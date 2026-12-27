extends Node3D

## [GSHumanoidFigure]'s distance tuning and bone names, at the bottom of its chain: the frame and aim helpers read
## them here (by path) instead of naming GSHumanoidFigure, which named them back, a parser cycle Godot 4.7 never
## frees. Read them through GSHumanoidFigure as before.

## Within this distance of the camera the clip is advanced every frame; then every second frame
## to [constant ANIM_FAR], and every fourth beyond.
const ANIM_NEAR := 22.0
const ANIM_FAR := 45.0
## Bones (by name prefix) the native clips stop posing past [constant ANIM_FAR].
const FAR_SKIPPED_BONES: Array[String] = ["Thumb", "Index", "Middle", "Ring", "Pinky"]

## Out of the camera's view or hidden, the frame step is this many times its distance's: only a shadow and a kill-cam
## recording see the pose. Hit zones are not bones, so they never lag.
const OFFSCREEN_STEP := 2

## Frames apart a figure is posed when nothing of it is drawn: hidden, or out of view past [member shadow_range]
## (no shadow either). It is redrawn the frame it comes back into view.
const UNSEEN_STEP := 8

## The frame step of a figure with nothing drawn while [member lazy_unseen] is on: so large no frame is ever a drawn one.
## The figure is posed again, over the time it owed up to [constant LAZY_OWED_MAX], the frame it is seen.
const LAZY_STEP := 1 << 30
const LAZY_OWED_MAX := 0.5

## Past this distance a figure in view draws no support hand on the foregrip, and past [constant ANIM_FAR] no carry
## pose on the gun arm (the clip's own arm is drawn). Out of view only its shadow is drawn: no aim, carry or support,
## and the feet are not kept out of the floor. With no camera (a server, a suite) every layer is drawn.
const SUPPORT_RANGE := ANIM_NEAR

## Seconds an [member auto_animate] body may stand still between moves before it counts as stopped: longer than a
## physics tick or a snapshot gap, short enough that a stop shows at once.
const AUTO_HOLD := 0.1

## Shortest span [member auto_animate] measures a speed over: several ticks, so the frames that fall between a stepped
## body's moves (two or three a tick at a few hundred frames a second) shake the measure by a few percent, not a third.
const AUTO_WINDOW := 0.05

## Longest an [member auto_animate] body keeps one pose while it stands between steps (its idle still breathes).
const AUTO_POSE_GAP := 1.0 / 60.0

## The share of [constant AUTO_POSE_GAP] a still body's pending time must reach to be posed: a 60 Hz frame a hair short of 1/60 (a recorded or
## vsynced frame is rarely exact) would otherwise be skipped and the next posed over two frames, a stall then a double step in every few frames.
const AUTO_POSE_DUE := 0.9

## Below 1, the mesh switches to its simpler levels sooner; a person is small on screen past a few metres.
const LOD_BIAS := 0.4

## Past this distance from the camera a person casts no shadow: the shadow pass was over half of a crowd's triangles.
const SHADOW_RANGE := 28.0

## Nothing drawn past this.
const DRAW_RANGE := 140.0

## Counts the writes to the ranges and steps below, so the native list is told them only after one.
static var tuning_revision := 0

## The ranges a client uses, defaulting to the constants above and read live (a game binds its cvars to them). 0 is
## no limit. A negative, infinite or NaN value is refused with an error and the last good value kept, never clamped.
## Past [member shadow_range] a figure casts no shadow (0: at every distance).
static var shadow_range: float = SHADOW_RANGE:
	set(value):
		if _range_ok("shadow_range", value):
			shadow_range = value
			tuning_revision += 1
## Past [member draw_range] a figure is not drawn (0: drawn at every distance).
static var draw_range: float = DRAW_RANGE:
	set(value):
		if _range_ok("draw_range", value):
			draw_range = value
			tuning_revision += 1
