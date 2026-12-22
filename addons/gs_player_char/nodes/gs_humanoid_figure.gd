class_name GSHumanoidFigure
extends "gs_humanoid_figure_body.gd"

## One of the family's people, drawn: a skinned body from `people/` wearing a [GSHumanoidLook]'s colours, playing
## [GSHumanoidClips] from how it moves, holding a weapon, and handing its skeleton to [GSPlayerRagdoll] on death.
## Client side only. The upper body is written over the locomotion pose after the clip (LOD rates in docs/people.md).

## The frame, from the figure's own `_process` or the tree's ticker ([member central_tick]).
func _tick(delta: float) -> void:
	if not auto_animate or delta <= 0.0:
		if global_position != _lift_at and _lifts_between_steps():
			_lift_body()
		return
	# Measured over at least AUTO_WINDOW, not frame to frame: a body carried in physics ticks or snapshots stands still on the frames between, and a per-frame measure flips the clip
	# (and pays its crossfade and stride match) several times a tick. A stop shows after AUTO_HOLD seconds without a move.
	var at := global_position
	var stepped := at != _auto_seen
	_auto_since += delta
	_auto_still += delta
	_auto_pending += delta
	if _auto_last == Vector3.INF:
		_auto_last = at
		_auto_seen = at
		_auto_since = 0.0
		_auto_still = 0.0
		_auto_velocity = Vector3.ZERO
	elif stepped:
		_auto_seen = at
		_auto_still = 0.0
		if _auto_since >= AUTO_WINDOW:
			_auto_velocity = (at - _auto_last) / _auto_since
			_auto_last = at
			_auto_since = 0.0
	elif _auto_still > AUTO_HOLD:
		_auto_velocity = Vector3.ZERO
		_auto_last = at
		_auto_since = 0.0
	# Posed when the body steps, so each drawn place has its own pose and none is drawn twice; a body standing
	# between steps keeps the last pose (the skeleton untouched, so the engine skips the skin too) for at most
	# AUTO_POSE_GAP. A body moved every frame is posed every frame.
	if not stepped and _auto_pending < AUTO_POSE_GAP * AUTO_POSE_DUE:
		return
	var step := _auto_pending
	_auto_pending = 0.0
	var moved := _auto_velocity
	# Written into the figure's own copy, never the caller's set_motion Dictionary; copied once per
	# set_motion instead of per frame.
	if not is_same(_motion, _auto_motion):
		_auto_motion.clear()
		_auto_motion.merge(_motion)
		_motion = _auto_motion
	_motion["vertical"] = moved.y
	_motion["on_floor"] = absf(moved.y) < 1.5
	var ground := Vector2(moved.x, moved.z).length()
	if auto_smooth_time > 0.0:
		ground = lerpf(_speed, ground, 1.0 - exp(-step / auto_smooth_time))
	animate(ground, step)


# The registered body's mesh for a camera [param distance] away.
func _pick_detail(distance: float) -> void:
	var level := 0
	for far in GSHumanoidAssets.lod_distances:
		if distance > far and level + 1 < _details.size():
			level += 1
	# Swapped on a change of level only: a figure that replaced its own mesh (the view arms' stripped copy) keeps it near.
	if level != _detail:
		_detail = level
		_mesh.mesh = _details[level]


## The look changed colours only: a new material, no rebuild.
func recolour(p_look: GSHumanoidLook) -> void:
	if p_look == null:
		return
	if look == null or p_look.body != look.body or _mesh == null:
		build(p_look, height)
		return
	look = p_look
	_mesh.material_override = material_for(look)


## Puts the figure where its player is drawn, facing [param yaw_radians] at ground [param speed],
## and advances the animation by the time since the last call.
func pose(at: Vector3, yaw_radians: float, speed: float) -> void:
	global_position = at
	rotation = Vector3(0.0, yaw_radians, 0.0)
	animate(speed, frame_delta())


## Game seconds since the last call (0 on a second call in a frame), clamped to 0.1. Game time,
## not wall clock, or a slowed or recorded frame skates the feet.
func frame_delta() -> float:
	var now := Engine.get_process_frames()
	var frames := 0 if _posed_frame < 0 else now - _posed_frame
	_posed_frame = now
	var step := get_process_delta_time() if is_inside_tree() else 0.0
	return clampf(step * frames, 0.0, 0.1)


## Advances the animation by [param delta] at ground [param speed]. [method pose] calls it; a suite or a contact sheet calls it to step time exactly.
func animate(speed: float, delta: float) -> void:
	_frame_tf_on = true  # [method _to_figure] cannot change within a step: read once.
	if _step_open(speed, delta):
		_step_restore(null)
		_step_upper(null)
		_step_lower(null)
		_step_close()
	_step_shut()


# [method animate] in stages for [GSHumanoidFigureBatch] (one native call a stage for all): given a
# [param batch] list a stage appends its call's arguments, given null it calls; the `_st_` fields carry over.

