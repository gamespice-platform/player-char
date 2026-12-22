extends "gs_humanoid_figure_body.gd"

## [GSHumanoidFigure]'s overlays (swing, flinch, gesture and the held-gun arms) over the locomotion pose, split out to
## keep each file small.


## Writes the upper body over the locomotion pose: a playing overlay (swing, flinch, gesture),
## else the held-gun arms in a clip that is not a gun clip (nor a full-body action such as a dance). Not while swimming, where the
## stroke is the arms.
func _apply_overlays() -> void:
	if _skeleton == null:
		return
	var source: Animation = null
	var t := 0.0
	var weight := 0.0
	_overlay_weight = 0.0
	if overlay != &"":
		source = _anim.get_animation(overlay)
		if source == null or (not _overlay_loop and _overlay_time >= source.length):
			overlay = &""
			action = &""
			_overlay_loop = false
			source = null
		elif _overlay_loop:
			t = fposmod(_overlay_time, source.length)
			weight = minf(1.0, _overlay_time / _overlay_blend)
			if _overlay_stopping:
				weight *= 1.0 - minf(1.0, _stop_time / ACTION_BLEND_OUT)
				if _stop_time >= ACTION_BLEND_OUT:
					overlay = &""
					_overlay_loop = false
					_overlay_stopping = false
					_stop_time = 0.0
					source = null
		else:
			t = _overlay_time
			weight = minf(1.0, _overlay_time / _overlay_blend) * minf(1.0, (source.length - _overlay_time) / BLEND_OUT)
	# How far the overlay takes the held gun's arms off (the carry's `under`). A flinch never does: a bot under fire
	# flinches nearly every frame, and dropping the carry to the hit clip's arms drew the rifle hanging at the hip.
	if source != null and not (overlay == GSHumanoidClips.HIT and hold == Hold.GUN):
		_overlay_weight = clampf(weight, 0.0, 1.0)
	if source == null and hold == Hold.GUN and not downed and _action_full == &"" and not String(clip).ends_with("_gun") and clip != GSHumanoidClips.DEATH and clip != GSHumanoidClips.SWIM:
		if _idle_gun == null:
			_idle_gun = _anim.get_animation(GSHumanoidClips.IDLE_GUN)
		source = _idle_gun
		t = 0.0
		weight = 1.0
	if _overlay_n != null:
		_overlay_native(source, t, weight)
		return
	if source == null or weight <= 0.0:
		_overlay_last.clear()
		return
	var pairs := _overlay_pairs(source)
	var w := clampf(weight, 0.0, 1.0)
	if t == 0.0:
		# A clip's first frame never changes: sampled once per clip, not per bone on every drawn frame.
		if not _overlay_first.has(source):
			var built: Array[Quaternion] = []  # perf-lint: allow alloc once per clip, kept until the clips are cleared
			for k in range(0, pairs.size(), 2):
				built.append(source.rotation_track_interpolate(pairs[k + 1], 0.0))
			_overlay_first[source] = built
		var first: Array[Quaternion] = _overlay_first[source]
		for k in range(0, pairs.size(), 2):
			var at := pairs[k]
			_set_overlay_bone(at, k >> 1, GSHumanoidBlend.toward(_skeleton.get_bone_pose_rotation(at), first[k >> 1], w, _overlay_gain), not _overlay_loop)
		return
	for k in range(0, pairs.size(), 2):
		var index := pairs[k]
		var q := source.rotation_track_interpolate(pairs[k + 1], t)
		_set_overlay_bone(index, k >> 1, GSHumanoidBlend.toward(_skeleton.get_bone_pose_rotation(index), q, w, _overlay_gain), not _overlay_loop)


## The overlay's bones written by GameSpice Sim ([member _overlay_n]), told [param source]'s tracks the first time it plays.
func _overlay_native(source: Animation, t: float, weight: float) -> void:
	if source == null or weight <= 0.0:
		if _overlay_wrote:
			_overlay_wrote = false
			_overlay_n.call(&"rest")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		return
	if not _overlay_tracks.has(source):
		_overlay_n.call(&"tracks", source, _overlay_pairs(source))  # perf-lint: allow dynamic_call once per clip, kept until the clips are cleared
	_overlay_wrote = true
	_overlay_n.call(&"write", _skeleton, source.get_instance_id(), t, clampf(weight, 0.0, 1.0), _overlay_gain,  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		-1.0 if _overlay_loop else _overlay_most())


## [param source]'s upper-body bones as [index, track] pairs, looked up once per clip.
func _overlay_pairs(source: Animation) -> PackedInt32Array:
	var known: Variant = _overlay_tracks.get(source)
	if known != null:
		return known
	var pairs := PackedInt32Array()
	for bone: String in _upper:
		var track := source.find_track(_upper_paths[bone], Animation.TYPE_ROTATION_3D)
		if track >= 0:
			pairs.append(_upper[bone])
			pairs.append(track)
	_overlay_tracks[source] = pairs
	return pairs


## How far a one-shot overlay may turn a bone this tick. Also no more than a 4th of [constant SWING_POP_DEG] a frame: a frame
## that lasts longer than it is sampled at (a capture running slow) must not let a window of four frames turn the bone past
## the gate.
func _overlay_most() -> float:
	return minf(deg_to_rad(SWING_POP_DEG) * maxf(_st_delta, 0.0) / SWING_POP_SPAN, deg_to_rad(SWING_POP_DEG) / 4.0)


## Sets bone [param index] (the [param slot]th overlay bone) to [param target]. A one-shot overlay ([param slew]) may not turn
## the bone faster than [constant SWING_POP_DEG] per [constant SWING_POP_SPAN] seconds from where the last frame left it, so
## a swing thrown inside another, or a fast stroke blended in, cannot pop the bone past the filmstrip's bone_pop gate.
func _set_overlay_bone(index: int, slot: int, target: Quaternion, slew: bool) -> void:
	if slew:
		if _overlay_last.size() <= slot:
			_overlay_last.resize(slot + 1)
		var last: Quaternion = _overlay_last[slot]
		if last != Quaternion() and last.is_normalized():
			var angle := last.angle_to(target)
			var most := _overlay_most()
			if angle > most and angle > 0.0:
				target = last.slerp(target, most / angle)
		_overlay_last[slot] = target
	_skeleton.set_bone_pose_rotation(index, target)
