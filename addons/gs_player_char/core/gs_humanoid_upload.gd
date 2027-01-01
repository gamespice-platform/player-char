extends RefCounted

## An uploaded humanoid clip posed onto the people's rig, whatever its own rig: bones along any axis, T-pose or A-pose at rest, any units or facing, with or without a skin.
## Every frame each source bone's turn since rest is taken in scene space and given to the kit's bone, so nothing depends on bone roll. Used by [method GSHumanoidActions.from_upload].

const Actions := preload("gs_humanoid_actions.gd")

const FPS := 20.0

## The profile bone at the far end of a limb bone: which way the limb points at rest is read between the two.
const LIMB_END := {"UpperArm": "LowerArm", "LowerArm": "Hand", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}
## The kit bone at the far end of the kit's own limb bone.
const KIT_LIMB_END := {"UpperArm": "LowerArm", "LowerArm": "Middle1", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}

## A clip that turns a leg or the hips further than this from its rest (radians), or moves the hips further than
## [constant BODY_SHIFT] hip heights, needs the whole body; anything less is an upper-body gesture that plays over a walk.
const BODY_TURN := 0.35
const BODY_SHIFT := 0.08
## The hips never leave the player's spot by more than this many hip heights: a clip that travels must not draw a body
## away from the player it belongs to.
const MAX_SHIFT := 1.0

## The source as one flat list, a parent before its children: scene nodes and the bones of its skeletons alike (a clip
## without a skin has no skeleton, only nodes).
var _names := PackedStringArray()
var _parents := PackedInt32Array()
var _rests: Array[Transform3D] = []
## Per entry: the node it is, and its bone there (-1 for the node itself).
var _entry_nodes: Array[Node3D] = []
var _entry_bones := PackedInt32Array()
## Per entry: the clip's rotation, position and scale track, -1 for none.
var _tracks := PackedInt32Array()
## Profile bone -> entry.
var _bones: Dictionary = {}
## The entries a mapped bone's place depends on, in order.
var _used := PackedInt32Array()


## [param source], an animation of [param scene] played by [param player], as a clip of [param skeleton] with its tracks
## under [param prefix], starting from [param idle]'s first frame (the rests when null). A clip that needs the whole body
## carries the meta [constant GSHumanoidActions.META_FULL_BODY].
static func retarget(scene: Node, player: AnimationPlayer, source: Animation, skeleton: Skeleton3D, prefix: String, idle: Animation = null) -> GSResult:
	var me := new()
	me._read(scene, player, source)
	var named := 0
	var moved := 0
	for bone: String in me._bones:
		if Actions.KIT_BONES.has(bone):
			named += 1
			moved += 1 if me._is_moved(me._bones[bone]) else 0
	# Counted on the rig, not the clip: a track that never leaves the rest is dropped when the file is read, so a nod has two.
	if named < Actions.MIN_UPLOAD_BONES or moved == 0:
		return GSResult.fail(GSError.CODE_INVALID, "the clip moves too few humanoid bones", "%d named, %d moved" % [named, moved])
	return GSResult.success(me._made(source, skeleton, prefix, idle))


func _read(scene: Node, player: AnimationPlayer, source: Animation) -> void:
	var paths := {}
	var root := player.get_node_or_null(player.root_node) if player.is_inside_tree() or player.get_parent() != null else null
	if root == null:
		root = scene
	_add_node(scene, -1, root, paths)
	_tracks.resize(_names.size() * 3)
	_tracks.fill(-1)
	const KINDS := {Animation.TYPE_ROTATION_3D: 0, Animation.TYPE_POSITION_3D: 1, Animation.TYPE_SCALE_3D: 2}
	for t in source.get_track_count():
		var kind: int = KINDS.get(source.track_get_type(t), -1)
		var entry: int = paths.get(String(source.track_get_path(t)), -1)
		if kind >= 0 and entry >= 0:
			_tracks[entry * 3 + kind] = t
	_name_bones()
	mark_used()


## The rig of [param scene] alone, without a clip; [method mark_used] is the caller's, after it has settled the bones.
func read_rig(scene: Node) -> void:
	_add_node(scene, -1, scene, {})
	_name_bones()


func _name_bones() -> void:
	for i in _names.size():
		var bone := Actions.profile_bone_of(_names[i])
		if bone != "" and not _bones.has(bone):
			_bones[bone] = i


# hot-script: rules runs when a figure or look is built or changes. Per-tick work here: WRITE IT IN RUST.
func mark_used() -> void:
	var used := {}
	for bone: String in _bones:
		var i: int = _bones[bone]
		while i >= 0 and not used.has(i):
			used[i] = true
			i = _parents[i]
	for i in _names.size():
		if used.has(i):
			_used.append(i)


