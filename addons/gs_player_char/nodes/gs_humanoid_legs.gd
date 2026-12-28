## Where a figure's legs point and where its feet land: the lower body turned toward the way it
## moves (the chest keeps facing the aim), a backward walk played in reverse, feet set on the
## wall plane during a wall run and kept out of the floor. One per [GSHumanoidFigure]; it calls these around its clip.
class_name GSHumanoidLegs
extends RefCounted

## Most the hips turn from the facing, radians: a pure strafe past it slides a little sideways.
const MAX_TWIST := deg_to_rad(80.0)
## Past this angle from the facing the legs walk backward; under [constant BACK_EXIT] forward again.
const BACK_ENTER := deg_to_rad(105.0)
const BACK_EXIT := deg_to_rad(75.0)
## Below this ground speed the legs face forward again.
const MOVING := 0.4
## How fast the hips turn toward the wanted twist, radians a second.
const TURN_RATE := 9.0
## How fast the hips' turn speeds up and slows down, radians a second squared: the turn eases in over a few frames
## instead of stepping 8.6 degrees in its first one (a start-up the smoothness check reads as a snap).
const TURN_ACCEL := 220.0
## How much of a foot's clip height above the lowest foot is kept off the wall.
const WALL_LIFT := 0.6
## A foot within this part of its leg's reach of its rest height is on the wall, not off it by a share of that (only fully on the wall: eased, the band would pop the knee).
const WALL_CONTACT := 0.01
## How far to the side, in leg lengths, the hips' middle may stand from the plane the feet run on ([method feet_wall]).
const WALL_REACH := 0.55
## The wall-side hip's distance off the wall, in leg lengths, from which the feet begin to leave it for that plane, and where they are on it.
const WALL_NEAR := 0.75
const WALL_FAR := 0.88
const LEGS := [["UpperLeg.L", "LowerLeg.L", "Foot.L"], ["UpperLeg.R", "LowerLeg.R", "Foot.R"]]
## Steepest face [method floor_lift] stands a body on (the normal's y): a wall or a riser is not a floor.
const FLOOR_NORMAL := 0.7

## The lower body's turn from the facing now, radians (positive to the figure's left).
var twist: float = 0.0
## The way the legs travel off the facing, eased, radians: [member twist] and what a side step's own feet add ([GSHumanoidSideStep]).
var travel: float = 0.0
## The side being stepped to: 1 left, -1 right, 0 a plain stride; and how much of the travel its feet make now, radians.
var side: float = 0.0
var side_yaw: float = 0.0
## How fast [member travel] is turning now, radians a second.
var _twist_rate: float = 0.0
## Whether the stride clip plays backward.
var backward: bool = false
## Ground speed along the legs' own direction, for the stride-matched rate.
var along_speed: float = 0.0
## How far the feet are drawn onto the wall, 0 to 1.
var wall_weight: float = 0.0

var _saved: Dictionary = {}
# [method apply]'s Root position as the clip left it (NAN until it has moved it).
var _saved_root_at: Vector3 = Vector3(NAN, NAN, NAN)
# The twist and up the last [method apply] turned by (NAN until one has).
var _applied_twist: float = NAN
var _applied_up: Vector3 = Vector3.ZERO
var _ray := PhysicsRayQueryParameters3D.new()
# [method on_floor]'s bones, worked out once per skeleton: per leg [upper, lower, foot's end in lower, root-to-upper
# chain, root-to-lower chain]; empty when a bone is missing.
var _floor_of: int = 0
var _floor_count: int = 0
var _floor_legs: Array = []
## [method apply]'s Root and Hips on the skeleton it last saw ([member _floor_of] style: by id and bone count).
var _turn_of: int = 0
var _turn_count: int = 0
var _turn_root: int = -1
var _turn_hips: int = -1
# [method hold_feet]: per leg the world point a planted ankle is held at (or null), the hold's offset from the clip's ankle as last drawn,
# how fast a lifted foot's offset eases off (m/s), and the clip's ankle last step (world; INF before one).
var _holds: Array = [null, null]
var _held: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _letting: Array[float] = [0.0, 0.0]
var _was: Array[Vector3] = [Vector3.INF, Vector3.INF]
# [method step_off]: per leg how far through its step (0..1, -1 when not stepping) and the world point it steps from.
var _off: Array[float] = [-1.0, -1.0]
var _off_from: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
## Per leg, whether the step has been taken since the stride ended; [member _armed] while a stride is being followed through.
var _stepped: Array[bool] = [false, false]
var _armed := false
## The bone work in GameSpice Sim ([GSHumanoidNativeLegs]), or null for this script's.
var _n: RefCounted = GSHumanoidNativeLegs.legs() \
		if not GSNativeHooks.overridden(self, GSHumanoidLegs, GSHumanoidNativeLegs.HOOKS, "figure legs") else null

