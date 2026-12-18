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


## The build's first stage: the figure, with the head, hidden and finger bones found.
func _build_figure() -> void:
	var figure := GSHumanoidFigure.new()
	figure.name = "Arms"
	# Arms at the eye stand on no floor: the figure's feet hang under the camera, and a floor lift there would move
	# the arms off their solved grips.
	figure.floor_mask = 0
	figure.at_eye = true
	add_child(figure)
	figure.build(drawn_look, height)
	_arms = figure
	var skeleton := figure.skeleton()

	if skeleton != null:
		_head = skeleton.find_bone("Head")

		for bone in HIDDEN_BONES:
			var i := skeleton.find_bone(bone)
			if i >= 0:
				_bones.append(i)

		for root in FINGER_ROOTS:
			for side in [".L", ".R"]:
				var f := skeleton.find_bone(root + side)
				if f >= 0:
					_fingers.append(f)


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


## Gear is skinned into the body mesh, so it goes by dropping its triangles from this figure's own copy of the mesh.
## Hides every drawn thing under [param figure] but its body mesh: a body's second mesh (hair, a hat, a pack) or an
## overlay on a mount is never stripped, so it drew whole at the eye, a lock of hair floating beside the gun (FC's kill
## view, 2026-12-02). Only the arms are drawn in first person; the real hands are added after this.
static func _hide_strays(figure: GSHumanoidFigure) -> void:
	var body := figure.mesh()
	for node in figure.find_children("*", "GeometryInstance3D", true, false):  # perf-lint: allow node_lookup once per arms build
		if node != body:
			(node as GeometryInstance3D).visible = false


## [param arrays]' arms tapered at the forearm ([member forearm_taper]) and thickened ([member arm_girth]), in place.
func _reshape_arms(arrays: Array, skeleton: Skeleton3D, skin: Skin) -> void:  # perf-lint: allow untyped_array a surface-arrays list, untyped by the Mesh API
	if skin == null:
		return
	if sleeve_fit and real_hands:
		_fit_sleeves(arrays, skeleton, skin)
	if forearm_taper != 1.0:
		_taper_forearms(arrays, skeleton, skin, clampf(forearm_taper, 0.3, 1.5))
	if arm_girth != 1.0:
		_thicken_arms(arrays, skeleton, skin, clampf(arm_girth, 0.5, 2.5))


## Strips the figure's mesh to arms whole: [method _strip_begin], then [method _strip_phase] until it says done.
func _strip_gear(figure: GSHumanoidFigure) -> void:
	_strip_begin(figure)
	while not _strip_phase():
		pass


## The first of the strip's phases: the cached result when this body was stripped before (then [method _strip_phase]
## has nothing left), else the empty meshes the phases fill. The strip is the dearest part of a first build, so it runs
## in pieces ([method GSPlayerViewArms.build_step] does one a call): a surface's triangles dropped and the arms reshaped,
## its smoothing, its cap and one-arm copy.
func _strip_begin(figure: GSHumanoidFigure) -> void:
	_strip_phase_at = _STRIP_DONE
	var instance := figure.mesh()
	var skeleton := figure.skeleton()

	if instance == null or skeleton == null or instance.mesh == null:
		return

	var old := instance.mesh
	# The hide function by hash, never the Callable: a lambda held in this static outlives its script and corrupted the heap at exit.
	var cache_key := [old.get_instance_id(), mirror_support_forearm, sleeve_smooth_levels, forearm_taper, arm_girth, sleeve_fit and real_hands, hide_vertex_fn.hash()]  # perf-lint: allow alloc cold build stage, not per tick
	var hit: Array = _strip_cache.get(cache_key, [])  # perf-lint: allow all cold build stage, not per tick
	if not hit.is_empty() and hit[0] == old:
		instance.set_instance_shader_parameter(&"cut_region", hit[3])
		instance.mesh = hit[1]
		_two_arm_mesh = hit[1]
		_one_arm_mesh = hit[2]
		_cut_past_shoulder = hit[4]
		return
	_strip_old = old
	_strip_key = cache_key
	_strip_instance = instance
	_strip_skeleton = skeleton
	_strip_out = ArrayMesh.new()
	_strip_one = ArrayMesh.new()
	_strip_cut = _cut_region(skeleton, instance.skin)
	_strip_surface = 0
	_strip_phase_at = _STRIP_REDUCE if old.get_surface_count() > 0 else _STRIP_FINISH


