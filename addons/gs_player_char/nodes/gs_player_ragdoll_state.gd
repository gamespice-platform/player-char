extends Node3D

## [GSPlayerRagdoll]'s constants, part record and state, split out to keep each file small.

const CHANNEL := "player.ragdoll"
const PLANK_MIN_SPIN := 1.6
const PLANK_PUSH_SECONDS := 1.0
## How long a face plant's plank may stand still on its feet before it goes limp where it is.
const PLANK_STALL_SECONDS := 0.15
## A plank still on its feet this long after death lets go whether or not it is still, so a jittering
## contact (a prop it shoves, a cushion edge) cannot hold it up until max_sim_time freezes it standing.
const PLANK_GIVE_UP_AGE := 2.5
## The plank goes limp once its up axis is this far down (22 degrees): held to 50 it was a statue on its toes for most
## of a second, and held to the ground it fell as one, in the pose of the clip it died in.
const PLANK_LET_GO_UP := 0.93
## The fastest a limb or the head turns, radians a second; the torso is not held. The joints add to it within a
## step: at 14 an arm landing on its cone's edge was thrown back at 26.
const LIMB_SPIN_CEILING := 10.0
## The looser hold in the free start below: unheld, an arm or head was kicked to 28 by a short drop.
const LIMB_SPIN_START_CEILING := 18.0
## A body born overlapping a wall is thrown out of it by these spins: held at the ceiling above from
## the start, its arm stayed through the wall.
const LIMB_SPIN_FREE_SECONDS := 0.4

## A body's sound: the reaction's start or land sound, where, and how hard (0 to 1).
signal sound(id: StringName, position: Vector3, strength: float)

## Every part has stopped and been frozen.
signal settled_now

enum Role { TORSO, HEAD, ARM_L, ARM_R, LEG_L, LEG_R, OTHER, FOREARM_L, FOREARM_R, SHIN_L, SHIN_R, HIPS }

## Share of the body's mass each part carries; renormalised over the parts a figure has.
const MASS_SHARE := {
	Role.TORSO: 0.46, Role.HEAD: 0.08, Role.ARM_L: 0.055, Role.ARM_R: 0.055,
	Role.LEG_L: 0.175, Role.LEG_R: 0.175,
}

## How far each joint swings and twists, in degrees, before [member GSPlayerDeathReaction.looseness].
## A shoulder swings far and a neck does not; a hip in between. Cone limits are symmetric.
## Knees and elbows are hinges of their own (gs_player_ragdoll_limbs.gd).
const SWING_DEG := {
	Role.HIPS: 45.0, Role.HEAD: 40.0, Role.ARM_L: 95.0, Role.ARM_R: 95.0, Role.LEG_L: 60.0, Role.LEG_R: 60.0,
}
const TWIST_DEG := {
	Role.HIPS: 25.0, Role.HEAD: 35.0, Role.ARM_L: 40.0, Role.ARM_R: 40.0, Role.LEG_L: 15.0, Role.LEG_R: 15.0,
}

## The part a body was built as: one rigid body (or, for TOPPLE, one node) and its role.
class Part:
	extends RefCounted
	## A skinned leg's swing centre in the torso's frame; zero centres the cone on the pose it was joined in.
	var swing_centre := Vector3.ZERO
	var role: int = Role.OTHER
	var body: Node3D = null
	var joint: Joint3D = null
	var cone: Cone = null
	var copies: Array[MeshInstance3D] = []
	## Each copy's transform as built, for the fade to shrink from.
	var copy_rest: Array[Transform3D] = []
	var size: Vector3 = Vector3.ZERO
	## The box's centre in the body's own space.
	var local_centre: Vector3 = Vector3.ZERO
	## The joint's frame in this part's own space, for rebuilding it where the part now is.
	var joint_local: Transform3D = Transform3D.IDENTITY
	## A skinned body's bones this part carries, and each one's transform in the part's frame.
	var bones: PackedInt32Array = PackedInt32Array()
	var bone_offsets: Array[Transform3D] = []
	## Where its joint goes, in world space when built; INF for "work it out from the box".
	var pivot: Vector3 = Vector3.INF

## One knee or elbow: its hinge's axis in the upper limb's frame, and its angles in radians from straight.
## Kept here, not in gs_player_ragdoll_limbs.gd: beside its use there it closed a parser cycle Godot 4.7 never frees.
class Bend:
	extends RefCounted
	var upper: RigidBody3D
	var lower: RigidBody3D
	var axis: Vector3
	var rest: Basis
	var start: float
	var least: float
	var most: float

	## How far the limb is folded now, in radians from straight; negative is the wrong way.
	func angle() -> float:
		var turned := (upper.global_basis.inverse() * lower.global_basis * rest).get_rotation_quaternion()
		return start + wrapf(2.0 * atan2(Vector3(turned.x, turned.y, turned.z).dot(axis), turned.w), -PI, PI)