## The standing planter's defaults ([method set_stand]): how far (m) and how far round (degrees) the pose moves from a planted foot before it steps, one
## step's length (s) and height (m).
const STAND_DISTANCE := 0.08
const STAND_ANGLE := 35.0
const STAND_SECONDS := 0.2
const STAND_LIFT := 0.09
## The stride's defaults ([method set_step]).
const STEP_CLEARANCE := 0.0
const STEP_KEEP := false


func _init() -> void:
	set_stand(STAND_DISTANCE, STAND_ANGLE, STAND_SECONDS, STAND_LIFT)
	set_step(STEP_CLEARANCE, STEP_KEEP)


## A grounded body out of its stride keeps each foot where it stands, heading and all, and steps one at a time once the pose is [param distance] metres
## or [param angle] degrees from it: a turn on the spot, the stop after a run, a landing. It takes the place of [method step_off] while a distance is set;
## 0 turns it off. GameSpice Sim's only: the script legs and an older library keep [method step_off].
# hot-script: hook called when a setting changes, not per frame
func set_stand(distance: float, angle: float, seconds: float, lift: float) -> void:
	if _n != null and _n.has_method(&"set_stand"):  # perf-lint: allow dynamic_call only when a setting changes
		_n.call(&"set_stand", distance, deg_to_rad(angle), seconds, lift)  # perf-lint: allow dynamic_call only when a setting changes


## A stride's foot that travels without being planted passes [param clearance] metres over the floor (0: as posed), and with [param keep] a standing
## foot is held on as the body strides off, and stays where the stride left it as the body stops. GameSpice Sim's only (level 236).
# hot-script: hook called when a setting changes, not per frame
func set_step(clearance: float, keep: bool) -> void:
	if _n != null and _n.has_method(&"set_step"):  # perf-lint: allow dynamic_call only when a setting changes
		_n.call(&"set_step", clearance, keep)  # perf-lint: allow dynamic_call only when a setting changes


## Reads the ground [param velocity] (world) against [param facing] (the figure's world basis) and eases the travel and the twist.
func update(facing: Basis, velocity: Vector3, dt: float) -> void:
	var local := facing.inverse() * velocity if not is_zero_approx(facing.determinant()) else Vector3.ZERO
	var flat := Vector2(local.x, local.z)
	var speed := flat.length()
	var want := 0.0
	along_speed = speed
	if speed >= MOVING:
		var angle := atan2(-local.x, -local.z)
		backward = absf(angle) > (BACK_EXIT if backward else BACK_ENTER)
		var legs_dir := wrapf(angle - PI, -PI, PI) if backward else angle
		want = clampf(legs_dir, -MAX_TWIST, MAX_TWIST)
		along_speed = speed * maxf(cos(legs_dir - want), 0.0)
	else:
		backward = false
	var step := maxf(dt, 0.0)
	var gap := want - travel
	var cap := minf(TURN_RATE, sqrt(2.0 * TURN_ACCEL * absf(gap)))
	_twist_rate = move_toward(_twist_rate, signf(gap) * cap, TURN_ACCEL * step)
	var moved := _twist_rate * step
	if absf(moved) >= absf(gap):
		travel = want
		_twist_rate = 0.0
	else:
		travel += moved
	twist = travel - side_yaw


## Steps to [param to] ([member side]) and hands the feet their share of the travel over [constant GSHumanoidSideStep.SECONDS].
func step_to(to: float, dt: float) -> void:
	side = to
	side_yaw = move_toward(side_yaw, to * GSHumanoidSideStep.YAW, GSHumanoidSideStep.YAW * maxf(dt, 0.0) / GSHumanoidSideStep.SECONDS)
	twist = travel - side_yaw