## One piece of the strip; true once it is whole (and when none is pending).
func _strip_phase() -> bool:
	match _strip_phase_at:
		_STRIP_REDUCE:
			_strip_reduce()
			_strip_phase_at = _STRIP_SMOOTH
		_STRIP_SMOOTH:
			_strip_arrays = _SMOOTH.subdivide(_strip_arrays, sleeve_smooth_levels)
			_strip_phase_at = _STRIP_CAP
		_STRIP_CAP:
			_strip_cap()
			_strip_surface += 1
			_strip_phase_at = _STRIP_REDUCE if _strip_surface < _strip_old.get_surface_count() else _STRIP_FINISH
		_STRIP_FINISH:
			_strip_finish()
			_strip_phase_at = _STRIP_DONE
			return true
		_:
			return true
	return false


## The surface's triangles without the gear, the arms reshaped, the rest positions and the hidden bones' triangles gone.
func _strip_reduce() -> void:
	var old := _strip_old
	var s := _strip_surface
	var instance := _strip_instance
	var skeleton := _strip_skeleton
	var arrays := old.surface_get_arrays(s)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var per := bones.size() / maxi(verts.size(), 1)
	var gear := PackedByteArray()
	gear.resize(verts.size())

	for v in verts.size():
		if per < 1 or weights.size() < verts.size() * per:
			break

		var best := 0
		for k in per:
			if weights[v * per + k] > weights[v * per + best]:
				best = k

		var bone := StringName(skeleton.get_bone_name(bones[v * per + best]))  # perf-lint: allow alloc cold build stage, not per tick
		gear[v] = 1 if _is_gear(bone, verts[v]) else 0

	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if index.is_empty():
		index.resize(verts.size())
		for i in verts.size():
			index[i] = i

	var kept := PackedInt32Array()
	for t in range(0, index.size() - 2, 3):
		if gear[index[t]] == 0 and gear[index[t + 1]] == 0 and gear[index[t + 2]] == 0:
			kept.append_array(index.slice(t, t + 3))

	arrays[Mesh.ARRAY_INDEX] = kept
	_reshape_arms(arrays, skeleton, instance.skin)
	arrays[Mesh.ARRAY_CUSTOM0] = _rest_positions(arrays[Mesh.ARRAY_VERTEX])
	if mirror_support_forearm and instance.skin != null:
		_mirror_forearm(arrays, skeleton, instance.skin)
	# Shrunk to a point, a hidden bone still pulls every vertex that carries any of its weight: the collar and hip
	# triangles blended onto the head or a leg stretched into a skin wedge across the lower view (PLAYLOT).
	arrays[Mesh.ARRAY_INDEX] = _keep_off(arrays, skeleton, instance.skin, HIDDEN_BONES)
	_strip_arrays = arrays


## The surface's shoulder cut closed and its one-arm copy.
func _strip_cap() -> void:
	var old := _strip_old
	var s := _strip_surface
	var instance := _strip_instance
	var skeleton := _strip_skeleton
	var arrays := _strip_arrays
	# The shoulder cut leaves each sleeve end open; a cap closes it (a hollow ring on the support arm of a two-handed gun otherwise).
	arrays = _CAP.cut_and_cap(arrays, _strip_cut)
	_strip_out.add_surface_from_arrays(old.surface_get_primitive_type(s), arrays, [], {}, GSViewArmsMaterial.REST_FORMAT)  # perf-lint: allow alloc cold build stage, not per tick
	_strip_out.surface_set_material(s, old.surface_get_material(s))
	var one := arrays.duplicate()  # perf-lint: allow alloc cold build stage, not per tick
	one[Mesh.ARRAY_INDEX] = _keep_off(arrays, skeleton, instance.skin, LEFT_ARM_BONES)
	_strip_one.add_surface_from_arrays(old.surface_get_primitive_type(s), one, [], {}, GSViewArmsMaterial.REST_FORMAT)  # perf-lint: allow alloc cold build stage, not per tick
	_strip_one.surface_set_material(s, old.surface_get_material(s))
	_strip_arrays = []  # perf-lint: allow alloc cold build stage, not per tick


