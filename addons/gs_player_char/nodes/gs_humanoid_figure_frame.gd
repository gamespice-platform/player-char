class_name GSHumanoidFigureFrame
extends RefCounted
## A settled figure's whole step (mind, clip, overlay, sway, arms and legs) as one row of `GSSimFigureSteps.frames`: armed after a
## step the script took, then drawn there until something the row does not carry changes. A figure that is not [method plain],
## or whose script overrides one of the hooks [member GSHumanoidFigureRig._frame_hooks] lists, keeps the staged passes.

const ArmPose := preload("gs_humanoid_arm_pose.gd")
const ROW := 17
const OUT := 28
## The first of the mind's answers, the clip's matched rate, the rig's answer and the lower's, in a figure's answer.
const MIND := 1
const RATE := 16
const RIG := 17
const TWIST := 23
const YAW := 24
const PLAN := 25
const DROP := 26
const TURNED := 27
const DONE := 2.0
const MINDED := 1.0
const STATES: Array[StringName] = [GSPlayerAnimState.IDLE, GSPlayerAnimState.WALK, GSPlayerAnimState.RUN,
	GSPlayerAnimState.CROUCH_IDLE, GSPlayerAnimState.CROUCH_WALK]


## Whether nothing the row leaves out is going on: an action, a strike, a blend, a move pose, a crawl.
static func plain(f: GSHumanoidFigure) -> bool:
	if not f._frame_hooks or f.hold != GSHumanoidFigure.Hold.GUN or f.downed or f.seated or f.driving or f.propped:
		return false
	if not f.state in STATES or f._action_full != &"" or f.action != &"" or (f._ease.left > 0.0 and not _eased(f)):
		return false
	if f.overlay != &"" and (f.overlay != GSHumanoidClips.HIT or f._overlay_loop or not GSHumanoidNativeSteps.overs()):
		return false
	if f._anim == null or f._clips == null or f._rig == null or f._skeleton == null or f._overlay_n == null or f.secondary._native == null:
		return false
	if f.wall_run.weight > 0.0 or f.move_pose.kind != &"" or f._own.mode != GSHumanoidOwnView.THIRD or f._own.hide_head:
		return false
	if f._traverse_weight > 0.0 or f._crawl.weight != 0.0 or not f._crawl.at.is_empty() or f._lower_tune:
		return false
	return _arms_plain(f) and _told(f)


## Whether the carry and the arms do nothing but hold the gun: reloading or at a wall too, but not once a switch has let the fore-end go.
static func _arms_plain(f: GSHumanoidFigure) -> bool:
	var c := f.carry
	if c.scripted or GSHumanoidNativeCarry.walled(c):
		return false
	# Asked before the step moves the swap on: a change under way may cross FREE_FROM inside it.
	if (c.switching or c.swap >= GSHumanoidCarryPose.FREE_FROM) and c.explicit and c.style != null and c.style.two_handed:
		return false
	var a := f.arms
	return not (a.release_at < 1.0 or a.charge >= 0.0 or a._hold_left > 0.0)


## Whether the slot keeps all the staged passes would tell it.
static func _told(f: GSHumanoidFigure) -> bool:
	if not f._holds or not f._plans_natively() or not GSHumanoidNativeSteps.tells() or not GSHumanoidNativeMind.tucks \
			or not GSHumanoidNativeClips.steps():
		return false
	# The step's own mind may raise the carry's weight, so a near gun's arm must be told even while the weight is still nothing.
	var near := f._st_seen and f._st_far <= GSHumanoidFigure.ANIM_FAR
	return f._is_told(near) and (f._told_arm or not near)