func _add_node(node: Node, parent: int, root: Node, paths: Dictionary) -> void:
	var here := parent
	if node is Node3D:
		here = _add(String(node.name), parent, (node as Node3D).transform, node as Node3D)
		var path := String(root.get_path_to(node)) if root == node or root.is_ancestor_of(node) else String(node.name)
		paths[path] = here
		if node is Skeleton3D:
			_add_bones(node as Skeleton3D, here, path, paths)
	for child in node.get_children():
		_add_node(child, here, root, paths)


func _add_bones(skeleton: Skeleton3D, node: int, path: String, paths: Dictionary) -> void:
	var at := {-1: node}
	var left := range(skeleton.get_bone_count())
	# A bone may be listed before its parent.
	while not left.is_empty():
		var later := []
		for i: int in left:
			var parent := skeleton.get_bone_parent(i)
			if not at.has(parent):
				later.append(i)
				continue
			at[i] = _add(skeleton.get_bone_name(i), at[parent], skeleton.get_bone_rest(i), skeleton, i)
			paths["%s:%s" % [path, skeleton.get_bone_name(i)]] = at[i]
		if later.size() == left.size():
			return
		left = later


func _add(named: String, parent: int, rest: Transform3D, node: Node3D, bone: int = -1) -> int:
	_names.append(named)
	_entry_nodes.append(node)
	_entry_bones.append(bone)
	_parents.append(parent)
	_rests.append(rest)
	return _names.size() - 1


func _is_moved(entry: int) -> bool:
	return _tracks[entry * 3] >= 0 or _tracks[entry * 3 + 1] >= 0


## Every used entry's place in the scene at [param time] of [param source], or at rest when it is null.
func _places(source: Animation, time: float) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	out.resize(_names.size())
	for i in _used:
		var local := _rests[i]
		if source != null:
			var r := _tracks[i * 3]
			var p := _tracks[i * 3 + 1]
			var s := _tracks[i * 3 + 2]
			if r >= 0 or s >= 0:
				var turn := source.rotation_track_interpolate(r, time) if r >= 0 else _turn_of(local.basis).get_rotation_quaternion()
				var size := source.scale_track_interpolate(s, time) if s >= 0 else local.basis.get_scale()
				local.basis = Basis(turn.normalized()) * Basis.from_scale(size)
			if p >= 0:
				local.origin = source.position_track_interpolate(p, time)
		out[i] = local if _parents[i] < 0 else out[_parents[i]] * local
	return out


## [param basis] without its scale; a flattened one (a bone scaled to nothing) is no turn.
static func _turn_of(basis: Basis) -> Basis:
	return basis.orthonormalized() if absf(basis.determinant()) > 1e-18 else Basis.IDENTITY


## The middle of the hip joints (else the hips bone): what the body turns about.
func _hip_centre(at: Array[Transform3D]) -> Vector3:
	if _bones.has("LeftUpperLeg") and _bones.has("RightUpperLeg"):
		return (at[_bones["LeftUpperLeg"]].origin + at[_bones["RightUpperLeg"]].origin) * 0.5
	return at[_bones["Hips"]].origin if _bones.has("Hips") else Vector3.ZERO


## The turn from the scene to the kit's frame (+X its left, +Y up, +Z ahead), read from where the rest has its left and
## right. A rig with every bone in one place says nothing, and is taken to face +Z as glTF asks.
func _facing(rest: Array[Transform3D]) -> Basis:
	for pair: String in ["UpperLeg", "UpperArm", "Shoulder"]:
		if not (_bones.has("Left" + pair) and _bones.has("Right" + pair)):
			continue
		var across := rest[_bones["Left" + pair]].origin - rest[_bones["Right" + pair]].origin
		var up := Vector3.UP
		if _bones.has("Head"):
			var spine := rest[_bones["Head"]].origin - _hip_centre(rest)
			# glTF is Y-up; a rig lying on its back at rest was exported Z-up.
			if not spine.is_zero_approx() and spine.normalized().dot(up) < 0.7:
				up = spine.normalized()
		var x := across - up * across.dot(up)
		if x.length() > across.length() * 0.1 and x.length() > 1e-6:
			x = x.normalized()
			return Basis(x, up, x.cross(up)).transposed()
	return Basis.IDENTITY


## Which way the source's limb [param bone] (`LeftUpperArm`) points at rest in the kit's frame, or zero when it does not say.
func _limb_dir(bone: String, rest: Array[Transform3D], facing: Basis) -> Vector3:
	var side := "Left" if bone.begins_with("Left") else "Right"
	var part := bone.trim_prefix(side)
	var end: String = side + String(LIMB_END[part])
	if _bones.has(bone) and _bones.has(end):
		var along := rest[_bones[end]].origin - rest[_bones[bone]].origin
		if along.length() > 1e-6:
			return (facing * along).normalized()
	if part == "LowerArm" or part == "LowerLeg":
		return _limb_dir(side + part.replace("Lower", "Upper"), rest, facing)
	# A leg in one piece hangs straight; an arm in one piece is taken to rest as the kit's does.
	return Vector3.DOWN if part == "UpperLeg" else Vector3.ZERO