## Whether a figure's [Skeleton3D] keeps the engine's default per-frame process, which looks for modifiers every frame. Off (the default), a skeleton with no [SkeletonModifier3D] under it is set to manual:
## the figure writes its pose itself, so the check buys nothing. A modifier added under it later turns the process back on. Read when a figure is built.
static var skeleton_self_process: bool = false
## Whether a body off the floor (and off a wall) draws its legs as posed, not held to [member limb_turn_rate]. On a take-off the stride's clip still plays a frame or two after the foot hold lets go,
## and a knee held back from the tuck leaves the foot control most of a shin off its leg. With a GameSpice Sim build that lacks it ([method GSHumanoidNativeLegs.frees_air_stride])
## the whole limit, arms too, is off in the air. A game binds a cvar to it.
static var air_legs_free: bool = true
const FigureTicks := preload("gs_humanoid_figure_ticks.gd")

## Past [member lift_range] from the camera, or out of its view, a figure stands on the floor under it only on the
## frames its clip steps, not on every frame between (one floor ray each). 0: every frame at every distance.
static var lift_range: float = 0.0:
	set(value):
		if _range_ok("lift_range", value):
			lift_range = value
			FigureTicks.lift_range = value
			tuning_revision += 1
## The animation LOD a client uses, defaulting to the constants above and read live (a game binds its cvars to them). Within [member anim_near_range] of the camera a figure is posed every frame, then every second to
## [member anim_far_range] and every fourth beyond (0: no limit, that band reaches every distance).
## Only the frame step: the support hand, carry and finger ranges stay at [constant SUPPORT_RANGE] and [constant ANIM_FAR].
static var anim_near_range: float = ANIM_NEAR:
	set(value):
		if _range_ok("anim_near_range", value):
			anim_near_range = value
			tuning_revision += 1
static var anim_far_range: float = ANIM_FAR:
	set(value):
		if _range_ok("anim_far_range", value):
			anim_far_range = value
			tuning_revision += 1
## The frame step's factor out of view ([constant OFFSCREEN_STEP]) and the step when nothing is drawn ([constant UNSEEN_STEP]); 1 or more.
static var offscreen_step: int = OFFSCREEN_STEP:
	set(value):
		if _step_ok("offscreen_step", value):
			offscreen_step = value
			tuning_revision += 1
static var unseen_step: int = UNSEEN_STEP:
	set(value):
		if _step_ok("unseen_step", value):
			unseen_step = value
			tuning_revision += 1
## Whether a figure with nothing of it drawn (hidden, or out of view past its shadow's range) is not posed at all until it
## is seen again, as Source builds a model's bones only when something asks for them. Off: it is posed every
## [member unseen_step] frames, as before.
static var lazy_unseen: bool = true:
	set(value):
		lazy_unseen = value
		tuning_revision += 1
## The mesh's [member GeometryInstance3D.lod_bias]; under 1 its simpler levels come sooner. Must be above 0.
static var lod_bias: float = LOD_BIAS:
	set(value):
		if is_finite(value) and value > 0.0:
			lod_bias = value
			tuning_revision += 1
		else:
			push_error("GSHumanoidFigure.lod_bias must be a finite number above 0, got %s" % value)


static func _step_ok(what: String, value: int) -> bool:
	if value < 1:
		push_error("GSHumanoidFigure.%s must be 1 or more frames, got %s" % [what, value])
		return false
	return true


static func _range_ok(what: String, value: float) -> bool:
	if is_finite(value) and value >= 0.0:
		return true
	push_error("GSHumanoidFigure.%s must be a finite number of metres, 0 or more (0: no limit), got %s" % [what, value])
	return false

## Whether a setting `GSSimFigureSteps.limits_body` takes changed since the native list was told.
var _lower_tune := true
## Farthest a planted foot of a stride is held off where its clip draws it, metres ([method GSHumanoidLegs.hold_feet]): the clip, played at the matched rate,
## still sweeps a planted foot back a little faster or slower than the ground goes by, and the hold pins it where it came down instead. Past this it drags
## (a sharp turn, a teleport). 0 draws the clip's feet as they are. Drawing only.
var foot_hold_reach: float = FOOT_HOLD_REACH:
	set(value):
		if _rate_ok("foot_hold_reach", value, "0: off"):
			foot_hold_reach = value
			_lower_tune = true
