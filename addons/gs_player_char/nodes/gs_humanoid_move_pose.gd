extends RefCounted
## A dash, a launch and a wall jump as others see them: a short pose of the legs and chest (and the free arms in a launch) laid over the clip, eased in and out.
## Drawn only, and the chest lean is kept small so the head stays near the hit zones, which do not move.

const DASH := &"dash"
const LAUNCH := &"launch"
const WALL_JUMP := &"wall_jump"
## Seconds each move is drawn for, ease out included.
const SECONDS: Dictionary[StringName, float] = {DASH: 0.4, LAUNCH: 0.6, WALL_JUMP: 0.45}
## Degrees the chest tips: toward the travel in a dash and a wall jump, back in a launch.
const LEAN: Dictionary[StringName, float] = {DASH: 22.0, LAUNCH: -10.0, WALL_JUMP: 14.0}
const EASE_IN := 0.08
const EASE_OUT := 0.18
## A launch or wall jump found on the floor after this long has landed, so its pose eases out.
const LAND_AFTER := 0.15
const CHEST_BONE := "Torso"

## The move being drawn, or empty.
var kind := &""
## The drawn share, 0 to 1, after [method step].
var weight := 0.0
## The travel in the figure's frame (x right, -z forward), flat and of length 1; taken from the motion's velocity on the move's first step.
var direction := Vector3.ZERO
var _time := 0.0
var _left := 0.0


## Starts [param named] ([constant DASH], [constant LAUNCH] or [constant WALL_JUMP]) from where the body is posed now. False for any other name.
func play(named: StringName) -> bool:
	if not SECONDS.has(named):
		return false
	kind = named
	direction = Vector3.ZERO
	_time = 0.0
	_left = SECONDS[named]
	return true


func clear() -> void:
	kind = &""
	weight = 0.0


## Advances the move by [param delta] under [param motion], the figure facing [param facing]; [param live] false drops it. Returns the weight.
func step(motion: Dictionary, facing: Basis, delta: float, live: bool) -> float:
	if kind == &"":
		return 0.0
	if not live or bool(motion.get("wall_running", false)) or not bool(motion.get("alive", true)):
		clear()
		return 0.0
	if direction == Vector3.ZERO:
		var velocity: Vector3 = motion.get("velocity", Vector3.ZERO)
		var local := facing.orthonormalized().inverse() * velocity
		local.y = 0.0
		direction = local.normalized() if local.length() > 0.5 else Vector3.FORWARD
	var dt := maxf(delta, 0.0)
	_time += dt
	_left -= dt
	if kind != DASH and _time > LAND_AFTER and bool(motion.get("on_floor", false)):
		_left = minf(_left, EASE_OUT)
	if _left <= 0.0:
		clear()
		return 0.0
	weight = smoothstep(0.0, 1.0, minf(_time / EASE_IN, _left / EASE_OUT))
	return weight


## Poses [param skeleton] at [member weight]. [param to_figure] is skeleton space to the figure's frame; a free arm ([param free_right], [param free_left]) is posed too.
func apply(skeleton: Skeleton3D, to_figure: Transform3D, free_right: bool, free_left: bool) -> void:
	if skeleton == null or weight <= 0.0 or kind == &"":
		return
	_lean(skeleton, to_figure)
	var side := direction.x
	if kind == DASH:
		# The leg on the side dashed to leads; straight ahead, the left.
		var lead := ".R" if side > 0.4 else ".L"
		_leg(skeleton, to_figure, lead, direction * 0.66 + Vector3.DOWN * 0.68)
		_leg(skeleton, to_figure, ".L" if lead == ".R" else ".R", direction * -0.82 + Vector3.DOWN * 0.55)
	elif kind == WALL_JUMP:
		# The leg nearer the wall (away from the travel) is the one that pushed off and trails straight.
		var push := ".L" if side > 0.0 else ".R"
		_leg(skeleton, to_figure, push, direction * -0.85 + Vector3.DOWN * 0.5)
		_leg(skeleton, to_figure, ".L" if push == ".R" else ".R", direction * 0.55 + Vector3.DOWN * 0.32)
	else:
		_leg(skeleton, to_figure, ".L", Vector3(0.0, -0.75, 0.55))
		_leg(skeleton, to_figure, ".R", Vector3(0.0, -0.45, 0.72))
		if free_right:
			_arm(skeleton, to_figure, ".R", Vector3(0.45, -0.85, 0.25))
		if free_left:
			_arm(skeleton, to_figure, ".L", Vector3(-0.45, -0.85, 0.25))


func _lean(skeleton: Skeleton3D, to_figure: Transform3D) -> void:
	var chest := skeleton.find_bone(CHEST_BONE)
	var angle := deg_to_rad(LEAN[kind]) * weight
	var toward := direction if kind != LAUNCH else Vector3.FORWARD
	if chest < 0 or angle == 0.0:
		return
	var parent := skeleton.get_bone_parent(chest)
	var to_fig := to_figure.basis.get_rotation_quaternion()
	var turn := to_fig.inverse() * Quaternion(Vector3.UP.cross(toward).normalized(), angle) * to_fig
	var parent_q := GSHumanoidIk.chain_rotation(skeleton, parent) if parent >= 0 else Quaternion.IDENTITY
	var global_q := parent_q * skeleton.get_bone_pose_rotation(chest)
	skeleton.set_bone_pose_rotation(chest, (parent_q.inverse() * turn * global_q).normalized())


## Sends one ankle to [param reach] leg lengths from its hip (figure frame), the knee forward.
func _leg(skeleton: Skeleton3D, to_figure: Transform3D, side: String, reach: Vector3) -> void:
	var thigh := skeleton.find_bone("UpperLeg" + side)
	var knee := skeleton.find_bone("LowerLeg" + side)
	var foot := skeleton.find_bone("Foot" + side)
	if thigh < 0 or knee < 0 or foot < 0:
		return
	# The foot is a control off the root: the ankle is where it rests on the shin.
	var rest := skeleton.get_bone_global_rest(knee)
	var end := rest.affine_inverse() * skeleton.get_bone_global_rest(foot).origin
	var length := rest.origin.distance_to(skeleton.get_bone_global_rest(thigh).origin) + end.length()
	var hip := GSHumanoidIk.global_pose(skeleton, thigh).origin
	var into := to_figure.basis.inverse()
	var target := hip + (into * reach).normalized() * length * minf(reach.length(), 0.99)
	var _at := GSHumanoidIk.two_bone_to(skeleton, thigh, knee, end, target, (into * Vector3.FORWARD).normalized(), weight)


## Points one free arm along [param along] (figure frame), nearly straight.
func _arm(skeleton: Skeleton3D, to_figure: Transform3D, side: String, along: Vector3) -> void:
	var upper := skeleton.find_bone("UpperArm" + side)
	var lower := skeleton.find_bone("LowerArm" + side)
	var hand := skeleton.find_bone("Middle1" + side)
	if upper < 0 or lower < 0 or hand < 0:
		return
	var shoulder := GSHumanoidIk.global_pose(skeleton, upper).origin
	var elbow := GSHumanoidIk.global_pose(skeleton, lower).origin
	var length := shoulder.distance_to(elbow) + elbow.distance_to(GSHumanoidIk.global_pose(skeleton, hand).origin)
	var into := to_figure.basis.inverse()
	GSHumanoidIk.two_bone(skeleton, [upper, lower, hand] as Array[int], shoulder + (into * along).normalized() * length * 0.94,
		(into * Vector3.BACK).normalized(), weight)
