extends "gs_player_ragdoll_native.gd"

## [GSPlayerRagdoll]'s drawing between physics steps. The parts move once a physics tick (66 Hz in
## Fatal Contact), so on a faster screen a body drawn only then moves in visible steps. Every frame
## draws the bones and meshes between the last two steps instead; the parts themselves are untouched.

## False draws a body only where its last physics step left it (the baseline a suite compares with).
static var smooth := true

# Where each part was before the last step and after it.
var _step_from: Array[Transform3D] = []
var _step_to: Array[Transform3D] = []
# Stand-ins for the parts, placed between steps, which a second native poser reads.
var _stand_ins: Array[Node3D] = []
var _between: Object = null


func _process(_delta: float) -> void:
	draw_between(Engine.get_physics_interpolation_fraction())


## Draws the body at [param fraction] (0 to 1) of the way through its last physics step.
func draw_between(fraction: float) -> void:
	var count := _parts.size()
	if not smooth or settled or _step_to.size() != count:
		return
	if _skel != null and _poser != null:
		if _between == null:
			_plan_between()
		for p in count:
			_stand_ins[p].global_transform = _step_from[p].interpolate_with(_step_to[p], fraction)
		_between.pose(_skel, _skel_base.affine_inverse())  # perf-lint: allow dynamic_call the library's class is only known at run time
	elif _skel != null:
		_bones_between(fraction)
	if not expiring:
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
func _copies_between(fraction: float) -> void:
	for p in _parts.size():
		var part := _parts[p]
		if part.copies.is_empty():
			continue
		var off := part.body.global_transform.affine_inverse() * _step_from[p].interpolate_with(_step_to[p], fraction)
		for i in part.copies.size():
			part.copies[i].transform = off * part.copy_rest[i]


func _plan_between() -> void:
	for p in _parts.size():
		var stand_in := Node3D.new()
		add_child(stand_in)
		_stand_ins.append(stand_in)
	_between = _planned(_stand_ins)


## Notes where a physics step left the parts; the first note after a change of parts has no step before it.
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
	var count := _parts.size()
	if _step_to.size() != count:
		_forget_steps()
		for part in _parts:
			_step_from.append(part.body.global_transform)
			_step_to.append(part.body.global_transform)
		return
	for p in count:
		var now := _parts[p].body.global_transform
		_step_from[p] = _step_to[p]
		if now.is_finite():
			_step_to[p] = now


func _forget_steps() -> void:
	_step_from.clear()
	_step_to.clear()
	_between = null
	for stand_in in _stand_ins:
		stand_in.queue_free()
	_stand_ins.clear()


func _drop_poser() -> void:
	super()
	_forget_steps()
