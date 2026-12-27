extends "gs_humanoid_figure_clips.gd"

## [GSHumanoidFigure]'s arms as rows for GameSpice Sim, split out to keep each file small. What the rows are made from (the rig,
## the carry's style, the clip, the fore-end) is left in the figure's slot and told again only when it changes; a steady frame
## hands over fifteen numbers. A figure whose script overrides one of [constant HOLD_HOOKS] makes its whole row here.

const HOLD_HOOKS: PackedStringArray = ["_aim_plan", "_clip_plan", "_carry_args", "_carry_pitch", "_carry_sprint", "_stride_fraction",
	"_stride_for", "_rig_grip", "_support_node_at", "_handed", "_handed_local", "_to_figure", "_queue_rig", "_bind_rig", "_is_told",
	"_queue_told", "_tell_hold", "_put_rig"]

## What a settled figure's one native step replaces: a script with its own version of one keeps the staged passes.
const FRAME_HOOKS: PackedStringArray = ["_step_go", "_step_restore", "_step_clip", "_step_upper", "_step_lower", "_step_close",
	"_mind_done", "_apply_overlays", "_overlay_native", "_apply_secondary", "_apply_upper", "_regrip", "_feet_follow", "_stride_args",
	"_stride_for", "_matched_rate", "_play", "_want", "_lift_body", "_rig_done", "_tuck_in_air", "_apply_swim", "_step_move_pose"]

## What `GSSimFigureSteps.crowd` replaces besides [constant FRAME_HOOKS]; one of these overridden is handed a row each frame.
const CROWD_HOOKS: PackedStringArray = ["_stride_done", "_tell_sprint", "_mind_told", "_mind_bind", "_worn_step", "_count_action",
	"_set_clip_detail", "_skeleton_up", "_stride_fraction"]

## What the rig is bound to and what it was told last.
var _rig_skeleton: Skeleton3D = null
var _rig_carry: GSHumanoidCarryPose = null
var _rig_ease: RefCounted = null
var _rig_clip := &""
var _rig_arm := PackedInt32Array()
var _rig_keyed := PackedByteArray()
var _rig_plan := PackedFloat64Array()
var _rig_row := PackedFloat64Array()

## Whether the slot may keep the hold, the frame it last stepped this figure's mind in, and what the hold was told from.
var _holds := _rig != null and GSHumanoidNativeSteps.holds() \
		and not GSHumanoidNativeSupport.overridden(self, HOLD_HOOKS, "figure hold")
var _mood_frame := -1
## [GSHumanoidFigureFrame]'s: whether the list holds this figure's settled step, whether it took this frame's, the clip the mind
## asked for last and what the step was armed from.
var _frame_hooks := not GSHumanoidNativeSupport.overridden(self, FRAME_HOOKS, "figure frame")
var _crowd_hooks := not GSHumanoidNativeSupport.overridden(self, CROWD_HOOKS, "figure crowd")
var _frame_armed := false
var _frame_done := false
var _frame_source := false
var _frame_up := Vector3.UP
var _frame_clips: RefCounted = null
var _frame_rates := Vector4.ZERO
var _frame_span := 0.0
var _told_slot := -1
var _told_arm := false
var _told_hand := false
## Whether the support hand was measured for the game's grip since; a cupped hand is measured by its first wrap.
var _told_wrap := false
var _told_style: GSHumanoidCarry = null
var _told_clips: RefCounted = null
var _told_node: Variant = null
var _told_offset := Vector3.ZERO
var _told_height := 0.0
var _told_basis := Basis.IDENTITY
var _told_origin := Vector3.ZERO


## A figure just given a slot tells its hold afresh.
# hot-script: once when a figure joins the batch, never on a steady frame
func _step_join(steps: RefCounted) -> void:
	super(steps)
	_told_slot = -1
	_frame_armed = false


## The slot steps this figure's mind this frame, so the arms read its answers there.
func _mind_bind(steps: RefCounted) -> void:
	super(steps)
	_mood_frame = Engine.get_process_frames()