## The step up to its first bone work: the state machine, the clip wanted and the legs' motion; false when nothing is posed.
func _step_open(speed: float, p_delta: float) -> bool:
	return _step_count(speed, p_delta) and _step_due()


## One step counted against [member anim_step]: false when it is a skipped one, else its time is owed to [method _step_due].
func _step_count(speed: float, delta: float) -> bool:
	_speed = speed
	_st_speed = speed
	if _anim != null and _skip_frame(delta):
		return false
	_owed += delta
	return true


func _step_due() -> bool:
	var delta := _owed
	_owed = 0.0
	return _step_go(delta, _step_seen, _step_distance)


## [method _step_due] over [param delta] seconds, seen or not from [param far] metres.
func _step_go(delta: float, seen: bool, far: float) -> bool:
	_st_delta = delta
	_st_seen = seen or _anim == null
	_st_far = far if _anim != null else 0.0
	if _mind != null:
		var at := global_transform if is_inside_tree() else transform
		return _mind_done(_mind.call(&"step", _motion, at, delta, _st_speed, _mind_told()), 0, at.basis)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	_step_state(delta, _st_speed)
	if _anim == null:
		return false
	_st_facing = global_basis if is_inside_tree() else basis
	legs.update(_st_facing, _motion.get("velocity", Vector3.ZERO), delta)  # perf-lint: allow dynamic_call a Dictionary read
	_st_wanted = _clip_for(state, _st_speed)
	if overlay != &"":
		_overlay_time += delta * _overlay_rate
		if _overlay_stopping:
			_stop_time += delta
	_st_up = _skeleton_up()
	return true


## [method _step_go]'s other half with the native mind: what it decided, from entry [param i] of [param out], read back for
## the stages that pose the figure ([param facing] is the figure's own), and the carry and arms eased by it.
func _mind_done(out: PackedFloat64Array, i: int, facing: Basis) -> bool:
	var delta := _st_delta
	var bits := int(out[i + GSHumanoidNativeMind.Out.BITS])
	state = GSHumanoidNativeMind.STATES[int(out[i])]
	crouch_amount = out[i + GSHumanoidNativeMind.Out.CROUCH]
	_fold = out[i + GSHumanoidNativeMind.Out.FOLD]
	_sprint = out[i + GSHumanoidNativeMind.Out.SPRINT]
	_climb = out[i + GSHumanoidNativeMind.Out.CLIMB]
	_support_weight = out[i + GSHumanoidNativeMind.Out.SUPPORT]
	_sprint_clip = bits & GSHumanoidNativeMind.OUT_SPRINT_CLIP != 0
	if bits & GSHumanoidNativeMind.OUT_STOP != 0:
		stop_action()
	carry.step(delta, bits & GSHumanoidNativeMind.OUT_CARRYING != 0)
	_tell_sprint()
	var standing := bits & GSHumanoidNativeMind.OUT_STANDING != 0
	arms.fist_to = 1.0 if hold == Hold.MELEE and standing else 0.0
	if not standing:
		arms.charge = -1.0
	arms.step(delta, bits & GSHumanoidNativeMind.OUT_PUMPING != 0, _speed, _stride_fraction() if _anim != null else -1.0)
	if _anim == null:
		return false
	_st_facing = facing
	legs.twist = out[i + GSHumanoidNativeMind.Out.TWIST]
	legs.along_speed = out[i + GSHumanoidNativeMind.Out.ALONG]
	legs.backward = bits & GSHumanoidNativeMind.OUT_BACKWARD != 0
	var which := int(out[i + GSHumanoidNativeMind.Out.CLIP])
	var named: StringName
	if which >= 0:
		named = GSHumanoidNativeMind.CLIPS[which]
	elif which == GSHumanoidNativeMind.CLIP_ACTION:
		named = _action_full
	else:
		named = downed_clips[&"propped" if which == GSHumanoidNativeMind.CLIP_PROPPED else &"crawl"]
	_st_wanted = _want(named, out[i + GSHumanoidNativeMind.Out.RATE])
	if overlay != &"":
		_overlay_time += delta * _overlay_rate
		if _overlay_stopping:
			_stop_time += delta
	_st_up = _skeleton_up()
	return true


## The clip and its rate, stepped now or, given a [param group] list, queued for one `GSSimClipBatch` call ([method _clip_done]).
func _step_clip(group: Variant) -> void:
	_st_clipped = true
	_play(_st_wanted[0], _st_wanted[1])
	var speed := legs.along_speed if _motion.has("velocity") else _st_speed
	if _clips != null and GSHumanoidNativeClips.steps():
		_set_clip_detail(_st_far > ANIM_FAR)
		if group != null:
			var args := _stride_args(speed, _st_delta)  # perf-lint: allow alloc the native call's argument row
			var calls: Array = group  # perf-lint: allow untyped_array the batch's flat call list
			calls.append_array([_clips, clip, args[0], args[1], args[2], args[3], args[4], args[5]])  # perf-lint: allow alloc the native call row
			return
		_stride_step(speed, _st_delta)
	else:
		var matched := _matched_rate(speed, _st_delta)
		if not is_nan(matched):
			_set_clip_rate(matched)
		_set_clip_detail(_st_far > ANIM_FAR)
		_advance_clip(_st_delta)


