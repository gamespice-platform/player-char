extends "gs_player_view_arms_pole.gd"

## The native object behind [GSPlayerViewArms]'s reach, hands, trunk hold and swap ease, and putting back what a reach stretched.


## How far under the view's bottom edge a stretched shoulder joint stays, in the kit's metres: about the upper arm's girth.
const SHOULDER_HIDE_MARGIN := 0.06


## Makes the native arms once; without GameSpice Sim the held arms do not reach.
func _native_arms() -> void:
	if _reacher_tried:
		return
	_reacher_tried = true
	if not ClassDB.class_exists(&"GSSimViewArms"):
		return
	_pass = ClassDB.instantiate(&"GSSimViewArms")
	_poser = _pass
	_hander = _pass
	_hand_points.resize(17)
	_hand_numbers.resize(8)
	_seat_points.resize(8)
	_seat_numbers.resize(6)


## Puts back what the last reach stretched and zeroes its readings.
func _reset_reach(skeleton: Skeleton3D) -> void:
	_pass_moved = false
	_pass.reach_release(skeleton)
	reach_extended_right = 0.0
	reach_extended_left = 0.0
	hand_gap_right = 0.0
	hand_gap_left = 0.0
	arm_depth_right = 0.0
	arm_depth_left = 0.0
