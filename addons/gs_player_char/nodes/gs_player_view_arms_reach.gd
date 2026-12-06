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
	# The eye is read once a reach ([method _arm_frame]): up to four arms' worth of calls a tick saw the same camera.
	if _arm_tick != _ticks:
		_eye_frame()
	if not _eye_on or bone < 0 or not target.is_finite():
		return limit
	var to_eye := _eye_inverse
	var joint := skeleton.global_transform * _arm_pose(skeleton, bone).origin
	var at := to_eye * joint
	var way := to_eye.basis * (target - joint).normalized()
	# Drawn y is the lens's scale of the view y; under the bottom edge is y * k <= z * tan(fov / 2) (z < 0 ahead), less
	# the arm's own girth so the cut end's rim stays under it too.
	var k := _eye_lens
	var edge := _eye_edge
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

## The view mesh's own copy of its skin, whose upper-arm binds [method _stretch_bind] lengthens, and each bone's bind in it.
var _stretch_skin: Skin = null
var _stretch_bind_of: Dictionary[int, int] = {}
## The binds stretched this frame and what they were, put back by [method _reset_reach].
var _stretched_binds: PackedInt32Array = PackedInt32Array()
var _stretched_from: Array[Transform3D] = []


## Puts back what last frame's reach stretched and zeroes the reach's readings, before this frame's.
func _reset_reach(skeleton: Skeleton3D) -> void:
	for bone in _extended:
		skeleton.set_bone_pose_position(bone, skeleton.get_bone_rest(bone).origin)
	_extended.clear()
	if _stretch_skin != null:
		for i in range(_stretched_binds.size() - 1, -1, -1):
			_stretch_skin.set_bind_pose(_stretched_binds[i], _stretched_from[i])
	_stretched_binds.clear()
	_stretched_from.clear()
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


## Lengthens the arm of [param bones] (upper arm and forearm) by what the shoulder's stretch toward [param target] (world) may not cover
## ([method _extend_limit_to]), up to [method extend_limit]: its cut end stays under the view's bottom edge and the hand
## still reaches the grip. Held to the shoulder alone, a pistol held high left both hands short of it in the air. The
## metres added (figure space); [method _reach] puts the bones back each frame.
func _stretch_upper(skeleton: Skeleton3D, bones: Array[int], target: Vector3) -> float:
	if not extend_reach or bones.size() < 3 or not target.is_finite():
		return 0.0
	var upper := _arm_pose(skeleton, bones[0])
	var short := (skeleton.global_transform.affine_inverse() * target - upper.origin).length() - _reach_local(skeleton, bones)
	var limit := _extend_limit_to(skeleton, bones[0], target)
	if limit >= 0.0:
		short -= limit
	if reach_extend_max > 0.0:
		short = minf(short, extend_limit())
	var lower := GSHumanoidIk.global_pose_below(skeleton, bones[0], upper, bones[1])
	var length := (lower.origin - upper.origin).length()
	if not (short > 0.0) or length < 0.01:
		return 0.0
	# The length is spread over the upper arm and the forearm alike (the wrist moved out too): put on the upper arm alone,
	# a long grip's support arm drew it four times its length, every edge of its skin past the torn limit.
	var wrist := bones[2]
	while wrist >= 0 and skeleton.get_bone_parent(wrist) != bones[1]:
		wrist = skeleton.get_bone_parent(wrist)
	var forearm := (GSHumanoidIk.global_pose_below(skeleton, bones[1], lower, wrist).origin - lower.origin).length() if wrist >= 0 else 0.0
	var factor := (length + forearm + short) / (length + forearm)
	var upper_factor := factor
	if forearm > 0.0 and reach_forearm_max > 1.0 and factor > reach_forearm_max and skeleton.get_bone_pose_scale(wrist).x < 0.5:
		factor = reach_forearm_max
		upper_factor = (length + forearm + short - forearm * factor) / length
	skeleton.set_bone_pose_position(bones[1], skeleton.get_bone_pose_position(bones[1]) * upper_factor)
	_extended.append(bones[1])
	if forearm > 0.0:
		# Every bone off the forearm (the finger roots hang off it at the wrist, with no hand bone): one left behind
		# tore the hand. The one toward the grip goes first: the forearm's skin is stretched along it.
		var first := _extended.size()
		_extended.append(wrist)
		for child in skeleton.get_bone_children(bones[1]):
			if child != wrist:
				_extended.append(child)
		# All by the wrist's move, not each scaled from the elbow: that spread the roots apart and tore the thumb off the palm.
		var shift := skeleton.get_bone_pose_position(wrist) * (factor - 1.0)
		for k in range(first, _extended.size()):
			skeleton.set_bone_pose_position(_extended[k], skeleton.get_bone_pose_position(_extended[k]) + shift)
	return short


