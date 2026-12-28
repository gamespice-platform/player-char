extends "gs_humanoid_figure_support.gd"

## [GSHumanoidFigure]'s clip choice, aim, upper body and swim lean, split out to keep each file small.

## The arms in one native call ([GSHumanoidNativeRig]), null for the script.
var _rig: RefCounted = GSHumanoidNativeRig.make(self)

## The clip and rate [param p_state] plays at [param speed]: [member _st_wanted], written in place (read it before the next call).
func _clip_for(p_state: StringName, speed: float) -> Array:
	var gun := hold == Hold.GUN
	if downed and propped:
		var named := StringName(downed_clips.get(&"propped", &""))
		if named == &"":
			named = GSHumanoidClips.IDLE_GUN if gun else GSHumanoidClips.IDLE
		return _want(named, 1.0)
	if downed:
		return _want(StringName(downed_clips.get(&"crawl", GSHumanoidClips.CRAWL)), clampf(speed / CRAWL_NATURAL, 0.0, 3.4))
	if _action_full != &"":
		return _want(_action_full, 1.0)
	# A rider is carried: whatever speed the seat moves at, the legs stay sat.
	if seated and p_state != GSPlayerAnimState.DEAD:
		if driving and _anim != null and _anim.has_animation(GSHumanoidClips.DRIVE):
			return _want(GSHumanoidClips.DRIVE, 1.0)
		return _want(GSHumanoidClips.SIT, 1.0)
	# Running along a wall: the legs run in the air (the body is rolled onto the wall by the game).
	if bool(_motion.get("wall_running", false)) and p_state in [
			GSPlayerAnimState.JUMP, GSPlayerAnimState.FALL, GSPlayerAnimState.LAND]:
		return _want(GSHumanoidClips.RUN_GUN if gun else GSHumanoidClips.RUN, clampf(speed / 5.0, 0.7, 1.5))
	# A slide on the ground: leant back, legs forward. The game's `sliding` key; in the air it is a fall.
	if bool(_motion.get("sliding", false)) and p_state in [
			GSPlayerAnimState.CROUCH_IDLE, GSPlayerAnimState.CROUCH_WALK, GSPlayerAnimState.RUN,
			GSPlayerAnimState.WALK, GSPlayerAnimState.IDLE] and _anim != null and _anim.has_animation(GSHumanoidClips.SLIDE):
		return _want(GSHumanoidClips.SLIDE, 1.0)
	if zombie_gait and not gun and _anim != null:
		var zombie := _zombie_clip_for(p_state, speed)
		if not zombie.is_empty():
			return zombie
	match p_state:
		GSPlayerAnimState.DEAD:
			return _want(GSHumanoidClips.DEATH, 1.0)
		GSPlayerAnimState.SWIM:
			return _want(GSHumanoidClips.SWIM, clampf(speed / 2.5, 0.45, 1.3))
		GSPlayerAnimState.JUMP:
			return _want(GSHumanoidClips.JUMP, 1.0)
		GSPlayerAnimState.FALL:
			return _want(GSHumanoidClips.FALL, 1.0)
		GSPlayerAnimState.LAND:
			return _want(GSHumanoidClips.LAND, 1.4)
		GSPlayerAnimState.CROUCH_IDLE:
			return _want(GSHumanoidClips.CROUCH, 1.0)
		GSPlayerAnimState.CROUCH_WALK:
			return _want(GSHumanoidClips.CROUCH_WALK, clampf(speed / 1.6, 0.5, 1.6))
		GSPlayerAnimState.WALK:
			# A game whose run threshold sits above its sprint speed would walk at a sprinter's pace.
			if sprint_speed > 0.0 and speed >= sprint_speed and _sprint_clip_for(speed):
				return _want(GSHumanoidClips.SPRINT, 1.0)
			return _want(GSHumanoidClips.WALK_GUN if gun else GSHumanoidClips.WALK, clampf(speed / WALK_NATURAL, 0.6, 1.8))
		GSPlayerAnimState.RUN:
			if _sprint_clip_for(speed):
				return _want(GSHumanoidClips.SPRINT, 1.0)
			return _want(GSHumanoidClips.RUN_GUN if gun else GSHumanoidClips.RUN, clampf(speed / 5.0, 0.7, 1.5))
		GSPlayerAnimState.CLIMB:
			return _want(GSHumanoidClips.CLIMB, clampf(absf(float(_motion.get("vertical", 0.0))) / 2.5, 0.0, 1.2))
	return _want(GSHumanoidClips.IDLE_GUN if gun else GSHumanoidClips.IDLE, 1.0)


## [member _st_wanted] set to [param named] at [param rate]: the clip choice builds no array per step.
func _want(named: StringName, rate: float) -> Array:  # perf-lint: allow untyped_array [name, rate] pair, the shape _clip_for returns
	_st_wanted[0] = named
	_st_wanted[1] = rate
	return _st_wanted


