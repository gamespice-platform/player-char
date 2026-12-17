extends "gs_humanoid_figure_state.gd"

## [GSHumanoidFigure]'s clip choice, overlays, aim, support hand and swim lean, split out to keep each file small.

## Shared empties handed to the native calls, so none is built per tick (read only).
const _NO_ARGS: Array = []
static var _no_ints := PackedInt32Array()
static var _no_bytes := PackedByteArray()
static var _no_floats := PackedFloat64Array()
static var _no_table := PackedFloat32Array()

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


func _stride_for(clip_id: StringName) -> PackedFloat32Array:
	if not _strides.has(clip_id):
		_strides[clip_id] = GSHumanoidStride.table_for(_anim.get_animation(clip_id), _skeleton, _model, _to_figure())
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
	var from := _stride_fraction()
	var low_from := clip == GSHumanoidClips.SLIDE or clip == GSHumanoidClips.CROUCH or clip == GSHumanoidClips.CROUCH_WALK
	var low_to := wanted == GSHumanoidClips.SLIDE or wanted == GSHumanoidClips.CROUCH or wanted == GSHumanoidClips.CROUCH_WALK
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
	var animation := _anim.get_animation(clip)
	if animation == null:
		return null
	var arm := 1 if hold != Hold.NONE else 0
	var plans: Variant = _aim_plans.get(animation)
	if plans == null:
		plans = [null, null]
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


## Where the support hand goes: the weapon's foregrip, [constant Vector3.INF] when the gun is held with one
## hand or none. In world space; called every frame by the held weapon, since it moves with the gun. Kept in
## skeleton space ([member _support_local]): the body moves before the next arm IK, and a world point left the
## hand where the gun was a frame earlier (0.1 m behind the fore-end at a 5.7 m/s run).
func set_support_grip(point: Vector3) -> void:
	support_point = point
	_grip_age = 0
	_support_local = _skeleton.global_transform.affine_inverse() * point \
		if point.is_finite() and _skeleton != null and _skeleton.is_inside_tree() else Vector3.INF


## The weapon model's own fore-end node for the support hand, with [param offset] in its space; null for none. Read at
## the arm IK every frame, from the gun hand's pose this frame when the node hangs off a [BoneAttachment3D] of this
## skeleton (a point handed over in world space was read off last frame's gun, and pulled short of the gun when a
## game judged it out of reach: FC's fc_swat ran with the hand 0.24 m off the AK's fore-end). Without the node, or
## while it is hidden, the hand goes to [member support_point] as before.
func set_support_node(node: Node3D, offset: Vector3 = Vector3.ZERO) -> void:
	support_node = node
	support_node_offset = offset


## [member support_node]'s point in skeleton space as drawn this frame; INF when there is none or it is hidden.
func _support_node_local() -> Vector3:
	if _skeleton == null or not is_instance_valid(support_node) or not support_node.is_visible_in_tree():
		return Vector3.INF
	var rel := Transform3D.IDENTITY
	var walk: Node = support_node
	while walk != null and walk != _skeleton:
		if walk is BoneAttachment3D:
			var bone := (walk as BoneAttachment3D).bone_idx
			if bone >= 0 and walk.get_parent() == _skeleton:
				return _skeleton.get_bone_global_pose(bone) * rel * support_node_offset
			break
		rel = (walk as Node3D).transform * rel if walk is Node3D else rel
		walk = walk.get_parent()
	return _skeleton.global_transform.affine_inverse() * (support_node.global_transform * support_node_offset)


