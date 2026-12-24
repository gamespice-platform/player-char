extends "gs_player_ragdoll_native.gd"

## [GSPlayerRagdoll]'s drawing between physics steps. The parts move once a physics tick (66 Hz in
## Fatal Contact), so on a faster screen a body drawn only then moves in visible steps. Every frame
## draws the bones and meshes between the last two steps instead; the parts themselves are untouched.

## False draws a body only where its last physics step left it (the baseline a suite compares with).
static var smooth := true
static var _native_between_known := -1
static var _native_copies_known := -1

# The native poser holding both transforms of every part itself (then the arrays below stay empty), or
# null while this script keeps them.
var _keeper: Object = null
# Whether that poser moves the rigid meshes too.
var _keeper_copies := false
# Where each part was before the last step and after it.
var _step_from: Array[Transform3D] = []
var _step_to: Array[Transform3D] = []
# Stand-ins for the parts, placed between steps, which a second native poser reads.
var _stand_ins: Array[Node3D] = []
var _between: Object = null


func _process(_delta: float) -> void:
	draw_between(Engine.get_physics_interpolation_fraction())


## Whether the library's poser keeps the last step and draws within it; an older one only poses.
static func native_between_available() -> bool:
	if _native_between_known < 0:
		_native_between_known = 1 if native_pose_available() and ClassDB.class_has_method(NATIVE_POSE_CLASS, &"pose_between") else 0
	return _native_between_known == 1


## Draws the body at [param fraction] (0 to 1) of the way through its last physics step.
# hot-script: chooses the library (GSSimRagdollPose.pose_between, copies_between) or the script of an older one
func draw_between(fraction: float) -> void:
	var count := _parts.size()
	if not smooth or settled or (_keeper == null and _step_to.size() != count):
		return
	if _keeper != null:
		var _drawn: bool = _keeper.pose_between(_skel, _skel_base.affine_inverse(), fraction)
	elif _skel != null and _poser != null:
		if _between == null:
			_plan_between()
		for p in count:
			_stand_ins[p].global_transform = _step_from[p].interpolate_with(_step_to[p], fraction)
		_between.pose(_skel, _skel_base.affine_inverse())  # perf-lint: allow dynamic_call the library's class is only known at run time
	elif _skel != null:
		_bones_between(fraction)
	if expiring:
		return
	if _keeper_copies:
		_keeper.copies_between(fraction)
	else:
		_copies_between(fraction)


## [method GSPlayerRagdoll._pose_bones_script], from between the steps.
func _bones_between(fraction: float) -> void:
	var base_inverse := _skel_base.affine_inverse()
	_wanted.clear()
	for p in _parts.size():
		var part := _parts[p]
		var at := base_inverse * _step_from[p].interpolate_with(_step_to[p], fraction)
		for i in part.bones.size():
			_wanted[part.bones[i]] = at * part.bone_offsets[i]
	for bone in _bone_order:
		if _wanted.has(bone):
			_skel.set_bone_global_pose(bone, _wanted[bone])


## The rigid meshes (a block figure's all, a skinned one's gun). They hang on their part, so each is
## moved within it; the fade writes them itself.
# native-twin: GSSimRagdollPose.copies_between
func _copies_between(fraction: float) -> void:
	for p in _parts.size():
		var part := _parts[p]
		if part.copies.is_empty():
			continue
		var off := part.body.global_transform.affine_inverse() * _part_between(p, fraction)
		for i in part.copies.size():
			part.copies[i].transform = off * part.copy_rest[i]


func _part_between(p: int, fraction: float) -> Transform3D:
	if _keeper != null:
		return _keeper.between_at(p, fraction)
	return _step_from[p].interpolate_with(_step_to[p], fraction)


func _plan_between() -> void:
	for p in _parts.size():
		var stand_in := Node3D.new()
		add_child(stand_in)
		_stand_ins.append(stand_in)
	_between = _planned(_stand_ins)


## Notes where a physics step left the parts; the first note after a change of parts has no step before it.
# native-twin: GSSimRagdollPose.note_between
func _note_step() -> void:
	if settled:
		if is_processing():
			_forget_steps()
			set_process(false)
			for part in _parts:
				for i in part.copies.size():
					if not expiring:
						part.copies[i].transform = part.copy_rest[i]
		return
	if not is_processing():
		set_process(true)
	if _keeper != null:
		_keeper.note_between()
		return
	var count := _parts.size()
	if _step_to.size() != count:
		_forget_steps()
		if _skel != null and _poser != null and native_between_available():
			_keeper = _poser
			_keeper_copies = _hand_copies()
			_keeper.note_between()
			return
		for part in _parts:
			_step_from.append(part.body.global_transform)
			_step_to.append(part.body.global_transform)
		return
	for p in count:
		var now := _parts[p].body.global_transform
		_step_from[p] = _step_to[p]
		if now.is_finite():
			_step_to[p] = now


## Gives [member _keeper] the rigid meshes and where each hangs on its part; false when the library cannot move them.
# hot-script: runs once, when a body starts falling
func _hand_copies() -> bool:
	if _native_copies_known < 0:
		_native_copies_known = 1 if ClassDB.class_has_method(NATIVE_POSE_CLASS, &"copies_between") else 0
	if _native_copies_known == 0:
		return false
	var part_of := PackedInt32Array()
	var meshes: Array[Node3D] = []
	var rest: Array[Transform3D] = []
	for p in _parts.size():
		var part := _parts[p]
		for i in part.copies.size():
			part_of.append(p)
			meshes.append(part.copies[i])
			rest.append(part.copy_rest[i])
	_keeper.plan_copies(part_of, meshes, rest)
	return true


# hot-script: runs once, when a body stops falling
func _forget_steps() -> void:
	if _keeper != null:
		_keeper.forget_between()
		_keeper = null
		_keeper_copies = false
	_step_from.clear()
	_step_to.clear()
	_between = null
	for stand_in in _stand_ins:
		stand_in.queue_free()
	_stand_ins.clear()


func _drop_poser() -> void:
	super()
	_forget_steps()