## The strip's last piece: the cut handed to the material, the meshes seated and cached.
func _strip_finish() -> void:
	var instance := _strip_instance
	# The material discards the same region per pixel; it must hear this body's, not the kit's.
	instance.set_instance_shader_parameter(&"cut_region", _strip_cut)
	instance.mesh = _strip_out
	_two_arm_mesh = _strip_out
	_one_arm_mesh = _strip_one
	_strip_cache[_strip_key] = [_strip_old, _strip_out, _strip_one, _strip_cut, _cut_past_shoulder]  # perf-lint: allow alloc cold build stage, not per tick
	_strip_old = null
	_strip_instance = null
	_strip_skeleton = null
	_strip_out = null
	_strip_one = null


## [param arrays]' triangle indices less the triangles with a vertex carrying more than [constant TOUCH_WEIGHT] on a bone
## at or under one of [param roots].
func _keep_off(arrays: Array, skeleton: Skeleton3D, skin: Skin, roots: Array[String]) -> PackedInt32Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var n := verts.size()
	var per := bones.size() / maxi(n, 1)
	if per < 1 or weights.size() < n * per:
		return index
	var under := {}
	var touch := PackedByteArray()
	touch.resize(n)
	for v in n:
		for k in per:
			if weights[v * per + k] <= TOUCH_WEIGHT:
				continue
			var b := bones[v * per + k]
			if not under.has(b):
				under[b] = _under(skeleton, _bind_bone(skeleton, skin, b) if skin != null else b, roots)
			if under[b]:
				touch[v] = 1
				break
	var kept := PackedInt32Array()
	for t in range(0, index.size() - 2, 3):
		if touch[index[t]] == 0 and touch[index[t + 1]] == 0 and touch[index[t + 2]] == 0:
			kept.append_array(index.slice(t, t + 3))
	# A surface wholly on those bones keeps one empty triangle: an empty one fails to build, and the surfaces after it
	# would shift onto the wrong materials.
	if kept.is_empty() and n > 0:
		kept = PackedInt32Array([0, 0, 0])
	return kept


## The shoulder cut for this body, scaled from its own right upper arm: a registered body's arms are shorter than the kit's, and the
## kit's region took its whole upper arm and the top of its forearm, leaving torn flaps and no elbow.
func _cut_region(skeleton: Skeleton3D, skin: Skin) -> Vector2:
	var shoulder := Vector3.ZERO
	var elbow := Vector3.ZERO
	var found := 0
	if skin != null:
		for b in skin.get_bind_count():
			var bone := _bind_bone(skeleton, skin, b)
			if bone < 0:
				continue
			var bone_name := skeleton.get_bone_name(bone)
			if bone_name == "UpperArm.R":
				shoulder = skin.get_bind_pose(b).affine_inverse().origin
				found |= 1
			elif bone_name == "LowerArm.R":
				elbow = skin.get_bind_pose(b).affine_inverse().origin
				found |= 2
	var cut := Vector2(_CAP.CUT_X, _CAP.CUT_Y) if found != 3 else _CAP.cut_for(shoulder, elbow)
	var from := absf(shoulder.x) if found == 3 else _CAP.KIT_SHOULDER.x
	_cut_past_shoulder = maxf(cut.x - from, 0.0)
	return cut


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
	# A rig whose finger roots all sit on one point (the kit) roots them at the wrist, not the knuckles: the forearm runs to
	# there, and PALM_AT of the way took its far half, so the reach drew an elbow stub and a hand floating on the grip
	# (prop hunt's real_match judge, 2026-12-02).
	if index.is_finite() and index.distance_to(root) < 0.01:
		return absf(root.x)
	return absf(lerpf(elbow.x, root.x, PALM_AT))


