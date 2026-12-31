class_name GSSkinSurfaces
extends RefCounted

## A skinned mesh's arrays as a dead body reads them, read once per mesh and kept (main thread only).
## [method Mesh.surface_get_arrays] copies a whole surface, and every broken limb and built body read it
## again: 8 ms a limb on a 31-bot kill frame. A mesh edited after its first death needs [method forget].

const CHANNEL := "player.ragdoll"

## Meshes kept before the cache starts over: a game has a handful of bodies, not hundreds.
const MAX_KEPT := 64

const NATIVE_CLASS := &"GSSimSkinMesh"

static var _kept: Dictionary = {}
## Mesh instance id to its `GSSimSkinMesh`.
static var _natives: Dictionary = {}
static var _known := -1


## Whether the loaded library sorts and bakes skinned meshes; asked once.
static func available() -> bool:
	if _known < 0:
		_known = 1 if ClassDB.class_has_method(NATIVE_CLASS, &"bake") else 0
	return _known == 1


## The `GSSimSkinMesh` that bakes [param mesh], reading the mesh if need be; null without GameSpice Sim.
static func native_of(mesh: Mesh) -> RefCounted:
	if mesh == null:
		return null
	var _surfaces := of(mesh)
	return _natives.get(mesh.get_instance_id())


## The readable surfaces of [param mesh] (skinned: vertices, bones and weights present), each a Dictionary with [code]surface verts normals uvs colors index bones weights per strongest by_bind samples[/code].
## [code]by_bind[b][/code] holds the first index (into [code]index[/code]) of every triangle whose first corner [code]b[/code] moves most; [code]samples[b][/code] every third vertex [code]b[/code] moves most.
static func of(mesh: Mesh) -> Array:
	return GSSimSkinMesh.surfaces(mesh, preload("gs_skin_surfaces.gd"))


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