## Puts back what [method apply] wrote, before the clip is advanced: a bone no track keys would keep it and add up.
func restore(skeleton: Skeleton3D) -> void:
	if _n != null:
		_n.call(&"restore", skeleton)
		return
	for bone: int in _saved:
		skeleton.set_bone_pose_rotation(bone, _saved[bone])
	_saved.clear()
	if not is_nan(_saved_root_at.x):
		skeleton.set_bone_pose_position(_turn_root, _saved_root_at)
		_saved_root_at = Vector3(NAN, NAN, NAN)


## Whether [method restore] then [method apply] with [param up] would write back exactly the poses already on the
## skeleton: the same turn about the same up, over a clip that has not moved since.
func holds(up: Vector3) -> bool:
	return twist == _applied_twist and up == _applied_up


## [method apply] made by a fused `GSSimFigurePose.upper` call: records the turn as applied and returns the
## `GSSimLegs` that makes it, or null when there is no turn to make.
func fused_twist(up: Vector3) -> RefCounted:
	_applied_twist = twist
	_applied_up = up
	return null if is_zero_approx(twist) else _n


## Turns the root by [member twist] about [param up] (skeleton space) and the hips back by as much. The turn pivots
## at the hips, so the upper body stays over the clip's spot: about the root's floor point, crouched hips (a hand
## behind it) swung the head sideways off its hit zone.
func apply(skeleton: Skeleton3D, up: Vector3) -> void:
	_applied_twist = twist
	_applied_up = up
	if skeleton == null or is_zero_approx(twist):
		return
	if _n != null:
		_n.call(&"apply", skeleton, up, twist)
		return
	if _turn_of != skeleton.get_instance_id() or _turn_count != skeleton.get_bone_count():
		_turn_of = skeleton.get_instance_id()
		_turn_count = skeleton.get_bone_count()
		_turn_root = skeleton.find_bone("Root")
		_turn_hips = skeleton.find_bone("Hips")
	var root := _turn_root
	var hips := _turn_hips
	if root < 0 or hips < 0:
		return
	_saved[root] = skeleton.get_bone_pose_rotation(root)
	_saved[hips] = skeleton.get_bone_pose_rotation(hips)
	_saved_root_at = skeleton.get_bone_pose_position(root)
	var hips_at := GSHumanoidIk.global_pose(skeleton, hips).origin
	var turn := Quaternion(up.normalized(), twist)
	var root_parent := GSHumanoidIk.chain_rotation(skeleton, skeleton.get_bone_parent(root))
	skeleton.set_bone_pose_rotation(root, (root_parent.inverse() * turn * root_parent * _saved[root]).normalized())
	var parent_pose := GSHumanoidIk.global_pose(skeleton, skeleton.get_bone_parent(root))
	var root_at := parent_pose * _saved_root_at
	skeleton.set_bone_pose_position(root, parent_pose.affine_inverse() * (hips_at + turn * (root_at - hips_at)))
	var hips_parent := GSHumanoidIk.chain_rotation(skeleton, skeleton.get_bone_parent(hips))
	skeleton.set_bone_pose_rotation(hips, (hips_parent.inverse() * turn.inverse() * hips_parent * _saved[hips]).normalized())