const FOOT_HOLD_REACH := 0.15
## Seconds a foot held through a stride takes to step onto the stopped pose when the body stops ([method GSHumanoidLegs.step_off]): without it the idle blend
## drags the planted foot across the floor. 0 lets the blend have it. Drawing only.
var foot_step_off: float = FOOT_STEP_OFF:
	set(value):
		if _rate_ok("foot_step_off", value, "0: off"):
			foot_step_off = value
			_lower_tune = true
const FOOT_STEP_OFF := 0.3
## Seconds a landing takes to step the feet it came down on onto the pose the next clip draws ([method GSHumanoidLegs.step_off] from a landing): the air
## clip's feet come down ahead of the stance and the blend slid them back (a jump read foot_slide 1.1 m/s on the clip metric). 0 lets the blend have it.
## Drawing only.
var foot_land_plant: float = FOOT_LAND_PLANT:
	set(value):
		if _rate_ok("foot_land_plant", value, "0: off"):
			foot_land_plant = value
			_lower_tune = true
const FOOT_LAND_PLANT := 0.3
## How high (metres) that step lifts the foot.
const FOOT_STEP_LIFT := 0.16


## How far past the clip's pose a flinch turns the upper body (1 is the clip as authored, 0 no flinch clip). The clip
## is only about 5 degrees at 1, which nobody sees across a room.
var flinch_gain := 2.0
## Solve each arm of the gun carry and support hand from its held-gun pose, so the upper arm's roll holds through a clip change;
## false solves from the clip's pose. Native pose solve only, read by [method GSHumanoidFigure.build].
var hold_arm_roll := true
## A standing foot planted this far (m) from where the pose draws it steps to it ([method GSHumanoidLegs.set_stand]); 0: the stand planter off. Drawing only.
var stand_step_distance: float = GSHumanoidLegs.STAND_DISTANCE:
	set(value):
		if _rate_ok("stand_step_distance", value, "0: off"):
			stand_step_distance = value
			_tell_stand()
## The same for the body's heading, degrees: a turn on the spot steps round once it is this far.
var stand_step_angle: float = GSHumanoidLegs.STAND_ANGLE:
	set(value):
		if _rate_ok("stand_step_angle", value, "any angle steps"):
			stand_step_angle = value
			_tell_stand()
## One standing step's length (s) and, below, its height (m).
var stand_step_seconds: float = GSHumanoidLegs.STAND_SECONDS:
	set(value):
		if _rate_ok("stand_step_seconds", value, "at once"):
			stand_step_seconds = value
			_tell_stand()
var stand_step_lift: float = GSHumanoidLegs.STAND_LIFT:
	set(value):
		if _rate_ok("stand_step_lift", value, "no lift"):
			stand_step_lift = value
			_tell_stand()


## Hands the standing planter's settings to the legs; the state layer, which holds them, overrides it.
func _tell_stand() -> void:
	pass


static func _rate_ok(what: String, value: float, zero := "0: no limit") -> bool:
	if is_finite(value) and value >= 0.0:
		return true
	push_error("GSHumanoidFigure.%s must be a finite number, 0 or more (%s), got %s" % [what, zero, value])  # perf-lint: allow string_build only for a refused setting
	return false

## The bone a weapon is held in. The kit's people are left-handed, so the clip set is mirrored once
## on load ([method GSHumanoidClips.mirror]) and others see the gun in the hand first person holds it in.
const HAND_BONE := "Middle1.R"

## The head bone, which the crown mounts hang from.
const HEAD_BONE := "Head"

## Where a weapon's grip sits from that bone at the held-gun pose, in metres.
const HAND_OFFSET := Vector3(0.0, 0.03, -0.02)

## How far the gun arm drops at a full sprint carry, in radians, on top of the view's pitch.
const SPRINT_DROP := 0.6
