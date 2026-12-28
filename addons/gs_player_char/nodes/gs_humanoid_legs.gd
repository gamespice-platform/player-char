## Where a figure's legs point and where its feet land: the lower body turned toward the way it
## moves (the chest keeps facing the aim), a backward walk played in reverse, feet set on the
## wall plane during a wall run and kept out of the floor. One per [GSHumanoidFigure]. `GSSimLegs` poses the bones and
## `GSSimFigureMind` decides the turn; this holds what they answer and the settings.
class_name GSHumanoidLegs
extends RefCounted

## Most the hips turn from the facing, radians: a pure strafe past it slides a little sideways.
const MAX_TWIST := deg_to_rad(80.0)
## Past this angle from the facing the legs walk backward; under [constant BACK_EXIT] forward again.
const BACK_ENTER := deg_to_rad(105.0)
const BACK_EXIT := deg_to_rad(75.0)
const LEGS := [["UpperLeg.L", "LowerLeg.L", "Foot.L"], ["UpperLeg.R", "LowerLeg.R", "Foot.R"]]
## The standing planter's defaults ([method set_stand]): how far (m) and how far round (degrees) the pose moves from a planted foot before it steps, one
## step's length (s) and height (m).
const STAND_DISTANCE := 0.08
const STAND_ANGLE := 35.0
const STAND_SECONDS := 0.2
const STAND_LIFT := 0.09

## The lower body's turn from the facing now, radians (positive to the figure's left).
var twist: float = 0.0
## The way the legs travel off the facing, eased, radians: [member twist] and what a side step's own feet add ([GSHumanoidSideStep]).
var travel: float = 0.0
## The side being stepped to: 1 left, -1 right, 0 a plain stride; and how much of the travel its feet make now, radians.
var side: float = 0.0
var side_yaw: float = 0.0
## Whether the stride clip plays backward.
var backward: bool = false
## Ground speed along the legs' own direction, for the stride-matched rate.
var along_speed: float = 0.0
## How far the feet are drawn onto the wall, 0 to 1.
var wall_weight: float = 0.0
## The bone work in GameSpice Sim ([GSHumanoidNativeLegs]).
var _n: RefCounted = GSHumanoidNativeLegs.legs()


func _init() -> void:
	set_stand(STAND_DISTANCE, STAND_ANGLE, STAND_SECONDS, STAND_LIFT)


## A grounded body out of its stride keeps each foot where it stands, heading and all, and steps one at a time once the pose is [param distance] metres
## or [param angle] degrees from it: a turn on the spot, the stop after a run, a landing. 0 metres turns it off.
# native-twin: GSSimLegs.set_stand
func set_stand(distance: float, angle: float, seconds: float, lift: float) -> void:
	if _n != null:
		_n.call(&"set_stand", distance, deg_to_rad(angle), seconds, lift)  # perf-lint: allow dynamic_call only when a setting changes


## Steps to [param to] ([member side]) and hands the feet their share of the travel over [constant GSHumanoidSideStep.SECONDS].
func step_to(to: float, dt: float) -> void:
	side = to
	side_yaw = move_toward(side_yaw, to * GSHumanoidSideStep.YAW, GSHumanoidSideStep.YAW * maxf(dt, 0.0) / GSHumanoidSideStep.SECONDS)
	twist = travel - side_yaw


## Puts back what [method apply] wrote, before the clip is advanced: a bone no track keys would keep it and add up.
# native-twin: GSSimLegs.restore
func restore(skeleton: Skeleton3D) -> void:
	if _n != null:
		_n.call(&"restore", skeleton)  # perf-lint: allow dynamic_call the native legs are reached by name only


## The `GSSimLegs` a fused `GSSimFigurePose.upper` call turns by [member twist], or null when there is no turn to make.
func fused_twist(_up: Vector3) -> RefCounted:
	return null if is_zero_approx(twist) else _n


## Turns the root by [member twist] about [param up] (skeleton space) and the hips back by as much. The turn pivots
## at the hips, so the upper body stays over the clip's spot: about the root's floor point, crouched hips (a hand
## behind it) swung the head sideways off its hit zone.
# native-twin: GSSimLegs.apply
func apply(skeleton: Skeleton3D, up: Vector3) -> void:
	if _n != null and not is_zero_approx(twist):
		_n.call(&"apply", skeleton, up, twist)  # perf-lint: allow dynamic_call the native legs are reached by name only


## Lifts each drawn ankle (the end of its leg; the foot controls follow it in [method feet_on_legs]) that the pose puts under [param floor_y] (per leg, its rest height in the figure's frame) back up to it, by two-bone IK on
## the leg; the knee bends further, the foot control is left alone. [param to_figure] is skeleton space to the figure's frame (y up, the floor at its origin, or [param raised] above it). Drawing only: nothing a game
## simulates reads these bones. [method restore] puts the leg back before the next clip frame, so lifts never add up.
# native-twin: GSSimLegs.on_floor
func on_floor(skeleton: Skeleton3D, to_figure: Transform3D, floor_y: PackedFloat32Array, raised: float = 0.0) -> void:
	if _n != null and skeleton != null and floor_y.size() >= LEGS.size():
		_n.call(&"on_floor", skeleton, to_figure, floor_y, raised)  # perf-lint: allow dynamic_call the native legs are reached by name only


## Pulls each foot control back to its leg's end as drawn now: the shoe's bones hang off the root, so a leg turned after the clip (floor lift, foot hold,
## step off, turn and stride limits) leaves the shoe where the clip keyed it, stretched from the shin's end into a flat flipper. The clip keys the controls every frame,
## so nothing is restored; done again it changes nothing. Drawing only.
# native-twin: GSSimLegs.feet_on_legs
func feet_on_legs(skeleton: Skeleton3D) -> void:
	if _n != null and skeleton != null:
		_n.call(&"feet_on_legs", skeleton)  # perf-lint: allow dynamic_call the native legs are reached by name only


## Whether any foot is held or still stepping off its hold.
# native-twin: GSSimLegs.holding
func holding() -> bool:
	return _n != null and bool(_n.call(&"holding"))  # perf-lint: allow dynamic_call the native legs are reached by name only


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