## The matched rate [param matched] that `GSSimClipBatch` returned for this figure's queued clip step.
func _clip_done(matched: float) -> void:
	_stride_done(matched)


## The overlays, then the upper body: [method _apply_upper], else the aim, legs, carry and support one by one.
func _step_upper(batch: Variant) -> void:
	var delta := _st_delta
	if not _st_clipped:
		_step_clip(null)
	_st_clipped = false
	_apply_overlays()
	_apply_secondary(delta)
	if _apply_upper(_st_seen, _st_far, _st_up, batch):
		return
	if _st_seen:
		_apply_aim()
	_ease.step(_skeleton, delta)
	legs.apply(_skeleton, _st_up)
	if _st_seen and _st_far <= ANIM_FAR:
		_apply_carry()
	if _st_seen and _st_far <= SUPPORT_RANGE:
		_apply_support()
	if _st_seen and _st_far <= ANIM_FAR:
		carry.ease_due(_skeleton, _anim.get_animation(clip))
		# The ease turned the spine and gun arm under the solved support hand: solve it again on the eased gun.
		if carry.eased and _st_far <= SUPPORT_RANGE:
			_apply_support()


## The arms, swim and crawl, then the legs after the upper body: [method _lower_native], else wall, floor, turn limit and resettle.
func _step_lower(batch: Variant) -> void:
	var seen := _st_seen
	var delta := _st_delta
	if seen and _st_far <= ANIM_FAR and hold != Hold.GUN:
		arms.apply(_skeleton, _model, _anim.get_animation(clip), _to_figure())
		arms.close_hands(_skeleton, _model, _anim)
	_apply_swim(delta)
	_apply_crawl_feet(_st_speed, delta)  # After the body's tilt: a plant is a world point.
	# Then the legs' own pose turns no faster than they are drawn before the foot hold reads it: the hold then pins a foot where it
	# is drawn, not where a clip raced at the matched rate would put it. Held back after the hold, a planted foot skates.
	var wall_up := _st_facing.y.normalized()
	var on_wall := wall_run.step(_motion, delta, is_inside_tree())  # Eased, not flipped: a flip pops legs and arm.
	if seen and _st_far <= ANIM_FAR and on_wall > 0.0:
		wall_run.apply(_skeleton, _model, _anim.get_animation(clip), _to_figure(), hold == Hold.NONE, hold != Hold.GUN)
	# The air clips are drawn as posed: their foot controls are keyed on the end of each leg ([method GSHumanoidPoseMath._feet_on_legs]),
	# and a knee held back from the take-off's tuck (about 1100 degrees a second) left the shoe half a shin off it (FC GPU probe).
	# Not while the wall run is still eased in: its run clip gives way to the fall clip the frame the run ends, and the limit let
	# go with it drew the arms as posed, the support hand 0.37 m across in one frame (game-fatal-contact, headless_figure_fit).
	var rate := deg_to_rad(limb_turn_rate) if seen and (on_wall > 0.0 or not clip in AIR_CLIPS) else 0.0
	# Off the floor the legs are drawn as posed even while the stride's clip still plays (a take-off's first frames): see
	# [member air_legs_free]: neither the stride limit nor the turn limit holds them. On a library whose fused lower cannot free
	# both ([method GSHumanoidNativeLegs.frees_air_stride]) the whole limit is off, fused or not, so both native paths pose alike.
	_air_legs = air_legs_free and seen and on_wall <= 0.0 and not (downed or seated or driving) \
			and "on_floor" in _motion and not bool(_motion["on_floor"]) \
			and not ("wall_running" in _motion and bool(_motion["wall_running"])) \
			and state != GSPlayerAnimState.SWIM and state != GSPlayerAnimState.CLIMB
	# The script path too with the library there: it frees legs only through [method GSHumanoidNativeLegs.frees_legs], so on an older
	# library it held back what the native figure drew free (people parity check 0.2 apart at a take-off).
	if _air_legs and (_turn_limit._n != null or GSHumanoidNativeLegs.available()) and not GSHumanoidNativeLegs.frees_air_stride():
		rate = 0.0
	# On the pose as drawn: a floor IK let go on landing turns no faster than a clip.
	var striking := overlay in STRIKE_CLIPS or arms.release_at < 1.0
	var arm_rate := deg_to_rad(strike_turn_rate) if striking else (deg_to_rad(arm_turn_rate) if arm_turn_rate > 0.0 and seen else -1.0)
	# Read off the clip's pose before either path below steps the legs, so both lower the body alike.
	_flight_gap = legs.lowest_ankle(_skeleton, _model.transform * _skel_to_model, _floor_ankles) + _flight_drop - floor_lift \
			if seen and run_flight_floor_m > 0.0 and state == GSPlayerAnimState.RUN else INF
	if _lower_native(seen, delta, on_wall, wall_up, rate, arm_rate, batch):
		return
	# A stride limit held in the air kept the knee back from the take-off's tuck: the FC shoe 0.68 shins off its leg.
	legs.on_wall_then_step(_skeleton, wall_run.wall, wall_up, on_wall, _stride_limit, 0.0 if _air_legs else rate, delta)
	var planted := _apply_floor(seen, delta)
	# A foot stepping off its hold is the floor IK's: its leg is not held back from it (the native lower decides the same).
	_turn_limit.free_legs = _floor_did == 2 or _air_legs
	_turn_limit.step(_skeleton, rate, delta, arm_rate)
	# A leg held back can carry its ankle under the floor again; the lift only lifts. A held foot stays where drawn down to.
	if planted and _turn_limit.turned():
		legs.resettle(_skeleton, global_transform * _model.transform * _skel_to_model)
		legs.on_floor(_skeleton, _model.transform * _skel_to_model, _floor_ankles, floor_lift)
		# The next step turns from the lifted legs, the pose drawn, not from the step's.
		_turn_limit.drawn_as(_skeleton)
	_regrip()
	_feet_follow()


