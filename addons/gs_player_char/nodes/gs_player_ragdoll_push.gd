extends "gs_player_ragdoll_air.gd"
## [GSPlayerRagdoll] as it is let go: the pushes a death gives its parts.


# hot-script: runs once per death as the body is built, never in a tick or frame
func _drive(forward: Vector3, velocity: Vector3) -> void:
	var k := rules.force_scale
	# Launches and flips are the exaggerated option; off, a LAUNCH reaction falls as a limp one.
	var wild := 1.0 if rules.exaggerate else 0.0
	var torque := rules.torque_scale
	# Along the ground, mostly: a trap that kills "downward" or a shot from a roof pushes a body
	# into the floor, which reads as nothing. With no sideways part at all there is no push.
	var dir := death.direction
	var flat := Vector3(dir.x, 0.0, dir.z)
	if not (flat.length() >= 0.1):
		dir = Vector3.ZERO
	else:
		dir = GSPlayerRagdollMath.unit(GSPlayerRagdollMath.unit(flat, Vector3.FORWARD) + Vector3.UP * clampf(dir.y, -0.3, 0.3), Vector3.ZERO)
	var strength := clampf(death.damage, 0.0, 300.0) / 100.0

	var base := velocity
	base += dir * reaction.push * strength * k
	base += dir * reaction.launch_along * k * wild
	base += Vector3.UP * reaction.launch_up * k * wild

	var torso := _part(Role.TORSO)
	var hit := _part(Role.HEAD) if death.headshot and _part(Role.HEAD) != null else torso

	match reaction.pose:
		GSPlayerDeathReaction.Pose.FACE_PLANT:
			_drive_plank(forward, velocity)
			return
		GSPlayerDeathReaction.Pose.CRUMPLE:
			# The legs fold forward under the body, which drops and tips back or forward by
			# the seed: a body sitting down hard and going over.
			var axis := Vector3.UP.cross(forward).normalized()
			var back := 1.0 if _rng.randf() < 0.5 else -1.0
			var thigh := Vector3.ZERO
			for part in _parts:
				var body := part.body as RigidBody3D
				body.linear_velocity = base + Vector3.DOWN * 1.2
				if part.role == Role.LEG_L or part.role == Role.LEG_R:
					body.angular_velocity = -axis * _rng.randf_range(4.0, 6.5) * torque
					body.linear_velocity += forward * 1.4
					thigh = body.angular_velocity
				elif is_leg(part.role):
					# The shin is drawn after its thigh, and folds back under it.
					body.angular_velocity = thigh * -0.8
					body.linear_velocity += forward * 0.7
				elif part.role == Role.TORSO:
					body.angular_velocity = axis * back * _rng.randf_range(0.8, 1.6) * torque
		_:
			for part in _parts:
				(part.body as RigidBody3D).linear_velocity = base

	if hit != null and dir != Vector3.ZERO:
		(hit.body as RigidBody3D).linear_velocity += dir * reaction.hit_push * k * (1.0 if rules.exaggerate or reaction.pose != GSPlayerDeathReaction.Pose.LAUNCH else 0.2)

	if torso != null:
		var body := torso.body as RigidBody3D
		# Tipped the way the shot went (or backward from the facing with no shot), so nobody
		# balances upright on their feet, plus the reaction's seeded tumble.
		var fall_dir := dir if dir != Vector3.ZERO else -forward
		var tip := Vector3.UP.cross(fall_dir).normalized() * (1.2 + strength * 0.4)
		var tumble := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * reaction.spin * 0.35 * wild
		var flip := Vector3.UP.cross(fall_dir).normalized() * reaction.spin * k * wild
		if _in_flight:
			_throw_as_one(torso, (Vector3.UP.cross(_air_way(fall_dir, forward, base)).normalized() * _air_turn(base.y) + tumble * AIR_TUMBLE) * torque)
			return
		body.angular_velocity += (tip + tumble + flip) * torque
		if _part(Role.HIPS) != null:
			(_part(Role.HIPS).body as RigidBody3D).angular_velocity += (tip * 0.5 + tumble + flip) * torque


## Starts a face plant: every part rotates as one rigid body about the point under the toes.
func _drive_plank(forward: Vector3, velocity: Vector3) -> void:
	# A plank falling about its feet: every part moves as one rigid rotation round the
	# point under the toes, so it goes over straight rather than folding.
	var axis := Vector3.UP.cross(forward).normalized()
	var feet := _feet_point(forward)
	var omega := axis * 1.6
	for part in _parts:
		var body := part.body as RigidBody3D
		# Undamped until it lands: the damping ate the spin of a plank going over, and a person
		# holding a gun out is a deep box that stood back up.
		body.angular_damp = 0.0
		body.angular_velocity = omega
		body.linear_velocity = velocity + omega.cross(_part_centre(part) - feet)
	if _parts.size() == 1:
		_plank_axis = axis
		_plank_pivot = feet
		_plank_time = 0.0


## The ground point under the toes, for a fall forward.
func _feet_point(forward: Vector3) -> Vector3:
	var lowest := INF
	var front := -INF
	for part in _parts:
		var c := _part_centre(part)
		lowest = minf(lowest, c.y - part.size.y * 0.5)
		front = maxf(front, c.dot(forward) + part.size.z * 0.5)
	var torso := _part(Role.TORSO)
	var at := _part_centre(torso) if torso != null else global_position
	var along := at.dot(forward)
	return Vector3(at.x, lowest, at.z) + forward * (front - along)


## Tops up a tipping plank's spin. False once it is past the angle it falls by itself from.
# native-twin: GSSimRagdollPose.tip_plank
func _push_plank(part: Part) -> bool:
	var body := part.body as RigidBody3D
	var tilt := acos(clampf(body.global_basis.y.dot(Vector3.UP), -1.0, 1.0))
	# The tipping angle of a box standing on its toe edge: the diagonal through its centre.
	var tipping := atan2(part.size.z, part.size.y)
	if tilt > tipping + 0.2:
		return false
	if body.angular_velocity.dot(_plank_axis) < PLANK_MIN_SPIN:
		var omega := _plank_axis * PLANK_MIN_SPIN
		body.angular_velocity = omega
		body.linear_velocity = omega.cross(_part_centre(part) - _plank_pivot)
	return true
