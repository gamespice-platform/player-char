extends "gs_player_ragdoll_smooth.gd"

## [GSPlayerRagdoll]'s knees and elbows: a skinned figure's arms and legs are two parts each, joined by
## a hinge that bends one way. A figure of rigid blocks, or one with no such bones, keeps whole limbs.

## False builds a skinned body with whole arms and legs, as before (the baseline a suite compares with).
static var bend := true
## A hinged arm's grip on the floor. At [constant FRICTION], which every other part keeps, an arm folded
## under the chest can hold the body off the ground; slippery, it slides out.
static var arm_friction := 0.1
## False leaves a knee's and elbow's stops to the physics engine alone, with lower limbs as easy to turn as
## their boxes (the baseline a suite compares with).
static var brake := true
## False lets a part's end stay through a wall that faces away while its centre is this side of it (the
## baseline a suite compares with).
static var reach := true
## False lets a leg start outside its cone (the baseline a suite compares with): the engine closes the whole gap in one
## step, which spun the trunk at 55 rad/s and threw the head off its neck.
static var start_inside := true
## How much of a part's depth in the floor the engine takes back each step. A dying body's shins and feet start a few
## centimetres under it, and the engine's own share shoved them out at up to 50 rad/s in the first tenth of a second.
## 0 leaves that to the engine (the baseline a suite compares with). Read as the parts are built, and not used for a
## body killed off the ground: it starts clear of the floor, and eased, its head was turned harder as it landed.
static var contact_ease := 0.1

const FRICTION := 0.9
## Where a skinned hip's swing cone is centred: this far forward of straight down the spine.
const HIP_REST_DEG := 25.0

## Each lower limb and the upper one it hangs from.
const UPPER_OF: Dictionary[int, int] = {
	Role.FOREARM_L: Role.ARM_L, Role.FOREARM_R: Role.ARM_R,
	Role.SHIN_L: Role.LEG_L, Role.SHIN_R: Role.LEG_R,
}
const LOWER_OF: Dictionary[int, int] = {
	Role.ARM_L: Role.FOREARM_L, Role.ARM_R: Role.FOREARM_R,
	Role.LEG_L: Role.SHIN_L, Role.LEG_R: Role.SHIN_R,
}
## A skinned body's parts, each after the one it hangs from.
const SKINNED_ROLES: Array[int] = [
	Role.TORSO, Role.HIPS, Role.HEAD, Role.ARM_L, Role.FOREARM_L, Role.ARM_R, Role.FOREARM_R,
	Role.LEG_L, Role.SHIN_L, Role.LEG_R, Role.SHIN_R,
]
const LOWER_WORDS: Array[String] = ["lowerarm", "forearm", "hand", "wrist", "lowerleg", "shin", "calf", "foot", "toe"]
const UPPER_LEG_WORDS: Array[String] = ["upleg", "upperleg", "thigh"]
## Rig controls: they have a place but no flesh, so no limb is measured from them.
const CONTROL_WORDS: Array[String] = ["ctrl", "ik", "roll", "pole"]
## An upper limb's share of the whole limb's mass.
const UPPER_SHARE := 0.6
## How far a knee and an elbow fold, and the give past straight, in degrees.
const KNEE_DEG := 115.0
const ELBOW_DEG := 145.0
const STRAIGHT_GIVE_DEG := 4.0
## The brake holds a limb this short of straight, so what a step adds after it still ends near straight.
const BRAKE_SHORT_DEG := 8.0
## How much harder a limb is to turn than its box: a thin arm that lands spins too fast for a physics step.
const LIMB_INERTIA := 4.0
## Times [constant LIMB_INERTIA] for this body: more for one that falls ([member air_weight]).
var _limb_weight := 1.0
## A lower limb turning less than this in a step is left to the hinge's own stop, in radians.
const BRAKE_FROM := 0.05
## How much of the way back to its stop a limb already past it is turned in one step.
const BRAKE_BACK := 0.3
## The fastest the animated pose may throw a part at death: metres and radians a second.
const LIMB_SPEED_MAX := 6.0
const LIMB_SPIN_MAX := 12.0

# How each bone was moving in the world as the figure died, from its animation; empty for none.
var _bone_speeds: PackedVector3Array = PackedVector3Array()
var _bends: Array[Bend] = []
# The native poser that was last offered [member _bends], and whether it brakes them.
var _brake_poser: Object = null
var _brakes_native := false


static func is_arm(role: int) -> bool:
	return role == Role.ARM_L or role == Role.ARM_R or role == Role.FOREARM_L or role == Role.FOREARM_R