## Clips drawn without the limb turn limit.
const AIR_CLIPS: Array[StringName] = [GSHumanoidClips.JUMP, GSHumanoidClips.FALL, GSHumanoidClips.LAND]


## Counts this frame against [member anim_step] and, when it is not a drawn one, carries its time and returns true.
func _skip_frame(p_delta: float) -> bool:
	# The figure is drawn less often far from the camera or out of view. A skipped frame only carries its time: state, carry, legs
	# and clip are worked out on the next drawn one over all of it, and no bone is written (a write redoes global poses and skin).
	_frame += 1
	var was_step := anim_step
	if at_eye:
		anim_step = 1
		GSHumanoidFrames.last_distance = 0.0
		GSHumanoidFrames.last_seen = is_visible_in_tree()
	else:
		anim_step = GSHumanoidFrames.step_for_distance(self, _mesh)
	_step_distance = GSHumanoidFrames.last_distance
	_step_seen = GSHumanoidFrames.last_seen
	if not _details.is_empty():
		_pick_detail(GSHumanoidFrames.last_distance)
	if GSHumanoidFrames.skips(_frame, anim_step, was_step, _drawn):
		_owed = minf(_owed + p_delta, LAZY_OWED_MAX) if anim_step == LAZY_STEP else _owed + p_delta
		# The drawn origin still moves between drawn frames: the body follows the floor under it.
		if not is_inside_tree() or (global_position != _lift_at and _lifts_between_steps()):
			_lift_body()
		return true
	_drawn = true
	return false


## Advances the state machine, the sprint and support blends, the carry and the arms by [param delta].
func _step_state(delta: float, speed: float) -> void:
	_machine.land_stride_speed = land_stride_speed
	state = _machine.advance(_motion, delta, speed)
	_ease_stance(delta)
	_end_action_if_moved()
	var carry_sprint := sprinting if _motion.has("sprinting") else state == GSPlayerAnimState.RUN
	var port := carry_sprint or _gun_at_wall(delta)
	var sprint_to := 1.0 if port and hold == Hold.GUN and not downed else 0.0
	_sprint = move_toward(_sprint, sprint_to, delta / SPRINT_SECONDS)
	var standing := not (downed or seated or driving) and _action_full == &"" and state != GSPlayerAnimState.DEAD
	# Carried on a ladder too, at the climb port: switched off there, the climb clip's raised arms held the gun straight up.
	var climb_to := 1.0 if state == GSPlayerAnimState.CLIMB and hold == Hold.GUN and not downed else 0.0
	_climb = move_toward(_climb, climb_to, delta / CLIMB_CARRY_SECONDS)
	carry.step(delta, hold == Hold.GUN and standing and state != GSPlayerAnimState.SWIM)
	var grip := support_point.is_finite() or carry.support_grip.is_finite()
	var support_to := 1.0 if grip and hold == Hold.GUN and not downed else 0.0
	_support_weight = move_toward(_support_weight, support_to, delta / 0.15)
	if not _blends_seeded:
		# A figure that appears already running with a gun is not seen raising it: its first frame is the held stance, not the
		# ready pose the blends ease out of; the support hand below is the same, else the clip's splayed arm shows (the judge's frame-0 flung arm).
		_blends_seeded = true
		_sprint = sprint_to
		_climb = climb_to
		_ease_stance(INF)
	_tell_sprint()
	if not _support_seeded and hold == Hold.GUN and not downed and (support_to > 0.0 or (carry.explicit and carry.style != null and carry.style.two_handed)):
		# The carry's own support point is known only once it has been drawn, so a two-handed class is taken as gripping from the first frame.
		# Held at full until the grip is known, so the weight does not decay in the frames before it arrives.
		_support_seeded = support_to > 0.0
		_support_weight = 1.0
	# A blade carried at a run pumps tucked arms too, not the empty-handed clip's wide swing (FC knife judge D7).
	var pumping := ((carry_sprint and _motion.has("sprinting")) or (hold == Hold.MELEE and state == GSPlayerAnimState.RUN)) and hold != Hold.GUN and standing and overlay == &"" \
		and (state == GSPlayerAnimState.RUN or state == GSPlayerAnimState.WALK or wall_run.weight > 0.0)
	arms.fist_to = 1.0 if hold == Hold.MELEE and standing else 0.0
	if downed or not standing:
		arms.charge = -1.0
	arms.step(delta, pumping, _speed, _stride_fraction() if _anim != null else -1.0)


