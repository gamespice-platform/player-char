extends GSSimHumanoidFigureNode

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
## and a knee held back from the tuck leaves the foot control most of a shin off its leg. A game binds a cvar to it.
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
## Farthest a planted foot of a stride is held off where its clip draws it, metres (`GSSimLegs.hold_feet`): the clip, played at the matched rate,
## still sweeps a planted foot back a little faster or slower than the ground goes by, and the hold pins it where it came down instead. Past this it drags
## (a sharp turn, a teleport). 0 draws the clip's feet as they are. Drawing only.
var foot_hold_reach: float = FOOT_HOLD_REACH:
	set(value):
		if _rate_ok("foot_hold_reach", value, "0: off"):
			foot_hold_reach = value
			_lower_tune = true
const FOOT_HOLD_REACH := 0.15
## Seconds a foot held through a stride takes to step onto the stopped pose when the body stops (`GSSimLegs.step_off`): without it the idle blend
## drags the planted foot across the floor. 0 lets the blend have it. Drawing only.
var foot_step_off: float = FOOT_STEP_OFF:
	set(value):
		if _rate_ok("foot_step_off", value, "0: off"):
			foot_step_off = value
			_step_rate = 0.0 if _in_slide else value
			_lower_tune = true
const FOOT_STEP_OFF := 0.3
## The body slides: its legs go straight out from the stride. A foot stepped off the ground it stood on folded the front leg up behind the hip for a frame.
var _in_slide := false
## [member foot_step_off], or 0 in a slide.
var _step_rate := FOOT_STEP_OFF
## Seconds a landing takes to step the feet it came down on onto the pose the next clip draws (`GSSimLegs.step_off` from a landing): the air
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
var flinch_gain := 0.9
## Seconds the flinch clip takes to come in. The clip starts at its peak, so a short one is a snap of a single frame.
var flinch_blend_in := 0.14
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
## Whether a standing foot is held on as the body strides off, until its clip lifts it, and one that is down as the body stops stays where the
## stride left it. Off: the blend to the other clip sweeps it over the floor. GameSpice Sim level 236.
var foot_keep: bool = GSHumanoidLegs.STEP_KEEP:
	set(value):
		foot_keep = value
		_tell_stand()
## A stride's foot that travels without being planted passes this high (m) over the floor: a blend of two clips otherwise brushes it along.
## 0: as posed. GameSpice Sim level 236.
var foot_clearance: float = GSHumanoidLegs.STEP_CLEARANCE:
	set(value):
		if _rate_ok("foot_clearance", value, "0: as posed"):
			foot_clearance = value
			_tell_stand()

## Fastest a leg bone (upper, lower, feet) turns on screen, degrees a second; 0 draws every pose as posed (arms too). Off-pace clips, clip cuts or a foot let go by the floor IK otherwise swing a knee 100 degrees in a frame or two.
## 700 (under 12 degrees a 60 fps frame) holds a knee under the pop threshold. Its cost: the limit drags a fast runner's planted foot (much less at 1300), so a game with fast people and no knee pops sets 1300 on its rig
## before [method build] (the default stays 700 for Fatal Contact's pop-prone people). The arms keep [member arm_turn_rate]. A reshaped run ([GSHumanoidRunStride]) raises it for the legs with its speed. Drawing only ([GSHumanoidTurnLimit]).
var limb_turn_rate: float = 700.0:
	set(value):
		if _rate_ok("limb_turn_rate", value):
			limb_turn_rate = value
			_follow_legs()
## Most a followed leg bone's turn speed changes, degrees a second squared. With GameSpice Sim level 224 the legs are followed while the body
## is off the floor and for [member land_follow_time] after: they follow their pose at any speed instead of under [member limb_turn_rate],
## which snapped a knee on a landing, and a falling body's legs are kept out of the floor they land on. On the floor otherwise the rate cap
## stays ([member leg_even_time] 0) or [member floor_turn_accel] holds. 27000 (7.5 degrees a 60 fps frame) stays under the 8 a snap is judged from. 0 (or [member limb_turn_rate] 0, or an older library)
## keeps the rate cap throughout. Drawing only.
var limb_turn_accel: float = LIMB_TURN_ACCEL:
	set(value):
		if _rate_ok("limb_turn_accel", value, "0: the rate cap"):
			limb_turn_accel = value
			_follow_legs()
const LIMB_TURN_ACCEL := 27000.0
## The share of [member limb_turn_accel] a followed leg brakes for its pose with, over 0 up to 1: lower closes on the pose later and swings past it less.
var limb_turn_brake: float = 0.6:
	set(value):
		if _rate_ok("limb_turn_brake", value, "0: the least"):
			limb_turn_brake = value
			_follow_legs()
## [member limb_turn_accel] for a followed leg whose foot is held while the body moves under [member slow_turn_speed]: the foot stops in one
## frame there, and a leg too slow to follow it drags the foot along the floor. At or under [member limb_turn_accel] is none.
var slow_turn_accel: float = 27000.0:
	set(value):
		if _rate_ok("slow_turn_accel", value, "0: limb_turn_accel"):
			slow_turn_accel = value
			_follow_legs()
## Metres a second along the ground; a walk is 2.6.
var slow_turn_speed: float = 2.8:
	set(value):
		if _rate_ok("slow_turn_speed", value, "0: never"):
			slow_turn_speed = value
			_follow_legs()
