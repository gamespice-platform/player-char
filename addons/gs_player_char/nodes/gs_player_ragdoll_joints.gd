extends "gs_player_ragdoll_limbs.gd"

## [GSPlayerRagdoll]'s waist and cone joints. A skinned body is two parts at the middle, chest and hips, so
## the trunk bends; each cone joint is braked before a step carries a part past it.

## True splits a skinned body's trunk into chest and hips. Off: at every limit measured, a
## bending waist left more knees bent backwards or thighs folded than ragdoll_limb_checks allows.
static var waist := false
## False leaves the cone joints' stops to the physics engine alone (the baseline a suite compares with).
static var cone_brake := false

## The hips' share of the trunk's mass.
const HIPS_SHARE := 0.6
## The fastest the brake turns a part that is already past its cone back into it, radians a second.
const CONE_RETURN_MAX := 5.0
## Where the brake holds a part, as a share of the joint's span: what a step adds after it still ends inside.
const CONE_HOLD := 0.9
## A leg's cone is centred no further than this share of its span from the pose the leg died in: an engine that
## starts a joint outside its cone closes the whole gap in one step.
const CONE_START := 0.85
## How much of the way back into its cone the engine turns a part in one step. The engine adds the swing about both
## axes, so an arm 5 degrees past its 95 reads as twice past: at the stock 0.3 one step threw it back at 25 rad/s.
const CONE_BIAS := 0.1
static var cone_bias := CONE_BIAS


## Gives the pelvis, and the bones above it, their own part: what is below the first spine bone.
func _split_waist() -> void:
	if not bend or not waist:
		return
	var pelvis := -1
	for bone in _bone_order:
		var text := _plain(bone)
		if _bone_roles[bone] == Role.TORSO and (text.contains("hips") or text.contains("pelvis")):
			pelvis = bone
			break
	if pelvis < 0:
		return
	var above: Dictionary[int, bool] = {}
	for bone in _bone_order:
		var parent := _skel.get_bone_parent(bone)
		if parent == pelvis or above.has(parent):
			above[bone] = true
		elif _bone_roles[bone] == Role.TORSO:
			_bone_roles[bone] = Role.HIPS


## A trunk with flesh on only one side of the waist is one part.
func _fold_waist(points: Dictionary) -> void:
	if points.has(Role.HIPS) == points.has(Role.TORSO) and _waist_point() != Vector3.INF:
		return
	if points.has(Role.HIPS):
		var trunk: Array = points.get(Role.TORSO, [])
		trunk.append_array(points[Role.HIPS] as Array)
		points[Role.TORSO] = trunk
		var _gone := points.erase(Role.HIPS)
	for bone in _bone_roles.size():
		if _bone_roles[bone] == Role.HIPS:
			_bone_roles[bone] = Role.TORSO


## Where the spine leaves the pelvis, or INF when no chest bone hangs from a hips one.
func _waist_point() -> Vector3:
	for bone in _bone_order:
		var parent := _skel.get_bone_parent(bone)
		if parent >= 0 and _bone_roles[bone] == Role.TORSO and _bone_roles[parent] == Role.HIPS:
			return _bone_at(bone)
	return Vector3.INF


func _mass_share(role: int, points: Dictionary) -> float:
	if role == Role.HIPS:
		return float(MASS_SHARE[Role.TORSO]) * HIPS_SHARE
	var share := super(role, points)
	return share * (1.0 - HIPS_SHARE) if role == Role.TORSO and points.has(Role.HIPS) else share


## The part [param part]'s cone hangs from: the hips for a leg when the body has them, else [param torso].
func _parent_of(part: Part, torso: Part) -> Part:
	if part.role == Role.LEG_L or part.role == Role.LEG_R:
		var hips := _part(Role.HIPS)
		if hips != null:
			return hips
	return torso


## What the brake needs of [param joint], read as it is made.
func _cone_of(parent: Part, part: Part, joint: ConeTwistJoint3D, looseness: float) -> Cone:
	var cone := Cone.new()
	cone.parent = parent.body as RigidBody3D
	cone.child = part.body as RigidBody3D
	var from_parent := parent.body.global_basis.orthonormalized().inverse()
	cone.axis = (from_parent * joint.global_basis.x).normalized()
	cone.along = part.joint_local.basis.x.normalized()
	cone.rest = (from_parent * part.body.global_basis.orthonormalized()).inverse()
	cone.swing = deg_to_rad(float(SWING_DEG.get(part.role, 45.0)) * looseness)
	cone.twist = deg_to_rad(float(TWIST_DEG.get(part.role, 20.0)) * looseness)
	return cone


## Slows a part that would swing or twist past its cone within the next step, as [method _brake_bends] does
## for a hinge: the engine's cone pushes back only once a step has ended outside it.
func _brake_cones(delta: float) -> void:
	if not cone_brake or delta <= 0.0:
		return
	_offer_limbs()
	if _cones_native:
		_poser.brake_cones(delta)
	else:
		_brake_cones_script(delta)


# native-twin: GSSimRagdollPose.brake_cones
func _brake_cones_script(delta: float) -> void:
	for part in _parts:
		var cone := part.cone
		if cone == null or part.joint == null:
			continue
		var spin := cone.child.angular_velocity
		var rel := spin - cone.parent.angular_velocity
		var out := cone.swing_axis()
		var change := Vector3.ZERO
		if out != Vector3.ZERO:
			change += out * _cone_excess(rel.dot(out), cone.swing_angle(), cone.swing, delta)
		var turned := cone.twist_angle()
		var side := -1.0 if turned < 0.0 else 1.0
		var about := cone.child.global_basis * cone.along * side
		change += about * _cone_excess(rel.dot(about), absf(turned), cone.twist, delta)
		if change != Vector3.ZERO:
			cone.child.angular_velocity = spin - change


