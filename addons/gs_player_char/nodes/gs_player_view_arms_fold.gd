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
		_swap_frame = -1
		_swap_left = 0.0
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
