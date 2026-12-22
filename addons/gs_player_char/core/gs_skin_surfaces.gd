class_name GSSkinSurfaces
extends RefCounted

## A skinned mesh's arrays as a dead body reads them, read once per mesh and kept (main thread only).
## [method Mesh.surface_get_arrays] copies a whole surface, and every broken limb and built body read it
## again: 8 ms a limb on a 31-bot kill frame. A mesh edited after its first death needs [method forget].

const CHANNEL := "player.ragdoll"

## Meshes kept before the cache starts over: a game has a handful of bodies, not hundreds.
const MAX_KEPT := 64

const NATIVE_CLASS := &"GSSimSkinMesh"

## Sort meshes and bake limbs in GameSpice Sim when it is loaded. A mesh already read keeps its side until [method forget].
static var native := true

static var _kept: Dictionary = {}
## Mesh instance id to its `GSSimSkinMesh`; a mesh the script sorted has none.
static var _natives: Dictionary = {}
static var _known := -1


## Whether the loaded library sorts and bakes skinned meshes; asked once.
static func available() -> bool:
	if _known < 0:
		_known = 1 if ClassDB.class_has_method(NATIVE_CLASS, &"bake") else 0
	return _known == 1


## The `GSSimSkinMesh` that bakes [param mesh], reading the mesh if need be, or null for the script.
static func native_of(mesh: Mesh) -> RefCounted:
	if not native or mesh == null:
		return null
	var _surfaces := of(mesh)
	return _natives.get(mesh.get_instance_id())


## The readable surfaces of [param mesh] (skinned: vertices, bones and weights present), each a Dictionary with [code]surface verts normals uvs colors index bones weights per strongest by_bind samples[/code].
## [code]by_bind[b][/code] holds the first index (into [code]index[/code]) of every triangle whose first corner [code]b[/code] moves most; [code]samples[b][/code] every third vertex [code]b[/code] moves most.
static func of(mesh: Mesh) -> Array:
	if mesh == null:
		return []
	var key := mesh.get_instance_id()
	if _kept.has(key):
		return _kept[key]
	if _kept.size() >= MAX_KEPT:
		_kept.clear()
		_natives.clear()
	var out: Array = []
	var sorter: RefCounted = ClassDB.instantiate(NATIVE_CLASS) if native and available() else null
	var all := sorter != null
	for surface in mesh.get_surface_count():
		var read := _read(mesh, surface)
		if not read.is_empty() and not _sort_native(read, sorter):
			_sort(read)
			all = false
		if not read.is_empty():
			out.append(read)
	_kept[key] = out
	if all:
		_natives[key] = sorter
	GSLog.debug(CHANNEL, "skin arrays read", {"mesh": mesh.resource_name, "surfaces": out.size()})
	return out


## Reads [param figure]'s skinned meshes now (under a loading cover), so its first death does not.
## Returns the surfaces read.
static func warm(figure: Node) -> int:
	var n := 0
	for mesh in GSRagdollScan.skinned_meshes(figure):
		n += of(mesh.mesh).size()
	return n


## Drops what was kept for [param mesh] (every mesh when null).
static func forget(mesh: Mesh = null) -> void:
	if mesh == null:
		_kept.clear()
		_natives.clear()
	else:
		var _e := _kept.erase(mesh.get_instance_id())
		var _n := _natives.erase(mesh.get_instance_id())


static func _read(mesh: Mesh, surface: int) -> Dictionary:
	var arrays := mesh.surface_get_arrays(surface)
	if arrays.size() <= Mesh.ARRAY_WEIGHTS or arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_BONES] == null:
		return {}
	if arrays[Mesh.ARRAY_WEIGHTS] == null:
		return {}
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	if verts.is_empty() or bones.is_empty():
		return {}
	return {
		"verts": verts,
		"normals": arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array(),
		"uvs": arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array(),
		# A team body's shader reads its vertex colour (how far to dye, the side marker): a piece without it dyed whole.
		"colors": arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray(),
		"surface": surface,
		"index": arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(verts.size())),
		"bones": bones,
		"weights": arrays[Mesh.ARRAY_WEIGHTS],
		"per": bones.size() / verts.size(),
	}


## Hands [param read] to [param sorter] and adds its [code]strongest by_bind samples[/code]. False leaves them to the script.
static func _sort_native(read: Dictionary, sorter: RefCounted) -> bool:
	if sorter == null:
		return false
	# perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	if not sorter.call(&"add", read["surface"], read["verts"], read["normals"], read["uvs"], read["colors"],
			read["bones"], read["weights"], read["index"]):
		return false
	var sorted: Array = sorter.call(&"sorted") # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	read["strongest"] = sorted[0]
	read["by_bind"] = sorted[1]
	read["samples"] = sorted[2]
	return true


static func _sort(read: Dictionary) -> void:
	var verts: PackedVector3Array = read["verts"]
	var bones: PackedInt32Array = read["bones"]
	var weights: PackedFloat32Array = read["weights"]
	var index: PackedInt32Array = read["index"]
	var per: int = read["per"]

	var strongest := PackedInt32Array()
	var _r := strongest.resize(verts.size())
	var top := -1
	for v in verts.size():
		var best := 0
		for k in per:
			if weights[v * per + k] > weights[v * per + best]:
				best = k
		strongest[v] = bones[v * per + best]
		top = maxi(top, strongest[v])

	# Plain Arrays while filling: a packed array read out of an Array is a copy, and appends to it are lost.
	var tris: Array = []
	var picks: Array = []
	for b in top + 1:
		tris.append([])
		picks.append([])
	for t in range(0, index.size() - 2, 3):
		var bind := strongest[index[t]]
		if bind >= 0:
			(tris[bind] as Array).append(t)
	for v in range(0, verts.size(), 3):
		var bind := strongest[v]
		if bind >= 0:
			(picks[bind] as Array).append(verts[v])
	var by_bind: Array[PackedInt32Array] = []
	var samples: Array[PackedVector3Array] = []
	for b in top + 1:
		by_bind.append(PackedInt32Array(tris[b]))
		samples.append(PackedVector3Array(picks[b]))

	read["strongest"] = strongest
	read["by_bind"] = by_bind
	read["samples"] = samples