## Two-bone IK on the left arm toward [member support_point], blended by the support weight, after the clip,
## the overlays and the aim so it lands on the gun wherever they put it. Only on bones the clip keys (a bone no
## track writes keeps last frame's pose, and the turn would add up).
func _apply_support() -> void:
	if _skeleton == null or downed:
		return
	var weight := maxf(_support_weight, carry.free_weight()) * _regrip_blend
	var target := _support_target() if weight > 0.0 else Vector3.INF
	if not target.is_finite() and not _handed():
		weight = carry.free_weight()
		target = carry.free_hand(_skeleton, _to_figure(), height / 1.8) if weight > 0.0 else Vector3.INF
	if not target.is_finite():
		return
	var bones := _support_bones_for(clip)
	if bones.is_empty():
		return
	var chain := _support_chain(bones)
	if _pose_n != null:
		_pose_n.call(&"support", _skeleton, PackedInt32Array(bones), chain, target,
			_to_figure().basis.inverse() * SUPPORT_POLE, weight)
		_wrap_w = _wrap_weight()
		_reach_support(_reach_weight())
		_wrap_support()
		return
	GSHumanoidIk.two_bone_under(_skeleton, bones, GSHumanoidIk.chain_pose(_skeleton, chain), target,
		_to_figure().basis.inverse() * SUPPORT_POLE, weight)
	_wrap_w = _wrap_weight()
	_reach_support(_reach_weight())
	_wrap_support()


## A foregrip the straightened support arm falls short of: the forearm and hand lengthen (at most [constant REACH_STRETCH])
## so the wrist lands on it, a long gun's fore-end being past a short arm's reach. Set from the rest offsets each tick
## (the clip does not key them), so it never builds up, and put back to rest when the grip is not held.
func _reach_support(weight: float) -> void:
	var bones := _support_bones_for(clip)
	if bones.size() < 3:
		return
	var links := _reach_links_for(bones)
	var rest: float = _reach_rest[bones[0]]
	var k := 1.0
	if weight > 0.0 and rest > 0.01:
		var shoulder := GSHumanoidIk.global_pose(_skeleton, bones[0]).origin
		var want := _support_target().distance_to(shoulder)
		if want > rest:
			k = 1.0 + (minf(want / rest, REACH_STRETCH) - 1.0) * clampf(weight, 0.0, 1.0)
	if k == 1.0 and not _reached:
		return
	_reached = k != 1.0
	for link in links:
		_skeleton.set_bone_pose_position(link, _skeleton.get_bone_rest(link).origin * k)


## The bones below the upper arm down to the one the IK aims, cached per arm with their summed rest offsets
## in [member _reach_rest].
func _reach_links_for(bones: Array[int]) -> PackedInt32Array:
	var cached: Variant = _reach_links.get(bones[0])
	if cached != null:
		return cached
	var links := PackedInt32Array()
	var at := bones[2]
	var rest := 0.0
	while at >= 0 and at != bones[0]:
		links.append(at)
		rest += _skeleton.get_bone_rest(at).origin.length()
		at = _skeleton.get_bone_parent(at)
	_reach_links[bones[0]] = links
	_reach_rest[bones[0]] = rest
	return links


## How far the support arm stretches toward its grip this tick ([method _reach_support]): a two-handed gun's foregrip, the
## game's or the carry's own fore-end, never the free hand. On the game's foregrip only, a sprint's port arms left the
## carry's own fore-end 0.1 m past the straightened arm, the hand beside the gun.
func _reach_weight() -> float:
	if downed or carry.style == null or not carry.style.two_handed:
		return 0.0
	if not support_point.is_finite() and not carry.support_grip.is_finite():
		return 0.0
	return clampf(_support_weight, 0.0, 1.0) * clampf(carry.weight, 0.0, 1.0) * (1.0 - clampf(carry.reload, 0.0, 1.0)) \
		* (1.0 - clampf(carry.swap, 0.0, 1.0))


## How far the support hand is closed round a held gun this tick: on a gun's own foregrip only (not the carry's
## guess, the free hand or the reload path), with the support and carry weights.
func _wrap_weight() -> float:
	if not support_point.is_finite() or downed or carry.style == null or not carry.style.two_handed:
		return 0.0
	return clampf(_support_weight, 0.0, 1.0) * clampf(carry.weight, 0.0, 1.0) * (1.0 - clampf(carry.reload, 0.0, 1.0)) \
		* (1.0 - clampf(carry.swap, 0.0, 1.0))


