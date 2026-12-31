extends "gs_player_view_arms_state.gd"

const _SMOOTH := preload("gs_view_arms_smooth.gd")
const _CAP := preload("gs_view_arms_cap.gd")

## The build-time half of [GSPlayerViewArms]: stripping the figure's mesh down to arms and hands.


## The stripped meshes per source body mesh and mirror flag, as [source, two-arm, one-arm]: the strip walks every vertex in GDScript (10 ms a build),
## and it reads only the body's mesh and skeleton, never the look, so a second arms rig on the same body reuses the first one's meshes. The
## source is held, so its id cannot be reused by another mesh.
static var _strip_cache: Dictionary = {}
## The atlas spot of a stripped mesh's hand per mesh id and side.
static var _hand_uv_cache: Dictionary = {}

## The strip in progress ([method _strip_begin]): what it reads, what it fills, and the phase to run next.
const _STRIP_DONE := 0
const _STRIP_REDUCE := 1
const _STRIP_SMOOTH := 2
const _STRIP_CAP := 3
const _STRIP_FINISH := 4
var _strip_phase_at := 0
var _strip_begun := false
var _strip_surface := 0
var _strip_old: Mesh = null
var _strip_key: Array = []  # perf-lint: allow untyped_array cold build stage, not per tick
var _strip_instance: MeshInstance3D = null
var _strip_skeleton: Skeleton3D = null
var _strip_out: ArrayMesh = null
var _strip_one: ArrayMesh = null
var _strip_cut := Vector2.ZERO
var _strip_arrays: Array = []  # perf-lint: allow untyped_array a surface-arrays list, untyped by the Mesh API


## The build's second stage, after the strip ([method _strip_phase]): strays hidden, the palm measured, the arms' material.
func _build_dress(figure: GSHumanoidFigure) -> void:
	var skeleton := figure.skeleton()
	_hide_strays(figure)
	if skeleton != null and figure.mesh() != null and figure.mesh().skin != null:
		_palm_x = _palm_from(skeleton, figure.mesh().skin)
	if figure.mesh() != null:
		figure.mesh().cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if detailed and figure.mesh() != null:
		figure.mesh().material_override = GSViewArmsMaterial.for_look(drawn_look, long_sleeves, glove_colour, sleeve_colour)
		_detail_on = true


## Gear is skinned into the body mesh, so it goes by dropping its triangles from this figure's own mesh copy. Hides every drawn thing under [param figure] but its body mesh:
## a second mesh (hair, a hat, a pack) or a mounted overlay is never stripped, so it would draw whole at the eye (a lock of hair floating beside the gun).
## Only the arms are drawn in first person; the real hands are added after this.
static func _hide_strays(figure: GSHumanoidFigure) -> void:
	var body := figure.mesh()
	for node in figure.find_children("*", "GeometryInstance3D", true, false):  # perf-lint: allow node_lookup once per arms build
		if node != body:
			(node as GeometryInstance3D).visible = false


## Strips the figure's mesh to arms whole: [method _strip_begin], then [method _strip_phase] until it says done.
func _strip_gear(figure: GSHumanoidFigure) -> void:
	_strip_begin(figure)
	while not _strip_phase():
		pass


## [member hide_vertex_fn] in the strip cache's key. A Callable's hash takes in the object it is bound to, so [method GSPlayerViewArms.not_arm]
## bound to each rig stripped the same body again for every rig (a kill view's spike): static, it is keyed by its script instead.
func _hide_key() -> int:
	if hide_vertex_fn.is_standard() and hide_vertex_fn.get_method() == &"not_arm" and hide_vertex_fn.get_object() == self:
		return hash([&"not_arm", (get_script() as Script).get_instance_id()])  # perf-lint: allow alloc cold build stage, not per tick
	return hide_vertex_fn.hash()


## The first of the strip's phases: the cached result when this body was stripped before ([method _strip_phase] then has nothing left), else the empty meshes the phases fill.
## The strip is the dearest part of a first build, so it runs in pieces ([method GSPlayerViewArms.build_step] does one a call):
## a surface's triangles dropped and the arms reshaped, its smoothing, its cap and one-arm copy.
func _strip_begin(figure: GSHumanoidFigure) -> void:
	GSSimViewArms.strip_begin(self)


## One piece of the strip; true once it is whole (and when none is pending).
func _strip_phase() -> bool:
	return GSSimViewArms.strip_step(self)


