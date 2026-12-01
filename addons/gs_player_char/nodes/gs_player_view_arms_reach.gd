extends "gs_player_view_arms_pole.gd"

## The native half of [GSPlayerViewArms]'s reach: packing one arm for GameSpice Sim's [code]GSSimViewArms.reach_arm[/code] and writing its
## answer back. The script reach in [GSPlayerViewArms] stays the specification and the fallback.


## [code]GSSimViewArms.reach_arm[/code]'s flags: stretch the shoulder ([member extend_reach]), slide the support hand toward the firing hand,
## turn the elbow clear of the weapon, unwind the turn it had, hold a clear turn ([member hold_clear_turn]).
const _REACH_EXTEND := 1
const _REACH_SLIDE := 2
const _REACH_CLEAR := 4
const _REACH_UNWIND := 8
const _REACH_HOLD := 16


## What both arms' native reach reads this frame, the same values the script's [method _steady_pole] and [method _clear_pole] compute.
func _reach_native_frame(skeleton: Skeleton3D) -> void:
	_reach_skel = skeleton.global_transform
	_reach_to_skel = _reach_skel.affine_inverse()
	var bounds := _grip.bounds_local()
	_reach_box = bounds.grow(arm_radius) if keep_arms_clear and bounds.has_volume() else AABB()
	_reach_to_anchor = _grip.anchor.global_transform.affine_inverse() * _reach_skel if _reach_box.has_volume() else Transform3D.IDENTITY
	var to_local := _reach_skel.basis.inverse()
	_reach_vecs[3] = to_local * (global_transform.basis * Vector3.DOWN)
	_reach_vecs[4] = to_local * (global_transform.basis * Vector3.UP)


## One arm's whole reach in GameSpice Sim's [code]GSSimViewArms.reach_arm[/code]: [method _extend], [method _slide_to_reach], [method _steady_pole],
## [method _clear_pole] or the unwind, [method _slew_pole], the solve and [method _gap], to the bit; the arm's state written back. Returns the target reached (world).
func _reach_native(skeleton: Skeleton3D, right: bool, target: Vector3, slide_to: Vector3, pole: Vector3, flags: int) -> Vector3:
	if not extend_reach:
		flags &= ~_REACH_EXTEND
	if hold_clear_turn:
		flags |= _REACH_HOLD
	var bones := _reach_bones_right if right else _reach_bones_left
	var from: Array[int] = _right if right else _left
	if bones.size() != from.size():
		bones = PackedInt32Array(from)
		if right:
			_reach_bones_right = bones
		else:
			_reach_bones_left = bones
	var last := _last_pole_right if right else _last_pole_left
	_reach_vecs[0] = target
	_reach_vecs[1] = slide_to
	_reach_vecs[2] = pole
	_reach_state[0] = _turn_right if right else _turn_left
	_reach_state[1] = last.x
	_reach_state[2] = last.y
	_reach_state[3] = last.z
	_reach_state[4] = _pole_speed_right if right else _pole_speed_left
	var r: PackedFloat64Array = _reacher.reach_arm(skeleton, bones, _reach_skel, _reach_to_skel, _reach_to_anchor, _reach_box, _reach_vecs, flags, reach_extend_max, _reach_state)
	if r.size() != 11:
		return target
	if r[0] > 0.0:
		_extended.append(from[0])
	if right:
		reach_extended_right = r[0]
		_turn_right = r[1]
		arm_depth_right = r[2]
		_last_pole_right = Vector3(r[3], r[4], r[5])
		_pole_speed_right = r[6]
		hand_gap_right = r[7]
	else:
		reach_extended_left = r[0]
		_turn_left = r[1]
		arm_depth_left = r[2]
		_last_pole_left = Vector3(r[3], r[4], r[5])
		_pole_speed_left = r[6]
		hand_gap_left = r[7]
	return Vector3(r[8], r[9], r[10])