## The physics space the wall probe casts into, taken once on entering the tree (a cold path) so the 8 Hz probe does no lookup.
func _enter_tree() -> void:
	_wall_space = get_world_3d().direct_space_state
	if _mind != null:
		_mind.call(&"set_space", _wall_space)


func _exit_tree() -> void:
	_wall_space = null
	if _mind != null:
		_mind.call(&"set_space", null)


## Whether a wall, pillar or crate is within a gun's length ahead of the chest, so the carry rides at the high port (the sprint stance) clear of it.
## Two rays (chest and hip) at about 8 Hz, only for a figure holding a gun in the tree; the answer holds between casts.
func _gun_at_wall(delta: float) -> bool:
	if wall_reach <= 0.0 or hold != Hold.GUN or not is_inside_tree() or downed or floor_mask == 0:
		_wall_hit = false
		return false
	_wall_wait -= delta
	if _wall_wait > 0.0:
		return _wall_hit
	_wall_wait = WALL_PROBE_SECONDS
	if _wall_space == null:
		return false
	_wall_query.collision_mask = floor_mask
	var size := height / 1.8
	var ahead := -global_basis.z.slide(Vector3.UP).normalized() * wall_reach * size
	_wall_hit = false
	for h: float in WALL_PROBE_HEIGHTS:
		var from := global_position + Vector3(0.0, h * size, 0.0)
		_wall_query.from = from
		_wall_query.to = from + ahead
		if not _wall_space.intersect_ray(_wall_query).is_empty():
			_wall_hit = true
			return true
	## The muzzle rides a little off the facing (ready_turn), so a pillar or door frame at its side is hit without being dead ahead.
	var chest := global_position + Vector3(0.0, WALL_PROBE_HEIGHTS[0] * size, 0.0)
	_wall_query.from = chest
	for yaw: float in WALL_PROBE_SIDE_YAWS:
		_wall_query.to = chest + ahead.rotated(Vector3.UP, yaw)
		if not _wall_space.intersect_ray(_wall_query).is_empty():
			_wall_hit = true
			break
	return _wall_hit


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


## Keeps a standing body's drawn feet out of the floor its origin stands on ([method GSHumanoidLegs.on_floor]):
## a clip's stride can carry an ankle under it; first the body is stood on the floor under its origin ([member floor_mask]).
## Not in the air, on a wall, a ladder, a seat or the ground.
## Stands the body on the floor and lifts drawn ankles out of it; returns whether the feet were kept out of the floor.
## With [param delta] (a clip step), a stride's planted feet are first held where they came down ([member foot_hold_reach]).
func _apply_floor(feet: bool = true, delta: float = 0.0) -> bool:
	var plan := _floor_plan(feet, delta)
	_floor_did = plan & 3
	match plan & 3:
		1:
			var to_figure := _model.transform * _skel_to_model
			legs.hold_feet(_skeleton, global_transform * to_figure, to_figure, _floor_ankles, FOOT_HOLD_HEIGHT, FOOT_HOLD_SETTLE,
				foot_hold_reach, FOOT_HOLD_RELEASE, delta)
		2:
			var to_figure := _model.transform * _skel_to_model
			legs.step_off(_skeleton, global_transform * to_figure, to_figure, _floor_ankles, FOOT_HOLD_HEIGHT,
				foot_land_plant if _landing else foot_step_off, FOOT_STEP_LIFT, delta)
			_landing = _landing and legs.holding()
		3:
			legs.let_go()
	if plan & 4:
		legs.on_floor(_skeleton, _model.transform * _skel_to_model, _floor_ankles, floor_lift)
	return plan & 4 != 0