## A body crouched in the air is drawn crouched: a crouch-jump pulls the feet up to the crouched hull, so the upright air clip
## stood a head above it. Its legs fold back ([constant GSHumanoidClips.AIR_TUCK]); a wall run with no wall falls ([member GSHumanoidNativeMind.tucks]).
# native-twin: GSSimFigureMind.step
func _tuck_in_air() -> void:
	if _st_wanted[0] in STRIDE_CLIPS and "wall_running" in _motion and bool(_motion["wall_running"]) and "wall" in _motion and (_motion["wall"] as Plane).normal == Vector3.ZERO:
		if state == GSPlayerAnimState.JUMP:
			_want(GSHumanoidClips.JUMP, 1.0)
		elif state == GSPlayerAnimState.FALL:
			_want(GSHumanoidClips.FALL, 1.0)
		elif state == GSPlayerAnimState.LAND:
			_want(GSHumanoidClips.LAND, 1.4)
	if clip_in_air(_st_wanted[0]) and "crouched" in _motion and bool(_motion["crouched"]):
		_want(GSHumanoidClips.AIR_TUCK if _anim != null and _anim.has_animation(GSHumanoidClips.AIR_TUCK) else GSHumanoidClips.CROUCH, 1.0)


## Whether [param named] is a clip of a body off the floor or just landed.
static func clip_in_air(named: StringName) -> bool:
	return named == GSHumanoidClips.JUMP or named == GSHumanoidClips.FALL or named == GSHumanoidClips.LAND


## The zombie gait's clip and rate for a ground state, or empty. The rates are the clips' own ground speeds (metres a second).
func _zombie_clip_for(p_state: StringName, speed: float) -> Array:
	match p_state:
		GSPlayerAnimState.IDLE:
			if _anim.has_animation(GSHumanoidClips.ZOMBIE_IDLE):
				return _want(GSHumanoidClips.ZOMBIE_IDLE, 1.0)
		GSPlayerAnimState.WALK:
			if _anim.has_animation(GSHumanoidClips.ZOMBIE_WALK):
				return _want(GSHumanoidClips.ZOMBIE_WALK, clampf(speed / ZOMBIE_WALK_NATURAL, 0.6, 1.8))
		GSPlayerAnimState.RUN:
			if _anim.has_animation(GSHumanoidClips.SPRINT):
				return _want(GSHumanoidClips.SPRINT, clampf(speed / ZOMBIE_SPRINT_NATURAL, 0.7, 1.5))
	return _NO_ARGS


## Whether a runner at [param speed] plays the sprint clip: the game's `sprinting` key when it sends one, else the speed, with a gap so it does not flicker.
func _sprint_clip_for(speed: float) -> bool:
	if _anim == null or not _anim.has_animation(GSHumanoidClips.SPRINT):
		return false
	var from := sprint_speed if sprint_speed > 0.0 else _machine.run_speed * 1.6
	# The run clip hovers (both feet up) above its own pace, whoever says sprinting; the sprint clip stays grounded.
	# That pace is a 1.8 m body's: a smaller one strides shorter, so the same ground speed is a faster run for it.
	var body := height / 1.8
	if run_clip_max_speed > 0.0:
		from = minf(from, run_clip_max_speed * body)
	var fast := speed >= from - (SPRINT_EXIT * body if _sprint_clip else 0.0)
	_sprint_clip = (sprinting or fast) if _motion.has("sprinting") else fast
	return _sprint_clip


## The rate that moves the lower foot back exactly as far as the body goes this step (negative walking backward), or NAN when the
## clip is not a stride. The clips have no root motion and sweep the planted foot back unevenly, so
## any constant rate skates it; the rate is read off the clip's distance table instead.
func _matched_rate(speed: float, dt: float) -> float:
	if dt <= 0.0 or not state in STRIDE_STATES:
		return NAN
	if not clip in STRIDE_CLIPS or _current_clip() != clip:
		return NAN
	var table := _stride_for(clip)
	if table.size() < 2 or table[-1] <= 0.0:
		return NAN
	var length := _clip_length()
	var phase := fposmod(_clip_position(), length) / length
	var back := -1.0 if legs.backward else 1.0
	var want := GSHumanoidStride.distance_at(table, phase) + back * speed * dt
	var laps := floorf(want / table[-1])
	var to := GSHumanoidStride.phase_at(table, want - laps * table[-1]) + laps
	var most := stride_max_rate if stride_max_rate > 0.0 else INF
	# Where the table says the foot hardly moves the matched rate races the clip, and a leg swings through in a frame or two.
	if stride_rate_span > 0.0:
		most = minf(most, speed * length / table[-1] * stride_rate_span)
	return clampf((to - phase) * length / dt * back, 0.0, most) * back


## [method _matched_rate], [method _set_clip_rate] with it and [method _advance_clip] in one native call (the clips in GameSpice Sim).
func _stride_step(speed: float, dt: float) -> void:
	var args := _stride_args(speed, dt)
	_stride_done(_clips.call(&"stride_step", clip, args[0], args[1], args[2], args[3], args[4], args[5]))  # perf-lint: allow dynamic_call the native player is reached by name only