## Sets each foot on [param wall] (a world plane facing the runner) by two-bone IK: planted while it carries
## the body, kept off by [constant WALL_LIFT] of its lift in the clip while it swings. [param up] is world up.
## A foot the leg cannot reach straight across is moved up the wall until it can.
func on_wall(skeleton: Skeleton3D, wall: Plane, up: Vector3, weight: float) -> void:
	wall_weight = clampf(weight, 0.0, 1.0)
	if skeleton == null or wall_weight <= 0.0 or wall.normal == Vector3.ZERO:
		return
	var to_skel := skeleton.global_transform.affine_inverse()
	var plane := to_skel * wall
	var up_s := (to_skel.basis * up).normalized()
	if _n != null:
		_n.call(&"on_wall", skeleton, plane, up_s, wall_weight)
		return
	var heights: Array[float] = []
	var ankles: Array[Vector3] = []
	var ids: Array = []
	for names: Array in LEGS:
		var leg: Array[int] = [skeleton.find_bone(names[0]), skeleton.find_bone(names[1]), skeleton.find_bone(names[2])]
		if leg.has(-1):
			return
		var ankle := GSHumanoidIk.global_pose(skeleton, leg[2]).origin
		ids.append(leg)
		ankles.append(ankle)
		heights.append((ankle - skeleton.get_bone_global_rest(leg[2]).origin).dot(up_s))
	for k in 2:
		var leg: Array[int] = ids[k]
		var end_local := skeleton.get_bone_global_rest(leg[1]).affine_inverse() * skeleton.get_bone_global_rest(leg[2]).origin
		var hip := GSHumanoidIk.global_pose(skeleton, leg[0]).origin
		var knee := GSHumanoidIk.global_pose(skeleton, leg[1])
		var span := ((knee.origin - hip).length() + (knee.basis * end_local).length()) * 0.98
		var target := _within(plane, hip, plane.project(ankles[k]), span) + plane.normal * maxf(heights[k] - span * WALL_CONTACT * pow(wall_weight, 8.0), 0.0) * WALL_LIFT
		var reached := GSHumanoidIk.two_bone_to(skeleton, leg[0], leg[1], end_local, ankles[k].lerp(target, wall_weight), plane.normal + up_s * 0.5, 1.0)
		var parent := skeleton.get_bone_parent(leg[2])
		skeleton.set_bone_pose_position(leg[2], reached if parent < 0 else GSHumanoidIk.global_pose(skeleton, parent).affine_inverse() * reached)


## The plane the feet of a wall run step on: [param wall] while the wall-side leg reaches it; past that, eased from
## [constant WALL_NEAR] to [constant WALL_FAR], one parallel to it [constant WALL_REACH] leg lengths off the hips: legs
## aimed at a wall they cannot reach point straight sideways, a runner sitting in the air.
static func feet_wall(skeleton: Skeleton3D, wall: Plane) -> Plane:
	if skeleton == null or wall.normal == Vector3.ZERO:
		return wall
	var xform := skeleton.global_transform
	var near := INF
	var middle := 0.0
	var length := 0.0
	for names: Array in LEGS:
		var hip := skeleton.find_bone(names[0])
		var knee := skeleton.find_bone(names[1])
		var foot := skeleton.find_bone(names[2])
		if hip < 0 or knee < 0 or foot < 0:
			return wall
		var off := wall.distance_to(xform * GSHumanoidIk.global_pose(skeleton, hip).origin)
		near = minf(near, off)
		middle += off * 0.5
		var knee_at := skeleton.get_bone_global_rest(knee).origin
		length += (knee_at.distance_to(skeleton.get_bone_global_rest(hip).origin) + knee_at.distance_to(skeleton.get_bone_global_rest(foot).origin)) * 0.5
	length *= xform.basis.get_scale().y
	var over := maxf(middle - length * WALL_REACH, 0.0) * smoothstep(WALL_NEAR * length, WALL_FAR * length, near)
	return Plane(wall.normal, wall.d + over) if over > 0.0 else wall


## [method on_wall], then [param stride]'s [method GSHumanoidTurnLimit.step] at [param rate] over [param dt]:
## one GameSpice Sim call when both are native and [method GSHumanoidNativeLegs.fuses].
func on_wall_then_step(skeleton: Skeleton3D, wall: Plane, up: Vector3, weight: float, stride: GSHumanoidTurnLimit, rate: float, dt: float) -> void:
	if _n == null or stride._n == null or not GSHumanoidNativeLegs.fuses():
		on_wall(skeleton, wall, up, weight)
		stride.step(skeleton, rate, dt)
		return
	wall_weight = clampf(weight, 0.0, 1.0)
	var on := skeleton != null and wall_weight > 0.0 and wall.normal != Vector3.ZERO
	var to_skel := skeleton.global_transform.affine_inverse() if on else Transform3D.IDENTITY
	_n.call(&"on_wall_with", skeleton, to_skel * wall, (to_skel.basis * up).normalized(), wall_weight if on else 0.0, stride._n, rate, dt)