## Lowers a running body through its clip's flight phase so its lower foot is never more than [member run_flight_floor_m] (at 1.8 m) above the floor: the
## kit run clip has both feet up to 0.21 m off the floor for half of each stride, which reads as a figure gliding over the ground. Eased at
## [constant RUN_FLIGHT_DROP_MPS] (a body dropped in one frame jerks the held gun), only in [constant GSPlayerAnimState.RUN] on the floor; 0 turns it off.
## At most [constant RUN_FLIGHT_DROP_MAX_M]: the whole 0.13 m drop sank the hips below the stance's every flight phase, a runner bobbing
## down into a squat where a real one is highest (FC real match, 2026-12-16: hip 0.39 m in flight against 0.52 m at stance).
func _drop_flight(grounded: bool, delta: float) -> void:
	var size := height / 1.8
	var wanted := clampf(_flight_gap - run_flight_floor_m * size, 0.0, RUN_FLIGHT_DROP_MAX_M * size) \
			if grounded and is_finite(_flight_gap) else 0.0
	var drop := move_toward(_flight_drop, wanted, RUN_FLIGHT_DROP_MPS * size * delta)
	if drop != _flight_drop:
		_flight_drop = drop
		_model.transform = _model_transform()
		_frame_tf_ok = false


## [method _apply_floor]'s decisions and their state, posing nothing: the body is stood on the floor first, then bits 0 and 1
## say what the feet's hold does (1 holds them, 2 steps them off, 3 lets go, 0 nothing) and bit 2 that the feet are on the floor.
func _floor_plan(feet: bool, delta: float) -> int:
	_lift_body()
	var on_floor := _skeleton != null and not (downed or seated or driving) and bool(_motion.get("on_floor", true)) \
		and not bool(_motion.get("wall_running", false)) and wall_run.weight <= 0.0 and not state in OFF_FLOOR_STATES
	var grounded := feet and on_floor
	# A landing out of the air plants the feet where they came down (the next clip's stance is not where the air clip's feet are).
	if delta > 0.0 and grounded and not _on_floor_before and foot_land_plant > 0.0 and foot_hold_reach > 0.0 \
			and not (state in STRIDE_STATES and clip in STRIDE_CLIPS) and is_inside_tree():
		legs.arm()
		_landing = true
	var plan := 4 if grounded else 0
	if delta > 0.0:
		_drop_flight(grounded, delta)
		_on_floor_before = on_floor
		if grounded and foot_hold_reach > 0.0 and state in STRIDE_STATES and clip in STRIDE_CLIPS and is_inside_tree():
			_landing = false
			plan |= 1
		elif grounded and foot_hold_reach > 0.0 and (foot_land_plant if _landing else foot_step_off) > 0.0 and legs.holding() and is_inside_tree():
			plan |= 2
		else:
			_landing = false
			plan |= 3
	return plan


## The step's legs after the upper body ([method GSHumanoidLegs.on_wall_then_step], [method _apply_floor], the turn limit and the
## resettle) as one GameSpice Sim call when [method GSHumanoidNativeLegs.lowers] (queued on [param batch] when given); false, posing
## nothing, when it cannot.
func _lower_native(seen: bool, delta: float, weight: float, up: Vector3, rate: float, arm_rate: float, batch: Variant = null) -> bool:
	if _skeleton == null or _model == null or legs._n == null or _turn_limit._n == null or _stride_limit._n == null \
			or not GSHumanoidNativeLegs.lowers():
		return false
	# The wall in skeleton space before the body is lifted, as the separate calls read it.
	var wall: Plane = wall_run.wall
	legs.wall_weight = clampf(weight, 0.0, 1.0)
	var on := legs.wall_weight > 0.0 and wall.normal != Vector3.ZERO
	var to_skel := _skeleton.global_transform.affine_inverse() if on else Transform3D.IDENTITY
	var plan := _floor_plan(seen, delta)
	var to_figure := _model.transform * _skel_to_model
	var a := _lower_args
	a[0] = legs.wall_weight if on else 0.0
	a[1] = rate
	a[2] = delta
	a[3] = plan & 3
	a[4] = 1.0 if plan & 4 else 0.0
	a[5] = FOOT_HOLD_HEIGHT
	a[6] = FOOT_HOLD_SETTLE if plan & 3 == 1 else (foot_land_plant if _landing else foot_step_off)
	a[7] = foot_hold_reach if plan & 3 == 1 else FOOT_STEP_LIFT
	a[8] = FOOT_HOLD_RELEASE
	a[9] = floor_lift
	a[10] = arm_rate
	a[11] = 1.0 if _air_legs else 0.0
	_st_plan = plan
	var wall_at := to_skel * wall
	var up_at := (to_skel.basis * up).normalized()
	var to_world := global_transform * to_figure
	if batch is Array:
		batch.append_array([legs._n, _skeleton, wall_at, up_at, _turn_limit._n, _stride_limit._n, to_world, to_figure, _floor_ankles, a])
	else:
		_lower_done(legs._n.call(&"lower", _skeleton, wall_at, up_at, _turn_limit._n, _stride_limit._n, to_world, to_figure, _floor_ankles, a))
	return true