# hot-script: once each time a figure settles into a clip, not per frame
## Arms [param f] from the script's own last step, when the clip it plays is the one its mind asked for.
static func arm(steps: RefCounted, f: GSHumanoidFigure) -> void:
	var base := GSHumanoidSideStep.base(f.clip)
	var which := GSHumanoidNativeMind.CLIPS.find(base)
	if which < 0 or f._st_wanted.is_empty() or f.clip != f._st_wanted[0]:
		return
	var side := 0.0
	if base != f.clip:
		side = 1.0 if GSHumanoidSideStep.LEFT[base] == f.clip else -1.0
	var sides := 0
	if f._anim.has_animation(GSHumanoidSideStep.LEFT.get(base, &"")):
		sides |= 1
	if f._anim.has_animation(GSHumanoidSideStep.RIGHT.get(base, &"")):
		sides |= 2
	var held: Animation = null
	if not String(f.clip).ends_with("_gun"):
		held = f._idle_gun
		if held == null or not f._overlay_tracks.has(held):
			return
	var sway := f.secondary
	if not sway._tuned:
		sway._tune()
	var animation := f._anim.get_animation(f.clip)
	if not sway._keyed.has(animation):
		sway._keyed[animation] = GSHumanoidSecondary._keyed_of(f._skeleton, f._model, animation)
	var bones: PackedInt32Array = sway._keyed[animation]
	var stride := f.state in GSHumanoidFigure.STRIDE_STATES and f.clip in GSHumanoidFigure.STRIDE_CLIPS
	var table: PackedFloat32Array = f._stride_for(f.clip) if stride else f._no_table
	var up := f._st_up
	var turn := deg_to_rad(GSHumanoidFigure.SWING_POP_DEG)
	var plan := 1 | (2 if stride else 0) | (4 if f.is_inside_tree() else 0) \
			| (32 if f.run_flight_floor_m > 0.0 and f.state == GSPlayerAnimState.RUN else 0)
	var numbers := PackedFloat64Array([GSHumanoidNativeMind.STATES.find(f.state), which, side, sides,
		GSHumanoidFigure.ANIM_NEAR, GSHumanoidFigure.ANIM_FAR, GSHumanoidFigure.SUPPORT_RANGE, f.stride_max_rate, f.stride_rate_span,
		deg_to_rad(f.limb_turn_rate) if f.limb_turn_rate > 0.0 else 0.0, f._leg_turns.get(f.clip, 0.0),
		deg_to_rad(f.arm_turn_rate) if f.arm_turn_rate > 0.0 else -1.0,
		-1.0 if f._overlay_loop else turn / GSHumanoidFigure.SWING_POP_SPAN, turn / 4.0, f._overlay_gain, up.x, up.y, up.z, plan])
	f._frame_source = held != null
	f._frame_gain = f._overlay_gain
	f._frame_up = up
	f._frame_clips = f._clips
	f._frame_rates = _rates(f)
	f._frame_span = f.stride_rate_span
	f._frame_armed = steps.call(&"frame_arm", f._step_slot, f._clips, f.clip, table, f._overlay_n,
			held.get_instance_id() if held != null else 0, sway._native, bones, numbers)
	if f._frame_armed:
		_arm_more(steps, f)


# native-twin: GSSimFigureSteps.frame_ease
## Hands an armed figure's ease to the step, and its parts to the crowd's step when they are the addon's own.
static func _arm_more(steps: RefCounted, f: GSHumanoidFigure) -> void:
	if _eased(f):
		steps.call(&"frame_ease", f._step_slot, f._ease)
	if f._crowd_hooks and GSHumanoidNativeSteps.crowds() and _stock(f):
		steps.call(&"frame_crowd", f._step_slot, [f.carry, f.arms, f.legs, f.secondary, f.wall_run, f.move_pose], f.state,
				f._stride_for(f.clip) if f.clip in GSHumanoidFigure.STRIDE_CLIPS else f._no_table)


# hot-script: hook asks whether a game put its own blend in
## Whether GameSpice Sim writes [param f]'s ease out of a clip cut: a game's own blend is called, never skipped.
static func _eased(f: GSHumanoidFigure) -> bool:
	return GSHumanoidNativeSteps.eases() and f._ease.get_script() == GSHumanoidBlend


## Whether [param f]'s carry, arms and legs are the addon's own scripts: a game's own version of one is called, never skipped.
static func _stock(f: GSHumanoidFigure) -> bool:
	return f.carry.get_script() == GSHumanoidCarryPose and f.legs.get_script() == GSHumanoidLegs \
			and f.arms.get_script() == ArmPose and f.secondary.get_script() == GSHumanoidSecondary


static func _rates(f: GSHumanoidFigure) -> Vector4:
	return Vector4(f.limb_turn_rate, f.arm_turn_rate, f.run_flight_floor_m, f.stride_max_rate)


## Whether an armed figure's step may go there this frame; one that may not is let go.
static func ready(steps: RefCounted, f: GSHumanoidFigure) -> bool:
	if f._frame_clips == f._clips and f._frame_span == f.stride_rate_span and f._frame_rates == _rates(f) \
			and f._frame_gain == f._overlay_gain and f.secondary._tuned and plain(f) and f._skeleton_up().is_equal_approx(f._frame_up):
		if f.support_point.is_finite():
			f._tell_wrap(f._st_seen and f._st_far <= GSHumanoidFigure.ANIM_FAR)
		return true
	f._frame_armed = false
	steps.call(&"frame_drop", f._step_slot)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	return false


