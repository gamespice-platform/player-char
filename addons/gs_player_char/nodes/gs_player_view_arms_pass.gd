extends "gs_player_view_arms_unarmed.gd"

## What the native reach of [GSPlayerViewArms] is handed once per skeleton (its six bones), and the debug lines of a pass.


## The debug lines of a pass ([member debug_pose]).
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
	_pass_bones.clear()
	if _right.size() != 3 or not (_left.is_empty() or _left.size() == 3) or _right.has(-1) or _left.has(-1):
		return
	_pass_bones.append_array(PackedInt32Array(_right))
	_pass_bones.append_array(PackedInt32Array(_left) if _left.size() == 3 else PackedInt32Array([-1, -1, -1]))