## The support hand rolled palm up under the fore-end and its fingers closed round it ([member _wrap]), after the IK.
func _wrap_support() -> void:
	if _wrap_w <= 0.0:
		return
	var up := _skeleton.global_basis.inverse() * Vector3.UP
	_wrap.apply(_skeleton, _model, _anim, GSHumanoidCarryPose.GRIP_CLIP, up, _wrap_w)
	# The middle of the palm on the fore-end, not the wrist: the arm solved again with the wrist back by the palm's
	# offset, then rolled and closed again (the curl is already there; the roll moves a little with the new elbow).
	# Back from the grip, not from where the first solve left the wrist: at full stretch (a run's swung chest) that wrist
	# was short of the grip already, and the palm's offset pulled it a further 0.08 m off (FC headless_figure_fit).
	var bones := _support_bones_for(clip)
	var seat := _wrap.seat(_skeleton, PALM_SEAT) if bones.size() >= 3 else Vector3.ZERO
	var grip := _support_target()
	if seat.length_squared() < 1e-8 or not grip.is_finite():
		return
	# Out of reach even stretched (a run's swung chest), the first solve's straight arm at the grip already puts the palm
	# nearest it; pulled back by the seat, the palm fell 0.083 m short of the fore-end (FC headless_figure_carry).
	var shoulder := GSHumanoidIk.global_pose(_skeleton, bones[0]).origin
	var elbow := GSHumanoidIk.global_pose(_skeleton, bones[1]).origin
	var wrist := GSHumanoidIk.global_pose(_skeleton, bones[2]).origin
	if (grip - seat).distance_to(shoulder) >= shoulder.distance_to(elbow) + elbow.distance_to(wrist) - 0.002:
		return
	GSHumanoidIk.two_bone_under(_skeleton, bones, GSHumanoidIk.chain_pose(_skeleton, _support_chain(bones)), grip - seat,
		_to_figure().basis.inverse() * SUPPORT_POLE, _wrap_w)
	_wrap.apply(_skeleton, _model, _anim, GSHumanoidCarryPose.GRIP_CLIP, up, _wrap_w)


## Where the support hand goes in skeleton space: the held weapon's foregrip as handed over, else the carry's.
func _support_target() -> Vector3:
	if not _handed():
		return carry.support_grip
	if support_node != null and carry.reload <= 0.0:
		var on_node := _support_node_local()
		if on_node.is_finite():
			return on_node
	return _support_local if _support_local.is_finite() else _skeleton.global_transform.affine_inverse() * support_point


## Whether a foregrip handed over is the one to hold. The first frame after [method resume] it was read off the gun as frozen
## when hidden (a crouch, a slide), so the carry's own grip, solved from this frame's gun hand, is held instead.
func _handed() -> bool:
	return support_point.is_finite() and not _grip_stale and _grip_age <= GRIP_FRESH_STEPS


## The bones from the root down to the support arm's parent, cached per arm.
func _support_chain(bones: Array[int]) -> PackedInt32Array:
	return _support_chain_from(bones[0])


## [method _support_chain] by the support arm's upper-arm bone.
func _support_chain_from(first: int) -> PackedInt32Array:
	var chain: Variant = _support_chains.get(first)
	if chain == null:
		chain = GSHumanoidIk.chain_to(_skeleton, _skeleton.get_bone_parent(first))
		_support_chains[first] = chain
	return chain