func _under(skeleton: Skeleton3D, bone: int, roots: Array[String]) -> bool:
	while bone >= 0:
		if skeleton.get_bone_name(bone) in roots:
			return true
		bone = skeleton.get_bone_parent(bone)
	return false


## The two real hands, coloured as the kit's own hand is drawn: the arms' material and its hand's spot on the atlas.
func _make_hands(figure: GSHumanoidFigure) -> void:
	var instance := figure.mesh()
	var material: Material = instance.material_override if instance.material_override != null else instance.get_active_material(0)
	# A registered body's hands draw with the stock body's material (GSViewArmsMaterial.for_hands), so they read the stock
	# body's atlas, and both read its firing hand's spot: the registered body's UVs landed each hand on a different stock swatch,
	# a dark-brown firing hand beside a tan support one (FC sniper judge 2026-12-07).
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


## Each vertex's rest position for [GSViewArmsMaterial]'s pattern, four floats a vertex.
func _rest_positions(verts: PackedVector3Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(verts.size() * 4)
	for v in verts.size():
		out[v * 4] = verts[v].x
		out[v * 4 + 1] = verts[v].y
		out[v * 4 + 2] = verts[v].z
		out[v * 4 + 3] = 1.0
	return out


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


## Scales both arms about their bones in the bind pose to [constant SLEEVE_ELBOW_RADIUS] at the elbow, easing to
## [constant SLEEVE_WRIST_RADIUS] at the wrist; the upper arm takes the elbow's factor, so the two meet. Lengths are kept.
func _fit_sleeves(arrays: Array, skeleton: Skeleton3D, skin: Skin) -> void:  # perf-lint: allow untyped_array a surface-arrays list, untyped by the Mesh API
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var n := verts.size()
	var per := bones.size() / maxi(n, 1)
	if per < 1 or weights.size() < n * per:
		return
	var at := {}  # perf-lint: allow alloc once per cached mesh build
	# bind -> [side ".L"/".R", is forearm]
	var role := {}  # perf-lint: allow alloc once per cached mesh build
	for b in skin.get_bind_count():
		var bone := _bind_bone(skeleton, skin, b)
		if bone < 0:
			continue
		var bone_name := skeleton.get_bone_name(bone)
		at[bone_name] = skin.get_bind_pose(b).affine_inverse().origin
		if bone_name.begins_with("UpperArm.") or bone_name.begins_with("LowerArm."):
			role[b] = [bone_name.right(2), bone_name.begins_with("LowerArm.")]  # perf-lint: allow alloc once per cached mesh build
	var best_of := PackedInt32Array()  # perf-lint: allow alloc once per cached mesh build
	best_of.resize(n)
	var t_of := PackedFloat32Array()  # perf-lint: allow alloc once per cached mesh build
	t_of.resize(n)
	# side -> [elbow sum, elbow count, wrist sum, wrist count], from the forearm's own rings.
	var rings := {".L": [0.0, 0, 0.0, 0], ".R": [0.0, 0, 0.0, 0]}  # perf-lint: allow alloc once per cached mesh build
	for v in n:
		var best := 0
		for k in per:
			if weights[v * per + k] > weights[v * per + best]:
				best = k
		var bind := bones[v * per + best]
		best_of[v] = bind if role.has(bind) else -1
		if best_of[v] < 0:
			continue
		var r: Array = role[bind]  # perf-lint: allow untyped_array a [side, forearm] pair
		var a: Vector3 = at.get(("LowerArm" if r[1] else "UpperArm") + r[0], Vector3.ZERO)  # perf-lint: allow string_build once per cached mesh build
		var b2: Vector3 = at.get(("Middle1" if r[1] else "LowerArm") + r[0], a)  # perf-lint: allow string_build once per cached mesh build
		var along := b2 - a
		if along.length_squared() < 0.00000001:
			best_of[v] = -1
			continue
		var t := (verts[v] - a).dot(along) / along.length_squared()
		t_of[v] = t
		# The kit's sleeve ends at about 0.65 of the way to the knuckle root; past it are the mitt's own vertices.
		if r[1] and (t < 0.4 or (t > WRIST_BAND.x and t < WRIST_BAND.y)):
			var sum: Array = rings[r[0]]  # perf-lint: allow untyped_array a running sum
			var i := 0 if t < 0.4 else 2
			sum[i] += (verts[v] - a - along * t).length()
			sum[i + 1] += 1
	for v in n:
		if best_of[v] < 0:
			continue
		var r: Array = role[best_of[v]]  # perf-lint: allow untyped_array a [side, forearm] pair
		var sum: Array = rings[r[0]]  # perf-lint: allow untyped_array a running sum
		if sum[1] == 0 or sum[3] == 0:
			continue
		var elbow := clampf(SLEEVE_ELBOW_RADIUS / maxf(sum[0] / sum[1], 0.001), 0.2, 1.5)
		var wrist := clampf(SLEEVE_WRIST_RADIUS / maxf(sum[2] / sum[3], 0.001), 0.2, 1.5)
		var a: Vector3 = at.get(("LowerArm" if r[1] else "UpperArm") + r[0], Vector3.ZERO)  # perf-lint: allow string_build once per cached mesh build
		var along: Vector3 = at.get(("Middle1" if r[1] else "LowerArm") + r[0], a) - a  # perf-lint: allow string_build once per cached mesh build
		var t := t_of[v]
		var on := a + along * clampf(t, 0.0, 1.0)
		var f := lerpf(elbow, wrist, smoothstep(0.1, WRIST_BAND.x, t)) if r[1] else elbow
		verts[v] = on + (verts[v] - on) * f
	# The sleeve's cuff: a forearm vertex carries (1, 0, 0, t), t its place from the elbow to the knuckle root, so the
	# cloth shader can draw a hemmed ribbed cuff at the wrist. Any other vertex stays white, which the shader reads as
	# "no cuff" (an arm mesh without this array is white throughout). The red is the body's own: a registered body's
	# team shader dyes by it (its cloth mask), and a forced 1 dyed the first-person sleeve in the full side colour
	# while the body's own cloth took a sixth of it (fc_military's arm cloth is 0.17, fc_swat's 0): a maroon sleeve
	# over a green body in team modes (FC judge 2026-12-18). Other vertices keep the body's colour too.
	var had: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var colors := PackedColorArray()  # perf-lint: allow alloc once per cached mesh build
	colors.resize(n)
	for v in n:
		var forearm: bool = best_of[v] >= 0 and role[best_of[v]][1]
		var own := had[v] if had.size() == n else Color.WHITE
		colors[v] = Color(own.r, 0.0, 0.0, clampf(t_of[v], 0.0, 1.0)) if forearm else own
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_VERTEX] = verts