## Lifts each drawn ankle (the end of its leg; the foot controls follow it in [method feet_on_legs]) that the pose puts under [param floor_y] (per leg, its rest height in the figure's frame) back up to it, by two-bone IK on
## the leg; the knee bends further, the foot control is left alone. [param to_figure] is skeleton space to the figure's frame (y up, the floor at its origin, or [param raised] above it). Drawing only: nothing a game
## simulates reads these bones. [method restore] puts the leg back before the next clip frame, so lifts never add up.
func on_floor(skeleton: Skeleton3D, to_figure: Transform3D, floor_y: PackedFloat32Array, raised: float = 0.0) -> void:
	if skeleton == null or floor_y.size() < LEGS.size():
		return
	if _n != null:
		_n.call(&"on_floor", skeleton, to_figure, floor_y, raised)
		return
	_legs_for(skeleton)
	var to_skel := to_figure.affine_inverse()
	for k in _floor_legs.size():
		var leg: Array = _floor_legs[k]
		var upper: int = leg[0]
		var lower: int = leg[1]
		var end_local: Vector3 = leg[2]
		var knee := GSHumanoidIk.chain_pose(skeleton, leg[4])
		var ankle := knee * end_local
		var at := to_figure * ankle
		var lift := floor_y[k] + raised - at.y
		if lift <= 0.0:
			continue
		for bone in [upper, lower]:
			if not _saved.has(bone):
				_saved[bone] = skeleton.get_bone_pose_rotation(bone)
		var pole := knee.origin - (GSHumanoidIk.chain_pose(skeleton, leg[3]).origin + ankle) * 0.5
		if pole.length_squared() < 1e-8:
			pole = to_skel.basis * Vector3.FORWARD
		var _reached := GSHumanoidIk.two_bone_to(skeleton, upper, lower, end_local, to_skel * (at + Vector3.UP * lift), pole, 1.0)


## Holds each planted drawn ankle at the world point it came down on, by two-bone IK: a stride clip has no root motion, so even at the matched rate its planted foot skates. Planted is within [param height] of rest ([param floor_y], figure frame),
## coming down under [param settle] m/s in the world as drawn (a low swinging foot is not); held until it lifts past [param height]. A hold never pulls the ankle over [param reach] metres off the clip's (it drags: a sharp turn, a teleport);
## a lifted foot eases back over [param release] seconds. [param to_world] is skeleton to world, [param to_figure] skeleton to figure frame. Drawing only; [method restore] puts the legs back before the next clip frame.
func hold_feet(skeleton: Skeleton3D, to_world: Transform3D, to_figure: Transform3D, floor_y: PackedFloat32Array, height: float, settle: float,
		reach: float, release: float, dt: float) -> void:
	if skeleton == null or floor_y.size() < LEGS.size() or dt <= 0.0:
		return
	if _n != null:
		_n.call(&"hold_feet", skeleton, to_world, to_figure, floor_y, height, settle, reach, release, dt)
		return
	_legs_for(skeleton)
	_off = [-1.0, -1.0]
	_stepped = [false, false]
	_armed = true
	var to_skel := to_world.affine_inverse()
	var knees: Array[Transform3D] = []
	var lows := PackedFloat32Array()
	for k in _floor_legs.size():
		knees.append(GSHumanoidIk.chain_pose(skeleton, _floor_legs[k][4]))
		lows.append((to_figure * (knees[k] * (_floor_legs[k][2] as Vector3))).y - floor_y[k])
	for k in _floor_legs.size():
		var leg: Array = _floor_legs[k]
		var knee := knees[k]
		var ankle_s: Vector3 = knee * (leg[2] as Vector3)
		var ankle := to_world * ankle_s
		var flat := Vector2(ankle.x - _was[k].x, ankle.z - _was[k].z).length() / dt if _was[k].is_finite() else INF
		_was[k] = ankle
		# Only the coming down needs the foot slow: once held, the clip racing its foot back (the matched rate at a handoff) is what the
		# hold is for. A body on the floor stands on something, so the lower foot with the other one up is held however it moves (a blend in from the idle).
		var other := 1 - k if _floor_legs.size() > 1 else k
		var support := other != k and lows[k] < lows[other] and _holds[other] == null
		var planted := lows[k] <= height and (flat <= settle or _holds[k] != null or support)
		var shift := Vector3.ZERO
		if planted:
			if _holds[k] == null:
				# Down where it is drawn now, so a foot still easing off a hold is not snapped back to its clip's.
				_holds[k] = ankle + _held[k]
			var held: Vector3 = _holds[k]
			shift = Vector3(held.x - ankle.x, 0.0, held.z - ankle.z)
			if reach > 0.0 and shift.length() > reach:
				shift = shift.limit_length(reach)
				_holds[k] = Vector3(ankle.x + shift.x, held.y, ankle.z + shift.z)
			_letting[k] = shift.length() / release if release > 0.0 else INF
		else:
			_holds[k] = null
			shift = _held[k].move_toward(Vector3.ZERO, _letting[k] * dt)
		_held[k] = shift
		if shift.length_squared() < 1e-10:
			continue
		_pin(skeleton, leg, knee, ankle_s, to_world, to_skel, shift)


