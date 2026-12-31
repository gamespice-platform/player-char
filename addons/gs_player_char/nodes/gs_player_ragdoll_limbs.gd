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


func _plain(bone: int) -> String:
	return _skel.get_bone_name(bone).to_lower().replace("_", "").replace("-", "").replace(".", "").replace(" ", "")


static func _has_word(text: String, words: Array[String]) -> bool:
	for word in words:
		if text.contains(word):
			return true
	return false


func _bone_at(bone: int) -> Vector3:
	return _skel_base * _skel.get_bone_global_pose(bone).origin


## Gives the native poser the bends, once for each poser.
func _hand_bends() -> bool:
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