## Narrows each forearm toward its wrist in the bind pose: a vertex carried mostly by LowerArm.L/R moves toward the
## forearm's axis (the elbow joint to the middle finger's root) by [param wrist] at the wrist end, eased from the elbow, so
## the sleeve reads as a forearm, not a pipe of one girth. The elbow ring is left as built, so the upper arm still meets it.
func _taper_forearms(arrays: Array, skeleton: Skeleton3D, skin: Skin, wrist: float) -> void:  # perf-lint: allow untyped_array a surface-arrays list, untyped by the Mesh API
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var n := verts.size()
	var per := bones.size() / maxi(n, 1)
	if per < 1 or weights.size() < n * per:
		return
	var binds := skin.get_bind_count()
	var side_of := PackedInt32Array()  # perf-lint: allow alloc once per cached mesh build
	side_of.resize(binds)
	# The elbow and middle-finger root of the left arm, then of the right; [code]found[/code] has a bit per point seen.
	var ends := PackedVector3Array()  # perf-lint: allow alloc once per cached mesh build
	ends.resize(4)
	var found := 0
	for b in binds:
		var bone := _bind_bone(skeleton, skin, b)
		if bone < 0:
			continue
		var at := skin.get_bind_pose(b).affine_inverse().origin
		match skeleton.get_bone_name(bone):
			"LowerArm.L":
				ends[0] = at
				found |= 1
				side_of[b] = 1
			"Middle1.L":
				ends[1] = at
				found |= 2
			"LowerArm.R":
				ends[2] = at
				found |= 4
				side_of[b] = 2
			"Middle1.R":
				ends[3] = at
				found |= 8
	for v in n:
		var best := 0
		for k in per:
			if weights[v * per + k] > weights[v * per + best]:
				best = k
		var bind := bones[v * per + best]
		if bind < 0 or bind >= binds:
			continue
		var side := side_of[bind]
		if side == 0 or ((found >> ((side - 1) * 2)) & 3) != 3:
			continue
		var a := ends[(side - 1) * 2]
		var along := ends[(side - 1) * 2 + 1] - a
		var length := along.length()
		if length < 0.0001:
			continue
		var dir := along / length
		var s := (verts[v] - a).dot(dir)
		var on := a + dir * s
		verts[v] = on + (verts[v] - on) * lerpf(1.0, wrist, smoothstep(0.1, 0.8, s / length))
	arrays[Mesh.ARRAY_VERTEX] = verts


