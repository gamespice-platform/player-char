extends "gs_player_ragdoll_state.gd"

## [GSPlayerRagdoll]'s side of GameSpice Sim's native step: which library is loaded, the plan it is given
## and what it hands back. Without the library a body does not fall: its bones and parts stay as they were.

## GameSpice Sim's class that steps, brakes and draws a body, reached by name so this addon loads without the extension.
const NATIVE_POSE_CLASS := &"GSSimRagdollPose"
## Its class that tips a one-piece body over.
const TOPPLE_CLASS := &"GSSimRagdollTopple"
## Metres across from which a limb is looked at by its corners too: a corner of a thinner one stands
## little past its end.
const THICK := 0.2
static var _native_known := -1
# One native instance for the box maths, which keeps nothing between calls.
static var _native_boxes: Object = null
# This body's native poser, planned from its parts' bones at its first step; dropped when the parts change ([method _carry_bones], [method _become_jointed]).
var _poser: Object = null
# Whether [member _poser] owns the parts' last places, speeds and rest clock.
var _armed := false
# The poser last offered this body's boxes and cones ([method _offer_limbs]), and which of them it took.
var _offered_to: Object = null
var _reach_turns_native := false
## Which half of the ends the wall check looked at last.
var _reach_turn := 1
var _cones_native := false


## Whether the gs_sim extension is loaded, without which no body falls; asked once.
static func native_step_available() -> bool:
	if _native_known < 0:
		_native_known = 1 if ClassDB.class_exists(NATIVE_POSE_CLASS) else 0
	return _native_known == 1


## Makes this body's native poser: its parts and the bones each carries.
# hot-script: runs once for each set of parts
func _plan_native() -> void:
	_plan_bodies.clear()
	for part in _parts:
		_plan_bodies.append(part.body)
	_poser = ClassDB.instantiate(NATIVE_POSE_CLASS)
	_plan_offsets.clear()
	var part_of := PackedInt32Array()
	var bones := PackedInt32Array()
	for p in _parts.size():
		var part := _parts[p]
		for i in part.bones.size():
			part_of.append(p)
			bones.append(part.bones[i])
			_plan_offsets.append(part.bone_offsets[i])
	var _writes: int = _poser.plan(_plan_bodies, part_of, bones, _plan_offsets, _bone_order)


## Forgets the native plan because the parts changed; the rest clock carries on into the next one.
func _drop_poser() -> void:
	if _armed:
		_still_for = _poser.still_for()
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


## Gives the native poser each part's ends and each joint's cone, once for each poser and again when a joint
## is rebuilt.
func _offer_limbs() -> void:
	if _offered_to == _poser:
		return
	_offered_to = _poser
	_reach_turns_native = _hand_reaches()
	_cones_native = _hand_cones()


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


## The points of every role in [param roles], in the order of the roles.
static func _native_cloud(roles: Dictionary, points: Dictionary) -> PackedVector3Array:
	var cloud := PackedVector3Array()
	for role: int in roles:
		cloud.append_array(PackedVector3Array(points.get(role, []) as Array))  # perf-lint: allow alloc once a body, as it is built
	return cloud


## The box round [param cloud] seen through [param inverse], without its farthest points unless [param whole].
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
