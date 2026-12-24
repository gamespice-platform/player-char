extends "gs_player_view_arms_pass.gd"

## The native half of [GSPlayerViewArms]'s hands: packing their pose rows for GameSpice Sim's [code]GSSimViewArms.aim_hands[/code] (where the
## wrists go) and [code]seat_hands[/code] (the hands on the solved wrists). The script steps they stand for stay the specification and the fallback.


## [code]aim_hands[/code]' flags: real hands, a two-hand grip, both fists up, the free left's target too.
const _AIM_REAL := 1
const _AIM_TWO := 2
const _AIM_UNARMED := 4
const _AIM_FREE := 8


## Where the wrists go for the held grip and its [param hands] (empty for the mitts): the firing target, with [member _wrists]
## and the free left's kept as [method _wrist_targets] and [method _unarmed_right] would.
func _aim_hands(hands: Array) -> Vector3:  # perf-lint: allow untyped_array GSViewHandPoses' untyped rows
	var two := _grip.is_two_hand()
	var fists := _unarmed()
	var flags := (_AIM_TWO if two else 0) | (_AIM_UNARMED if fists else 0) | (_AIM_FREE if _runs_left() else 0)
	_hand_points[0] = _grip.grip_world()
	_hand_points[1] = _grip.support_world() if two else Vector3.ZERO
	_hand_numbers[0] = hand_life_size()
	if hands.is_empty():
		_hand_points[6] = palm_offset
	else:
		flags |= _AIM_REAL
		_hand_numbers[1] = _pack_aim(2, hands[0], 0)
		if two:
			_hand_numbers[2] = _pack_aim(7, hands[1], 1)
	_hand_points[12] = _sway
	_hand_points[13] = _unarmed_rest if _unarmed_grip == _grip else Vector3.INF
	_hand_points[14] = unarmed_pump
	_hand_points[15] = run_left
	_hand_points[16] = run_left_pump
	_hand_numbers[3] = hand_min_depth
	_hand_numbers[4] = unarmed_follow_rate
	_hand_numbers[5] = _delta
	_hand_numbers[6] = run
	_hand_numbers[7] = run_phase
	var aimed: PackedVector3Array = _hander.aim_hands(global_transform, _hand_points, _hand_numbers, flags)
	_wrists[0] = aimed[0]
	_wrists[1] = aimed[1]
	if fists:
		_unarmed_grip = _grip
		_unarmed_left = aimed[3]
		_unarmed_rest = aimed[4]
	else:
		_free_left = aimed[3]
	return aimed[2]


## One hand's axes, palm, fingers and centre at [param at] of the aim's points; its row's own size.
func _pack_aim(at: int, pose: Dictionary, hand: int) -> float:  # perf-lint: allow untyped_array a hand pose row
	_hand_points[at] = _grip.hand_forward_world(hand)
	_hand_points[at + 1] = _grip.hand_up_world(hand)
	_hand_points[at + 2] = pose.get(&"palm", Vector3.LEFT)
	_hand_points[at + 3] = pose.get(&"fingers", Vector3.BACK)
	_hand_points[at + 4] = pose.get(&"centre", Vector3.ZERO)
	return float(pose.get(&"size", 1.0))


## One hand's row at [param at] of the seating's points; its row's own size.
func _pack_seat(at: int, pose: Dictionary, forward: Vector3, up: Vector3) -> float:  # perf-lint: allow untyped_array a hand pose row
	_seat_points[at] = forward
	_seat_points[at + 1] = up
	_seat_points[at + 2] = pose.get(&"palm", Vector3.LEFT)
	_seat_points[at + 3] = pose.get(&"fingers", Vector3.BACK)
	return float(pose.get(&"size", 1.0))


## Seats the packed hands on the solved wrists; true when one had to be drawn smaller to stay within [member hand_max_life].
func _seat_hands(skeleton: Skeleton3D, left_on: bool) -> bool:
	_seat_numbers[0] = hand_life_size()
	_seat_numbers[3] = _fold
	_seat_numbers[4] = cycle_grip
	_seat_numbers[5] = hand_max_life
	var over: float = _hander.seat_hands(skeleton, _hands[0], _hands[1] if left_on else null, global_transform,
			Vector2i(_right[2], _left[2] if left_on else -1), _seat_points, _seat_numbers)
	_hand_life = maxf(_hand_life, over)
	return over > 0.0
