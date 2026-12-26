extends "gs_player_ragdoll_joints.gd"

## [GSPlayerRagdoll]'s death clip: for the first moments of a fall every joint is turned toward the pose an authored
## clip has then, and the hold fades out, so the body reacts before it goes limp. Only the joints' relative turn is
## driven: where the body goes and which way it falls stay the physics engine's.

## False leaves a body limp from the first step (the baseline a suite compares with).
static var clip_drive := true

## Seconds between the clip poses read when the body is built; the drive eases between them.
const DRIVE_STEP := 1.0 / 15.0
## Seconds a joint takes to close most of its distance to the clip's pose.
const DRIVE_REACH := 0.07
## Seconds for the joint's spin to follow what the drive asks, at strength 1.
const DRIVE_GRIP := 0.05
## The fastest a joint is driven, radians a second.
const DRIVE_SPIN_MAX := 9.0
## The share of the drive's time it holds in full before it fades.
const DRIVE_FULL := 0.35
## Seconds the hold lasts once the body has landed.
const DRIVE_LAND_FADE := 0.15

var _clip: Animation = null
var _driven: Array[Driven] = []
var _driven_to: Object = null
var _drives_native := false
var _drive_left: float = 1.0


## Reads the clip's poses for every joint. A body with no skeleton or no clip has none and stays limp.
func _build_clip_drive() -> void:
	_driven.clear()
	_driven_to = null
	if not clip_drive or _clip == null or _skel == null or rules.drive_strength <= 0.0 or rules.drive_time <= 0.0:
		return
	var torso := _part(Role.TORSO)
	if torso == null:
		return
	var tracks: Dictionary[int, int] = {}
	for track in _clip.get_track_count():
		if _clip.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			tracks[_skel.find_bone(String(_clip.track_get_path(track).get_concatenated_subnames()))] = track
	for part in _parts:
		if part == torso:
			continue
		var upper := _part(UPPER_OF[part.role]) if UPPER_OF.has(part.role) else _parent_of(part, torso)
		var lower := part
		if part.role == Role.HIPS:  # its joint hangs from the chest, but the chest's bones hang from the pelvis
			upper = part
			lower = torso
		var bone := _drive_bone(lower)
		if upper == null or bone < 0 or not (lower.body is RigidBody3D) or not (upper.body is RigidBody3D):
			continue
		var chain := PackedInt32Array()
		var above := bone
		while above >= 0 and not upper.bones.has(above):
			chain.append(above)
			above = _skel.get_bone_parent(above)
		if above < 0:
			continue
		var joint := Driven.new()
		joint.parent = upper.body as RigidBody3D
		joint.child = lower.body as RigidBody3D
		var pivot := part.body.global_transform * part.joint_local.origin if part.pivot == Vector3.INF else part.pivot
		joint.pivot = joint.child.global_transform.affine_inverse() * pivot
		joint.centre = lower.local_centre
		for bend_of in _bends:
			if bend_of.lower == joint.child:
				joint.hinge = bend_of.axis
		var mine := joint.child.mass * lower.size.length_squared()
		var theirs := joint.parent.mass * upper.size.length_squared()
		joint.share = theirs / maxf(mine + theirs, 0.0001)
		var before := _drive_turn(upper, above)
		var after := _drive_turn(lower, bone).inverse()
		for i in ceili(rules.drive_time / DRIVE_STEP) + 1:
			var at := minf(reaction.clip_from + i * DRIVE_STEP * reaction.clip_rate, _clip.length)
			var turn := Quaternion.IDENTITY
			for link in chain:
				var local := _skel.get_bone_rest(link).basis.get_rotation_quaternion()
				if tracks.has(link):
					local = _clip.rotation_track_interpolate(tracks[link], at)
				turn = local * turn
			joint.poses.append((before * turn * after).normalized())
		_driven.append(joint)


## The bone whose turn is the part's: a lower limb's is the one that hangs from the upper (a foot control may hang
## from the root), an upper limb's the one its lower hangs from, any other part's its topmost.
func _drive_bone(part: Part) -> int:
	if UPPER_OF.has(part.role):
		for bone in part.bones:
			var parent := _skel.get_bone_parent(bone)
			if parent >= 0 and _bone_roles[parent] == UPPER_OF[part.role]:
				return bone
	if LOWER_OF.has(part.role):
		var lower := _part(LOWER_OF[part.role])
		if lower != null:
			var hung := _skel.get_bone_parent(_drive_bone(lower))
			if part.bones.has(hung):
				return hung
	for bone in _bone_order:
		if part.bones.has(bone) and not _has_word(_plain(bone), CONTROL_WORDS):
			return bone
	return -1


