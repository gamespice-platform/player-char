extends "gs_player_view_arms_reach.gd"

## The free arm and the weapon swap half of [GSPlayerViewArms]: whether a weapon is held, the free left arm folding away
## over [member swap_ease], and the arm bones eased across a cut ([method _swap_begin], [method _swap_blend]).


func _holding() -> bool:
	return _grip != null and not _downed


func _left_hidden() -> bool:
	return _holding() and not show_idle_left_arm and not _grip.is_two_hand() and not _runs_left()


func _runs_left() -> bool:
	return is_finite(run) and run > 0.0 and _grip != null and not _grip.is_two_hand() and not show_idle_left_arm


var _left_sent := Vector4(NAN, 0.0, 0.0, 0.0)
## How far the free left arm has folded away, 0 to 1, eased over [member swap_ease].
var _fold := 0.0

## The arm bones a cut eases ([member swap_ease]): shoulder, upper arm, forearm and hand on both sides, for [member _swap_skeleton].
const SWAP_BONES: Array[String] = ["Shoulder.R", "UpperArm.R", "LowerArm.R", "Hand.R", "Middle1.R", "Shoulder.L", "UpperArm.L", "LowerArm.L", "Hand.L", "Middle1.L"]
var _swap_skeleton: Skeleton3D
var _swap_bones := PackedInt32Array()
## The bones' rotations as the last tick drew them, and the process frame that drew them.
var _swap_from: Array[Quaternion] = []
var _swap_frame := -1
## Seconds left of the ease; a new grip since the last tick; whether the free arm was folded and a weapon held then.
var _swap_left := 0.0
var _swap_cut := false
var _swap_hid := false
var _swap_held := false


## Starts an ease when this tick is a cut (a new grip, the free arm folding or coming back, a weapon taken up or put
## away) and the last tick drew the arms (frames apart, the pose is stale).
func _swap_begin() -> void:
	var hid := _left_hidden()
	var held := _holding()
	var cut := _swap_cut or hid != _swap_hid or held != _swap_held
	_swap_cut = false
	_swap_hid = hid
	_swap_held = held
	var drawn := _swap_frame >= 0 and Engine.get_process_frames() - _swap_frame <= 2
	if not drawn:
		_fold = 1.0 if hid else 0.0  # nothing was drawn to fold from: the first frame is already where it goes
		_swap_left = 0.0
	elif cut and swap_ease > 0.0:
		_swap_left = swap_ease
		_swap_start[0] = _swap_near[0]
		_swap_start[1] = _swap_near[1]


## Eases the arm bones from the last tick's pose to this one's while [member _swap_left] runs, then keeps this tick's pose.
func _swap_blend(skeleton: Skeleton3D, delta: float) -> void:
	if swap_ease <= 0.0:
		_swap_frame = -1
		_swap_left = 0.0
		return
	if _swap_skeleton != skeleton:
		_swap_skeleton = skeleton
		_swap_bones.clear()
		for named in SWAP_BONES:
			var i := skeleton.find_bone(named)
			if i >= 0:
				_swap_bones.append(i)
		_swap_from.resize(_swap_bones.size())
		_swap_wrists = Vector2i(-2, -2)
		_swap_frame = -1
		_swap_left = 0.0
	_native_arms()
	if _poser != null:
		_swap_native(skeleton, delta)
		return
	if _swap_left > 0.0 and _swap_frame >= 0:
		_swap_left = maxf(_swap_left - delta, 0.0)
		# Smoothstep of the time gone, from the last drawn pose each tick: it leaves slowly, so the cut frame is no step.
		var t := smoothstep(0.0, 1.0, 1.0 - _swap_left / swap_ease)
		_swap_to.resize(_swap_bones.size())
		for n in _swap_bones.size():
			_swap_to[n] = skeleton.get_bone_pose_rotation(_swap_bones[n])
		# The floor is the nearer of the ease's two ends: where the cut left each wrist and where this tick puts it. Last
		# tick's distance less the slack let it creep in 5 mm a tick (a pistol hand from 0.24 m to 0.21).
		var floor_right := minf(_swap_wrist_eye(skeleton, _right), _swap_start[0])
		var floor_left := minf(_swap_wrist_eye(skeleton, _left), _swap_start[1]) if _fold <= 0.0 else 0.0
		# Each bone turned on its own path swings the wrist on an arc that can pass nearer the eye than either end: a pistol
		# hand came to 0.21 m on the way where it sits at 0.24, the widest hand in the view. Such a frame is taken a little
		# further on, never to the end (that is the cut the ease is there to hide).
		for step in SWAP_NEAR_STEPS + 1:
			for n in _swap_bones.size():
				skeleton.set_bone_pose_rotation(_swap_bones[n], _swap_from[n].slerp(_swap_to[n], t))
			if step == SWAP_NEAR_STEPS or t >= 1.0:
				break
			if _swap_wrist_eye(skeleton, _right) >= floor_right - SWAP_NEAR_SLACK and _swap_wrist_eye(skeleton, _left) >= floor_left - SWAP_NEAR_SLACK:
				break
			t = lerpf(t, 1.0, SWAP_NEAR_ADVANCE)
		if _arm_tick == _ticks:
			_arm_frame(skeleton)  # the hands are seated on the eased wrists, from the eased shoulders
	for n in _swap_bones.size():
		_swap_from[n] = skeleton.get_bone_pose_rotation(_swap_bones[n])
	_swap_near[0] = _swap_wrist_eye(skeleton, _right)
	_swap_near[1] = _swap_wrist_eye(skeleton, _left)
	_swap_frame = Engine.get_process_frames()