## The stride step's arguments after the clip: the table, speed, dt, direction, rate limit and span.
func _stride_args(speed: float, dt: float) -> Array:  # perf-lint: allow untyped_array the native call's mixed-type row
	var stride := state in STRIDE_STATES and clip in STRIDE_CLIPS
	var table := _stride_for(clip) if stride else _no_table
	return [table, speed, dt, -1.0 if legs.backward else 1.0, stride_max_rate, stride_rate_span]  # perf-lint: allow alloc the native call's argument row


## What follows the native stride step, which returned [param matched] (NaN: the rate was left alone).
func _stride_done(matched: float) -> void:
	if is_nan(matched) or (matched == _rate_set and _clips == _rate_clips and _anim == _rate_anim):
		return
	# The native rate is set already: the mixer's, and the record that skips setting it again.
	_rate_set = matched
	_rate_clips = _clips
	_rate_anim = _anim
	_anim.speed_scale = matched


# hot-script: fills each clip's row once per body; a steady frame is one dictionary read
func _stride_for(clip_id: StringName) -> PackedFloat32Array:
	if not _strides.has(clip_id):
		var animation := _anim.get_animation(clip_id)
		_strides[clip_id] = GSHumanoidStride.table_for(animation, _skeleton, _model, GSHumanoidSideStep.along(clip_id) * _to_figure())
		_leg_turns[clip_id] = GSHumanoidRunStride.leg_turn(animation, _skeleton, _to_figure())
	return _strides[clip_id]


func _play(wanted: StringName, rate: float) -> void:
	if _anim == null:
		return
	# Already playing it, so it exists: skip the library lookups every steady frame.
	if clip == wanted:
		_set_clip_rate(rate)
		_clip_seeded = true
		return
	# An action uploaded after the clips were baked: this figure goes back to its mixer.
	if _clips != null and _anim.has_animation(wanted) and not bool(_clips.call(&"has_animation", wanted)):
		_drop_native_clips()
	if not _anim.has_animation(wanted):
		wanted = GSHumanoidClips.IDLE
		if not _anim.has_animation(wanted):
			return
	_set_clip_rate(rate)
	if clip == wanted:
		return
	if not _clip_seeded:
		# The first clip after resume is cut to, not crossfaded: the clip frozen when hidden (a slide, a crouch) is stale, and easing
		# out of it drew a kneeling sprinter with the support hand off the gun (FC real match, first third-person frame).
		_clip_seeded = true
		clip = wanted
		_play_clip(wanted, 0.0)
		return
	if GSHumanoidSideStep.same_stride(clip, wanted) and _current_clip() == clip:
		# The same stride to another side: faded from where it is, as the hips take or give back the turn.
		var at := _clip_position()
		clip = wanted
		_play_clip(wanted, GSHumanoidSideStep.SECONDS)
		_seek_clip(at)
		return
	var from := _stride_fraction()
	var low_from := clip == GSHumanoidClips.SLIDE or clip == GSHumanoidClips.CROUCH or clip == GSHumanoidClips.AIR_TUCK or GSHumanoidSideStep.base(clip) == GSHumanoidClips.CROUCH_WALK
	var low_to := wanted == GSHumanoidClips.SLIDE or wanted == GSHumanoidClips.CROUCH or wanted == GSHumanoidClips.AIR_TUCK or GSHumanoidSideStep.base(wanted) == GSHumanoidClips.CROUCH_WALK
	# Into or out of a crouched or sliding clip: the stance's own time, not a stride's, so the head does not pop up or down.
	var stance := low_from != low_to
	var blend := SLIDE_BLEND if wanted == GSHumanoidClips.SLIDE or clip == GSHumanoidClips.SLIDE else (CROUCH_BLEND if stance else 0.15)
	clip = wanted
	var cross := from >= 0.0 and wanted in STRIDE_CLIPS
	# A stride cut keeps the feet planted but would snap the arms, hands and fingers, and the gun in the hand with them.
	if cross:
		_ease.begin(_skeleton, _cut_bones, HAND_BONE, blend if stance else GSHumanoidBlend.SECONDS)
	var feet := GSHumanoidStride.feet_now(_skeleton, _to_figure()) if cross else PackedVector3Array()
	_play_clip(wanted, 0.0 if cross else blend)
	if cross and not feet.is_empty():
		_seek_clip(GSHumanoidStride.matching_time(_anim.get_animation(wanted), _skeleton, _model, _to_figure(), feet))


## How far through its stride the playing clip's planted foot is, 0 to 1, or -1 when it is not a stride clip. A clip entered at this fraction keeps the foot it stands on travelling with the ground.
func _stride_fraction() -> float:
	if not clip in STRIDE_CLIPS:
		return -1.0
	if _clips != null and GSHumanoidNativeClips.steps():
		return float(_clips.call(&"stride_fraction", clip, _stride_for(clip)))  # perf-lint: allow dynamic_call the native player is reached by name only
	if _current_clip() != clip:
		return -1.0
	var table := _stride_for(clip)
	if table.size() < 2 or table[-1] <= 0.0:
		return -1.0
	var length := _clip_length()
	return GSHumanoidStride.distance_at(table, fposmod(_clip_position(), length) / length) / table[-1]


