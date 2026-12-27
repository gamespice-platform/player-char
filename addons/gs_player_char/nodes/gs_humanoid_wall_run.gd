extends RefCounted
## A wall run as others see it: how far on the wall the figure is, eased so entry and exit are drawn as a change, not a flip; the hips brought to where the legs reach the wall, the body leaning on it, the soles turned to it and a free wall-side hand on it.
## Mirrored by wall side. Drawn only: nothing a game simulates reads these bones. The feet are [method GSHumanoidLegs.on_wall], at [member weight].

const CHEST_BONE := "Torso"
const ARM_R: Array[String] = ["UpperArm.R", "LowerArm.R", "Middle1.R"]
const ARM_L: Array[String] = ["UpperArm.L", "LowerArm.L", "Middle1.L"]

## Seconds to go fully on or off the wall. 0 flips at once.
var ease_seconds := 0.3
## Degrees the chest bends toward the wall at full weight, off the wall's own upright however the body is rolled. 0 is off.
var lean_deg := 22.0
## How far off the wall the hips are drawn, in leg lengths, so the legs reach it bent. 0 leaves the hips to the clip. Needs [code]GSSimWallRun[/code].
var hips := 0.66
## Degrees the soles are rolled toward the wall at full weight. 0 leaves them to the clip. Needs [code]GSSimWallRun[/code].
var sole_deg := 50.0
## How far out the wall-side hand reaches for the wall, in arm lengths; it stops on the wall. 0 leaves the arm to the clip.
var reach := 0.9
## The drawn share on the wall, 0 to 1, after [method step].
var weight := 0.0
## The last wall run against (a world plane facing the runner), kept while easing off it.
var wall := Plane()
## 1 with the wall on the figure's right, -1 on its left, 0 before any wall.
var side := 0.0
var _raw := 0.0
var _keyed := {}
var _native: RefCounted
## Whether bones are written that the next [method apply] or [method release] has to give back.
var posed := false


## Moves [member weight] toward 1 while [param motion] has `wall_running` (and [param live]), else toward 0,
## over [member ease_seconds]; keeps its `wall`. Returns the weight.
func step(motion: Dictionary, delta: float, live: bool) -> float:
	var on := live and bool(motion.get("wall_running", false))
	if not on and _raw == 0.0:
		weight = 0.0
		return 0.0
	var w: Variant = motion.get("wall", null)
	if on and w is Plane and (w as Plane).normal != Vector3.ZERO:
		wall = w
	if wall.normal == Vector3.ZERO:
		on = false
	var to := 1.0 if on else 0.0
	_raw = to if ease_seconds <= 0.0 else move_toward(_raw, to, maxf(delta, 0.0) / ease_seconds)
	weight = _raw * _raw * (3.0 - 2.0 * _raw)
	return weight