static func _drive_turn(part: Part, bone: int) -> Quaternion:
	return part.bone_offsets[part.bones.find(bone)].basis.get_rotation_quaternion()


## Turns each joint toward the clip's pose. What a child gains its parent gives back, so the fall keeps its momentum.
func _drive_to_clip(delta: float) -> void:
	var grip := _drive_grip(delta)
	if grip < 0.0:
		return
	if _poser != null and _driven_to != _poser:
		_hand_driven()
	if _poser != null and _drives_native:
		_poser.drive(age, grip)
	else:
		_drive_joints_script(grip)


## This tick's share of the way to the clip's pose, moving the drive's fade on; below 0 when nothing is driven.
# hot-script: a few sums a body a tick, handed to GSSimRagdollPose.drive or after_step
func _drive_grip(delta: float) -> float:
	if _driven.is_empty():
		return -1.0
	if landed:
		_drive_left -= delta / DRIVE_LAND_FADE
	var hold := (1.0 - smoothstep(DRIVE_FULL, 1.0, age / rules.drive_time)) * _drive_left
	if hold <= 0.0:
		_driven.clear()
		_driven_to = null
		return -1.0
	return 1.0 - exp(-delta * rules.drive_strength * hold / DRIVE_GRIP)


## Gives the poser [member _driven], once for each poser.
func _hand_driven() -> void:
	_driven_to = _poser
	_drives_native = ClassDB.class_has_method(NATIVE_POSE_CLASS, &"drive")
	if not _drives_native:
		return
	var parents: Array[RigidBody3D] = []
	var children: Array[RigidBody3D] = []
	var hinges := PackedVector3Array()
	var pivots := PackedVector3Array()
	var centres := PackedVector3Array()
	var shares := PackedFloat64Array()
	var counts := PackedInt32Array()
	var turns := PackedFloat32Array()
	for joint in _driven:
		parents.append(joint.parent)
		children.append(joint.child)
		hinges.append(joint.hinge)
		pivots.append(joint.pivot)
		centres.append(joint.centre)
		shares.append(joint.share)
		counts.append(joint.poses.size())
		for turn in joint.poses:
			turns.append_array(PackedFloat32Array([turn.x, turn.y, turn.z, turn.w]))  # perf-lint: allow alloc once a body
	_drives_native = _poser.drives(parents, children, hinges, pivots, centres, shares, counts, turns)


# native-twin: GSSimRagdollPose.drive
func _drive_joints_script(grip: float) -> void:
	var at := age / DRIVE_STEP
	var index := int(at)
	for joint in _driven:
		var last := joint.poses.size() - 1
		var aim := joint.poses[mini(index, last)].slerp(joint.poses[mini(index + 1, last)], at - index)
		var frame := joint.parent.global_basis.get_rotation_quaternion()
		var off := frame * aim * joint.child.global_basis.get_rotation_quaternion().inverse()
		if off.w < 0.0:
			off = -off
		var spin := joint.child.angular_velocity - joint.parent.angular_velocity
		var change: Vector3
		if joint.hinge != Vector3.ZERO:
			# Only the turn the hinge can make: the clip's twist would use up the reach.
			var axis := joint.parent.global_basis * joint.hinge
			var bend := 2.0 * atan2(Vector3(off.x, off.y, off.z).dot(axis), off.w)
			change = axis * (clampf(bend / DRIVE_REACH, -DRIVE_SPIN_MAX, DRIVE_SPIN_MAX) - spin.dot(axis)) * grip
		else:
			var want := (off.get_axis() * off.get_angle() / DRIVE_REACH).limit_length(DRIVE_SPIN_MAX) if off.w < 0.99999 else Vector3.ZERO
			change = (want - spin) * grip
		var gained := change * joint.share
		joint.child.angular_velocity += gained
		joint.parent.angular_velocity -= change - gained
		# The limb turns about its joint, not its middle.
		var push := gained.cross(joint.child.global_basis * (joint.centre - joint.pivot))
		joint.child.linear_velocity += push
		joint.parent.linear_velocity -= push * joint.child.mass / joint.parent.mass