## [method _apply_aim], the legs' turn, [method _apply_carry] and [method _apply_support] as one `GSSimFigurePose.upper`
## call (the same pose), with what each works out handed over; false leaves them to the four steps: without
## [method GSHumanoidNativeLegs.chains], a native leg or carry, or while a stride ease runs between the aim and the legs.
## Given a [param batch] list, the call is appended there and [method _upper_done] is left to its caller.
func _apply_upper(seen: bool, far: float, up: Vector3, batch: Variant = null) -> bool:
	if _skeleton == null or _pose_n == null or _carry_n == null or legs._n == null or _ease.left > 0.0 \
			or carry.wall_pull > 0.0 or not GSHumanoidNativeLegs.chains():
		return false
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
		var free := not held_frame.is_empty() and not _handed() and held_frame[held_frame.size() - 1] == 0.0
		if free:
			weight = carry.free_weight()
			target = carry.free_hand(_skeleton, to, height / 1.8) if weight > 0.0 else Vector3.INF
		elif weight > 0.0:
			target = _support_target()
			from_carry = 1.0 if not held.is_empty() and not _handed() else 0.0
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
		_reach_support(_reach_weight())
		_wrap_support()
		carry.ease_fingers(_skeleton, _anim.get_animation(clip))
		if carry.eased and _st_supported:
			_apply_support()
	else:
		carry.ease_fingers_undrawn(_skeleton)


## [method _apply_carry]'s arm as `GSSimFigurePose` arguments ([method GSHumanoidCarryPose.native_args]), or empty.
func _carry_args() -> Array:
	if clip == GSHumanoidClips.DEATH or clip == GSHumanoidClips.SWIM:
		carry.support_grip = Vector3.INF
		return _NO_ARGS
	return carry.native_args(_carry_n, _skeleton, _model, _anim, _to_figure(), _anim.get_animation(clip), _stride_fraction(),
		_carry_pitch(), height / 1.8, _carry_sprint(), _speed, _overlay_weight)


## The view's pitch the carry takes: [member aim_pitch] with the muzzle lifted by the class's [member GSHumanoidCarry.crouch_lift]
## scaled by how far the clip folds the chest ([member _fold]: crouched, part of it in the sprint clip, lowered in a slide), aiming or
## not, so a long gun does not follow the folded chest to the floor, nor rise overhead with a slide's lean back.
## On a ladder the view's pitch fades out under [member climb_carry]: a climber looks up the ladder, and the gun must not follow. Up, it stops at [member GSHumanoidCarry.pitch_up].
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


## The support arm's bone indices if [param clip_id] keys them (a bone no track writes keeps last frame's pose), else empty; cached per clip.
func _support_bones_for(clip_id: StringName) -> Array[int]:
	if _support_cache.has(clip_id):
		return _support_cache[clip_id]
	var bones := GSHumanoidIk.keyed_bones(_skeleton, _model, _anim.get_animation(clip_id), SUPPORT_BONES)
	_support_cache[clip_id] = bones
	return bones


## [method _support_bones_for] packed for `GSSimFigurePose.upper`, cached per clip.
func _support_packed_for(clip_id: StringName) -> PackedInt32Array:
	var packed: Variant = _support_packed.get(clip_id)
	if packed == null:
		packed = PackedInt32Array(_support_bones_for(clip_id))
		_support_packed[clip_id] = packed
	return packed


## Swimming lays the whole body forward, about the hips, and eases back out of it. The swim clip
## is drawn upright ([method GSHumanoidClips._swimming]); this is what makes it horizontal.
func _apply_swim(delta: float) -> void:
	if _model == null:
		return
	var wanted := SWIM_LEAN if state == GSPlayerAnimState.SWIM and not downed else 0.0
	var before := _swim_pitch + _prop_pitch + _slide_lift + _own_back
	var sliding := state != GSPlayerAnimState.SWIM and clip == GSHumanoidClips.SLIDE
	_slide_lift = move_toward(_slide_lift, SLIDE_LIFT * height / 1.8 if sliding else 0.0, delta * 0.6)
	_swim_pitch = move_toward(_swim_pitch, wanted, delta * 3.0)
	_prop_pitch = move_toward(_prop_pitch, -PROP_LEAN if downed and propped else 0.0, delta * 3.0)
	_own_back = _own.back_for(_view_pitch) * height / 1.8
	var total := _swim_pitch + _prop_pitch
	if is_equal_approx(before, total + _slide_lift + _own_back) and total == 0.0 and _slide_lift == 0.0 and _own_back == 0.0:
		return
	_model.transform = _model_transform()
	_frame_tf_ok = false