## Ends a looping or full-body action when the player leaves the spot: a pose is for standing.
func _end_action_if_moved() -> void:
	if action == &"" and not _overlay_loop:
		return
	var still := state == GSPlayerAnimState.IDLE or state == GSPlayerAnimState.CROUCH_IDLE
	if _action_full != &"" and not still:
		stop_action()
	elif _overlay_loop and (downed or state in [GSPlayerAnimState.DEAD, GSPlayerAnimState.SWIM,
			GSPlayerAnimState.CLIMB, GSPlayerAnimState.JUMP, GSPlayerAnimState.FALL, GSPlayerAnimState.RUN]):
		stop_action()


func _start_overlay(which: StringName, rate: float) -> void:
	if _anim == null or not _anim.has_animation(which):
		return
	_overlay_loop = false
	_overlay_stopping = false
	_stop_time = 0.0
	_overlay_blend = BLEND_IN
	action = &""
	overlay = which
	_overlay_time = 0.0
	_overlay_rate = rate
	_overlay_gain = 1.0


## Bends the waist and chest by [member aim_pitch] after the clip and the overlays, so what the arms
## do points up or down with the view; not while down, dead, swimming or climbing, and only on a
## bone the playing clip keys (see [GSHumanoidAim]).
func _apply_aim() -> void:
	var plan: Variant = _aim_plan()
	if plan == null:
		return
	if _pose_n != null:
		_pose_n.call(&"aim", _skeleton, plan, _to_figure(), aim_pitch, -SPRINT_DROP * sprint_blend)
		return
	GSHumanoidAim.apply_plan(_skeleton, plan, _to_figure(), aim_pitch, sprint_blend)


## The plan [method _apply_aim] bends by this frame (flat for GameSpice Sim), or null when it bends nothing.
func _aim_plan() -> Variant:
	if _skeleton == null or (is_zero_approx(aim_pitch) and sprint_blend <= 0.0) or downed:
		return null
	if state == GSPlayerAnimState.DEAD or state == GSPlayerAnimState.SWIM or state == GSPlayerAnimState.CLIMB:
		return null
	return _clip_plan()


## The playing clip's aim plan, kept per animation, whether or not this frame bends by it.
# hot-script: made once an animation, then one lookup; a steady figure's slot keeps it
func _clip_plan() -> Variant:
	var animation := _anim.get_animation(clip)
	if animation == null:
		return null
	var arm := 1 if hold != Hold.NONE else 0
	var plans: Variant = _aim_plans.get(animation)
	if plans == null:
		plans = [null, null]  # perf-lint: allow alloc once an animation
	if plans[arm] == null:
		plans[arm] = GSHumanoidAim.plan(_skeleton, _model, animation, arm == 1)
		if _pose_n != null:
			plans[arm] = _flat_plan(plans[arm])
		_aim_plans[animation] = plans
	return plans[arm]


