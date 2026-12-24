extends "gs_player_view_arms_unarmed.gd"

## The whole of [GSPlayerViewArms]'s reach as one GameSpice Sim call ([code]GSSimViewArms.reach_pass[/code]): the lean, both arms'
## stretch, slide, elbow and solve, and the skin binds that follow. [method GSPlayerViewArms._reach] is the specification and the
## fallback, stage by stage; a subclass that overrides a stage in [constant PASS_HOOKS] gets that path.

## [code]reach_pass[/code]'s flags: [member extend_reach], [member hold_clear_turn], the figure leans, a two-hand grip, the left target is
## given (not the resting place), there is a camera, the left arm is drawn.
const _PASS_EXTEND := 1
const _PASS_HOLD := 2
const _PASS_LEAN := 4
const _PASS_TWO := 8
const _PASS_FREE := 16
const _PASS_EYE := 32
const _PASS_LEFT := 64


## Both arms' reach toward [param right_target] and [param support_target] (world) in one native call, the state written back.
## False when the stages must run instead: no such library, an override, or a kit whose arms are not three bones.
func _reach_pass(skeleton: Skeleton3D, figure: GSHumanoidFigure, right_target: Vector3, support_target: Vector3) -> bool:
	var two := _grip.is_two_hand()
	var free := _unarmed() or _runs_left()
	if _pass == null or _pass_bones.size() != 6 or (two and _unarmed()):
		return false
	if not _extended.is_empty():
		_reset_reach(skeleton)
	_eye_frame()
	var left_on := not _left.is_empty() and not _left_hidden()
	var flags := (_PASS_EXTEND if extend_reach else 0) | (_PASS_HOLD if hold_clear_turn else 0) | (_PASS_TWO if two else 0) \
			| (_PASS_LEAN if _fitted and max_lean > 0.0 else 0) | (_PASS_FREE if free else 0) | (_PASS_EYE if _eye_on else 0) | (_PASS_LEFT if left_on else 0)
	_pass_points[0] = right_target
	_pass_points[1] = support_target
	_pass_points[2] = right_target + (support_target - _grip.support_world()) if two else right_target
	_pass_points[3] = _free_left_target() if left_on and free else _base + LEFT_REST
	_pass_points[4] = _leaned
	_pass_points[5] = elbow_pole
	_pass_points[6] = support_elbow_pole
	_pass_points[7] = _last_pole_right
	_pass_points[8] = _last_pole_left
	var bounds := _grip.bounds_local() if keep_arms_clear else AABB()
	if bounds.has_volume():
		bounds = bounds.grow(arm_radius)
	else:
		bounds = AABB()
	_pass_points[9] = bounds.position
	_pass_points[10] = bounds.size
	_pass_numbers[0] = max_lean
	_pass_numbers[1] = lean_shoulder_ahead
	_pass_numbers[2] = LEAN_RATE * _delta
	_pass_numbers[3] = extend_limit() if reach_extend_max > 0.0 else -1.0
	_pass_numbers[4] = reach_forearm_max
	_pass_numbers[5] = _eye_lens
	_pass_numbers[6] = _eye_edge
	_pass_numbers[7] = SHOULDER_HIDE_MARGIN * _extend_scale
	_pass_numbers[8] = _cut_past_shoulder
	_pass_numbers[9] = _extend_scale
	_pass_numbers[10] = _turn_right
	_pass_numbers[11] = _pole_speed_right
	_pass_numbers[12] = _turn_left
	_pass_numbers[13] = _pole_speed_left
	var anchor := _grip.anchor.global_transform if bounds.has_volume() else Transform3D.IDENTITY
	var out: Array = _pass.reach_pass(skeleton, figure, figure.mesh(), _pass_bones, global_transform, _eye_inverse, anchor, _pass_points, _pass_numbers, flags)  # perf-lint: allow untyped_array the pass's state and two poses
	if out.size() != 3:
		return false
	_take_pass(skeleton, out[0], out[1], out[2])
	if debug_pose:
		_draw_pass(skeleton, figure, right_target, two, left_on)
	return true


## Writes one pass's answer back: the lean, each arm's readings and state, and the shoulders the hands are placed from.
func _take_pass(skeleton: Skeleton3D, s: PackedFloat64Array, above_right: Transform3D, above_left: Transform3D) -> void:
	_leaned = Vector3(s[0], s[1], s[2])
	reach_extended_right = s[3]
	_turn_right = s[4]
	arm_depth_right = s[5]
	_last_pole_right = Vector3(s[6], s[7], s[8])
	_pole_speed_right = s[9]
	hand_gap_right = s[10]
	reach_extended_left = s[11]
	_turn_left = s[12]
	arm_depth_left = s[13]
	_last_pole_left = Vector3(s[14], s[15], s[16])
	_pole_speed_left = s[17]
	hand_gap_left = s[18]
	_pass_left = Vector3(s[19], s[20], s[21])
	_pass_moved = s[22] > 0.0
	_above_right = skeleton.get_bone_parent(_pass_bones[0])
	_above_left = skeleton.get_bone_parent(_pass_bones[3]) if _pass_bones[3] >= 0 else -1
	_above_right_pose = above_right
	_above_left_pose = above_left
	_arm_tick = _ticks


## The debug lines of a pass ([member debug_pose]), as the stages draw them.
func _draw_pass(skeleton: Skeleton3D, figure: GSHumanoidFigure, right_target: Vector3, two: bool, left_on: bool) -> void:
	var drawn: Array = [[_grip.grip_world(), right_target, "Middle1.R"]]  # perf-lint: allow alloc, untyped_array the debug draw only
	if left_on:
		var from := _grip.support_world() if two else figure.global_transform * (_base + LEFT_REST)
		drawn.append([from, _pass_left, "Middle1.L"])  # perf-lint: allow alloc the debug draw only
	_draw_pose(skeleton, drawn)


func _draw_pose(skeleton: Skeleton3D, drawn: Array) -> void:  # perf-lint: allow untyped_array the debug draw only
	if _pose_debug == null:
		_pose_debug = GSViewArmsPoseDebug.new()
		add_child(_pose_debug)
	_pose_debug.draw(skeleton, drawn)


## The six bones a pass takes, right then left (-1 without a left arm); empty when an arm is not three bones the skeleton has.
func _pack_pass_bones() -> void:
	_pass_points.resize(11)
	_pass_numbers.resize(14)
	_pass_bones.clear()
	if _right.size() != 3 or not (_left.is_empty() or _left.size() == 3) or _right.has(-1) or _left.has(-1):
		return
	_pass_bones.append_array(PackedInt32Array(_right))
	_pass_bones.append_array(PackedInt32Array(_left) if _left.size() == 3 else PackedInt32Array([-1, -1, -1]))
