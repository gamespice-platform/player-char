extends "gs_player_view_arms_reach.gd"

## The free arm and the weapon swap half of [GSPlayerViewArms]: whether a weapon is held, the free left arm folding away
## over [member swap_ease], and the state the native tick eases the arm bones across a cut with.


func _holding() -> bool:
	return _grip != null and not _downed


func _left_hidden() -> bool:
	return _holding() and not show_idle_left_arm and not _grip.is_two_hand() and not _runs_left()


func _runs_left() -> bool:
	return is_finite(run) and run > 0.0 and _grip != null and not _grip.is_two_hand() and not show_idle_left_arm


var _left_sent := Vector4(NAN, 0.0, 0.0, 0.0)
## How far the free left arm has folded away, 0 to 1, eased over [member swap_ease].
var _fold := 0.0

## The arm bones a cut eases (the native tick finds them) and the skeleton they are of.
var _swap_skeleton: Skeleton3D
var _swap_bones := PackedInt32Array()
## The process frame that drew the bones last.
var _swap_frame := -1
## Seconds left of the ease; a new grip since the last tick; whether the free arm was folded and a weapon held then.
var _swap_left := 0.0
var _swap_cut := false
var _swap_hid := false
var _swap_held := false


## Each wrist's distance from the eye as the last tick drew it ([firing, support]).
var _swap_near := PackedFloat32Array([INF, INF])
## Each wrist's distance from the eye as drawn when the swap cut ([firing, support]): the near end of the ease.
var _swap_start := PackedFloat32Array([INF, INF])


## The bones under the arms held at their clip's mean pose while a weapon is held (the native tick).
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


## Takes the trunk's mean pose from the clip [param figure] plays and hands it to the native arms, once per clip.
# hot-script: hook once per clip, asked by the native tick
func _trunk_bind(skeleton: Skeleton3D, figure: GSHumanoidFigure) -> void:
	_trunk_skeleton = skeleton
	_trunk_clip = figure.clip
	_trunk_means(skeleton, _clip_of(figure))
	_trunk_send()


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
