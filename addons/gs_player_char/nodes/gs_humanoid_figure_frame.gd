class_name GSHumanoidFigureFrame
extends RefCounted
## A settled figure's whole step (mind, clip, overlay, sway, arms and legs) as one row of `GSSimFigureSteps.frames`: armed after a
## step the script took, then drawn there until something the row does not carry changes. A figure that is not [method plain]
## keeps the staged passes.

const ArmPose := preload("gs_humanoid_arm_pose.gd")
const STATES: Array[StringName] = [GSPlayerAnimState.IDLE, GSPlayerAnimState.WALK, GSPlayerAnimState.RUN,
	GSPlayerAnimState.CROUCH_IDLE, GSPlayerAnimState.CROUCH_WALK]


## Whether nothing the row leaves out is going on: an action, a strike, a blend, a move pose, a crawl.
# hot-script: hook asked only by settle and arm: when a clip, state or overlay changed
static func plain(f: GSHumanoidFigure) -> bool:
	if f.hold != GSHumanoidFigure.Hold.GUN or f.downed or f.seated or f.driving or f.propped:
		return false
	if not f.state in STATES or f._action_full != &"" or f.action != &"":
		return false
	if f.overlay != &"" and (f.overlay != GSHumanoidClips.HIT or f._overlay_loop):
		return false
	if f._anim == null or f._clips == null or f._rig == null or f._skeleton == null or f._overlay_n == null or f.secondary._native == null:
		return false
	if f.wall_run.weight > 0.0 or f.move_pose.kind != &"" or f._own.mode != GSHumanoidOwnView.THIRD or f._own.hide_head:
		return false
	if f._traverse_weight > 0.0 or f._crawl.weight != 0.0 or not f._crawl.at.is_empty() or f._lower_tune:
		return false
	return _arms_plain(f) and _told(f)


## Whether the carry and the arms do nothing but hold the gun: reloading or at a wall too, but not once a switch has let the fore-end go.
# hot-script: hook asked only by settle and arm: when a clip, state or overlay changed
static func _arms_plain(f: GSHumanoidFigure) -> bool:
	var c := f.carry
	# Asked before the step moves the swap on: a change under way may cross FREE_FROM inside it.
	if (c.switching or c.swap >= GSHumanoidCarryPose.FREE_FROM) and c.explicit and c.style != null and c.style.two_handed:
		return false
	var a := f.arms
	return not (a.release_at < 1.0 or a.charge >= 0.0 or a._hold_left > 0.0)


## Whether the slot keeps all the staged passes would tell it.
# hot-script: hook asked only by settle and arm: when a clip, state or overlay changed
static func _told(f: GSHumanoidFigure) -> bool:
	if f._swim_pitch + f._prop_pitch != 0.0 or f._own_back != 0.0:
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
## Hands an armed figure's ease to the step, and its parts to the crowd's step.
static func _arm_more(steps: RefCounted, f: GSHumanoidFigure) -> void:
	steps.call(&"frame_ease", f._step_slot, f._ease)
	steps.call(&"frame_crowd", f._step_slot, [f.carry, f.arms, f.legs, f.secondary, f.wall_run, f.move_pose], f.state,
			f._stride_for(f.clip) if f.clip in GSHumanoidFigure.STRIDE_CLIPS else f._no_table)


# hot-script: hook asked only by settle and arm: when a clip, state or overlay changed
static func _rates(f: GSHumanoidFigure) -> Vector4:
	return Vector4(f.limb_turn_rate, f.arm_turn_rate, f.run_flight_floor_m, f.stride_max_rate)


# hot-script: hook only when a figure's clip, state or overlay changed, or on every tenth step taken in stages
## Arms [param f]'s settled step in GameSpice Sim when nothing but its clip and its gun moves it, with the tracks of a flinch
## under way. An armed figure is stepped whole, with no script, until something else happens to it.
static func settle(steps: RefCounted, f: GSHumanoidFigure) -> void:
	if not plain(f):
		return
	arm(steps, f)
	var hit := f._anim.get_animation(f.overlay) if f._frame_armed and f.overlay != &"" else null
	if hit != null and not f._overlay_tracks.has(hit):
		f._overlay_n.call(&"tracks", hit, f._overlay_pairs(hit))  # perf-lint: allow dynamic_call once per clip, kept until the clips are cleared