## Everything else about how the player moves, as [method GSPlayerAnimState.advance] reads it, plus `downed`,
## `wall_running`, `sliding`, `velocity` (world; turns the legs), `wall` (a world [Plane]), `seated`
## ([method seat_height]), `driving` and `aim` (radians, up positive; left out, it stays).
func set_motion(motion: Dictionary) -> void:
	_motion = motion
	sprinting = bool(motion.get("sprinting", false))
	downed = bool(motion.get("downed", false))
	propped = downed and bool(motion.get("propped", false))
	seated = bool(motion.get("seated", false))
	driving = bool(motion.get("driving", false))
	if motion.has("aim"):
		aim(float(motion["aim"]))


## Where the player looks, up or down, in radians (up positive; `deg_to_rad` a controller's
## `state.pitch`). Drawn on the next [method animate]: waist and chest bend by it, held to
## [constant AIM_LIMIT].
func aim(pitch_radians: float) -> void:
	aim_pitch = clampf(pitch_radians, -AIM_LIMIT, AIM_LIMIT) if is_finite(pitch_radians) else 0.0
	_view_pitch = pitch_radians if is_finite(pitch_radians) else 0.0


## How high above the feet the hips are when sitting, in metres at this figure's height: a game
## puts the figure's origin this far under the seat.
func seat_height() -> float:
	var base: float = GSHumanoidAssets.sit_height()
	if _skeleton == null or base <= 0.0:
		return height * 0.25
	return base * height / maxf(GSHumanoidFrames.measure(_mesh, _model), 0.01)


## What the hand holds: [enum Hold].
func set_hold(kind: int) -> void:
	hold = kind


## A melee swing over whatever the legs are doing: [constant GSHumanoidClips.SLASH] by default,
## [constant GSHumanoidClips.STAB] or [constant GSHumanoidClips.PUNCH] for empty hands.
func swing(which: StringName = &"") -> void:
	if which == &"":
		which = GSHumanoidClips.PUNCH if hold == Hold.NONE else GSHumanoidClips.SLASH
	_start_overlay(which, 1.4)



## The knife throw's meter as the game reports it (0 to 1 while winding up, below 0 when not): the throwing arm
## cocks back over the head and the chest turns with it, further the fuller the meter.
func set_throw_charge(fraction: float) -> void:
	arms.charge = fraction if is_finite(fraction) else -1.0


## The throw itself: the arm whips forward from wherever the windup had it, and the chest turns through.
func throw_release() -> void:
	arms.charge = -1.0
	arms.release()


## A hit: the kit's flinch on the upper body, pushed past its authored pose so a third-person view reads it.
func flinch() -> void:
	_start_overlay(GSHumanoidClips.HIT, 1.0)
	_overlay_gain = FLINCH_GAIN
	secondary.hit()


## A gesture over the upper body: wave, yes, no.
func emote(which: StringName) -> void:
	_start_overlay(which, 1.0)


## Plays the avatar action [param id] that began [param elapsed] seconds ago, so a late joiner lands
## in step. Upper body over the legs, except [constant GSHumanoidActions.FULL_BODY] ids. A looping
## action holds until [method stop_action] or the player moves. False when the body has no clip.
func play_action(id: StringName, loop: bool = false, elapsed: float = 0.0) -> bool:
	var wanted := GSHumanoidActions.clip_name(id)
	if _anim == null or not _anim.has_animation(wanted):
		return false
	stop_action()
	if GSHumanoidActions.is_full_body(id):
		action = id
		_action_full = wanted
		return true
	var length := _anim.get_animation(wanted).length
	if not loop and elapsed >= length:
		return true
	_start_overlay(wanted, 1.0)
	action = id
	_overlay_loop = loop
	_overlay_blend = ACTION_BLEND_IN
	_overlay_time = maxf(elapsed, 0.0)
	return true


## Adds the uploaded action [param id] from [param scene] (a built GLB) so [method play_action] can
## play it; the library is shared by every figure of the body. Success is false when already there.
func add_action_scene(id: StringName, scene: Node, clip: String, loop: bool = false) -> GSResult:
	if _anim == null or _skeleton == null or not _anim.has_animation(GSHumanoidClips.IDLE):
		return GSResult.fail(GSError.CODE_STATE, "this figure has no skinned body to play a clip on")
	var wanted := GSHumanoidActions.clip_name(id)
	if _anim.has_animation(wanted):
		return GSResult.success(false)
	var prefix := GSHumanoidClips._skeleton_prefix(_anim.get_animation(GSHumanoidClips.IDLE))
	var made := GSHumanoidActions.from_upload(scene, clip, _skeleton, prefix, loop)
	if not made.ok:
		return made
	var err := _anim.get_animation_library(&"").add_animation(wanted, made.value)
	if err != OK:
		return GSResult.failure(GSError.from_engine(err, "adding an uploaded action"))
	return GSResult.success(true)