## How many kit units one source unit is, by the length of the legs (0: the source has no size, so its hips stay put).
func _scale(rest: Array[Transform3D], base: Array, skeleton: Skeleton3D) -> float:
	var kit := 0.0
	var own := 0.0
	var legs := ["UpperLeg", "LowerLeg", "Foot"]
	if _bones.has("LeftUpperLeg") and _bones.has("LeftLowerLeg") and _bones.has("LeftFoot"):
		for i in 2:
			own += rest[_bones["Left" + legs[i]]].origin.distance_to(rest[_bones["Left" + legs[i + 1]]].origin)
			kit += (base[skeleton.find_bone(legs[i] + ".L")] as Transform3D).origin.distance_to((base[skeleton.find_bone(legs[i + 1] + ".L")] as Transform3D).origin)
	else:
		own = absf(_hip_centre(rest).y)
		kit = (base[skeleton.find_bone("Hips")] as Transform3D).origin.y
	return kit / own if own > 1e-6 else 0.0


func _made(source: Animation, skeleton: Skeleton3D, prefix: String, idle: Animation) -> Animation:
	var count := skeleton.get_bone_count()
	var rests := []
	for i in count:
		rests.append(skeleton.get_bone_rest(i))
	var base_locals := GSHumanoidPoseMath._locals(idle, 0.0, skeleton) if idle != null else rests
	var base := GSHumanoidPoseMath._globals(base_locals, skeleton)
	var rest := _places(null, 0.0)
	var facing := _facing(rest)
	var kit := _Kit.new(skeleton, base, base_locals)
	# Per kit bone: the source entry that turns it, its rest turn undone, and the kit's base pose stood as the source rests.
	for bone: String in Actions.KIT_BONES:
		var from := bone
		if bone == "Chest" and _bones.has("UpperChest"):
			from = "UpperChest"  # the kit has one chest bone: it takes the top one's place in the scene
		if not _bones.has(from):
			continue
		var to := skeleton.find_bone("Body" if bone == "Hips" else String(Actions.KIT_BONES[bone]))
		if to < 0:
			continue
		var stand := Basis.IDENTITY
		var side := ".L" if bone.begins_with("Left") else ".R"
		var part := bone.trim_prefix("Left").trim_prefix("Right")
		if LIMB_END.has(part):
			var end := skeleton.find_bone(String(KIT_LIMB_END[part]) + side)
			var want := _limb_dir(bone, rest, facing)
			if end >= 0 and want != Vector3.ZERO:
				var now: Vector3 = ((base[end] as Transform3D).origin - (base[to] as Transform3D).origin).normalized()
				stand = Basis(Quaternion(now, want)) if now.dot(want) > -0.9999 else Basis(Vector3.BACK, PI)
		kit.drive(to, _bones[from], stand * (base[to] as Transform3D).basis)
	for side: String in [".L", ".R"]:
		var profile := "LeftFoot" if side == ".L" else "RightFoot"
		if not _bones.has(profile):
			profile = "LeftLowerLeg" if side == ".L" else "RightLowerLeg"
		kit.foot(side, _bones.get(profile, -1))

	var undo: Array[Basis] = []
	undo.resize(_names.size())
	for i in _used:
		undo[i] = _turn_of(rest[i].basis).transposed() * facing.transposed()
	var centre := _hip_centre(rest)
	var size := _scale(rest, base, skeleton)
	var tall: float = maxf(kit.hips.y, 0.01)
	var turns: Array[Basis] = []
	turns.resize(_names.size())
	turns.fill(Basis.IDENTITY)
	# Straightened legs reach further down than the idle's bent ones: the body stands that much higher.
	var lift := kit.ankle_base - kit.lowest_ankle(kit.pose(turns, Vector3.ZERO))

	var made := Animation.new()
	made.length = source.length
	var paths: Array[NodePath] = []
	for i in count:
		paths.append(NodePath("%s:%s" % [prefix, skeleton.get_bone_name(i)]))
		made.track_set_path(made.add_track(Animation.TYPE_ROTATION_3D), paths[i])
		made.track_set_path(made.add_track(Animation.TYPE_POSITION_3D), paths[i])
	var whole := false
	var frames := maxi(1, int(ceil(source.length * FPS)))
	for frame in frames + 1:
		var time := source.length * float(frame) / float(frames)
		var at := _places(source, time)
		for i in _used:
			turns[i] = (facing * _turn_of(at[i].basis) * undo[i]).orthonormalized()
		var shift := facing * (_hip_centre(at) - centre) * size
		var flat := Vector2(shift.x, shift.z).limit_length(tall * MAX_SHIFT)
		shift = Vector3(flat.x, clampf(shift.y, -tall * MAX_SHIFT, tall * MAX_SHIFT), flat.y)
		whole = whole or shift.length() > tall * BODY_SHIFT or _turns_body(turns)
		var locals := GSHumanoidPoseMath._back_to_locals(kit.pose(turns, shift + Vector3(0.0, lift, 0.0)), skeleton)
		for i in count:
			var local: Transform3D = locals[i]
			made.rotation_track_insert_key(i * 2, time, local.basis.orthonormalized().get_rotation_quaternion().normalized())
			made.position_track_insert_key(i * 2 + 1, time, local.origin)
	made.set_meta(Actions.META_FULL_BODY, whole)
	return made