static func is_leg(role: int) -> bool:
	return role == Role.LEG_L or role == Role.LEG_R or role == Role.SHIN_L or role == Role.SHIN_R


## Gives the bones past a knee or elbow the lower limb's role, parents first ([member _bone_order]).
func _split_limbs() -> void:
	if not bend:
		return
	for bone in _bone_order:
		var role := _bone_roles[bone]
		if not LOWER_OF.has(role):
			continue
		var parent := _skel.get_bone_parent(bone)
		var under := parent >= 0 and _bone_roles[parent] == LOWER_OF[role]
		if under or _is_lower(_plain(bone), _plain(parent) if parent >= 0 else ""):
			_bone_roles[bone] = LOWER_OF[role]


func _plain(bone: int) -> String:
	return _skel.get_bone_name(bone).to_lower().replace("_", "").replace("-", "").replace(".", "").replace(" ", "")


static func _has_word(text: String, words: Array[String]) -> bool:
	for word in words:
		if text.contains(word):
			return true
	return false


static func _is_lower(text: String, parent: String) -> bool:
	if _has_word(text, LOWER_WORDS):
		return true
	return text.contains("leg") and not _has_word(text, UPPER_LEG_WORDS) and _has_word(parent, UPPER_LEG_WORDS)


## A limb whose flesh is all on one side of its joint is one part: its lower bones go back to the upper.
## [param points] is by role, so it changes with them.
func _fold_limbs(points: Dictionary) -> void:
	for lower: int in UPPER_OF:
		var upper := UPPER_OF[lower]
		if points.has(lower) == points.has(upper):
			continue
		if points.has(lower):
			points[upper] = points[lower]
			var _gone := points.erase(lower)
		for bone in _bone_roles.size():
			if _bone_roles[bone] == lower:
				_bone_roles[bone] = upper


## The share of the body's mass a part of [param role] carries among the parts in [param points].
func _mass_share(role: int, points: Dictionary) -> float:
	if UPPER_OF.has(role):
		return float(MASS_SHARE[UPPER_OF[role]]) * (1.0 - UPPER_SHARE)
	var share := float(MASS_SHARE.get(role, 0.05))
	return share * UPPER_SHARE if LOWER_OF.has(role) and points.has(LOWER_OF[role]) else share


## The meshes a limb holds (a gun), moved to its lower part when that has the bone nearest them.
func _split_meshes(groups: Dictionary, points: Dictionary) -> Dictionary:
	var out := {}
	for role: int in groups:
		for mesh: MeshInstance3D in groups[role]:
			var to := role
			if LOWER_OF.has(role) and points.has(LOWER_OF[role]) and _nearest_role(mesh.global_position, role) == LOWER_OF[role]:
				to = LOWER_OF[role]
			if not out.has(to):
				out[to] = [] as Array[MeshInstance3D]
			(out[to] as Array[MeshInstance3D]).append(mesh)
	return out


func _nearest_role(at: Vector3, upper: int) -> int:
	var best := upper
	var best_d := INF
	for bone in _bone_roles.size():
		if _bone_roles[bone] != upper and _bone_roles[bone] != LOWER_OF[upper]:
			continue
		var d := at.distance_squared_to(_bone_at(bone))
		if d < best_d:
			best_d = d
			best = _bone_roles[bone]
	return best


func _bone_at(bone: int) -> Vector3:
	return _skel_base * _skel.get_bone_global_pose(bone).origin


## The knee or elbow: the lower limb's bone that hangs from the upper one, or INF when none does.
func _bend_point(role: int) -> Vector3:
	if UPPER_OF.has(role):
		for bone in _bone_order:
			var parent := _skel.get_bone_parent(bone)
			if _bone_roles[bone] == role and parent >= 0 and _bone_roles[parent] == UPPER_OF[role]:
				return _bone_at(bone)
	return Vector3.INF


## Where a lower limb ends: its foot or hand bone, else the middle of [param part]'s box. A boot's
## vertices are no guide, since most of them are in front of the ankle.
func _limb_end(part: Part) -> Vector3:
	for bone in part.bones:
		var text := _plain(bone)
		if not _has_word(text, CONTROL_WORDS) and (text.contains("foot") or text.contains("hand") or text.contains("wrist")):
			return _bone_at(bone)
	return part.body.global_transform * part.local_centre