## [method _swap_blend]'s ease and the pose kept for the next tick, natively, to the bit.
func _swap_native(skeleton: Skeleton3D, delta: float) -> void:
	var wrists := Vector2i(_right[2] if _right.size() >= 3 else -1, _left[2] if _left.size() >= 3 else -1)
	if wrists != _swap_wrists:
		_swap_wrists = wrists
		_poser.swap_set(_swap_bones, wrists.x, wrists.y)
	if _swap_left > 0.0 and _swap_frame >= 0:
		_swap_left = maxf(_swap_left - delta, 0.0)
		var t := smoothstep(0.0, 1.0, 1.0 - _swap_left / swap_ease)
		_poser.swap_ease(skeleton, skeleton.global_transform, global_position, t, Vector2(_swap_start[0], _swap_start[1]), _fold > 0.0)
		if _arm_tick == _ticks:
			_arm_frame(skeleton)
	var near: Vector2 = _poser.swap_keep(skeleton, skeleton.global_transform, global_position)
	_swap_near[0] = near.x
	_swap_near[1] = near.y
	_swap_frame = Engine.get_process_frames()


## How many times a swap frame that brings a wrist nearer the eye than both ends of the ease (by more than
## [constant SWAP_NEAR_SLACK] m) is taken [constant SWAP_NEAR_ADVANCE] of the way on to its end.
const SWAP_NEAR_STEPS := 1
const SWAP_NEAR_SLACK := 0.005
const SWAP_NEAR_ADVANCE := 0.2
## The ease's end rotations this tick, and each wrist's distance from the eye as the last tick drew it ([firing, support]).
var _swap_to: Array[Quaternion] = []
var _swap_near := PackedFloat32Array([INF, INF])
## Each wrist's distance from the eye as drawn when the swap cut ([firing, support]): the near end of the ease.
var _swap_start := PackedFloat32Array([INF, INF])


## [param bones]' wrist's distance from the eye (this node's origin) as the skeleton's local poses put it now; INF without one.
func _swap_wrist_eye(skeleton: Skeleton3D, bones: Array[int]) -> float:
	if bones.size() < 3 or bones[2] < 0:
		return INF
	return (skeleton.global_transform * GSHumanoidIk.global_pose(skeleton, bones[2]).origin).distance_to(global_position)


func _scale_left(skeleton: Skeleton3D, fore: float) -> void:
	var hide := _left_hidden()
	var holding_two := _holding() and _grip.is_two_hand()
	var girth := clampf(support_forearm_girth, 0.2, 1.0) if holding_two and is_finite(support_forearm_girth) else 1.0
	# The mesh without the arm when there is one; else the arm shrinks to its shoulder (a factory's own figure).
	var swap := _one_arm_mesh != null and _arms is GSHumanoidFigure and (_arms as GSHumanoidFigure).mesh() != null
	if swap:
		var instance := (_arms as GSHumanoidFigure).mesh()
		# The arm's mesh is dropped once it has folded away, and comes back as it starts to unfold.
		var want := _one_arm_mesh if hide and _fold >= 1.0 else _two_arm_mesh
		if instance.mesh != want:
			instance.mesh = want

	# The upper arm carries the scale (its child, the forearm, inherits it) so the sleeve shrinks about the shoulder joint.
	# With the arm's mesh dropped the bones still fold to the shoulder (the collar stays, it has no arm on it), so a
	# hidden arm is never left straight out in its rest T-pose for anything that reads the bones.
	if _arm_skeleton != skeleton:
		_arm_skeleton = skeleton
		_arm_left = [skeleton.find_bone("Shoulder.L"), skeleton.find_bone("UpperArm.L"), skeleton.find_bone("LowerArm.L")]
		_arm_upper_r = skeleton.find_bone("UpperArm.R")
		_arm_lower_r = skeleton.find_bone("LowerArm.R")
	var fold := smoothstep(0.0, 1.0, _fold)
	var key := Vector4(fore, float((1 if hide else 0) + (2 if swap else 0) + (4 if holding_two else 0)), girth, fold)
	if key == _left_sent:
		return
	_left_sent = key
	for n in 3:
		var i := _arm_left[n]
		if i >= 0:
			var folds: bool = not (swap and n == 0)
			var size := Vector3.ONE * (fore if n == 1 else 1.0)
			# The bone runs along its Y: the girth thins X and Z only, so the hand still lands on its grip.
			if n == 2 and holding_two:
				size = Vector3(girth, 1.0, girth)
			# Folded over [member swap_ease], not in one frame: the arm shrinking to its shoulder at once read as a snap.
			if folds and fold > 0.0:
				size = size.lerp(Vector3.ONE * 0.001, fold)
			skeleton.set_bone_pose_scale(i, size)

	if _arm_upper_r >= 0:
		skeleton.set_bone_pose_scale(_arm_upper_r, Vector3.ONE * fore)
	if _arm_lower_r >= 0:
		skeleton.set_bone_pose_scale(_arm_lower_r, Vector3.ONE)