func _turns_body(turns: Array[Basis]) -> bool:
	for bone: String in ["Hips", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg"]:
		if _bones.has(bone) and turns[_bones[bone]].get_rotation_quaternion().get_angle() > BODY_TURN:
			return true
	return false


## The kit's skeleton standing in its base pose, and posed by turns given in its own frame.
class _Kit extends RefCounted:
	var hips := Vector3.ZERO
	var ankle_base := 0.0
	var _base: Array = []
	var _locals: Array = []
	var _parents := PackedInt32Array()
	## Bones, a parent before its children.
	var _order := PackedInt32Array()
	## Per bone: the source entry whose turn it takes, -1 to follow its parent; and its basis before that turn.
	var _entry := PackedInt32Array()
	var _stood: Array[Basis] = []
	var _body := -1
	## Per foot: [foot, lower leg, pole target or -1, source entry or -1, the ankle in the lower leg's frame].
	var _feet: Array = []
	var _skeleton: Skeleton3D

	func _init(skeleton: Skeleton3D, base: Array, locals: Array) -> void:
		_skeleton = skeleton
		_base = base
		_locals = locals
		_body = skeleton.find_bone("Body")
		var hip := skeleton.find_bone("Hips")
		hips = (base[hip] as Transform3D).origin if hip >= 0 else Vector3.ZERO
		_entry.resize(base.size())
		_entry.fill(-1)
		_stood.resize(base.size())
		for i in base.size():
			_parents.append(skeleton.get_bone_parent(i))
			_stood[i] = (base[i] as Transform3D).basis
		var placed := {-1: true}
		while _order.size() < base.size():
			for i in base.size():
				if not placed.has(i) and placed.has(_parents[i]):
					placed[i] = true
					_order.append(i)

	func drive(bone: int, entry: int, stood: Basis) -> void:
		_entry[bone] = entry
		_stood[bone] = stood

	## The feet are controls off the root: each is put on the end of its own shin.
	func foot(side: String, entry: int) -> void:
		var foot_bone := _skeleton.find_bone("Foot" + side)
		var knee := _skeleton.find_bone("LowerLeg" + side)
		if foot_bone < 0 or knee < 0:
			return
		var ankle: Vector3 = (_base[knee] as Transform3D).affine_inverse() * (_base[foot_bone] as Transform3D).origin
		_feet.append([foot_bone, knee, _skeleton.find_bone("PoleTarget" + side), entry, ankle])
		ankle_base = lowest_ankle(_base)

	func lowest_ankle(pose_g: Array) -> float:
		var low := INF
		for f: Array in _feet:
			low = minf(low, (pose_g[f[0]] as Transform3D).origin.y)
		return low if low < INF else 0.0

	func pose(turns: Array[Basis], shift: Vector3) -> Array:
		var g := []
		g.resize(_base.size())
		for i in _order:
			var parent := _parents[i]
			var at: Transform3D = _locals[i] if parent < 0 else (g[parent] as Transform3D) * (_locals[i] as Transform3D)
			var entry := _entry[i]
			if entry >= 0:
				at.basis = turns[entry] * _stood[i]
			if i == _body:
				var turn := turns[entry] if entry >= 0 else Basis.IDENTITY
				at.origin = hips + shift + turn * ((_base[i] as Transform3D).origin - hips)
			g[i] = at
		for f: Array in _feet:
			var knee: Transform3D = g[f[1]]
			var turn := turns[f[3]] if int(f[3]) >= 0 else Basis.IDENTITY
			g[f[0]] = Transform3D(turn * (_base[f[0]] as Transform3D).basis, knee * (f[4] as Vector3))
			if int(f[2]) >= 0:
				var pole: Transform3D = _base[f[2]]
				pole.origin += knee.origin - (_base[f[1]] as Transform3D).origin
				g[f[2]] = pole
		return g