## Draws leg [param leg]'s ankle [param shift] (world) off where its clip puts it, by two-bone IK.
func _pin(skeleton: Skeleton3D, leg: Array, knee: Transform3D, ankle_s: Vector3, to_world: Transform3D, to_skel: Transform3D,
		shift: Vector3) -> void:
	for bone: int in [leg[0], leg[1]]:
		if not _saved.has(bone):
			_saved[bone] = skeleton.get_bone_pose_rotation(bone)
	var ankle := to_world * ankle_s
	var hip_s := GSHumanoidIk.chain_pose(skeleton, leg[3]).origin
	var pole: Vector3 = knee.origin - (hip_s + ankle_s) * 0.5
	if pole.length_squared() < 1e-8:
		pole = to_skel.basis * Vector3.FORWARD
	var target := _within_leg(to_world * hip_s, ankle + shift, (to_world * knee.origin).distance_to(to_world * hip_s)
		+ (to_world * knee.origin).distance_to(ankle))
	var _reached := GSHumanoidIk.two_bone_to(skeleton, leg[0], leg[1], leg[2], to_skel * target, pole, 1.0)


## Whether any foot is held by [method hold_feet] or still stepping off its hold ([method step_off]).
func holding() -> bool:
	if _n != null:
		return _n.call(&"holding")
	return _armed


## Makes [method step_off] follow through without a stride before it: each foot stays where it is drawn once it is down, then steps onto the
## clip's pose. For a landing: the air clip's feet come down ahead of the stance the next clip draws.
func arm() -> void:
	if _n != null:
		_n.call(&"arm")
		return
	_off = [-1.0, -1.0]
	_stepped = [false, false]
	_armed = true


## The stop after a stride: each foot comes down where its clip's blend puts it and stays ([method hold_feet]'s hold, or its landing), then steps (lifts [param lift] metres) onto where the clip now draws it over [param seconds],
## instead of the blend dragging a planted foot to its rest pose (a skate). A foot is down when its ankle is within [param height] of [param floor_y] (figure space, per leg; [param to_figure] is skeleton to figure).
## [param to_world] is skeleton to world. Drawing only; [method restore] undoes it. Ends ([method holding] false) when each foot has stepped.
func step_off(skeleton: Skeleton3D, to_world: Transform3D, to_figure: Transform3D, floor_y: PackedFloat32Array, height: float,
		seconds: float, lift: float, dt: float) -> void:
	if skeleton == null or dt <= 0.0 or floor_y.size() < LEGS.size():
		return
	if _n != null:
		_n.call(&"step_off", skeleton, to_world, to_figure, floor_y, height, seconds, lift, dt)
		return
	_legs_for(skeleton)
	var to_skel := to_world.affine_inverse()
	var pending := false
	for k in _floor_legs.size():
		if _stepped[k]:
			continue
		var leg: Array = _floor_legs[k]
		var knee := GSHumanoidIk.chain_pose(skeleton, leg[4])
		var ankle_s: Vector3 = knee * (leg[2] as Vector3)
		var ankle := to_world * ankle_s
		if _off[k] < 0.0:
			if _holds[k] != null:
				_off_from[k] = _holds[k]
			elif (to_figure * ankle_s).y - floor_y[k] <= height:
				_off_from[k] = ankle
			else:
				pending = true
				continue
			_off[k] = 0.0
			_holds[k] = null
			_held[k] = Vector3.ZERO
		_off[k] = minf(_off[k] + dt / maxf(seconds, 0.001), 1.0)
		var p: float = _off[k]
		if p >= 1.0:
			_off[k] = -1.0
			_stepped[k] = true
			continue
		pending = true
		var from: Vector3 = _off_from[k]
		var along := smoothstep(0.0, 1.0, p)
		var shift := Vector3((from.x - ankle.x) * (1.0 - along), lift * sin(PI * p), (from.z - ankle.z) * (1.0 - along))
		_pin(skeleton, leg, knee, ankle_s, to_world, to_skel, shift)
	if not pending:
		_armed = false