## Lays the wall run on the pose (native, gs-sim 212). A library without it only bends the chest toward the wall and reaches the wall-side hand out to it when that hand is free ([param free_right], [param free_left]).
## [param to_figure] is skeleton space to the figure's frame (x right, y up, -z forward). Not [param drawn], the pose is only given back.
## [param later] is the pose laid after this one ([code]release(skeleton)[/code]): it goes back first, or the hips it moved are kept as the clip's.
## Returns [param grip], the support hand's point in skeleton space, as the leaning chest took it along with the gun (only by the library).
# native-twin: GSSimWallRun.apply
func apply(skeleton: Skeleton3D, model: Node, animation: Animation, to_figure: Transform3D, free_right: bool, free_left: bool, drawn := true, later: RefCounted = null, grip := Vector3.INF) -> Vector3:
	if later != null:
		later.release(skeleton)
	if not drawn or skeleton == null or animation == null or weight <= 0.0 or wall.normal == Vector3.ZERO:
		release(skeleton)
		return grip
	if _native == null and ClassDB.class_exists(&"GSSimWallRun"):
		_native = ClassDB.instantiate(&"GSSimWallRun") as RefCounted
	if _native != null:
		_native.set(&"lean", lean_deg)
		_native.set(&"hips", hips)
		_native.set(&"sole", sole_deg)
		_native.set(&"reach", reach)
		posed = true
		var out: Vector4 = _native.call(&"apply", skeleton, to_figure, wall, weight, side, free_right, free_left, grip)  # perf-lint: allow dynamic_call the native pose is reached by name only
		side = out.w
		return Vector3(out.x, out.y, out.z)
	var to_skel := skeleton.global_transform.affine_inverse()
	var plane := to_figure * (to_skel * wall)
	var across := -plane.normal.x
	if absf(across) > 0.05:
		side = signf(across)
	if side == 0.0:
		return grip
	var chest := _bones(skeleton, model, animation, [CHEST_BONE, ARM_R[0]] as Array[String])
	if not chest.is_empty() and lean_deg != 0.0:
		_bend(skeleton, chest[0], to_figure, -side * deg_to_rad(lean_deg) * weight)
	var free := free_right if side > 0.0 else free_left
	if reach <= 0.0 or not free:
		return grip
	var arm := _bones(skeleton, model, animation, ARM_R if side > 0.0 else ARM_L)
	if arm.is_empty():
		return grip
	var shoulder := to_figure * GSHumanoidIk.global_pose(skeleton, arm[0]).origin
	var elbow := to_figure * GSHumanoidIk.global_pose(skeleton, arm[1]).origin
	var hand := to_figure * GSHumanoidIk.global_pose(skeleton, arm[2]).origin
	var length := shoulder.distance_to(elbow) + elbow.distance_to(hand)
	# Out to the side at shoulder height and a little ahead, stopped a palm short of the wall.
	var out := shoulder + Vector3(side * 0.85, -0.15, -0.35).normalized() * length * reach
	var gap := plane.distance_to(out)
	if gap < 0.04:
		out += plane.normal * (0.04 - gap)
	var pole := Vector3(side * 0.2, -1.0, 0.5)
	var inverse := to_figure.affine_inverse()
	GSHumanoidIk.two_bone(skeleton, arm, inverse * out, to_figure.basis.inverse() * pole, weight)
	return grip


## Gives back the bones the last native pose wrote, where nothing has written over them since.
func release(skeleton: Skeleton3D) -> void:
	if not posed or skeleton == null:
		return
	posed = false
	_native.call(&"apply", skeleton, Transform3D.IDENTITY, Plane(), 0.0, side, false, false, Vector3.INF)  # perf-lint: allow dynamic_call


## Whether [method apply] hands the grip back moved with the gun: the hand can go right back on it.
func rides_grip() -> bool:
	return _native != null


## What a test reads: the eased weight, the side and the wall's normal.
func describe() -> Dictionary:
	return {"weight": weight, "side": side, "normal": wall.normal}


func _bones(skeleton: Skeleton3D, model: Node, animation: Animation, names: Array[String]) -> Array[int]:
	var key := "%d:%s" % [animation.get_instance_id(), names[0]]
	if not _keyed.has(key):
		_keyed[key] = GSHumanoidIk.keyed_bones(skeleton, model, animation, names)
	return _keyed[key]


## Rolls [param bone] by [param angle] about the figure's forward axis (positive: the top toward -x).
func _bend(skeleton: Skeleton3D, bone: int, to_figure: Transform3D, angle: float) -> void:
	var parent := skeleton.get_bone_parent(bone)
	var to_fig := to_figure.basis.get_rotation_quaternion()
	var turn := to_fig.inverse() * Quaternion(Vector3.BACK, angle) * to_fig
	var parent_q := GSHumanoidIk.chain_rotation(skeleton, parent) if parent >= 0 else Quaternion.IDENTITY
	var global_q := parent_q * skeleton.get_bone_pose_rotation(bone)
	skeleton.set_bone_pose_rotation(bone, (parent_q.inverse() * turn * global_q).normalized())
