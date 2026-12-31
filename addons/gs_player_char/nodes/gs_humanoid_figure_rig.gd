extends "gs_humanoid_figure_clips.gd"

## [GSHumanoidFigure]'s arms as rows for GameSpice Sim, split out to keep each file small. What the rows are made from (the rig,
## the carry's style, the clip, the fore-end) is left in the figure's slot and told again only when it changes; a steady frame
## hands over fifteen numbers.

## What the rig is bound to and what it was told last.
var _rig_skeleton: Skeleton3D = null
var _rig_carry: GSHumanoidCarryPose = null
var _rig_ease: RefCounted = null
var _rig_clip := &""
var _rig_arm := PackedInt32Array()
var _rig_keyed := PackedByteArray()
var _rig_plan := PackedFloat64Array()

## The frame the slot last stepped this figure's mind in, and what the hold was told from.
var _mood_frame := -1
## [GSHumanoidFigureFrame]'s: whether the list holds this figure's settled step, whether it took this frame's, the clip the mind
## asked for last and what the step was armed from.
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


## Hands the slot's support hand its measured fingers, once a clip, for a drawn two-handed carry the game gave a grip.