## Tells an armed figure's step what goes over its arms: a flinch at this step's time, else rests what the last one wrote.
static func _over(steps: RefCounted, f: GSHumanoidFigure) -> void:
	f._frame_over = false
	if f.overlay != &"":
		var hit := f._anim.get_animation(f.overlay)
		var t := f._overlay_time + f._st_delta * f._overlay_rate
		if hit != null and t < hit.length:
			var weight := minf(1.0, t / f._overlay_blend) * minf(1.0, (hit.length - t) / GSHumanoidFigure.BLEND_OUT)
			if not f._overlay_tracks.has(hit):
				f._overlay_n.call(&"tracks", hit, f._overlay_pairs(hit))  # perf-lint: allow dynamic_call once per clip, kept until the clips are cleared
			f._frame_over = steps.call(&"frame_over", f._step_slot, hit.get_instance_id(), t, clampf(weight, 0.0, 1.0), f._overlay_gain)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	if f._overlay_wrote and not f._frame_over and not f._frame_source:
		f._overlay_wrote = false
		f._overlay_n.call(&"rest")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


## Adds this frame's numbers for [param f], its mind bound and its step's delta, speed and distance already set.
static func row(f: GSHumanoidFigure, rows: PackedFloat64Array) -> void:
	f._set_clip_detail(f._st_far > GSHumanoidFigure.ANIM_FAR)
	var before := f.floor_lift
	f._lift_body()
	var grip := f.carry.support_grip
	var local := f._support_local
	var flags := (1 if f._st_seen else 0) | (2 if f.carry.explicit else 0) | (4 if f.support_point.is_finite() else 0) \
			| (8 if f._on_floor_before else 0) | (16 if f._landing else 0)
	rows.append(f._step_slot)
	rows.append(f._st_delta)
	rows.append(f._st_speed)
	rows.append(f._mind_told())
	rows.append(f._st_far)
	rows.append(flags)
	rows.append(f.aim_pitch)
	rows.append(grip.x)
	rows.append(grip.y)
	rows.append(grip.z)
	rows.append(local.x)
	rows.append(local.y)
	rows.append(local.z)
	rows.append(f.floor_lift)
	rows.append(before)
	rows.append(f._flight_drop)
	rows.append(f.legs.side_yaw)


## Puts [param f] on the frame's native list, armed by the step it last ended if it has settled since; false leaves it to the staged passes.
static func take(steps: RefCounted, f: GSHumanoidFigure, framed: Array[GSHumanoidFigure], rows: PackedFloat64Array) -> bool:
	if not f._frame_armed and plain(f):
		arm(steps, f)
	if not f._frame_armed or not ready(steps, f):
		return false
	if f.overlay != &"" or f._overlay_wrote:
		_over(steps, f)
	else:
		f._frame_over = false
	row(f, rows)
	framed.append(f)
	return true


## Leaves on [param f] what the staged passes would have, from its answer at [param b] of [param out].
static func done(f: GSHumanoidFigure, out: PackedFloat64Array, b: int) -> void:
	var m := b + MIND
	var bits := int(out[m + GSHumanoidNativeMind.Out.BITS])
	f.crouch_amount = out[m + GSHumanoidNativeMind.Out.CROUCH]
	f._fold = out[m + GSHumanoidNativeMind.Out.FOLD]
	f._sprint = out[m + GSHumanoidNativeMind.Out.SPRINT]
	f._climb = out[m + GSHumanoidNativeMind.Out.CLIMB]
	f._support_weight = out[m + GSHumanoidNativeMind.Out.SUPPORT]
	f._sprint_clip = bits & GSHumanoidNativeMind.OUT_SPRINT_CLIP != 0
	if bits & GSHumanoidNativeCarry.OUT_STEPPED != 0:
		f.carry.stepped(f._st_delta, out, m + GSHumanoidNativeMind.Out.COUNT if bits & GSHumanoidNativeCarry.OUT_CHANGED != 0 else -1)
	else:
		f.carry.step(f._st_delta, bits & GSHumanoidNativeMind.OUT_CARRYING != 0)
	f._tell_sprint()
	f.arms.fist_to = 0.0
	f.arms.step(f._st_delta, bits & GSHumanoidNativeMind.OUT_PUMPING != 0, f._speed, f._stride_fraction())
	var legs := f.legs
	f._st_facing = (f.global_transform if f.is_inside_tree() else f.transform).basis
	legs.travel = out[m + GSHumanoidNativeMind.Out.TWIST]
	legs.along_speed = out[m + GSHumanoidNativeMind.Out.ALONG]
	legs.backward = bits & GSHumanoidNativeMind.OUT_BACKWARD != 0
	var rate := out[m + GSHumanoidNativeMind.Out.RATE]
	f._st_wanted[0] = f.clip
	f._st_wanted[1] = rate
	f._clip_seeded = true
	f._stride_done(rate if is_nan(out[b + RATE]) else out[b + RATE])
	f._overlay_weight = 0.0
	f._overlay_wrote = f._frame_source or f._frame_over
	if f.overlay != &"":
		f._overlay_time += f._st_delta * f._overlay_rate
		if not f._frame_over:
			f.overlay = &""
	f._st_up = f._frame_up
	legs.twist = out[b + TWIST]
	legs.side_yaw = out[b + YAW]
	var _fused := legs.fused_twist(f._frame_up)
	f._st_held = out[b + RIG + 5] > 0.0
	f._rig_done(out, b + RIG)
	_lowered(f, out, b)
	if f._worn != null:
		f._worn_step()
	f._frame_tf_on = false
	f._frame_tf_ok = false