## One cone joint as its brake sees it: the centre of the swing in the parent's frame, the part's own long axis, and
## the pose twist is counted from. Angles are radians.
class Cone:
	extends RefCounted
	var parent: RigidBody3D
	var child: RigidBody3D
	var axis: Vector3
	var along: Vector3
	var rest: Basis
	var swing: float
	var twist: float

	func swing_angle() -> float:
		return (parent.global_basis * axis).angle_to(child.global_basis * along)

	## The world axis a positive turn about swings the part further out; ZERO at the centre.
	func swing_axis() -> Vector3:
		return (parent.global_basis * axis).cross(child.global_basis * along).normalized()

	func twist_angle() -> float:
		var turned := (parent.global_basis.orthonormalized().inverse() * child.global_basis.orthonormalized() * rest).get_rotation_quaternion()
		return wrapf(2.0 * atan2(Vector3(turned.x, turned.y, turned.z).dot(axis), turned.w), -PI, PI)


## One joint as [method GSPlayerRagdoll._keep_joined] sees it: its place in both parts' own frames.
class Link:
	extends RefCounted
	var parent: RigidBody3D
	var child: RigidBody3D
	var in_parent: Vector3
	var in_child: Vector3


## One joint the clip drive holds: the turn of the child part in its parent's frame at each sample of the clip.
class Driven:
	extends RefCounted
	var parent: RigidBody3D
	var child: RigidBody3D
	var poses: Array[Quaternion] = []
	## The part of a change in their relative spin the child takes; the parent takes the rest, the other way.
	var share: float
	## The joint and the middle of the child, in the child's frame.
	var pivot: Vector3
	var centre: Vector3
	## A knee's or elbow's axis in the parent's frame: it is driven about that alone. ZERO for a cone joint.
	var hinge := Vector3.ZERO

var rules: GSPlayerRagdollRules = null
var reaction: GSPlayerDeathReaction = null
var death: GSPlayerDeath = null

## What this body was built as; see [enum GSPlayerRagdollRules.Style].
var style: int = GSPlayerRagdollRules.Style.RAGDOLL

## Seconds since death.
var age: float = 0.0

## Every part stopped and frozen.
var settled: bool = false

## The land sound has played.
var landed: bool = false

## Fading out, early or on time.
var expiring: bool = false

var _parts: Array[Part] = []
var _fade_from: float = -1.0
var _fade_len: float = 1.0
var _still_for: float = 0.0
var _fastest: float = 0.0
var _fade_pivot: Vector3 = Vector3.ZERO
var _last_speed: Dictionary = {}
var _last_pos: Dictionary = {}
var _anchor: Vector3 = Vector3.ZERO
var _jointed_on_land: bool = false
## A face plant's push, kept up until the plank is past tipping: the axis it turns about (ZERO when
## not pushing), the toe edge it turns round, and how long it has been pushed.
var _plank_axis: Vector3 = Vector3.ZERO
var _plank_pivot: Vector3 = Vector3.ZERO
var _plank_time: float = 0.0
var _source_roles: Dictionary = {}
var _topple_axis: Vector3 = Vector3.ZERO
var _topple_pivot: Vector3 = Vector3.ZERO
var _topple_angle: float = 0.0
var _topple_spin: float = 0.0
var _topple_start: Transform3D = Transform3D.IDENTITY
var _rng := RandomNumberGenerator.new()
var _sim_from: float = 0.0

# A skinned body: a copy of the figure's skeleton with copies of its skinned meshes on it, whose
# bones follow the parts (see [method _pose_bones]).
var _skel: Skeleton3D = null
var _skel_base: Transform3D = Transform3D.IDENTITY
var _skinned: Array[MeshInstance3D] = []
var _skinned_rest: Array[Transform3D] = []
var _bone_roles: PackedInt32Array = PackedInt32Array()
## Bones of a limb the body was broken off, shrunk to nothing: no part, no box and no joint, only carried on the trunk.
var _lost: Dictionary[int, bool] = {}
var _bone_order: PackedInt32Array = PackedInt32Array()
# Reused by [method _pose_bones_script] and the native plan, so posing allocates nothing per frame.
var _wanted: Dictionary = {}
var _plan_bodies: Array[Node3D] = []
var _plan_offsets: Array[Transform3D] = []