## Seconds after a landing the legs are still followed ([member limb_turn_accel]); 0 follows them in the air only.
var land_follow_time: float = 0.3:
	set(value):
		if _rate_ok("land_follow_time", value, "0: in the air only"):
			land_follow_time = value
			_follow_legs()
## A followed leg's foot is planted within this of its rest height, metres, when that is under [constant FOOT_HOLD_HEIGHT]:
## a foot still coming down is not pinned before the pose has it on the floor.
var foot_plant_height: float = 0.02:
	set(value):
		if _rate_ok("foot_plant_height", value, "0: only on the floor"):
			foot_plant_height = value
			_follow_legs()
## Seconds the drawn legs are the mean pose of, on the floor and off it (GameSpice Sim level 236; level 318 weights the mean to its middle).
## The mean of a planted foot's steady sweep is the same sweep a little later, so the foot stands; under the rate cap the leg came late to
## every plant and dragged the foot along the floor. 0 is the rate cap on the floor. Drawing only.
var leg_even_time: float = 0.05:
	set(value):
		if _rate_ok("leg_even_time", value, "0: the rate cap on the floor"):
			leg_even_time = value
			_follow_legs()
## [member limb_turn_accel] on the floor, from [member land_follow_time] after a landing, with [member leg_even_time] on: a stride's foot stops
## on the floor in a frame or two, and a leg held to the air's 27000 swings past its plant and drags. Higher stands truer, lower turns
## the knees more softly. At or under [member limb_turn_accel] is none.
var floor_turn_accel: float = 27000.0:
	set(value):
		if _rate_ok("floor_turn_accel", value, "0: limb_turn_accel"):
			floor_turn_accel = value
			_follow_legs()
## Body heights a second along the ground past which [member floor_turn_accel] grows with the square of the speed (to four times it),
## as the turn a stride needs does with its cadence (GameSpice Sim level 318): a sprint's leg held to a jog's bound overshoots and
## slides. 0 keeps one bound at any speed.
var floor_turn_pace: float = 2.7:
	set(value):
		if _rate_ok("floor_turn_pace", value, "0: one bound at any speed"):
			floor_turn_pace = value
			_follow_legs()
## Degrees a second squared a leg and its shoe speed up by at most as drawn (GameSpice Sim level 321); 0 is no bound.
## A planted foot the bound would drag along the floor gets up to twice as much (docs/people.md).
var leg_turn_most: float = 28000.0:
	set(value):
		if _rate_ok("leg_turn_most", value, "0: no bound of its own"):
			leg_turn_most = value
			_follow_legs()
## Seconds more of [member leg_even_time] per metre a second over [member slow_turn_speed]: a run's leg
## drawn as a short mean overshoots its plant and hovers. At most .065 s in all, as a sprinter's foot is down for less.
var leg_even_speed_time: float = 0.007:
	set(value):
		if _rate_ok("leg_even_speed_time", value, "0: the same at any speed"):
			leg_even_speed_time = value
			_follow_legs()
## Degrees a shoe turns off its shin at most while the legs are on a wall, on a ladder, in the water or in the air (GameSpice Sim level 237):
## past about 45 the skin between them shears into a spike. 0 draws the shoes as posed. Drawing only.
var ankle_deg: float = 42.0:
	set(value):
		if _rate_ok("ankle_deg", value, "0: as posed"):
			ankle_deg = value
			_follow_legs()
## Metres behind the torso bone the gun hangs on the back through an emote, a climb or a swim (GameSpice Sim level 314): the stock bodies' back.
## A thinner body takes less, or the gun floats off it; more for one with a pack.
var sling_back: float = 0.17:
	set(value):
		if _rate_ok("sling_back", value, "0: on the bone"):
			sling_back = value
			_follow_legs()

## Hands the standing planter's settings to the legs; the state layer, which holds them, overrides it.
func _tell_stand() -> void:
	pass


## Hands the followed legs' settings to the native turn limit; the body layer, which has it, overrides it.
func _follow_legs() -> void:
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

var _mind_tune := true

## How a figure starts, stops and changes gait, each 0 for off (by speed alone). Needs GameSpice Sim (API 235); without it the figure keeps the plain rule.
## Leaving a stand with at least this acceleration (m/s2) goes straight into the run, or the sprint while the motion says `sprinting`, not through a few frames of walk. Set it between a game's walking and running starts.
var start_run_accel: float = 0.0:
	set(value):
		if value != start_run_accel:
			start_run_accel = value
			_mind_tune = true
## Slowing by more than this (m/s2) keeps a sprint until the run's exit speed, so a stop does not flash the run between the sprint and the walk.
var brake_accel: float = 0.0:
	set(value):
		if value != brake_accel:
			brake_accel = value
			_mind_tune = true
## Below this ground speed (m/s) the motion's `sprinting` alone is not drawn as a sprint: no sprint clip and no port arms at a walk with the key held.
var sprint_min_speed: float = 0.0:
	set(value):
		if value != sprint_min_speed:
			sprint_min_speed = value
			_mind_tune = true
## How fast the standing and crouched idle clips play, up to 15% to either side by the figure's variation seed; 0 is as authored: one bob a second, which reads as a metronome. Needs GameSpice Sim (API 319).
var idle_clip_rate: float = 0.35:
	set(value):
		if value != idle_clip_rate:
			idle_clip_rate = value
			_mind_tune = true
