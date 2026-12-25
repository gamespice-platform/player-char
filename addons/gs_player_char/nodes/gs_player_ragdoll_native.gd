extends "gs_player_ragdoll_state.gd"

## [GSPlayerRagdoll]'s side of GameSpice Sim's native step: which library is loaded, the plan it is given
## and what it hands back. The switch ([member GSPlayerRagdoll.native_pose]) and the script step are there.

## GameSpice Sim's class that poses the bones natively (bit-identical to [method _pose_bones_script]),
## reached by name so this addon loads without the extension.
const NATIVE_POSE_CLASS := &"GSSimRagdollPose"
## Metres across from which a limb is looked at by its corners too: a corner of a thinner one stands
## little past its end.
const THICK := 0.2
static var _native_known := -1
static var _native_step_known := -1
# One native instance for the box maths, which keeps nothing between calls.
static var _native_boxes: Object = null
# This body's native poser, planned from its parts' bones on the first native pose; dropped when
# the parts change ([method _carry_bones], [method _become_jointed]).
var _poser: Object = null
# Whether [member _poser] owns the parts' last places, speeds and rest clock (else the script does).
var _armed := false
# Decided at the first step, so switching [member native_pose] never splits a body's state: -1 not
# yet, 0 the script, 1 native.
var _stepping := -1
# The poser last offered this body's boxes and cones ([method _offer_limbs]), and which of them it took.
var _offered_to: Object = null
var _reach_native := false
## The library can look at half the ends a step ([code]hold_reach_turn[/code]); an older one looks at all.
var _reach_turns_native := false
## Which half of the ends [method _hold_reach] looked at last.
var _reach_turn := 1
var _cones_native := false


## Whether the gs_sim extension provides [constant NATIVE_POSE_CLASS]; asked once.
static func native_pose_available() -> bool:
	if _native_known < 0:
		_native_known = 1 if ClassDB.class_exists(NATIVE_POSE_CLASS) else 0
	return _native_known == 1


## Whether that class also has the whole step ([method _step_native]); an older library only poses.
static func native_step_available() -> bool:
	if _native_step_known < 0:
		_native_step_known = 1 if native_pose_available() and ClassDB.class_has_method(NATIVE_POSE_CLASS, &"step") else 0
	return _native_step_known == 1


## [method _pose_bones_script] in GameSpice Sim: the same writes from the same transforms, to the bit.
func _pose_bones_native() -> void:
	if _poser == null:
		_plan_native()
	_poser.pose(_skel, _skel_base.affine_inverse())


func _plan_native() -> void:
	_plan_bodies.clear()
	for part in _parts:
		_plan_bodies.append(part.body)
	_poser = _planned(_plan_bodies)


## A new native poser of this body's bones from [param bodies], one for each part.
func _planned(bodies: Array[Node3D]) -> Object:
	var poser: Object = ClassDB.instantiate(NATIVE_POSE_CLASS)
	_plan_offsets.clear()
	var part_of := PackedInt32Array()
	var bones := PackedInt32Array()
	for p in _parts.size():
		var part := _parts[p]
		for i in part.bones.size():
			part_of.append(p)
			bones.append(part.bones[i])
			_plan_offsets.append(part.bone_offsets[i])
	var _writes: int = poser.plan(bodies, part_of, bones, _plan_offsets, _bone_order)
	return poser


## Forgets the native plan because the parts changed; the rest clock carries on into the next one.
func _drop_poser() -> void:
	if _armed:
		_still_for = _poser.still_for()
		_fastest = _poser.fastest()
	_armed = false
	_poser = null


## Runs one native step, arming it first; answers what the script must do (0 nothing, bit 0 a landing).
func _ask_native(delta: float) -> int:
	if _poser == null:
		_plan_native()
	if not _armed:
		_armed = _poser.arm(_skel, _skel_base.affine_inverse(), _anchor, rules.hold_walls, rules.collision_mask,
			PackedFloat64Array([  # perf-lint: allow alloc once per set of parts
				rules.settle_speed, rules.settle_time, rules.max_sim_time, reaction.land_speed,
				PLANK_STALL_SECONDS, PLANK_GIVE_UP_AGE]), _still_for)
	return _poser.step(delta, age, age - _sim_from, landed, _jointed_on_land)


## Gives the native poser what [method _hold_reach] and [method _brake_cones] read, once for each poser and again
## when a joint is rebuilt; a library without a twin leaves that one to the script.
func _offer_limbs() -> void:
	if _poser != null and _offered_to == _poser:
		return
	_offered_to = _poser
	_reach_native = _poser != null and rules != null and ClassDB.class_has_method(NATIVE_POSE_CLASS, &"hold_reach") and _hand_reaches()
	_reach_turns_native = _reach_native and ClassDB.class_has_method(NATIVE_POSE_CLASS, &"hold_reach_turn")
	_cones_native = _poser != null and ClassDB.class_has_method(NATIVE_POSE_CLASS, &"brake_cones") and _hand_cones()


func _hand_reaches() -> bool:
	var sizes := PackedVector3Array()
	var centres := PackedVector3Array()
	var wide := PackedByteArray()
	for part in _parts:
		sizes.append(part.size)
		centres.append(part.local_centre)
		wide.append(1 if _is_wide(part) else 0)
	return _poser.reaches(sizes, centres, wide, rules.collision_mask)


func _hand_cones() -> bool:
	var parents: Array[RigidBody3D] = []
	var children: Array[RigidBody3D] = []
	var axes := PackedVector3Array()
	var alongs := PackedVector3Array()
	var rests: Array[Basis] = []
	var spans := PackedFloat64Array()
	for part in _parts:
		var cone := part.cone
		if cone == null or part.joint == null or part.role == Role.HIPS:
			continue
		parents.append(cone.parent)
		children.append(cone.child)
		axes.append(cone.axis)
		alongs.append(cone.along)
		rests.append(cone.rest)
		spans.append(cone.swing)
		spans.append(cone.twist)
	return _poser.cones(parents, children, axes, alongs, rests, spans)


## The points of every role in [param roles], in the script's order.
static func _native_cloud(roles: Dictionary, points: Dictionary) -> PackedVector3Array:
	var cloud := PackedVector3Array()
	for role: int in roles:
		cloud.append_array(PackedVector3Array(points.get(role, []) as Array))  # perf-lint: allow alloc once a body, as it is built
	return cloud


## [method GSPlayerRagdollMath.trimmed_bounds] of [param cloud] in the library, to the bit.
static func _native_box(cloud: PackedVector3Array, inverse: Transform3D, whole: bool) -> AABB:
	if _native_boxes == null:
		_native_boxes = ClassDB.instantiate(NATIVE_POSE_CLASS)
	return _native_boxes.trimmed(cloud, inverse, whole)


func _restart_rest() -> void:
	_still_for = 0.0
	if _armed:
		_poser.stir()


## Whether a part is wide enough for a corner to be through a wall that both its ends are clear of.
static func _is_wide(part: Part) -> bool:
	var size := part.size
	var across := size.x + size.y + size.z - maxf(size.x, maxf(size.y, size.z)) - minf(size.x, minf(size.y, size.z))
	return across > THICK or part.role == Role.TORSO or part.role == Role.HIPS or part.role == Role.HEAD