## Joins [param lower] to [param upper] with a hinge from straight to folded, about the axis the limb
## is already bent round, or the way that joint bends when it is straight.
func _join_hinge(upper: Part, lower: Part, forward: Vector3) -> void:
	var leg := is_leg(lower.role)
	var up_dir := GSPlayerRagdollMath.unit((lower.pivot - upper.pivot) * 10.0, Vector3.DOWN)
	var low_dir := GSPlayerRagdollMath.unit((_limb_end(lower) - lower.pivot) * 10.0, up_dir)
	var fold := -forward if leg else forward
	var natural := up_dir.cross(fold)
	if natural.length_squared() < 0.01:
		natural = up_dir.cross(Vector3.DOWN if leg else Vector3.UP)
	var bent := up_dir.cross(low_dir)
	var axis := bent.normalized() if bent.length() > 0.26 else natural.normalized()
	var now := up_dir.signed_angle_to(low_dir, axis)
	var most := deg_to_rad(KNEE_DEG if leg else ELBOW_DEG)
	var give := deg_to_rad(STRAIGHT_GIVE_DEG)

	var joint := HingeJoint3D.new()
	joint.name = "Bend%d" % lower.role
	add_child(joint)
	var x := (up_dir - axis * up_dir.dot(axis)).normalized()
	joint.global_transform = Transform3D(Basis(x, axis.cross(x), axis), lower.pivot)
	joint.set_flag(HingeJoint3D.FLAG_USE_LIMIT, true)
	# The hinge counts its angle the other way round from a right-handed turn about its axis.
	joint.set_param(HingeJoint3D.PARAM_LIMIT_LOWER, -maxf(most - now, give))
	joint.set_param(HingeJoint3D.PARAM_LIMIT_UPPER, maxf(now, 0.0) + give)
	joint.node_a = joint.get_path_to(upper.body)
	joint.node_b = joint.get_path_to(lower.body)
	lower.joint = joint
	if is_arm(lower.role):
		for part: Part in [upper, lower]:
			(part.body as RigidBody3D).physics_material_override.friction = arm_friction
	var bend_of := Bend.new()
	bend_of.upper = upper.body as RigidBody3D
	bend_of.lower = lower.body as RigidBody3D
	bend_of.axis = (upper.body.global_basis.inverse() * axis).normalized()
	bend_of.rest = (upper.body.global_basis.inverse() * lower.body.global_basis).inverse()
	bend_of.start = now
	bend_of.least = minf(now, deg_to_rad(BRAKE_SHORT_DEG))
	bend_of.most = maxf(most, now + give)
	_bends.append(bend_of)
	if brake:
		_weigh_down(lower)


func _weigh_down(part: Part) -> void:
	var body := part.body as RigidBody3D
	var sides := part.size * part.size
	body.inertia = Vector3(sides.y + sides.z, sides.x + sides.z, sides.x + sides.y) * body.mass / 12.0 * LIMB_INERTIA * _limb_weight


## Slows a lower limb that would turn past its stop within the next step. The engine's hinge pushes back
## only once a step has ended past the stop, and a struck forearm turns 50 degrees in one.
func _brake_bends(delta: float) -> void:
	if not brake or delta <= 0.0 or _bends.is_empty():
		return
	if _poser != null:
		if _brake_poser != _poser:
			_brake_poser = _poser
			_brakes_native = _hand_bends()
		if _brakes_native:
			_poser.brake(delta)
			return
	for b in _bends:
		var spin := b.lower.angular_velocity
		var axis := b.upper.global_basis * b.axis
		var rate := (spin - b.upper.angular_velocity).dot(axis)
		if absf(rate) * delta < BRAKE_FROM:
			continue
		var angle := b.angle()
		var low := b.least - angle
		var high := b.most - angle
		var allowed := clampf(rate * delta, low if low < 0.0 else low * BRAKE_BACK, high if high > 0.0 else high * BRAKE_BACK) / delta
		if allowed != rate:
			b.lower.angular_velocity = spin + axis * (allowed - rate)


## Gives the native poser the bends, once for each poser; false from a library without the brake.
func _hand_bends() -> bool:
	if not ClassDB.class_has_method(NATIVE_POSE_CLASS, &"brake"):
		return false
	var uppers: Array[RigidBody3D] = []
	var lowers: Array[RigidBody3D] = []
	var axes := PackedVector3Array()
	var rests: Array[Basis] = []
	var stops := PackedFloat64Array()
	for b in _bends:
		uppers.append(b.upper)
		lowers.append(b.lower)
		axes.append(b.axis)
		rests.append(b.rest)
		stops.append(b.start)
		stops.append(b.least)
		stops.append(b.most)
	return _poser.bends(uppers, lowers, axes, rests, stops)