## How much of [param rate] (outwards, radians a second) to take off a part [param angle] from its centre.
static func _cone_excess(rate: float, angle: float, span: float, delta: float) -> float:
	var room := span * CONE_HOLD - angle
	var allowed := maxf(room * (1.0 if room > 0.0 else BRAKE_BACK) / delta, -CONE_RETURN_MAX)
	return maxf(rate - allowed, 0.0)


## The point a limb hangs from: the end of its long axis nearest [param torso_centre], or for a
## block (a head) the face nearest it.
func _pivot_of(part: Part, torso_centre: Vector3) -> Vector3:
	var body := part.body
	var half := part.size * 0.5
	var centre := body.global_transform * part.local_centre
	var axes := [body.global_basis.x, body.global_basis.y, body.global_basis.z]
	var longest := 0
	for i in range(1, 3):
		if half[i] > half[longest]:
			longest = i
	var sorted := [half.x, half.y, half.z]
	sorted.sort()
	var elongated: bool = float(sorted[2]) > float(sorted[1]) * 1.4

	if elongated:
		var a: Vector3 = centre + axes[longest] * half[longest]
		var b: Vector3 = centre - axes[longest] * half[longest]
		return a if a.distance_squared_to(torso_centre) < b.distance_squared_to(torso_centre) else b

	var toward := (torso_centre - centre)
	var best := 0
	var best_dot := -INF
	for i in range(3):
		var d := absf(toward.dot(axes[i])) / maxf(half[i], 0.01)
		if d > best_dot:
			best_dot = d
			best = i
	var sign_of := signf(toward.dot(axes[best]))
	return centre + axes[best] * half[best] * (sign_of if sign_of != 0.0 else -1.0)


func _part_centre(part: Part) -> Vector3:
	return part.body.global_transform * part.local_centre


## The parts joined to [param torso], and kept from colliding with each other.
func _finish_joints(torso: Part) -> void:
	if torso == null:
		return

	var torso_centre := _part_centre(torso)
	for part in _parts:
		var upper := _part(UPPER_OF[part.role]) if UPPER_OF.has(part.role) else null
		if upper != null and part.pivot != Vector3.INF:
			_join_hinge(upper, part, GSPlayerRagdollMath.unit(-_skel_base.basis.z, Vector3.FORWARD))
		elif part != torso:
			var parent := _parent_of(part, torso)
			_join(parent, part, torso_centre if parent == torso else _part_centre(parent))

	# No part of one body collides with another: blocks that overlap at a shoulder would
	# otherwise push apart on the first step, which is the exploding-ragdoll bug.
	for i in range(_parts.size()):
		for j in range(i + 1, _parts.size()):
			(_parts[i].body as RigidBody3D).add_collision_exception_with(_parts[j].body)


func _join(torso: Part, part: Part, torso_centre: Vector3) -> void:
	var pivot := _pivot_of(part, torso_centre) if part.pivot == Vector3.INF else part.pivot
	var along := (_part_centre(part) - pivot)
	along = along.normalized() if along.length_squared() > 0.0001 else Vector3.DOWN

	# The twist axis is the joint's X: down the limb, away from the torso.
	var up_hint := Vector3.UP if absf(along.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var z := along.cross(up_hint).normalized()
	var y := z.cross(along).normalized()

	part.joint_local = part.body.global_transform.affine_inverse() * Transform3D(Basis(along, y, z), pivot)
	_make_joint(torso, part, reaction.looseness)


## Builds [param part]'s joint to the torso where the part is now, at [param looseness], placed
## from the part's own frame ([member Part.joint_local]) so a rebuilt joint is where the limb is.
func _make_joint(torso: Part, part: Part, looseness: float) -> void:
	if part.joint != null:
		# Freed now, not queued: two joints on one pair for a frame would both be solved.
		remove_child(part.joint)
		part.joint.free()
		part.joint = null
	var joint := ConeTwistJoint3D.new()
	joint.name = "Joint%s" % String(Role.keys()[part.role]).to_pascal_case()
	add_child(joint)
	var held := _turn_to_swing_centre(torso, part, deg_to_rad(float(SWING_DEG.get(part.role, 45.0)) * looseness) * CONE_START)
	joint.global_transform = part.body.global_transform * part.joint_local
	_set_looseness_of(joint, part.role, looseness)
	joint.node_a = joint.get_path_to(torso.body)
	joint.node_b = joint.get_path_to(part.body)
	part.cone = _cone_of(torso, part, joint, looseness)
	part.body.global_transform = held
	part.body.force_update_transform()
	part.joint = joint
	_offered_to = null
	_weigh_down(part)


static func _set_looseness_of(joint: ConeTwistJoint3D, role: int, looseness: float) -> void:
	var swing := deg_to_rad(float(SWING_DEG.get(role, 45.0)) * looseness)
	var twist := deg_to_rad(float(TWIST_DEG.get(role, 20.0)) * looseness)
	joint.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, maxf(swing, 0.01))
	joint.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, maxf(twist, 0.01))
	joint.set_param(ConeTwistJoint3D.PARAM_SOFTNESS, 0.9)
	joint.set_param(ConeTwistJoint3D.PARAM_BIAS, cone_bias)
	joint.set_param(ConeTwistJoint3D.PARAM_RELAXATION, 1.0)