## Stretches the skin bind of each moved bone's parent ([member _extended]: the elbow [method _stretch_upper] carried
## out, the shoulder joint [method _extend] carried forward) so the parent's own vertices follow the joint: its rest
## offset maps onto where it now is, and a vertex at the parent's origin stays. Moving only the joint pulled the vertices
## blended between the two bones apart by the weight times the move: a 4 mm bind edge became 45 mm, a torn elbow (and
## shoulder). The skin is this mesh's own copy (others drawing the body share the original); [method _reset_reach] puts
## the binds back.
func _stretch_binds(skeleton: Skeleton3D) -> void:
	for i in _extended.size():
		var bone := _extended[i]
		var from := skeleton.get_bone_rest(bone).origin
		var by := skeleton.get_bone_pose_position(bone) - from
		var parent := skeleton.get_bone_parent(bone)
		if parent < 0 or from.length_squared() < 0.000001 or by.length_squared() < 0.00000001:
			continue
		# A parent whose several children moved together (the finger roots) is stretched once, by the first.
		var seen := false
		for j in i:
			seen = seen or skeleton.get_bone_parent(_extended[j]) == parent
		if seen:
			continue
		# I + by (x) from / |from|^2: takes from to from + by, keeps every offset square to from.
		var k := from / from.length_squared()
		_stretch_bind(skeleton, parent, Basis(Vector3.RIGHT + by * k.x, Vector3.UP + by * k.y, Vector3.BACK + by * k.z))


## Puts [param stretch] (the bone's own space) on [param bone]'s skin bind, in the view mesh's own copy of the skin.
func _stretch_bind(skeleton: Skeleton3D, bone: int, stretch: Basis) -> void:
	var instance := (_arms as GSHumanoidFigure).mesh() if _arms is GSHumanoidFigure else null
	if instance == null or instance.skin == null:
		return
	if instance.skin != _stretch_skin:
		_stretch_skin = instance.skin.duplicate() as Skin
		_stretch_bind_of.clear()
		instance.skin = _stretch_skin
	if not _stretch_bind_of.has(bone):
		_stretch_bind_of[bone] = -1
		for b in _stretch_skin.get_bind_count():
			if _bind_bone(skeleton, _stretch_skin, b) == bone:
				_stretch_bind_of[bone] = b
				break
	var bind: int = _stretch_bind_of[bone]
	if bind < 0:
		return
	var was := _stretch_skin.get_bind_pose(bind)
	_stretched_binds.append(bind)
	_stretched_from.append(was)
	_stretch_skin.set_bind_pose(bind, Transform3D(stretch, Vector3.ZERO) * was)


func _reach_local(skeleton: Skeleton3D, bones: Array[int]) -> float:
	# One walk down the chain (the same products global_pose makes), not three from the root.
	var upper_pose := _arm_pose(skeleton, bones[0])
	var lower_pose := GSHumanoidIk.global_pose_below(skeleton, bones[0], upper_pose, bones[1])
	var wrist := GSHumanoidIk.global_pose_below(skeleton, bones[1], lower_pose, bones[2]).origin
	return (lower_pose.origin - upper_pose.origin).length() + (wrist - lower_pose.origin).length() - 0.01