## [param target] raised as far as the leg needs to reach it from [param hip] with [param span] (world, metres): a held foot the
## body has run past comes up off the floor where it stands (the heel lifting at toe-off) instead of being dragged along it by
## a leg pointed at a ground point it cannot reach. Out of reach even straight below the hip, [param target] as it is.
static func _within_leg(hip: Vector3, target: Vector3, span: float) -> Vector3:
	var most := span * 0.995
	var flat := Vector2(target.x - hip.x, target.z - hip.z).length_squared()
	if most <= 0.0 or flat >= most * most or hip.distance_squared_to(target) <= most * most:
		return target
	return Vector3(target.x, maxf(target.y, hip.y - sqrt(most * most - flat)), target.z)


## Moves each [method hold_feet] hold to where its ankle is drawn now, across the ground: [GSHumanoidTurnLimit] held the leg back
## from the hold after it was set (a leg coming down faster than a limb may turn). Held where it was, the foot would spring back
## onto it next frame, a step drawn across the floor; moved, it stays where it came down.
func resettle(skeleton: Skeleton3D, to_world: Transform3D) -> void:
	if skeleton == null:
		return
	if _n != null:
		_n.call(&"resettle", skeleton, to_world)
		return
	for k in mini(_floor_legs.size(), _holds.size()):
		if _holds[k] == null:
			continue
		var leg: Array = _floor_legs[k]
		var ankle := to_world * (GSHumanoidIk.chain_pose(skeleton, leg[4]) * (leg[2] as Vector3))
		var held: Vector3 = _holds[k]
		_holds[k] = Vector3(ankle.x, held.y, ankle.z)


## Lets go of every [method hold_feet] hold at once (the feet left the floor, the clip is not a stride, the body was moved).
func let_go() -> void:
	if _n != null:
		_n.call(&"let_go")
		return
	_holds = [null, null]
	_held = [Vector3.ZERO, Vector3.ZERO]
	_was = [Vector3.INF, Vector3.INF]
	_off = [-1.0, -1.0]
	_armed = false


func _legs_for(skeleton: Skeleton3D) -> void:
	if _floor_of != skeleton.get_instance_id() or _floor_count != skeleton.get_bone_count():
		_floor_of = skeleton.get_instance_id()
		_floor_count = skeleton.get_bone_count()
		_floor_legs = _floor_bones(skeleton)


## [method on_floor]'s legs on [param skeleton], up to the first with a bone missing.
static func _floor_bones(skeleton: Skeleton3D) -> Array:
	var out := []
	for names: Array in LEGS:
		var upper := skeleton.find_bone(names[0])
		var lower := skeleton.find_bone(names[1])
		var foot := skeleton.find_bone(names[2])
		if upper < 0 or lower < 0 or foot < 0:
			break
		var end_local := skeleton.get_bone_global_rest(lower).affine_inverse() * skeleton.get_bone_global_rest(foot).origin
		out.append([upper, lower, end_local, GSHumanoidIk.chain_to(skeleton, upper), GSHumanoidIk.chain_to(skeleton, lower), foot,
				GSHumanoidIk.chain_to(skeleton, skeleton.get_bone_parent(foot))])
	return out


## The farthest a foot control is drawn off the end of its leg, metres (skeleton space): [method feet_on_legs] pulls a shoe back to this. A planted foot sits 0.02 to 0.03 m off its leg end through a stride
## (the native foot hold pins the ankle, the clip keys the control), and pulling that in slides the shoe as it comes down walking backward; a flipper is 0.16 m or more.
const FOOT_STRETCH := 0.04

## Pulls each foot control back to within [constant FOOT_STRETCH] of its leg's end as drawn now: the shoe's bones hang off the root, so a leg turned after the clip (floor lift, foot hold,
## step off, turn and stride limits) leaves the shoe where the clip keyed it, stretched from the shin's end into a flat flipper. The clip keys the controls every frame,
## so nothing is restored; done again it changes nothing. Drawing only.
func feet_on_legs(skeleton: Skeleton3D) -> void:
	if skeleton == null:
		return
	if _n != null and GSHumanoidNativeLegs.follows_feet():
		_n.call(&"feet_on_legs", skeleton)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		return
	_legs_for(skeleton)
	for k in _floor_legs.size():
		var ankle := GSHumanoidIk.chain_pose(skeleton, _floor_legs[k][4]) * (_floor_legs[k][2] as Vector3)
		var chain: PackedInt32Array = _floor_legs[k][6]
		var parent := GSHumanoidIk.chain_pose(skeleton, chain) if not chain.is_empty() else Transform3D.IDENTITY
		var foot := parent * skeleton.get_bone_pose_position(_floor_legs[k][5])
		var off := foot - ankle
		if off.length() <= FOOT_STRETCH:
			continue
		skeleton.set_bone_pose_position(_floor_legs[k][5], parent.affine_inverse() * (ankle + off.limit_length(FOOT_STRETCH)))


