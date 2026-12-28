extends "gs_humanoid_figure_body.gd"

## [GSHumanoidFigure]'s overlays (swing, flinch, gesture and the held-gun arms) over the locomotion pose, split out to
## keep each file small.

const STRIKE_CLASS := &"GSSimFigureStrike"

## Blows and throws (slash, stab, punch, a knife and a grenade leaving the hand) pose both arms and the chest in
## GameSpice Sim, stepped there, and a gun bash its body; off, or without the class, the clip's arms and the arm pose's release are drawn.
@export var native_strikes := true
## How far the hips and legs go into a stroke: the weight shifting over planted feet. 0 poses arms and chest only.
@export var strike_body := 1.0
## Whether what is thrown next is a blade (a flick from the ear) rather than a grenade (a long lob).
var throws_blade := true

var _strike_n: RefCounted
## A native stroke is playing: it writes the arms instead of the overlay clip and the arm pose's throw.
var _struck := false
## The playing stroke is a gun bash: the body only, the hands stay with the gun.
var _struck_gun := false


## Starts the native stroke [param which] (a GSSimFigureStrike constant), [param entry] of its first pose drawn already.
# hot-script: hook a strike, once per use
func _begin_strike(which: String, entry: float) -> void:
	var gun := which == "BASH"
	if not native_strikes or (hold == Hold.GUN) != gun or downed or not ClassDB.class_exists(STRIKE_CLASS) \
			or not ClassDB.class_has_integer_constant(STRIKE_CLASS, which):
		return
	if _strike_n == null:
		_strike_n = ClassDB.instantiate(STRIKE_CLASS)
		_strike_n.set(&"body", strike_body)  # perf-lint: allow dynamic_call once per figure; an older library ignores it
	_strike_n.call(&"begin", ClassDB.class_get_integer_constant(STRIKE_CLASS, which), entry)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	_struck = true
	_struck_gun = gun
	arms.struck = not gun


## The frame's arm pose (a melee hand or an empty one), and the playing stroke over it: one native call, which only
## counts the time for a figure not drawn.
# native-twin: GSSimFigureStrike.pose
func _step_arms(delta: float, drawn: bool) -> void:
	if drawn and hold != Hold.GUN:
		arms.apply(_skeleton, _model, _anim.get_animation(clip), _to_figure())
		arms.close_hands(_skeleton, _model, _anim)
	if not _struck:
		return
	if (hold == Hold.GUN) != _struck_gun or downed or _action_full != &"" or state == GSPlayerAnimState.DEAD:
		_strike_n.call(&"stop")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		_struck = false
	else:
		_struck = bool(_strike_n.call(&"pose", _skeleton if drawn else null, _to_figure(), delta))  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	arms.struck = _struck and not _struck_gun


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
		_overlay_native(source, t, 0.0 if _struck and overlay in STRIKE_CLIPS else weight)
		return
	if source == null or weight <= 0.0 or _struck and overlay in STRIKE_CLIPS:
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


## [param source]'s upper-body bones, and the fingers of an action that poses the hands, as [index, track] pairs, looked up once per clip.
func _overlay_pairs(source: Animation) -> PackedInt32Array:
	var known: Variant = _overlay_tracks.get(source)
	if known != null:
		return known
	var pairs := PackedInt32Array()
	for bone: String in (_upper_hands if source.has_meta(GSHumanoidActions.META_HANDS) else _upper):
		var track := source.find_track(_upper_paths[bone], Animation.TYPE_ROTATION_3D)
		if track >= 0:
			pairs.append(_upper_hands[bone])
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