## The bones under the arms held at their clip's mean pose while a weapon is held ([method _hold_trunk]).
const HELD_TRUNK: Array[String] = ["Root", "Body", "Hips", "Abdomen", "Torso", "Shoulder.L", "Shoulder.R"]
## How many points of the clip its mean is taken over.
const TRUNK_SAMPLES := 16
var _trunk_skeleton: Skeleton3D
var _trunk_clip: StringName = &""
var _trunk_bones := PackedInt32Array()
## Each held bone's mean rotation and position; a zero rotation or an INF position where the clip keys none.
var _trunk_mean: Array[Quaternion] = []
var _trunk_place := PackedVector3Array()
## How far the trunk is held, 0 to 1, eased over [member swap_ease].
var _trunk_hold := 0.0


## Holds the trunk and shoulders at the playing clip's mean pose while a weapon is held, eased over [member swap_ease]: a gun idle's breath swings chest and shoulder,
## so the reach and drawn arm length would wander with clip time and a weapon drawn again would measure unlike its first draw. The view's own [method sway] breathes instead.
func _hold_trunk(skeleton: Skeleton3D, delta: float) -> void:
	_trunk_hold = move_toward(_trunk_hold, 1.0 if _holding() else 0.0, delta / swap_ease if swap_ease > 0.0 else 1.0)
	if _trunk_hold <= 0.0 or not (_arms is GSHumanoidFigure):
		return
	var figure := _arms as GSHumanoidFigure
	if _trunk_skeleton != skeleton or _trunk_clip != figure.clip:
		_trunk_skeleton = skeleton
		_trunk_clip = figure.clip
		_trunk_means(skeleton, _clip_of(figure))
		_native_arms()
		if _poser != null:
			_trunk_send()
	if _poser != null:
		_poser.trunk_hold(skeleton, _trunk_hold)
		return
	for n in _trunk_bones.size():
		var i := _trunk_bones[n]
		if _trunk_mean[n].length_squared() > 0.5:
			skeleton.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i).slerp(_trunk_mean[n], _trunk_hold))
		if _trunk_place[n].is_finite():
			skeleton.set_bone_pose_position(i, skeleton.get_bone_pose_position(i).lerp(_trunk_place[n], _trunk_hold))


## Gives the native arms the bones and means [method _trunk_means] took: four floats a mean.
func _trunk_send() -> void:
	var means := PackedFloat32Array()
	for q in _trunk_mean:
		means.append_array([q.x, q.y, q.z, q.w])
	_poser.trunk_set(_trunk_bones, means, _trunk_place)


## The clip [param figure] plays, or null.
func _clip_of(figure: GSHumanoidFigure) -> Animation:
	var player := figure.body_node().find_child("AnimationPlayer", true, false) as AnimationPlayer
	return player.get_animation(figure.clip) if player != null and player.has_animation(figure.clip) else null


## Each [constant HELD_TRUNK] bone [param clip] turns, with its rotation (and position, where keyed) averaged over the
## clip; none without a clip.
func _trunk_means(skeleton: Skeleton3D, clip: Animation) -> void:
	_trunk_bones.clear()
	_trunk_mean.clear()
	_trunk_place.clear()
	if clip == null:
		return
	for named in HELD_TRUNK:
		var bone := skeleton.find_bone(named)
		var track := _trunk_track(clip, named, Animation.TYPE_ROTATION_3D)
		var moved := _trunk_track(clip, named, Animation.TYPE_POSITION_3D)
		if bone < 0 or (track < 0 and moved < 0):
			continue
		var place := Vector3.ZERO
		var sum := Vector4.ZERO
		var first := clip.rotation_track_interpolate(track, 0.0) if track >= 0 else Quaternion.IDENTITY
		for k in TRUNK_SAMPLES:
			var at := clip.length * k / TRUNK_SAMPLES
			if moved >= 0:
				place += clip.position_track_interpolate(moved, at) / TRUNK_SAMPLES
			if track >= 0:
				var q := clip.rotation_track_interpolate(track, at)
				q = -q if q.dot(first) < 0.0 else q
				sum += Vector4(q.x, q.y, q.z, q.w)
		sum = sum.normalized()
		_trunk_bones.append(bone)
		_trunk_place.append(place if moved >= 0 else Vector3.INF)
		_trunk_mean.append(Quaternion(sum.x, sum.y, sum.z, sum.w))


## [param clip]'s track of [param type] on the bone [param named], or -1.
func _trunk_track(clip: Animation, named: String, type: Animation.TrackType) -> int:
	for t in clip.get_track_count():
		if clip.track_get_type(t) == type and String(clip.track_get_path(t)).ends_with(":" + named):  # perf-lint: allow string_build once per clip change
			return t
	return -1