## The lower's part of [method done].
static func _lowered(f: GSHumanoidFigure, out: PackedFloat64Array, b: int) -> void:
	f._air_legs = false
	f.legs.wall_weight = 0.0
	if f._st_delta > 0.0:
		f._on_floor_before = true
	f._lower_args[12] = 1.0 if f._st_seen and f._limit_args[9] > 0.0 else 0.0
	var answer := int(out[b + PLAN])
	f._st_plan = maxi(answer, 0) & 7
	if answer >= 0:
		f._landing = answer & 16 != 0
	if f._st_plan & 3 == 2:
		f._landing = f._landing and answer & 8 != 0
	f._flight_drop = out[b + DROP]
	if out[b + TURNED] != 0.0:
		f._regrip()
	if f._lower_args[12] <= 0.0:
		f._feet_follow()


## Steps [param framed] through their [param rows]; the ones the list handed back go on in the staged passes.
static func run(steps: RefCounted, framed: Array[GSHumanoidFigure], rows: PackedFloat64Array, batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:
	if framed.is_empty():
		return
	var out: PackedFloat64Array = steps.call(&"frames", rows, GSHumanoidNativeClips.threads)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	var b := 0
	for f in framed:
		f._frame_done = true
		if out[b] == DONE:
			done(f, out, b)
		else:
			_back(steps, f, out, b, batch, live)
		b += OUT


# hot-script: only the frame a figure leaves its settled step
static func _back(steps: RefCounted, f: GSHumanoidFigure, out: PackedFloat64Array, b: int, batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:
	f._frame_armed = false
	var facing := (f.global_transform if f.is_inside_tree() else f.transform).basis
	if out[b] == MINDED:
		GSHumanoidFigureBatch._start(f, f._mind_done(out, b + MIND, facing), batch, live)
		return
	var minds: PackedFloat64Array = steps.call(&"minds", PackedFloat64Array([f._step_slot, f._st_delta, f._st_speed, f._mind_told()]))
	GSHumanoidFigureBatch._start(f, f._mind_done(minds, 0, facing), batch, live)


## The numbers a figure `crowd` handed back takes: its place in [param due], what is owed ([constant OWES]), then its answer.
const BACK := 2 + OUT
const LEFT := -1.0
## Figures the last call of [method crowd] stepped with no script of the staged passes, for checks and counters.
static var stepped := 0
enum OWES { SPRINT = 1, SUPPORT = 2, REGRIP = 4, WORN = 8, CARRY = 16 }


# native-twin: GSSimFigureSteps.crowd
## Steps the settled figures of [param due] (rows of five as `run` answers them) whole in GameSpice Sim. Answers the rows it left
## untouched (all of them without the native method), for the staged passes; script runs only for those and for what a drawn figure still owes.
static func crowd(steps: RefCounted, figures: Array, due: PackedFloat64Array, batch: RefCounted, live: Array[GSHumanoidFigure]) -> PackedFloat64Array:  # perf-lint: allow untyped_array the callers' lists are Array
	if not GSHumanoidNativeSteps.crowds():
		return due
	var back: PackedFloat64Array = steps.call(&"crowd", figures, due, GSHumanoidClips.HIT, GSHumanoidFigure.BLEND_OUT, GSHumanoidNativeClips.threads)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	var left := PackedFloat64Array()
	for at in range(0, back.size(), BACK):
		var from := int(back[at]) * 5
		if back[at + 2] == LEFT:
			left.append_array(due.slice(from, from + 5))
			continue
		var f: GSHumanoidFigure = figures[int(due[from])]
		if back[at + 2] == DONE:
			_owed(f, int(back[at + 1]), int(back[at + 2 + MIND + GSHumanoidNativeMind.Out.BITS]))
		else:
			f._frame_done = true
			_back(steps, f, back, at + 2, batch, live)
	stepped = (due.size() - left.size()) / 5
	return left


# hot-script: only a drawn figure whose sprint, support hand, grip, worn parts or carry changed this frame
static func _owed(f: GSHumanoidFigure, notes: int, bits: int) -> void:
	if notes & OWES.CARRY != 0:
		f.carry.step(f._st_delta, bits & GSHumanoidNativeMind.OUT_CARRYING != 0)
	if notes & (OWES.SPRINT | OWES.CARRY) != 0:
		f._tell_sprint()
	if notes & OWES.SUPPORT != 0:
		f._apply_support()
	if notes & OWES.REGRIP != 0:
		f._regrip()
	if notes & OWES.WORN != 0:
		f._worn_step()
