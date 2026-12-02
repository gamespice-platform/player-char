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
	var limit := _extend_limit_to(skeleton, (_right if right else _left)[0], target) if extend_reach else 0.0
	if limit == 0.0:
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
	var r: PackedFloat64Array = _reacher.reach_arm(skeleton, bones, _reach_skel, _reach_to_skel, _reach_to_anchor, _reach_box, _reach_vecs, flags, maxf(limit, 0.0), _reach_state)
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


## How far [method _extend] may move the shoulder joint [param bone] toward [param target] (world) now: [method extend_limit],
## cut to where the joint, and the cut end of the arm around it, would come up over the bottom of the drawn view. A
## stretched shoulder carried 36 cm out in front of the eye drew the arm's open cut end over a rifle's forend; what the
## stretch may not cover slides toward the firing hand instead. 0 is no stretch at all; negative is no limit
## ([member reach_extend_max] 0 with the joint never in view).
func _extend_limit_to(skeleton: Skeleton3D, bone: int, target: Vector3) -> float:
	var limit := extend_limit() if reach_extend_max > 0.0 else -1.0
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	if camera == null or bone < 0 or not target.is_finite():
		return limit
	var to_eye := camera.global_transform.affine_inverse()
	var joint := skeleton.global_transform * GSHumanoidIk.global_pose(skeleton, bone).origin
	var at := to_eye * joint
	var way := to_eye.basis * (target - joint).normalized()
	# Drawn y is the lens's scale of the view y; under the bottom edge is y * k <= z * tan(fov / 2) (z < 0 ahead), less
	# the arm's own girth so the cut end's rim stays under it too.
	var k := lens()
	var edge := tan(deg_to_rad(camera.fov) * 0.5)
	var margin := SHOULDER_HIDE_MARGIN * _extend_scale
	var climb := way.y * k - way.z * edge
	# The arm's open end is past the joint, at the shoulder cut, along the arm (taken as the way to the target).
	var over := at.y * k - at.z * edge + margin + maxf(climb, 0.0) * _cut_past_shoulder * _extend_scale
	if over >= 0.0:
		return 0.0
	if climb <= 0.0:
		return limit
	var room := -over / climb
	return room if limit < 0.0 else minf(limit, room)


## How far under the view's bottom edge a stretched shoulder joint stays, in the kit's metres: about the upper arm's girth.
const SHOULDER_HIDE_MARGIN := 0.06


## Puts back what last frame's reach stretched and zeroes the reach's readings, before this frame's.
func _reset_reach(skeleton: Skeleton3D) -> void:
	for bone in _extended:
		skeleton.set_bone_pose_position(bone, skeleton.get_bone_rest(bone).origin)
	_extended.clear()
	reach_extended_right = 0.0
	reach_extended_left = 0.0
	hand_gap_right = 0.0
	hand_gap_left = 0.0
	arm_depth_right = 0.0
	arm_depth_left = 0.0


## [param lean] (world) with its forward part cut so neither shoulder ends more than [member lean_shoulder_ahead] in
## front of the eye (this node's origin, -Z forward), and with no rise: a lifted shoulder brought the elbow up into
## the view and with it the cut end of the upper arm. A shoulder already past either limit is not pushed back: the
## lean only stops adding.
func _lean_kept_behind(lean: Vector3, shoulder_a: Vector3, shoulder_b: Vector3) -> Vector3:
	if lean_shoulder_ahead < 0.0:
		return lean
	var to_eye := global_transform.affine_inverse()
	var local := to_eye.basis * lean
	local.y = minf(local.y, 0.0)
	if local.z < 0.0:
		var front := minf((to_eye * shoulder_a).z, (to_eye * shoulder_b).z)
		local.z = maxf(local.z, minf(0.0, -lean_shoulder_ahead - front))
	return global_transform.basis * local


## Lengthens the upper arm of [param bones] by what the shoulder's stretch toward [param target] (world) may not cover
## ([method _extend_limit_to]), up to [method extend_limit]: its cut end stays under the view's bottom edge and the hand
## still reaches the grip. Held to the shoulder alone, a pistol held high left both hands short of it in the air. The
## metres added (figure space); [method _reach] puts the bone back each frame.
func _stretch_upper(skeleton: Skeleton3D, bones: Array[int], target: Vector3) -> float:
	if not extend_reach or bones.size() < 3 or not target.is_finite():
		return 0.0
	var upper := GSHumanoidIk.global_pose(skeleton, bones[0])
	var short := (skeleton.global_transform.affine_inverse() * target - upper.origin).length() - _reach_local(skeleton, bones)
	var limit := _extend_limit_to(skeleton, bones[0], target)
	if limit >= 0.0:
		short -= limit
	if reach_extend_max > 0.0:
		short = minf(short, extend_limit())
	var length := (GSHumanoidIk.global_pose_below(skeleton, bones[0], upper, bones[1]).origin - upper.origin).length()
	if not (short > 0.0) or length < 0.01:
		return 0.0
	skeleton.set_bone_pose_position(bones[1], skeleton.get_bone_pose_position(bones[1]) * ((length + short) / length))
	_extended.append(bones[1])
	return short


func _reach_local(skeleton: Skeleton3D, bones: Array[int]) -> float:
	# One walk down the chain (the same products global_pose makes), not three from the root.
	var upper_pose := GSHumanoidIk.global_pose(skeleton, bones[0])
	var lower_pose := GSHumanoidIk.global_pose_below(skeleton, bones[0], upper_pose, bones[1])
	var wrist := GSHumanoidIk.global_pose_below(skeleton, bones[1], lower_pose, bones[2]).origin
	return (lower_pose.origin - upper_pose.origin).length() + (wrist - lower_pose.origin).length() - 0.01