## Where [param skeleton]'s palm starts, rest |x|: [constant PALM_AT] of the way from the right elbow to its middle finger
## root, from [param skin]'s bind poses; the root itself on a rig whose finger roots all sit at the wrist. 0 when either
## is missing.
func _palm_from(skeleton: Skeleton3D, skin: Skin) -> float:
	var elbow := Vector3.INF
	var root := Vector3.INF
	var index := Vector3.INF
	for b in skin.get_bind_count():
		var bone := _bind_bone(skeleton, skin, b)
		if bone < 0:
			continue
		var bone_name := skeleton.get_bone_name(bone)
		if bone_name == "LowerArm.R":
			elbow = skin.get_bind_pose(b).affine_inverse().origin
		elif bone_name == "Middle1.R":
			root = skin.get_bind_pose(b).affine_inverse().origin
		elif bone_name == "Index1.R":
			index = skin.get_bind_pose(b).affine_inverse().origin
	if not elbow.is_finite() or not root.is_finite():
		return 0.0
	# A rig whose finger roots all sit on one point (the kit) roots them at the wrist, not the knuckles: the forearm runs to there, and PALM_AT of the way takes its far half,
	# so the reach would draw an elbow stub and a hand floating on the grip.
	if index.is_finite() and index.distance_to(root) < 0.01:
		return absf(root.x)
	return absf(lerpf(elbow.x, root.x, PALM_AT))


## The two real hands, coloured as the kit's own hand is drawn: the arms' material and its hand's spot on the atlas.
func _make_hands(figure: GSHumanoidFigure) -> void:
	var instance := figure.mesh()
	var material: Material = instance.material_override if instance.material_override != null else instance.get_active_material(0)
	# A registered body's hands draw with the stock body's material (GSViewArmsMaterial.for_hands), so they read the stock atlas, and both read its firing hand's spot:
	# the registered body's UVs would land each hand on a different stock swatch (a dark-brown firing hand beside a tan support one).
	var registered := material is ShaderMaterial and GSHumanoidLook.registered.has(look.body)
	var stock_uv := _stock_hand_uv() if registered else Vector2.ZERO
	for right in [true, false]:
		var hand := GSViewHand.new()
		hand.name = "HandR" if right else "HandL"
		hand.right = right
		hand.skin_uv = stock_uv if registered else _hand_uv(instance, figure.skeleton(), ".R" if right else ".L")
		hand.material = GSViewArmsMaterial.for_hands(drawn_look, long_sleeves, glove_colour) if registered else material
		hand.build()
		hand.visible = false
		add_child(hand)
		_hands.append(hand)


## The atlas spot of the kit hand on [param side] (".R"): the UV of a vertex bound mostly to a finger root, so a gloved
## outfit's hands stay gloved. Vector2.ZERO when the mesh has none.
func _hand_uv(instance: MeshInstance3D, skeleton: Skeleton3D, side: String) -> Vector2:
	var mesh := instance.mesh
	var uv_key := [mesh.get_instance_id(), side]
	var cached: Array = _hand_uv_cache.get(uv_key, [])
	if not cached.is_empty() and cached[0] == mesh:
		return cached[1]
	var found := _scan_hand_uv(instance, skeleton, side)
	_hand_uv_cache[uv_key] = [mesh, found]
	return found


## The stock body's (matt) firing-hand atlas spot, read once from its model; Vector2.ZERO when it does not load.
func _stock_hand_uv() -> Vector2:
	if _hand_uv_cache.has(&"stock"):
		return _hand_uv_cache[&"stock"]
	var found := Vector2.ZERO
	var packed := GSHumanoidAssets.scene(GSHumanoidAssets.body_path(&"matt"))
	if packed != null:
		var model := packed.instantiate()
		var skeleton := model.find_children("*", "Skeleton3D", true, false)  # perf-lint: allow node_lookup once, cached
		var meshes := model.find_children("*", "MeshInstance3D", true, false)  # perf-lint: allow node_lookup once, cached
		if not skeleton.is_empty() and not meshes.is_empty():
			found = _scan_hand_uv(meshes[0] as MeshInstance3D, skeleton[0] as Skeleton3D, ".R")
		model.free()
	_hand_uv_cache[&"stock"] = found
	return found


func _scan_hand_uv(instance: MeshInstance3D, skeleton: Skeleton3D, side: String) -> Vector2:
	var mesh := instance.mesh
	for s in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(s)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var n := uvs.size()
		var per := bones.size() / maxi(n, 1)
		if n == 0 or per < 1 or weights.size() < n * per:
			continue
		for v in n:
			var best := 0
			for k in per:
				if weights[v * per + k] > weights[v * per + best]:
					best = k
			if weights[v * per + best] < 0.9:
				continue
			var b := bones[v * per + best]
			var bone := _bind_bone(skeleton, instance.skin, b) if instance.skin != null else b
			if bone >= 0 and skeleton.get_bone_name(bone).trim_suffix(side) in FINGER_ROOTS and skeleton.get_bone_name(bone).ends_with(side):
				return uvs[v]
	return Vector2.ZERO