## The node a held weapon hangs from: "right_hand" or "hand" ([constant HAND_BONE]), turned so its
## -Z is the way the figure faces holding a gun, +Y up, at metre scale. "head_top", "crest" or
## "hat" is the crown of the head, upright, following the head bone (hidden by [member hide_head]).
func attachment(point: StringName) -> Node3D:
	if HEAD_MOUNTS.has(point):
		return _crown_mount()
	if point != &"right_hand" and point != &"hand":
		return null
	if _hand != null and is_instance_valid(_hand):
		return _hand
	_hand = _bone_mount("Hand", HAND_BONE, Vector3(0.26, height * 0.62, -0.34))
	if _hand.get_parent() != self:
		# The weapon follows the figure's height like the grips do (a 1.4 m body keeps a 1.8 m body's rifle in proportion).
		_hand.transform = GSHumanoidFrames.hand_frame(_skeleton, _anim, _model, _to_figure()) * Transform3D(Basis.from_scale(Vector3.ONE * held_scale * height / 1.8), Vector3.ZERO)
	return _hand


func _crown_mount() -> Node3D:
	if _crown != null and is_instance_valid(_crown):
		return _crown
	_crown = _bone_mount("Crown", HEAD_BONE, Vector3(0.0, height, 0.0))
	if _crown.get_parent() != self:
		_crown.transform = GSHumanoidFrames.crown_local(_skeleton, _to_figure(), height)
	return _crown


## A node under a bone attachment, or under the figure at [param fallback] when there is no such bone.
func _bone_mount(node_name: String, bone_name: String, fallback: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	if _skeleton == null or _skeleton.find_bone(bone_name) < 0:
		node.position = fallback
		add_child(node)
		return node
	var bone := BoneAttachment3D.new()
	bone.name = node_name + "Bone"
	bone.bone_name = bone_name
	_skeleton.add_child(bone)
	bone.add_child(node)
	return node


## The drawn model, for [GSPlayerRagdoll] (it finds the skeleton and the skinned mesh under it).
func body_node() -> Node3D:
	return _model


func skeleton() -> Skeleton3D:
	return _skeleton


func mesh() -> MeshInstance3D:
	return _mesh


## The pose as drawn now, for a replay (overlays, aim and swim tilt included); [method pose_apply]
## puts it back. See [GSHumanoidPoseRecord] for the layout.
func pose_record() -> PackedFloat32Array:
	return GSHumanoidPoseRecord.record(_skeleton, _model)


## Draws the pose between two [method pose_record]s, [param alpha] of the way to [param b]. False
## (and nothing changed) when either is from another skeleton.
func pose_apply(a: PackedFloat32Array, b: PackedFloat32Array, alpha: float) -> bool:
	if not GSHumanoidPoseRecord.apply(_skeleton, _model, a, b, alpha):
		return false
	# Two recorded rows apart the blend can carry a foot under the floor; every leg bone was just written, so the lift does not add up.
	_apply_floor()
	return true


## Shows or hides the body (the local player's own, in first person). The hand stays where it
## is: a weapon model hung there hides with it.
func set_drawn(on: bool) -> void:
	if _model != null:
		_model.visible = on


func describe() -> Dictionary:
	return {
		"art": from_art,
		"body": String(look.body) if look != null else "",
		"look": look.to_dict() if look != null else {},
		"state": String(state),
		"clip": String(clip),
		"overlay": String(overlay),
		"aim": snappedf(rad_to_deg(aim_pitch), 0.1),
		"seated": seated,
		"driving": driving,
		"hold": hold,
		"carry": carry.describe(),
		"arms": arms.describe(),
		"secondary": secondary.describe(),
		"downed": downed,
		"anim_step": anim_step,
		"visible": visible,
	}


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
	if source == null or weight <= 0.0:
		_overlay_last.clear()
		return
	var pairs: PackedInt32Array = _overlay_tracks.get(source, PackedInt32Array())
	if not _overlay_tracks.has(source):
		for bone: String in _upper:
			var track := source.find_track(_upper_paths[bone], Animation.TYPE_ROTATION_3D)
			if track >= 0:
				pairs.append_array([_upper[bone], track])
		_overlay_tracks[source] = pairs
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
			# Also no more than a 4th of it a frame: a frame that lasts longer than it is sampled at (a capture running slow)
			# must not let a window of four frames turn the bone past the gate.
			var most := minf(deg_to_rad(SWING_POP_DEG) * maxf(_st_delta, 0.0) / SWING_POP_SPAN, deg_to_rad(SWING_POP_DEG) / 4.0)
			if angle > most and angle > 0.0:
				target = last.slerp(target, most / angle)
		_overlay_last[slot] = target
	_skeleton.set_bone_pose_rotation(index, target)