## The node that poses [param skinned], or null: a game may hand the ragdoll a plain node with the figure inside it.
static func poser_of(root: Node, skinned: Node) -> Node:
	var at := skinned
	while at != null:
		if at.has_method(&"bone_speeds"):
			return at
		if at == root:
			return null
		at = at.get_parent()
	return null


## A floor or a joint can spin a light limb several turns a second in one tick, which reads as a twitch.
func _cap_limb_spin() -> void:
	if _poser != null and ClassDB.class_has_method(NATIVE_POSE_CLASS, &"cap_spins"):
		_poser.cap_spins(_limb_ceiling())
	else:
		_cap_limb_spin_script()


# native-twin: GSSimRagdollPose.cap_spins
func _cap_limb_spin_script() -> void:
	var ceiling := _limb_ceiling()
	for i in range(1, _parts.size()):
		var body := _parts[i].body as RigidBody3D
		if body != null and body.angular_velocity.length_squared() > ceiling * ceiling:
			body.angular_velocity = body.angular_velocity.limit_length(ceiling)


func _limb_ceiling() -> float:
	return LIMB_SPIN_CEILING if age >= LIMB_SPIN_FREE_SECONDS else LIMB_SPIN_START_CEILING


## Adds to each part the speed its animation was moving it at, so a body falls out of its stride
## rather than out of a statue.
func _carry_animation() -> void:
	if _bone_speeds.size() != _bone_roles.size():
		return
	for part in _parts:
		var body := part.body as RigidBody3D
		if body == null:
			continue
		var at := PackedVector3Array()
		var speed := PackedVector3Array()
		for bone in part.bones:
			if _lost.has(bone) or _has_word(_plain(bone), CONTROL_WORDS):
				continue
			at.append(_bone_at(bone))
			speed.append(_bone_speeds[bone])
			for child in _skel.get_bone_children(bone):
				if _lost.has(child):
					continue
				at.append(_bone_at(child))
				speed.append(_bone_speeds[child])
		if at.is_empty():
			continue
		var middle := Vector3.ZERO
		var drift := Vector3.ZERO
		for i in at.size():
			middle += at[i] / at.size()
			drift += speed[i] / at.size()
		var turn := Vector3.ZERO
		var spread := 0.0
		for i in at.size():
			turn += (at[i] - middle).cross(speed[i] - drift)
			spread += at[i].distance_squared_to(middle)
		var spin := (turn / spread).limit_length(LIMB_SPIN_MAX) if spread > 0.0001 else Vector3.ZERO
		var centre_at := body.global_transform * part.local_centre
		body.linear_velocity += (drift + spin.cross(centre_at - middle)).limit_length(LIMB_SPEED_MAX)
		body.angular_velocity += spin


func _part(role: int) -> Part:
	for part in _parts:
		if part.role == role:
			return part
	return null


## The lowest point of any part's box, in world space: a suite's "is it through the floor".
func lowest_point() -> float:
	var lowest := INF
	for part in _parts:
		var body := part.body
		for child in body.get_children():
			if child is CollisionShape3D:
				var box := (child as CollisionShape3D).shape as BoxShape3D
				var half := box.size * 0.5
				for sx in [-1.0, 1.0]:
					for sy in [-1.0, 1.0]:
						for sz in [-1.0, 1.0]:
							var p := body.global_transform * ((child as CollisionShape3D).position + Vector3(sx * half.x, sy * half.y, sz * half.z))
							lowest = minf(lowest, p.y)
	if lowest == INF and _skel != null:
		for part in _parts:
			var box := part.body.global_transform * AABB(part.local_centre - part.size * 0.5, part.size)
			lowest = minf(lowest, box.position.y)
	if lowest == INF:
		for part in _parts:
			for copy in part.copies:
				var b := copy.global_transform * copy.mesh.get_aabb()
				lowest = minf(lowest, b.position.y)
	return lowest


## A wall that faces away stops no contact, so this looks along each limb to both ends and to the corners of
## the trunk, the head and a thick limb, and pushes the part back where one reaches through such a face.
## Each step looks at half the ends, the other half the next: the rays are most of what a falling body costs.
func _hold_reach() -> void:
	if not reach or rules == null or not rules.hold_walls or not is_inside_tree():
		return
	_offer_limbs()
	_reach_turn = 1 - _reach_turn
	if _reach_turns_native:
		_poser.hold_reach_turn(_reach_turn)
	elif _reach_native:
		_poser.hold_reach()
	else:
		_hold_reach_script(_reach_turn)


