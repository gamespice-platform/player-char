extends "gs_humanoid_figure_state.gd"

## [GSHumanoidFigure]'s native-clip playback calls, split out to keep each file small.

## What the native list was last told this figure decides with.
var _bound_mind: RefCounted = null
var _bound_carry: RefCounted = null
var _bound_motion: Dictionary = {}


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


## Bakes the clips again when [param wanted] was added to the shared library after this figure was built
## (an uploaded emote), and goes on with the clip playing now.
func _take_added_clip(wanted: StringName) -> void:
	if _clips == null or bool(_clips.call(&"has_animation", wanted)):
		return
	var was := _current_clip()
	var at := _clip_position()
	var rate := _clip_rate()
	var far := _clips_far
	_start_native_clips()
	_rate_set = NAN
	_set_clip_rate(rate)
	if was != &"":
		_play_clip(was, 0.0)
		_seek_clip(at)
	_set_clip_detail(far)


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


## How each bone of the skeleton is moving in the world, in metres a second, from the clip that plays:
## a corpse takes it over. The pose is left as it was. Called once a death, never per frame.
func bone_speeds() -> PackedVector3Array:
	var out := PackedVector3Array()
	if _skeleton == null or _current_clip() == &"":
		return out
	const STEP := 1.0 / 60.0
	var count := _skeleton.get_bone_count()
	var held: Array[Transform3D] = []
	for bone in count:
		held.append(_skeleton.get_bone_pose(bone))
	var at := _clip_position()
	var from := maxf(minf(at, _clip_length() - STEP), 0.0)
	_seek_clip(from)
	var was := PackedVector3Array()
	for bone in count:
		was.append(_skeleton.get_bone_global_pose(bone).origin)
	_seek_clip(from + STEP)
	var turn := _skeleton.global_basis
	var rate := _clip_rate() / STEP
	for bone in count:
		out.append(turn * (_skeleton.get_bone_global_pose(bone).origin - was[bone]) * rate)
	_seek_clip(at)
	for bone in count:
		_skeleton.set_bone_pose(bone, held[bone])
	return out


## The clip a dead body is driven toward, or null when this body has none by that name.
func death_clip(id: StringName) -> Animation:
	return _anim.get_animation(id) if _anim != null and _anim.has_animation(id) else null


## An emote with a gun in the hands puts it on the back until the emote ends, so neither hand holds it through the gesture.
## Needs GameSpice Sim (API 215); without it, or false, the gun stays in the hand.
var emote_stows_gun := true:
	set(value):
		if value != emote_stows_gun:
			emote_stows_gun = value
			_mind_flags = true

static var _can_sling := ClassDB.class_exists(&"GSSimTraverse") and ClassDB.class_has_method(&"GSSimTraverse", &"sling")


## Whether the gun is on the back for the emote playing.
# hot-script: rules which actions put the gun away, off by a setting; the pose itself is GSSimTraverse's
func _slung() -> bool:
	return _can_sling and emote_stows_gun and hold == Hold.GUN and action != &"" and not (downed or seated or driving) \
			and _own.mode == GSHumanoidOwnView.THIRD


static var _can_gait := ClassDB.class_exists(&"GSSimFigureMind") and ClassDB.class_has_method(&"GSSimFigureMind", &"gait")
static var _can_pace := ClassDB.class_exists(&"GSSimFigureMind") and ClassDB.class_has_method(&"GSSimFigureMind", &"idle_rate")


## Hands the native mind the settings it decides by.
# native-twin: GSSimFigureMind.tune
func _tell_tune() -> void:
	_mind_tune = false
	var m := _machine
	_mind.call(&"tune", PackedFloat64Array([height, sprint_speed, run_clip_max_speed, wall_reach, floor_mask, m.run_speed, m.run_exit_speed, m.move_speed, m.move_exit_speed, m.air_grace, m.jump_speed, m.land_time, m.land_threshold, land_stride_speed]))  # perf-lint: allow all only when a setting changed
	if _can_gait:
		_mind.call(&"gait", start_run_accel, brake_accel, sprint_min_speed)  # perf-lint: allow dynamic_call only when a setting changed
	if _can_pace:
		_mind.call(&"idle_rate", idle_clip_rate * (0.85 + 0.3 * fposmod(secondary.variation_seed * 0.618034, 1.0)))  # perf-lint: allow dynamic_call only when a setting changed


## Tells the native mind the settings that changed since its last step, and returns the step's own bits.
func _mind_told() -> int:
	if _mind_tune:
		_tell_tune()
	if _mind_flags:
		_mind_flags = false
		_mind.call(&"flags", hold, _mind_bits(), downed_clips)  # perf-lint: allow dynamic_call only when a switch changed
	var bits := GSHumanoidNativeMind.IN_TREE if is_inside_tree() else 0
	if support_point.is_finite() or carry.support_grip.is_finite():
		bits |= GSHumanoidNativeMind.GRIP
	if carry.explicit and carry.style != null and carry.style.two_handed:
		bits |= GSHumanoidNativeMind.TWO_HANDED
	if wall_run.weight > 0.0:
		bits |= GSHumanoidNativeMind.ON_WALL
	return bits


## The figure's switches as [enum GSHumanoidNativeMind.Flag] bits.
func _mind_bits() -> int:
	var bits := int(downed) | int(propped) << 1 | int(seated) << 2 | int(driving) << 3 | int(sprinting) << 4 \
			| int(zombie_gait) << 5 | int(overlay != &"") << 6 | int(_overlay_loop) << 7 | int(action != &"") << 8 \
			| int(_action_full != &"") << 9 | int(GSHumanoidSideStep.base(clip) == GSHumanoidClips.SPRINT) << 10 | int(_slung()) << 19
	if _anim == null:
		return bits
	return bits | 1 << 11 | int(_anim.has_animation(GSHumanoidClips.DRIVE)) << 12 \
			| int(_anim.has_animation(GSHumanoidClips.SLIDE)) << 13 \
			| int(_anim.has_animation(GSHumanoidClips.ZOMBIE_IDLE)) << 14 \
			| int(_anim.has_animation(GSHumanoidClips.ZOMBIE_WALK)) << 15 \
			| int(_anim.has_animation(GSHumanoidClips.SPRINT)) << 16 \
			| 1 << 17 | int(_anim.has_animation(GSHumanoidClips.AIR_TUCK)) << 18