## This frame's arms as one row for the figure's rig, drawn with every other figure's by [method GSHumanoidNativeRig.flush]; false
## for a frame it does not draw: a free hand, or a carry whose finger ease is not made yet.
func _queue_rig(seen: bool, far: float, up: Vector3) -> bool:
	var style := carry.style
	var two := style != null and style.two_handed
	if _hold_n == null or carry._ease == null or carry._state == null \
			or (two and carry.explicit and carry.swap >= GSHumanoidCarryPose.FREE_FROM):
		return false
	if _holds and _mood_frame == Engine.get_process_frames() and _is_told(seen and far <= ANIM_FAR):
		_queue_told(seen, far, up)
		return true
	var bits := GSHumanoidNativeRig.TWIST if legs.fused_twist(up) != null else 0
	var plan: Variant = _aim_plan() if seen else null
	var held: Array = _carry_args() if seen and far <= ANIM_FAR else _NO_ARGS  # perf-lint: allow untyped_array one native call's mixed arguments
	_st_held = not held.is_empty()
	if plan != null:
		bits |= GSHumanoidNativeRig.AIM
	if _st_held:
		bits |= GSHumanoidNativeRig.HELD
	if downed:
		bits |= GSHumanoidNativeRig.DOWNED
	elif seen and far <= SUPPORT_RANGE:
		bits |= GSHumanoidNativeRig.RANGE
	if two:
		bits |= GSHumanoidNativeRig.TWO_HANDED
		if style.support.length() < CUP_REACH:
			bits |= GSHumanoidNativeRig.SHORT
	if carry.explicit:
		bits |= GSHumanoidNativeRig.EXPLICIT
	_rig_row.resize(GSHumanoidNativeRig.ROW)
	if bits & (GSHumanoidNativeRig.HELD | GSHumanoidNativeRig.RANGE) != 0:
		bits |= _rig_grip()
	_bind_rig(held, _clip_plan() if _holds and plan == null and _skeleton != null else plan)
	if _st_held and two and not downed and support_point.is_finite():
		_wrap.tell(_hold_n, _skeleton, _model, _anim, GSHumanoidCarryPose.GRIP_CLIP)
	_rig_row[0] = bits
	_rig_row[1] = aim_pitch
	_rig_row[2] = -SPRINT_DROP * sprint_blend
	_rig_row[3] = legs.twist
	_put_rig(4, up)
	_put_rig(10, carry.support_grip)
	_rig_row[13] = _support_weight
	if _st_held:
		var frame: PackedFloat64Array = held[2]
		for i in 6:
			_rig_row[14 + i] = frame[i]
	GSHumanoidNativeRig.queue(self, _rig, _to_figure(), _rig_row)
	if _holds and _step_bound:
		_tell_hold(two)
	return true


## Whether the figure's slot still keeps what the arms are made from, so only this frame's numbers cross.
func _is_told(near: bool) -> bool:
	if _step_slot < 0 or _step_slot != _told_slot or not _step_bound or clip != _rig_clip:
		return false
	if _rig_skeleton != _skeleton or _rig_carry != carry or _rig_ease != carry._ease or _told_style != carry.style:
		return false
	if near and carry.weight > 0.001 and (not _told_arm or carry._native_stale or carry._native != _carry_n):
		return false
	if _told_hand != (hold != Hold.NONE) or _told_clips != _clips or _told_height != height:
		return false
	if not is_same(_told_node, support_node) or _told_offset != support_node_offset:
		return false
	if _told_basis != _model_basis or _told_origin != _model_origin:
		return false
	return not support_point.is_finite() or _support_local.is_finite()


## This frame's numbers for [method GSHumanoidNativeRig.queue_told].
func _queue_told(seen: bool, far: float, up: Vector3) -> void:
	var now := GSHumanoidNativeRig.NOW_TWISTED if legs.fused_twist(up) != null else 0
	if seen:
		now |= GSHumanoidNativeRig.NOW_SEEN
	if far <= ANIM_FAR:
		now |= GSHumanoidNativeRig.NOW_NEAR
	if far <= SUPPORT_RANGE:
		now |= GSHumanoidNativeRig.NOW_IN_RANGE
	if downed:
		now |= GSHumanoidNativeRig.NOW_DOWNED
	if state != GSPlayerAnimState.DEAD and state != GSPlayerAnimState.SWIM and state != GSPlayerAnimState.CLIMB:
		now |= GSHumanoidNativeRig.NOW_AIMS
	if carry.explicit:
		now |= GSHumanoidNativeRig.NOW_EXPLICIT
	if support_point.is_finite():
		now |= GSHumanoidNativeRig.NOW_GIVEN
		_tell_wrap(seen and far <= ANIM_FAR)
	GSHumanoidNativeRig.queue_told(self, _step_native, _step_slot, now, aim_pitch, legs.twist, up, _overlay_weight, _speed,
			carry.support_grip, _support_local)


## Hands the slot's support hand its measured fingers, once a clip, for a drawn two-handed carry the game gave a grip.
func _tell_wrap(near: bool) -> void:
	if _told_wrap or not near or not _told_arm or downed or carry.style == null or not carry.style.two_handed:
		return
	_told_wrap = true
	_wrap.tell(_hold_n, _skeleton, _model, _anim, GSHumanoidCarryPose.GRIP_CLIP)