## The model under the figure: laid forward or back about the hips, raised by a slide and onto the floor, set back for its own view.
func _model_transform() -> Transform3D:
	var hips := Vector3(0.0, height * 0.55, 0.0)
	var tilt := Transform3D(Basis(Vector3.RIGHT, -(_swim_pitch + _prop_pitch)), Vector3.ZERO)
	var about := Transform3D(Basis.IDENTITY, hips) * tilt * Transform3D(Basis.IDENTITY, -hips)
	return Transform3D(Basis.IDENTITY, Vector3(0.0, _slide_lift + floor_lift - _flight_drop, _own_back)) * about * Transform3D(_model_basis, _model_origin)


## Ends the playing action, easing out.
func stop_action() -> void:
	_action_full = &""
	if overlay != &"" and _overlay_loop and not _overlay_stopping:
		_overlay_stopping = true
		_stop_time = 0.0
	action = &""


## Skeleton space to the figure's frame: the skeleton's own transform under the model, then the
## model's turn and scale.
func _to_figure() -> Transform3D:
	if _frame_tf_ok:
		return _frame_tf
	var skel_to_model := _model.global_transform.affine_inverse() * _skeleton.global_transform if _model.is_inside_tree() and absf(_model.global_basis.determinant()) > 1e-9 else Transform3D.IDENTITY
	var out := Transform3D(_model_basis, _model_origin) * skel_to_model
	if _frame_tf_on:
		_frame_tf = out
		_frame_tf_ok = true
	return out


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
	_own.cap_colour = GSHumanoidAssets.waist_colour(look)
	_own.apply(_skeleton, _mesh)


func _step_shut() -> void:
	_grip_stale = false
	_grip_age += 1
	_frame_tf_on = false
	_frame_tf_ok = false


## [method _lower_native]'s call answered: whether the feet's hold still holds.
func _lower_done(holding: bool) -> void:
	if _st_plan & 3 == 2:
		_landing = _landing and holding
	_regrip()
	_feet_follow()


## The shoes on the legs as the step left them drawn, on both lower paths ([method GSHumanoidLegs.feet_on_legs]). Not
## under a wall run: its feet are on the wall by design, and pulling them in popped a shin 12.3 degrees as the run eased
## off (people_selftest "wall run (right wall)", limit 12).
func _feet_follow() -> void:
	if _st_seen and wall_run.weight <= 0.0:
		legs.feet_on_legs(_skeleton)


## The arm limit held the support arm back from the gun it grips: the gun is carried smoothly, but a cut between clips
## turns the solved arm with the clip's own roll (the climb clip's raised arms, 40 degrees in a frame), and held back the
## hand sat 0.16 m off the fore-end. The hand goes back on the grip and the limit turns on from there. The same cut on the
## ground (into or out of a sprint, a crouch or a slide, and the first frame after `resume`) left the hand 0.4 to 0.9 m off
## the Rail Rifle's fore-end in game-fatal-contact's real match. In a wall run the hand returns only as far as the run has
## eased out (`1 - wall_run.weight`): a snap made it jump 0.29 to 0.37 m in a frame.
func _regrip() -> void:
	var blend := 1.0 - clampf(wall_run.weight, 0.0, 1.0) if _climb <= 0.0 else 1.0
	if blend <= 0.0 or not _st_seen or _st_far > SUPPORT_RANGE or _reach_weight() <= 0.0 or not _turn_limit.turned():
		return
	_regrip_blend = blend
	_apply_support()
	_regrip_blend = 1.0
	_turn_limit.drawn_as(_skeleton)


func _skeleton_up() -> Vector3:
	return (_to_figure().basis.inverse() * Vector3.UP).normalized()


func _apply_crawl_feet(speed: float, dt: float) -> void:
	var id := StringName(downed_clips.get(&"crawl", GSHumanoidClips.CRAWL))
	_crawl.step(self, _skeleton, downed and not propped and clip == id and _current_clip() == id, speed, dt)
