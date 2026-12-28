extends "gs_player_ragdoll_native.gd"

## [GSPlayerRagdoll]'s drawing between physics steps. The parts move once a physics tick (66 Hz in
## Fatal Contact), so on a faster screen a body drawn only then moves in visible steps. Every frame
## draws the bones and meshes between the last two steps instead; the parts themselves are untouched.

## False draws a body only where its last physics step left it (the baseline a suite compares with).
static var smooth := true
## False holds a body still for a step when it dies and when a face plant goes limp (the baseline a suite
## compares with): there was no step to draw within yet.
static var seeded := true
## A body is drawn this many steps ahead of its interpolation as it dies, so it leaves the pose it was
## killed in at once, and loses the lead over LEAD_STEPS steps.
const LEAD := 1.0
const LEAD_STEPS := 8.0

# The native poser holding every part's place before the last step and after it; null while no step is kept.
var _keeper: Object = null
# Whether that poser has the rigid meshes too.
var _keeper_copies := false
# Physics steps noted since the body died; the lead runs out over them.
var _steps_noted := 0


func _process(_delta: float) -> void:
	draw_between(_led(Engine.get_physics_interpolation_fraction()))


## [param fraction] with the lead added: [constant LEAD] steps at death, none after LEAD_STEPS.
# hot-script: one sum a body a frame, handed to the library's pose_between; a call for it would cost more
func _led(fraction: float) -> float:
	if not seeded:
		return fraction
	return fraction + maxf(0.0, LEAD * (1.0 - (_steps_noted - 1 + fraction) / LEAD_STEPS))


## Draws the body at [param fraction] of the way through its last physics step; past 1 it goes on as it moved.
## The rigid meshes (a block figure's all, a skinned one's gun) move within their parts; the fade writes them itself.
# native-twin: GSSimRagdollPose.pose_between
func draw_between(fraction: float) -> void:
	if not smooth or settled or _keeper == null:
		return
	var _drawn: bool = _keeper.pose_between(_skel, _skel_base.affine_inverse(), fraction)
	if not expiring:
		_keeper.copies_between(fraction)


## Notes where a physics step left the parts; the first note after a change of parts has no step before it.
# hot-script: hook the first step of a set of parts and a body come to rest; GSSimRagdollStep notes every other step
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
	_steps_noted += 1
	if _keeper == null:
		_start_steps()
		if not seeded:
			return
	if _keeper != null:
		_keeper.note_between()


## Gives new parts a last step to be drawn within: [param carried] by the one piece they were, or where their own
## speed had them one and two steps ago. Unseeded, both ends are where they are.
# hot-script: hook runs once, when a body starts falling or a face plant goes limp
func _start_steps(carried: Array[Transform3D] = []) -> void:
	_forget_steps()
	if not native_step_available():
		return
	if _poser == null:
		_plan_native()
	_keeper = _poser
	_hand_copies()
	if not seeded:
		_keeper.note_between()
		return
	var delta := 1.0 / Engine.physics_ticks_per_second
	var from: Array[Transform3D] = []
	var to: Array[Transform3D] = []
	for part in _parts:
		var now := part.body.global_transform
		from.append(carried[0] * now if not carried.is_empty() else _step_back(part, 2.0 * delta))
		to.append(carried[1] * now if not carried.is_empty() else _step_back(part, delta))
	_keeper.seed_between(from, to)


## What takes the one piece from where it is back to each end of its last step; empty before its first.
func _carried_steps() -> Array[Transform3D]:
	if not seeded or _keeper == null:
		return []
	var back := _parts[0].body.global_transform.affine_inverse()
	return [_keeper.between_at(0, 0.0) * back, _keeper.between_at(0, 1.0) * back]


## Where [param part] was [param seconds] ago at the speed it has now.
# hot-script: runs once a part, when a body starts falling
func _step_back(part: Part, seconds: float) -> Transform3D:
	var now := part.body.global_transform
	var body := part.body as RigidBody3D
	if body == null or seconds <= 0.0:
		return now
	var centre := now * part.local_centre
	var turn := body.angular_velocity * -seconds
	var basis := now.basis
	if turn.length_squared() > 0.0:
		basis = Basis(turn.normalized(), turn.length()) * basis
	return Transform3D(basis, centre - body.linear_velocity * seconds - basis * part.local_centre)


## Gives [member _keeper] the rigid meshes and where each hangs on its part.
# hot-script: runs once, when a body starts falling
func _hand_copies() -> void:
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
	_keeper_copies = true


# hot-script: runs once, when a body stops falling
func _forget_steps() -> void:
	if _keeper != null:
		_keeper.forget_between()
		_keeper = null
		_keeper_copies = false


func _drop_poser() -> void:
	super()
	_forget_steps()
