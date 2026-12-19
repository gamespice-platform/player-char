extends "gs_humanoid_figure_state.gd"

## [GSHumanoidFigure]'s native-clip playback calls, split out to keep each file small.

## Plays the clips in GameSpice Sim when it can ([GSHumanoidNativeClips]), leaving the mixer inactive.
func _start_native_clips() -> void:
	_clips = GSHumanoidNativeClips.player_for(_anim, _skeleton)
	_clips_far = false
	_anim.active = _clips == null


## Past [constant ANIM_FAR] the native clips stop posing the fingers (under a pixel there): fewer
## bones sampled and written. The [AnimationPlayer] fallback always poses every bone.
func _set_clip_detail(far: bool) -> void:
	if _clips == null or far == _clips_far:
		return
	_clips_far = far
	var skip := PackedByteArray()
	if far:
		skip.resize(_skeleton.get_bone_count())
		for i in skip.size():
			var bone_name := _skeleton.get_bone_name(i)
			for root: String in FAR_SKIPPED_BONES:
				if bone_name.begins_with(root):
					skip[i] = 1
					break
	_clips.call(&"set_skip", skip)


## Back to the [AnimationPlayer], on the clip playing now.
func _drop_native_clips() -> void:
	var was := _current_clip()
	var at := _clip_position()
	var rate := _clip_rate()
	_clips = null
	_anim.active = true
	_anim.speed_scale = rate
	_rate_set = NAN
	if was != &"":
		_anim.play(was, 0.0)
		_anim.seek(at, true)


# The playback calls of [member _anim], or of [member _clips] when the clips play natively.
func _play_clip(wanted: StringName, blend: float) -> void:
	if _clips != null:
		_clips.call(&"play", wanted, blend)
	else:
		_anim.play(wanted, blend)


func _seek_clip(time: float) -> void:
	if _clips != null:
		_clips.call(&"seek", time, true)
	else:
		_anim.seek(time, true)


func _advance_clip(delta: float) -> void:
	if _clips != null:
		_clips.call(&"advance", delta)
	else:
		_anim.advance(delta)


## The mixer's speed scale is kept too: what reads the figure's clip rate reads it there.
## Set again every frame with the same rate: skipped while the rate, the mixer and the native clips are the ones it was last set on.
func _set_clip_rate(rate: float) -> void:
	if rate == _rate_set and _clips == _rate_clips and _anim == _rate_anim:
		return
	_rate_set = rate
	_rate_clips = _clips
	_rate_anim = _anim
	_anim.speed_scale = rate
	if _clips != null:
		_clips.call(&"set_speed_scale", rate)


func _clip_rate() -> float:
	return float(_clips.call(&"get_speed_scale")) if _clips != null else _anim.speed_scale


## The playing clip, empty when none plays (a one-shot clip that ended).
func _current_clip() -> StringName:
	return StringName(_clips.call(&"current_animation")) if _clips != null else StringName(_anim.current_animation)


func _clip_position() -> float:
	return float(_clips.call(&"current_animation_position")) if _clips != null else _anim.current_animation_position


func _clip_length() -> float:
	return float(_clips.call(&"current_animation_length")) if _clips != null else _anim.current_animation_length