## Replaces the support forearm and hand with the firing ones mirrored across the body (x = the forearms' midpoint).
## A body's one-sided forearm gear (a bandage's loose wraps) otherwise crosses the view as torn-looking strips.
func _mirror_forearm(arrays: Array, skeleton: Skeleton3D, skin: Skin) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var n := verts.size()
	var per := bones.size() / maxi(n, 1)
	var bind_of := {}
	var at := {}
	for b in skin.get_bind_count():
		var bone := _bind_bone(skeleton, skin, b)
		if bone >= 0:
			bind_of[skeleton.get_bone_name(bone)] = b
			at[skeleton.get_bone_name(bone)] = skin.get_bind_pose(b).affine_inverse().origin
	if per < 1 or weights.size() < n * per or not at.has("LowerArm.L") or not at.has("LowerArm.R"):
		return
	var l: Vector3 = at["LowerArm.L"]
	var r: Vector3 = at["LowerArm.R"]
	if absf(l.y - r.y) > 0.01 or absf(l.z - r.z) > 0.01:
		return
	var mid := (l.x + r.x) * 0.5
	var side := PackedByteArray()
	side.resize(n)
	for v in n:
		var best := 0
		for k in per:
			if weights[v * per + k] > weights[v * per + best]:
				best = k
		side[v] = _forearm_side(skeleton, skin, bones[v * per + best])
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var kept := PackedInt32Array()
	var copied := {}
	var added := PackedInt32Array()
	for t in range(0, index.size() - 2, 3):
		var tri := [index[t], index[t + 1], index[t + 2]]
		if side[tri[0]] == 1 and side[tri[1]] == 1 and side[tri[2]] == 1:
			continue
		kept.append_array(index.slice(t, t + 3))
		if side[tri[0]] == 2 and side[tri[1]] == 2 and side[tri[2]] == 2:
			for c in [0, 2, 1]:
				if not copied.has(tri[c]):
					copied[tri[c]] = n + copied.size()
					added.append(tri[c])
				kept.append(copied[tri[c]])
	for a in arrays.size():
		var src = arrays[a]
		if a == Mesh.ARRAY_INDEX or not (src is PackedVector3Array or src is PackedFloat32Array or src is PackedVector2Array or src is PackedInt32Array or src is PackedColorArray):
			continue
		var w: int = src.size() / n
		for v in added:
			for k in w:
				var value = src[v * w + k]
				if a == Mesh.ARRAY_VERTEX:
					value = Vector3(2.0 * mid - value.x, value.y, value.z)
				elif a == Mesh.ARRAY_NORMAL:
					value = Vector3(-value.x, value.y, value.z)
				elif a == Mesh.ARRAY_TANGENT and (k == 0 or k == 3):
					value = -value
				elif a == Mesh.ARRAY_BONES:
					value = bind_of.get(String(skeleton.get_bone_name(_bind_bone(skeleton, skin, value))).trim_suffix(".R") + ".L", value)
				src.append(value)
		arrays[a] = src
	arrays[Mesh.ARRAY_INDEX] = kept


## A sleeved forearm's radius at the elbow and over a gloved wrist (metres, life size like [GSViewHand]); the glove's
## cuff is 0.025 by 0.02, so the sleeve's end just covers it.
const SLEEVE_ELBOW_RADIUS := 0.055
const SLEEVE_WRIST_RADIUS := 0.034
## Where the kit's wrist ring lies along the elbow-to-knuckle-root axis (0 to 1).
const WRIST_BAND := Vector2(0.55, 0.7)


## Widens both arms about their bones in the bind pose: a vertex carried mostly by an UpperArm or LowerArm bone moves away from that bone's segment (joint to next joint) by [param girth],
## so the length is kept. Both segments meet at the elbow, so the two rings there move alike. The segment of a vertex on no arm bone.
const _NO_SEGMENT: Array = []  # perf-lint: allow untyped_array a [start, end] pair


## 1 for a bind on the support forearm or hand (LowerArm.L and below), 2 on the firing one, else 0.
func _forearm_side(skeleton: Skeleton3D, skin: Skin, bind: int) -> int:
	var bone := _bind_bone(skeleton, skin, bind)
	while bone >= 0:
		var bone_name := skeleton.get_bone_name(bone)
		if bone_name == "LowerArm.L":
			return 1
		if bone_name == "LowerArm.R":
			return 2
		bone = skeleton.get_bone_parent(bone)
	return 0


func _bind_bone(skeleton: Skeleton3D, skin: Skin, bind: int) -> int:
	return skeleton.find_bone(skin.get_bind_name(bind)) if skin.get_bind_name(bind) != &"" else skin.get_bind_bone(bind)