## [param plan] (index, parent, share, arm flag per bone) as numbers for `GSSimFigurePose.aim`.
static func _flat_plan(plan: Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(plan.size())
	for k in plan.size():
		var v: Variant = plan[k]
		out[k] = (1.0 if v else 0.0) if v is bool else float(v)
	return out


## [method _apply_aim], the legs' turn, [method _apply_carry] and [method _apply_support] as one `GSSimFigurePose.upper` call (the same pose); false leaves them to the four steps:
## without [method GSHumanoidNativeLegs.chains], a native leg or carry, while a stride ease runs between the aim and the legs,
## or while a change of weapon has let the fore-end go.
## Given a [param batch] list, the call is appended there and [method _upper_done] is left to its caller.
func _apply_upper(seen: bool, far: float, up: Vector3, batch: Variant = null) -> bool:
	if _skeleton == null or _pose_n == null or _carry_n == null or legs._n == null or _ease.left > 0.0 \
			or carry.scripted or GSHumanoidNativeCarry.walled(carry) or not GSHumanoidNativeLegs.chains() \
			or (carry.switching or carry.swap >= GSHumanoidCarryPose.FREE_FROM) and carry.explicit and carry.style != null and carry.style.two_handed:
		return false
	if _rig != null and batch is Array and _queue_rig(seen, far, up):
		return true
	var plan: Variant = _aim_plan() if seen else null
	var turn := legs.fused_twist(up)
	var to := _to_figure()
	var held: Array = _NO_ARGS
	if seen and far <= ANIM_FAR:
		held = _carry_args()
	var bones: PackedInt32Array = _no_ints
	var from_carry := 0.0
	var target := Vector3.INF
	var weight := maxf(_support_weight, carry.free_weight())
	if seen and far <= SUPPORT_RANGE and not downed:
		# The carry's frame ends in whether the other hand holds the gun; when it lets go, the hand hangs free.
		var held_frame: PackedFloat64Array = held[2] if not held.is_empty() else _no_floats
		var free := not held_frame.is_empty() and not _game_grip() and held_frame[held_frame.size() - 1] == 0.0
		if free:
			weight = 0.0  # A hand a change of weapon frees took the four steps above: free_hand reads the posed chest.
		elif weight > 0.0:
			target = _support_target()
			from_carry = 1.0 if not held.is_empty() and not _game_grip() else 0.0
		if weight > 0.0 and (from_carry > 0.0 or target.is_finite()):
			bones = _support_packed_for(clip)
	_wrap_w = _wrap_weight() if not bones.is_empty() and not held.is_empty() else 0.0
	var pole := to.basis.inverse() * SUPPORT_POLE
	var aim_plan: Variant = plan if plan != null else _no_floats
	# Written in place: no array is built per tick (a batch still holding last tick's copies it on write).
	_upper_values[0] = aim_pitch
	_upper_values[1] = -SPRINT_DROP * sprint_blend
	_upper_values[2] = legs.twist
	_upper_values[3] = up.x
	_upper_values[4] = up.y
	_upper_values[5] = up.z
	_upper_values[6] = target.x
	_upper_values[7] = target.y
	_upper_values[8] = target.z
	_upper_values[9] = pole.x
	_upper_values[10] = pole.y
	_upper_values[11] = pole.z
	_upper_values[12] = weight
	_upper_values[13] = from_carry
	_st_held = not held.is_empty()
	_st_supported = not bones.is_empty()
	var arm: Variant = held[0] if _st_held else _no_ints
	var keyed: Variant = held[1] if _st_held else _no_bytes
	var frame: Variant = held[2] if _st_held else _no_floats
	var chain: Variant = _support_chain_from(bones[0]) if not bones.is_empty() else _no_ints
	if batch is Array:
		batch.append_array([_pose_n, _skeleton, turn, to, aim_plan, _upper_values, arm, keyed, frame, bones, chain])
	else:
		_upper_done(_pose_n.call(&"upper", _skeleton, turn, to, aim_plan, _upper_values, arm, keyed, frame, bones, chain))
	return true


## [method _apply_upper]'s call answered with the support hand's grip, kept when the figure carries.
func _upper_done(grip: Vector3) -> void:
	if _st_held:
		carry.support_grip = grip
		_close_support()
		carry.ease_fingers(_skeleton, _anim.get_animation(clip))
		if carry.eased and _st_supported:
			_apply_support()
	else:
		carry.ease_fingers_undrawn(_skeleton)


## `GSSimFigureBatch`'s answers for this figure: `upper`'s [param grip], and `hold`'s [param held], the grip after the
## finger ease with whether that moved it.
func _hold_done(grip: Vector3, held: Vector4) -> void:
	if _hold_n == null:
		_upper_done(grip)
		return
	if _st_held:
		carry.support_grip = grip
	if carry._ease != null:
		carry.ease_done(held)
	elif _st_held:
		carry.ease_fingers(_skeleton, _anim.get_animation(clip))
	else:
		carry.ease_fingers_undrawn(_skeleton)
	if _st_held and carry.eased and _st_supported:
		_apply_support()


## [code]gs_humanoid_figure_rig.gd[/code]'s arms in one native call; false for a frame they are not drawn that way.
func _queue_rig(_seen: bool, _far: float, _up: Vector3) -> bool:
	return false


## [method _apply_carry]'s arm as `GSSimFigurePose` arguments ([method GSHumanoidCarryPose.native_args]), or empty.
func _carry_args() -> Array:
	if clip == GSHumanoidClips.DEATH or clip == GSHumanoidClips.SWIM:
		carry.support_grip = Vector3.INF
		return _NO_ARGS
	return carry.native_args(_carry_n, _skeleton, _model, _anim, _to_figure(), _anim.get_animation(clip), _stride_fraction(),
		_carry_pitch(), height / 1.8, _carry_sprint(), _speed, _overlay_weight)


## The view's pitch the carry takes: [member aim_pitch], muzzle lifted by the class's [member GSHumanoidCarry.crouch_lift] scaled by how far the clip folds the chest ([member _fold]: crouch, part in sprint, lowered in slide),
## so a long gun neither follows the folded chest to the floor nor rises overhead with a slide's lean back. On a ladder it fades out under [member climb_carry]
## (a climber looks up the ladder; the gun must not follow). Up, it stops at [member GSHumanoidCarry.pitch_up].
func _carry_pitch() -> float:
	var lift: float = carry.style.crouch_lift if carry.style != null else 0.0
	var look: float = carry.style.limit_pitch(aim_pitch) if carry.style != null else aim_pitch
	return (look if lift <= 0.0 else look + deg_to_rad(lift) * clampf(_fold, -1.0, 1.0)) * (1.0 - _climb)


## The sprint stance's share the carry takes: the sprint blend, or on a ladder the climb carry ([member climb_carry]), the
## high port clear of the rungs.
func _carry_sprint() -> float:
	return maxf(_sprint, _climb)


## Steps [member secondary] over this frame's motion and lays it on the clip pose, faded out from [constant ANIM_NEAR] to
## [constant ANIM_FAR]; before the aim and the carry, so a held gun rides it.
func _apply_secondary(delta: float) -> void:
	# Read by key, not get(): every frame, for every person.
	var velocity: Vector3 = _motion["velocity"] if _motion.has("velocity") else -_st_facing.z.normalized() * _st_speed
	if _motion.has("vertical"):
		velocity.y = float(_motion["vertical"])
	var on_floor := bool(_motion["on_floor"]) if _motion.has("on_floor") else true
	var wall := bool(_motion["wall_running"]) if _motion.has("wall_running") else false
	var active := not (downed or seated or driving or wall) and _action_full == &"" \
		and state != GSPlayerAnimState.DEAD and state != GSPlayerAnimState.SWIM and state != GSPlayerAnimState.CLIMB
	secondary.step(delta, velocity, _st_facing, on_floor, crouch_amount, aim_pitch, hold == Hold.GUN,
		_sprint, active)
	# Faded under the wall run's eased weight as well as its own ease: the wall run's chest lean takes over on the same
	# curve it comes in on, so the two never pull the chest at once and neither pops on or off the wall.
	if _st_seen and _st_far <= ANIM_FAR:
		secondary.apply(_skeleton, _model, _anim.get_animation(clip), _to_figure(), _st_speed,
			(1.0 - smoothstep(ANIM_NEAR, ANIM_FAR, _st_far)) * (1.0 - clampf(wall_run.weight, 0.0, 1.0)))


func _apply_carry() -> void:
	if _skeleton == null or clip == GSHumanoidClips.DEATH or clip == GSHumanoidClips.SWIM:
		carry.support_grip = Vector3.INF
		return
	carry.defer_ease = true
	carry.apply(_skeleton, _model, _anim, _to_figure(), _anim.get_animation(clip), _stride_fraction(), _carry_pitch(),
		height / 1.8, _carry_sprint(), _speed, _overlay_weight, _carry_n)


## Ends a full-body upload that plays once when its clip is over: the clip itself would hold its last frame.
func _count_action(delta: float) -> void:
	if _action_left == INF:
		return
	_action_left -= delta
	if _action_left <= 0.0:
		stop_action()


## Ends the playing action, easing out.
func stop_action() -> void:
	_action_full = &""
	_action_from = -1.0
	_action_left = INF
	if overlay != &"" and _overlay_loop and not _overlay_stopping:
		_overlay_stopping = true
		_stop_time = 0.0
	action = &""


## Undoes last frame's limits and legs in the reverse of the order they were written: the turn limit last, so first.
func _step_restore(batch: Variant) -> void:
	if legs._n != null and _turn_limit._n != null and _stride_limit._n != null and GSHumanoidNativeLegs.restores():
		if batch is Array:
			batch.append(legs._n)
			batch.append(_skeleton)
			batch.append(_turn_limit._n)
			batch.append(_stride_limit._n)
		else:
			legs._n.call(&"restore_with", _skeleton, _turn_limit._n, _stride_limit._n)
		return
	_turn_limit.restore(_skeleton)
	legs.restore(_skeleton)
	_stride_limit.restore(_skeleton)


func _step_close() -> void:
	if _own.mode == GSHumanoidOwnView.LEGS:
		_own.cap_colour = GSHumanoidAssets.waist_colour(look)
	_step_traverse_and_own()
	if _worn != null:
		_worn_step()


## Metres between the ladder rungs the climb pose steps by; 0 leaves the climb to the clip.
var ladder_rung := 0.3
## Metres in front of the figure the rungs are.
var ladder_reach := 0.34
var _traverse: RefCounted
var _traverse_weight := 0.0
var _sling_told := false


## The swim, ladder and emote poses with the gun on the back (native, gs-sim; no pose without it), then the own view over them.
# native-twin: GSSimTraverse.step
func _step_traverse_and_own() -> void:
	var swim := state == GSPlayerAnimState.SWIM
	var climb := state == GSPlayerAnimState.CLIMB and ladder_rung > 0.0
	var slung := _slung()
	if _traverse == null and (swim or climb or slung) and ClassDB.class_exists(&"GSSimTraverse"):
		_traverse = ClassDB.instantiate(&"GSSimTraverse") as RefCounted
		_traverse.set(&"ankle_deg", ankle_deg)  # perf-lint: allow dynamic_call once, when it is made
	if _traverse != null and (_traverse_weight > 0.0 or swim or climb or slung):
		if slung != _sling_told:
			_sling_told = slung
			_traverse.call(&"sling", slung)  # perf-lint: allow dynamic_call only when it changes
		var off := downed or seated or driving or state == GSPlayerAnimState.DEAD or _own.mode != GSHumanoidOwnView.THIRD
		_traverse_weight = _traverse.call(&"step", _skeleton, _hand, _to_figure(), off, swim, climb, _st_delta, _speed,  # perf-lint: allow dynamic_call the native pose is reached by name only
				float(_motion.get("vertical", 0.0)), global_position.y, ladder_rung, ladder_reach)  # perf-lint: allow dynamic_call
	_own.apply(_skeleton, _mesh)


## The worn model in this step's pose. Its own player sees the kit's body in first person: that one can lose its head.
func _worn_step() -> void:
	var whole := first_person == GSHumanoidOwnView.THIRD and not hide_head
	if _worn.visible != whole:
		_worn.visible = whole
	if _mesh != null and _mesh.visible == whole:
		_mesh.visible = not whole
	if whole:
		_worn.follow(_skeleton)


func _step_shut() -> void:
	if _step_slot >= 0:
		_step_native.shut(_step_slot)
	else:
		_grip_stale = false
		_grip_age += 1
	_frame_tf_on = false
	_frame_tf_ok = false


## [method _lower_native]'s call answered: whether the feet's hold still holds. The call pulled the feet in itself when told to.
func _lower_done(holding: bool) -> void:
	if _st_plan & 3 == 2:
		_landing = _landing and holding
	_regrip()
	if _lower_args[12] <= 0.0:
		_feet_follow()


## Whether it stands on a floor: not in the air, on a wall, a ladder, a seat or the ground, nor in a move pose.
func _on_a_floor() -> bool:
	return _skeleton != null and not (downed or seated or driving) and bool(_motion.get("on_floor", true)) \
			and not bool(_motion.get("wall_running", false)) and wall_run.weight <= 0.0 and move_pose.weight <= 0.0 \
			and not state in OFF_FLOOR_STATES


## Whether this step's floor plan is the native list's: only over an upright body, whose model is as built but for its height.
func _plans_natively() -> bool:
	return _step_plans and legs._n != null and _swim_pitch + _prop_pitch == 0.0 and _own_back == 0.0 \
			and GSHumanoidNativeSteps.plans() and GSHumanoidNativeLegs.lowers()


## Stands the drawn body on the floor its origin is drawn inside ([member floor_mask]). Whatever the clip: a body interpolated across a riser is often drawn mid-hop (its drawn state is in the air) while its sim stands on the tread.
## Raised at once, never eased: an eased rise is a body sunk into the step it just climbed. Not seated, swimming, climbing or dead.
func _lift_body() -> void:
	var at := global_position if is_inside_tree() else Vector3.INF
	if _model == null:
		_lift_at = at
		return
	var allowed := _skeleton != null and not (seated or driving) and not state in NO_LIFT_STATES
	# Unmoved, with the same mask, reach and state: the floor under it is the one already found (the world is
	# taken as still under a still body, as between drawn frames), so no ray is cast again.
	if at == _lift_at and at.is_finite() and allowed == _lift_allowed and floor_mask == _lift_mask \
			and floor_reach == _lift_reach:
		return
	_lift_at = at
	_lift_allowed = allowed
	_lift_mask = floor_mask
	_lift_reach = floor_reach
	var lift := legs.floor_lift(self, floor_mask, floor_reach) if allowed else 0.0
	if lift != floor_lift:
		floor_lift = lift
		_model.transform = _model_transform()
		_frame_tf_ok = false


## What `GSSimFigureSteps.lower_plan` takes after [member _lower_args]: [method GSHumanoidFigure._floor_plan]'s state, in its order.
func _plan_row(seen: bool, delta: float, lift_before: float) -> void:
	var p := _plan_args
	p[0] = _plan_bits(seen, delta)
	p[1] = lift_before
	p[2] = height
	p[3] = run_flight_floor_m
	p[4] = _flight_drop
	p[5] = foot_hold_reach
	p[6] = FOOT_HOLD_SETTLE
	p[7] = FOOT_STEP_LIFT
	p[8] = foot_land_plant
	p[9] = foot_step_off


## The plan's six bits, and this step's floor kept for the next one's.
func _plan_bits(seen: bool, delta: float) -> int:
	var on_floor := _on_a_floor()
	var bits := ((1 if seen and on_floor else 0) | (2 if state in STRIDE_STATES and clip in STRIDE_CLIPS else 0)
			| (4 if is_inside_tree() else 0) | (8 if _on_floor_before else 0) | (16 if _landing else 0)
			| (32 if seen and run_flight_floor_m > 0.0 and state == GSPlayerAnimState.RUN else 0))
	if delta > 0.0:
		_on_floor_before = on_floor
	return bits


## Leaves the short row `GSSimFigureSteps.lower_told` takes for a body off the walls; the settings behind it go over only after one
## changed. False (an older library): [method _plan_row] fills the long one.
func _told_row(seen: bool, delta: float, lift_before: float, rate: float, arm_rate: float) -> bool:
	if not GSHumanoidNativeSteps.tells():
		return false
	if _lower_tune and not _tell_limits():
		return false
	var t := _told_args
	t[0] = _plan_bits(seen, delta) | (64 if seen else 0) | (128 if _air_legs else 0)
	t[1] = delta
	t[2] = floor_lift
	t[3] = lift_before
	t[4] = _flight_drop
	t[5] = rate
	t[6] = arm_rate
	# Read by [method _lower_done]: the native lower already drew the shoes on the legs, so the script must not again.
	_lower_args[12] = 1.0 if seen and _limit_args[9] > 0.0 else 0.0
	return true


# hot-script: runs only on the frame after a setting changed
## Hands the body's floor settings to the native list. False: the list refused them.
func _tell_limits() -> bool:
	var l := _limit_args
	l[0] = height
	l[1] = run_flight_floor_m
	l[2] = foot_hold_reach
	l[3] = FOOT_HOLD_SETTLE
	l[4] = FOOT_STEP_LIFT
	l[5] = foot_land_plant
	l[6] = foot_step_off
	l[7] = FOOT_HOLD_HEIGHT
	l[8] = FOOT_HOLD_RELEASE
	l[9] = 1.0 if GSHumanoidNativeLegs.follows_feet() else 0.0
	if not _step_native.limits_body(_step_slot, l):
		return false
	_lower_tune = false
	return true


## A planned lower answered: the plan's bits, 8 while the feet's hold holds and 16 while a landing goes on (below 0:
## nothing was posed), and how far the body is drawn lowered.
func _plan_done(answer: int, drop: float) -> void:
	_st_plan = maxi(answer, 0) & 7
	if answer >= 0:
		_landing = answer & 16 != 0
	if drop != _flight_drop:
		_flight_drop = drop
		_frame_tf_ok = false
	_lower_done(answer >= 0 and answer & 8 != 0)


## The shoes on the legs as the step left them drawn, on both lower paths ([method GSHumanoidLegs.feet_on_legs]). Not
## under a wall run: its feet are on the wall by design, and pulling them in popped a shin 12.3 degrees as the run eased
## off (people_selftest "wall run (right wall)", limit 12).
func _feet_follow() -> void:
	if _st_seen and wall_run.weight <= 0.0:
		legs.feet_on_legs(_skeleton)


## The arm limit holds the support arm back from the gun: a cut between clips turns the solved arm with the clip's own roll (climb's raised arms, 40 degrees in a frame; sprint, crouch, slide, or the first frame after `resume`),
## and held back the hand sits well off the fore-end. So the hand goes back on the grip and the limit turns on from there.
## In a wall run it goes back every frame (the library moves the grip with the gun); without it only as the run eases out.
func _regrip() -> void:
	if not _st_seen or _st_far > SUPPORT_RANGE:
		return
	var blend := 1.0 if wall_run.rides_grip or _climb > 0.0 else 1.0 - clampf(wall_run.weight, 0.0, 1.0)
	if blend <= 0.0 or _reach_weight() <= 0.0 or not (_turn_limit.turned() or wall_run.rides_grip and wall_run.weight > 0.0):
		return
	_regrip_blend = blend
	_apply_support()
	_regrip_blend = 1.0
	_turn_limit.drawn_as(_skeleton)


func _skeleton_up() -> Vector3:
	return (_to_figure().basis.inverse() * Vector3.UP).normalized()


func _apply_crawl_feet(speed: float, dt: float) -> void:
	if not downed and _crawl.weight == 0.0 and _crawl.at.is_empty():
		return
	var id := StringName(downed_clips.get(&"crawl", GSHumanoidClips.CRAWL))
	_crawl.step(self, _skeleton, downed and not propped and clip == id and _current_clip() == id, speed, dt)


# hot-script: a few compares and one sign flip on a row GSSimPoseBlend already made
## [param row] with its bone count negated when a gun was held but its hold was not solved: the body was off every camera or far, or
## is the player's own, with no gun model to reach for. [method _apply_record] solves the hold when it draws the row.
func _mark_unheld(row: PackedFloat32Array) -> PackedFloat32Array:
	if hold != Hold.GUN or row.is_empty() or downed or clip == GSHumanoidClips.DEATH:
		return row
	if first_person != GSHumanoidOwnView.THIRD or not (_st_seen and _st_far <= minf(ANIM_FAR, SUPPORT_RANGE)):
		row[0] = -row[0]
	return row


# hot-script: kill replay only; the blend it wraps runs in GSSimPoseBlend
## Draws the blend of two rows, then the gun's hold when either was marked by [method _mark_unheld]. Every bone was just written,
## so the solve starts from the row and does not add up.
func _apply_record(a: PackedFloat32Array, b: PackedFloat32Array, alpha: float) -> bool:
	# Turned positive in place for the blend and back after, so a replayed frame builds no array.
	var a_unheld := not a.is_empty() and a[0] < 0.0
	if a_unheld:
		a[0] = -a[0]
	var b_unheld := not b.is_empty() and b[0] < 0.0
	if b_unheld:
		b[0] = -b[0]
	var drawn := GSHumanoidPoseRecord.apply(_skeleton, _model, a, b, alpha)
	if a_unheld:
		a[0] = -a[0]
	if b_unheld:
		b[0] = -b[0]
	if drawn and (a_unheld or b_unheld) and clip != GSHumanoidClips.DEATH:
		_solve_unheld()
	return drawn


# hot-script: kill replay only, for rows recorded unsolved; calls the figure's own carry and support solves
## Both hands on the gun at full weight, whatever the live body does by now: it may have died or let go since the row was
## recorded, and its eased-out weights would leave one arm hanging. The live state is put back after.
func _solve_unheld() -> void:
	var was_support := _support_weight
	var was_carry := carry.weight
	var was_regrip := _regrip_blend
	var was_downed := downed
	_support_weight = 1.0
	carry.weight = 1.0
	_regrip_blend = 1.0
	downed = false
	# The player's own first-person body stands collapsed between steps: nothing to solve on.
	_own.unshrink(_skeleton, true)
	_apply_carry()
	_apply_support()
	_own.reshrink(_skeleton)
	_support_weight = was_support
	carry.weight = was_carry
	_regrip_blend = was_regrip
	downed = was_downed