## Leaves the slot what the arms are made from, as this frame drew them.
func _tell_hold(two: bool) -> void:
	var flags := 0
	var style := carry.style
	if two:
		flags |= GSHumanoidNativeRig.HOLD_TWO_HANDED
		if style.support.length() < CUP_REACH:
			flags |= GSHumanoidNativeRig.HOLD_SHORT
	if _clip_plan() != null:
		flags |= GSHumanoidNativeRig.HOLD_PLAN
	if _st_held:
		flags |= GSHumanoidNativeRig.HOLD_ARM
	var strides := clip in STRIDE_CLIPS and _clips != null
	_told_slot = -1
	if _step_native.call(&"hold_rig", _step_slot, _rig, flags,  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
			PackedFloat64Array([style.crouch_lift if style != null else 0.0, style.pitch_up if style != null else 0.0, height / 1.8]),
			Transform3D(_model_basis, _model_origin), _clips if strides else null, clip,
			_stride_for(clip) if strides else PackedFloat32Array(),
			support_node if is_instance_valid(support_node) else null, support_node_offset):
		_told_slot = _step_slot
	_told_arm = _st_held
	_told_wrap = false
	_told_hand = hold != Hold.NONE
	_told_style = style
	_told_clips = _clips
	_told_node = support_node
	_told_offset = support_node_offset
	_told_height = height
	_told_basis = _model_basis
	_told_origin = _model_origin


## Writes the game's own grip into [member _rig_row], as [method _support_target] picks it, and answers its bits.
func _rig_grip() -> int:
	var bits := GSHumanoidNativeRig.GIVEN if support_point.is_finite() else 0
	var handed := _handed()
	if handed:
		bits |= GSHumanoidNativeRig.HANDED
	var point := Vector3.INF
	if support_node != null and carry.reload <= 0.0 and carry.style != null and carry.style.two_handed:
		point = _support_node_at()
		if point.is_finite() and _node_bone >= 0:
			bits |= GSHumanoidNativeRig.ON_BONE
			_rig_row[20] = _node_bone
	if not point.is_finite() and handed:
		point = _support_local if _support_local.is_finite() else _handed_local()
	if point.is_finite():
		bits |= GSHumanoidNativeRig.GAME_GRIP
	_put_rig(7, point)
	return bits


func _put_rig(at: int, v: Vector3) -> void:
	_rig_row[at] = v.x
	_rig_row[at + 1] = v.y
	_rig_row[at + 2] = v.z


## Binds the rig to this body, and hands it the clip's bones, when either is not what it was told last. [param held] is
## [method _carry_args]'s answer and [param plan] the aim's, each kept as it was when there is none.
func _bind_rig(held: Array, plan: Variant) -> void:  # perf-lint: allow untyped_array one native call's mixed arguments
	var fresh := _rig_skeleton != _skeleton or _rig_carry != carry or _rig_ease != carry._ease
	if fresh:
		_rig_skeleton = _skeleton
		_rig_carry = carry
		_rig_ease = carry._ease
		_rig.call(&"bind_to", _skeleton, _pose_n, legs._n, _hold_n, carry._ease, carry._state)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	var arm: PackedInt32Array = held[0] if _st_held else _rig_arm
	var keyed: PackedByteArray = held[1] if _st_held else _rig_keyed
	var aim: PackedFloat64Array = plan if plan != null else _rig_plan
	if not fresh and clip == _rig_clip and is_same(arm, _rig_arm) and is_same(keyed, _rig_keyed) and is_same(aim, _rig_plan):
		return
	_rig_clip = clip
	_rig_arm = arm
	_rig_keyed = keyed
	_rig_plan = aim
	var support := _support_packed_for(clip)
	_rig.call(&"clip", _anim.get_animation(clip).get_instance_id(), arm, keyed, aim, support,  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		_support_chain_from(support[0]) if not support.is_empty() else _no_ints)


## The rig's answer for this figure, from [param at] in [param out].
func _rig_done(out: PackedFloat64Array, at: int) -> void:
	var told := int(out[at + 3])
	carry.support_grip = Vector3(out[at], out[at + 1], out[at + 2])
	carry.eased = told & GSHumanoidNativeRig.EASED != 0
	_wrap_w = out[at + 4]
	_st_supported = told & GSHumanoidNativeRig.SUPPORTED != 0
	if _st_held and carry.eased and _st_supported and told & GSHumanoidNativeRig.RESOLVED == 0:
		_apply_support()