## Looks at every end when [param turn] is negative, else at the half that turn (0 or 1) has: of a box's
## corners two opposite ones on every face, of a limb one end.
# native-twin: GSSimRagdollPose.hold_reach_turn
func _hold_reach_script(turn := -1) -> void:
	var space := get_world_3d().direct_space_state
	for i in _parts.size():
		var part := _parts[i]
		if not part.body is RigidBody3D:
			continue
		var half := part.size * 0.5
		if _is_wide(part):
			for corner in 8:
				if turn >= 0 and ((corner ^ corner >> 1 ^ corner >> 2) & 1) != turn:
					continue
				var x := half.x if corner & 1 else -half.x
				var y := half.y if corner & 2 else -half.y
				_hold_end(space, i, Vector3(x, y, half.z if corner & 4 else -half.z))
			continue
		var end := Vector3.ZERO
		var longest := part.size.max_axis_index()
		end[longest] = half[longest]
		if turn != 1:
			_hold_end(space, i, end)
		if turn != 0:
			_hold_end(space, i, -end)


## Pushes part [param i] back when [param end], from its middle, is through a face that looks away from it. A face
## looking at the part is left to the physics engine. The way in is cast first: in the open it is the only ray.
func _hold_end(space: PhysicsDirectSpaceState3D, i: int, end: Vector3) -> void:
	var part := _parts[i]
	var body := part.body as RigidBody3D
	var centre := body.global_transform * part.local_centre
	var tip := body.global_transform * (part.local_centre + end)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(tip, centre, rules.collision_mask))
	if hit.is_empty() or not space.intersect_ray(PhysicsRayQueryParameters3D.create(centre, tip, rules.collision_mask)).is_empty():
		return
	# Which side of a face is this body's: the side its trunk is on. A part
	# with a wall between it and the trunk is `_hold_walls`' to bring back.
	var trunk := _parts[0 if i > 0 else mini(1, _parts.size() - 1)]
	if trunk.body == null or _walled_off(space, trunk.body.global_transform * trunk.local_centre, centre):
		return
	var normal: Vector3 = hit.normal
	if normal.dot(centre - tip) < 0.0:
		normal = -normal
	body.global_position += normal * (((hit.position as Vector3) - tip).dot(normal) + 0.01)
	var into := body.linear_velocity.dot(normal)
	if into < 0.0:
		body.linear_velocity -= normal * into


func _walled_off(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> bool:
	for ray in [PhysicsRayQueryParameters3D.create(from, to, rules.collision_mask),
			PhysicsRayQueryParameters3D.create(to, from, rules.collision_mask)]:
		if not space.intersect_ray(ray).is_empty():
			return true
	return false


## Centres a skinned leg's swing cone down the spine, tipped forward: a hip goes much further forward than back.
## [param to_hip] runs from the torso to the hip; the centre is kept in the torso's frame.
func _centre_hip(leg: Part, torso: Part, to_hip: Vector3, forward: Vector3) -> void:
	var down := to_hip.slide(forward.cross(Vector3.UP).normalized()).normalized()
	var fwd := forward.slide(down).normalized()
	leg.swing_centre = torso.body.global_basis.inverse() * down.rotated(down.cross(fwd).normalized(), deg_to_rad(HIP_REST_DEG))


## A cone is centred on the pose its joint is made in: turns [param part] with a swing centre to it, so a leg caught
## mid-stride cannot swing as far again and fold the body in half. It turns at most [param widest], so the pose it is
## put back to lies inside the cone. Returns where the body was, to put it back after.
func _turn_to_swing_centre(torso: Part, part: Part, widest: float) -> Transform3D:
	var held := part.body.global_transform
	if part.swing_centre != Vector3.ZERO:
		var pivot := held * part.joint_local.origin
		var along := (held.basis * part.joint_local.basis.x).normalized()
		var way := Quaternion(along, (torso.body.global_basis * part.swing_centre).normalized())
		if start_inside:
			way = Quaternion.IDENTITY.slerp(way, minf(1.0, widest / maxf(way.get_angle(), 0.0001)))
		var turn := Basis(way)
		part.body.global_transform = Transform3D(turn * held.basis, pivot + turn * (held.origin - pivot))
		# The joint reads where the server has the body, and a node's move reaches it late.
		part.body.force_update_transform()
	return held