## Widens both arms about their bones in the bind pose: a vertex carried mostly by an UpperArm or LowerArm bone moves away
## from that bone's segment (the joint to the next joint) by [param girth], so the length is kept. Both segments meet at the
## elbow, so the two rings there move alike.
## The segment of a vertex on no arm bone.
const _NO_SEGMENT: Array = []  # perf-lint: allow untyped_array a [start, end] pair


func _thicken_arms(arrays: Array, skeleton: Skeleton3D, skin: Skin, girth: float) -> void:  # perf-lint: allow untyped_array a surface-arrays list, untyped by the Mesh API
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES] if arrays[Mesh.ARRAY_BONES] != null else PackedInt32Array()
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS] if arrays[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
	var n := verts.size()
	var per := bones.size() / maxi(n, 1)
	if per < 1 or weights.size() < n * per:
		return
	var binds := skin.get_bind_count()
	var at := {}  # perf-lint: allow alloc once per cached mesh build
	var bind_named := {}  # perf-lint: allow alloc once per cached mesh build
	for b in binds:
		var bone := _bind_bone(skeleton, skin, b)
		if bone >= 0:
			at[skeleton.get_bone_name(bone)] = skin.get_bind_pose(b).affine_inverse().origin
			bind_named[b] = skeleton.get_bone_name(bone)
	# bind -> [segment start, segment end]
	var segment := {}  # perf-lint: allow alloc once per cached mesh build
	for b in bind_named:
		var bone_name: String = bind_named[b]
		var side := bone_name.right(2)
		var next := ""
		if bone_name.begins_with("UpperArm."):
			next = "LowerArm" + side  # perf-lint: allow string_build once per cached mesh build
		elif bone_name.begins_with("LowerArm."):
			next = "Middle1" + side  # perf-lint: allow string_build once per cached mesh build
		if next != "" and at.has(next):
			segment[b] = [at[bone_name], at[next]]  # perf-lint: allow alloc once per cached mesh build
	for v in n:
		var best := 0
		for k in per:
			if weights[v * per + k] > weights[v * per + best]:
				best = k
		var ends: Array = segment.get(bones[v * per + best], _NO_SEGMENT)  # perf-lint: allow untyped_array a [start, end] pair
		if ends.is_empty():
			continue
		var a: Vector3 = ends[0]
		var along: Vector3 = ends[1] - a
		if along.length_squared() < 0.00000001:
			continue
		var on := a + along * clampf((verts[v] - a).dot(along) / along.length_squared(), 0.0, 1.0)
		verts[v] = on + (verts[v] - on) * girth
	arrays[Mesh.ARRAY_VERTEX] = verts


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


func _is_gear(bone: StringName, rest: Vector3) -> bool:
	if hide_vertex_fn.is_valid():
		return bool(hide_vertex_fn.call(bone, rest))

	# The trunk is never in a first-person view, but a kicked or lowered view showed its jacket as a flat block along the bottom edge.
	return (bone == PACK_BONE and rest.z < PACK_BEHIND) or bone in TRUNK_BONES