## The largest gap between a foot control and the end of its leg as drawn now (skeleton space, metres), for a check.
func feet_gap(skeleton: Skeleton3D) -> float:
	if skeleton == null:
		return 0.0
	_legs_for(skeleton)
	var gap := 0.0
	for k in _floor_legs.size():
		var ankle := GSHumanoidIk.chain_pose(skeleton, _floor_legs[k][4]) * (_floor_legs[k][2] as Vector3)
		var foot := GSHumanoidIk.chain_pose(skeleton, _floor_legs[k][6]) * skeleton.get_bone_pose(_floor_legs[k][5])
		gap = maxf(gap, ankle.distance_to(foot.origin))
	return gap


## How far the floor under [param figure]'s origin is above it, 0 to [param reach] metres: one ray straight down onto [param mask] from [param reach] above the origin. Only a floor face counts ([constant FLOOR_NORMAL]); a ray
## starting inside a solid (the player's own hull, a wall) does not see it. An origin drawn between two ticks cuts across a step's riser or a slope's crest and sits under the tread its feet are over; the figure raises the body
## by this. Drawing only: the origin, the hull and the hit zones stay where the game put them.
func floor_lift(figure: Node3D, mask: int, reach: float) -> float:
	if mask == 0 or reach <= 0.0 or not figure.is_inside_tree():
		return 0.0
	var space := figure.get_world_3d().direct_space_state
	if space == null:
		return 0.0
	var at := figure.global_position
	_ray.from = at + Vector3.UP * reach
	_ray.to = at
	_ray.collision_mask = mask
	_ray.hit_back_faces = false
	var hit := space.intersect_ray(_ray)
	if hit.is_empty() or (hit["normal"] as Vector3).y < FLOOR_NORMAL:
		return 0.0
	return clampf((hit["position"] as Vector3).y - at.y, 0.0, reach)


## [param target] on [param plane], or the nearest point to it on the plane within [param span] of [param hip].
static func _within(plane: Plane, hip: Vector3, target: Vector3, span: float) -> Vector3:
	var off := absf(plane.distance_to(hip))
	if hip.distance_to(target) <= span or off >= span:
		return target
	var foot := plane.project(hip)
	var along := target - foot
	return foot + along.normalized() * sqrt(span * span - off * off) if along.length() > 0.0001 else foot


## The lower drawn ankle's height over its rest height ([param floor_y], per leg, figure frame) as the pose stands now; [param to_figure] is skeleton space to the figure's frame. INF without legs.
func lowest_ankle(skeleton: Skeleton3D, to_figure: Transform3D, floor_y: PackedFloat32Array) -> float:
	if skeleton == null or floor_y.size() < LEGS.size():
		return INF
	if _n != null and GSHumanoidNativeLegs.follows_feet():
		return _n.call(&"lowest_ankle", skeleton, to_figure, floor_y)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	_legs_for(skeleton)
	var low := INF
	for k in _floor_legs.size():
		var ankle := GSHumanoidIk.chain_pose(skeleton, _floor_legs[k][4]) * (_floor_legs[k][2] as Vector3)
		low = minf(low, (to_figure * ankle).y - floor_y[k])
	return low


## The feet's ankles in world space, for a check.
static func ankles(skeleton: Skeleton3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if skeleton == null:
		return out
	for names: Array in LEGS:
		var foot := skeleton.find_bone(names[2])
		if foot >= 0:
			out.append(skeleton.global_transform * GSHumanoidIk.global_pose(skeleton, foot).origin)
	return out


func describe() -> Dictionary:
	return {"twist_deg": rad_to_deg(twist), "backward": backward, "along_speed": along_speed, "wall": wall_weight}
