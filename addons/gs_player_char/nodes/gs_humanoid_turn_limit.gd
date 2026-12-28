class_name GSHumanoidTurnLimit
extends RefCounted

## Caps how fast a figure's limbs turn on screen, after everything that poses them (clip, blend, overlays, floor IK): off-pace strides, clip cuts or a foot let go can swing a limb 100 degrees in a frame or two, a pop.
## Each limb bone turns at most [code]rate * dt[/code] from where last drawn, reaching that rate over about [member ease] seconds (a turn cut to the cap in one frame is itself a corner);
## it slows as fast as the pose does, so it never swings past where the pose stopped. Drawing only: nothing a game simulates reads these bones.

const BONES: Array[String] = ["UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R",
	"UpperArm.L", "LowerArm.L", "UpperArm.R", "LowerArm.R"]
## The bones of [constant BONES] that a step's own arm rate governs.
const ARM_BONES: Array[String] = ["UpperArm.L", "LowerArm.L", "UpperArm.R", "LowerArm.R"]
## The leg bones of [constant BONES].
const LEG_BONES: Array[String] = ["UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]

## The bones this limit turns: [constant BONES] unless [method _init] was given others.
var names: Array[String] = BONES
## Seconds a bone takes to reach the rate cap from rest: each turns no further than [code]cap * dt / ease[/code] from where its last turn carries it, or from any point short of that (slowing down is free).
## A turn under the cap and that acceleration is drawn as posed. 0 is a hard cap.
var ease: float = 0.0:
	set(value):
		ease = maxf(value, 0.0)
		if _n != null and ease > 0.0:
			_n.call(&"set_ease", ease)  # perf-lint: allow dynamic_call only when the setting changes

## The leg bones (those [constant ARM_BONES] does not name) are drawn as posed while true: the floor IK is stepping a foot off its hold, and a leg held back from it drags the planted foot. Their drawn rotations are still recorded.
var free_legs: bool = false:
	set(value):
		free_legs = value
		if _n != null:
			_n.call(&"set_free_legs", value)  # perf-lint: allow dynamic_call only when the setting changes

## `GSSimTurnLimit` ([GSHumanoidNativeLegs]), which turns the bones and keeps what was drawn: `GSSimFigureSteps` steps and restores it.
var _n: RefCounted = null


## [param bones] are the bones to turn (names in [constant BONES]); [param ease_seconds] is [member ease].
func _init(bones: Array[String] = BONES, ease_seconds: float = 0.0) -> void:
	names = bones
	_n = GSHumanoidNativeLegs.turn_limit(bones, ARM_BONES)
	ease = ease_seconds


## Takes the bones' rotations as they are now as the drawn ones, after something posed them since the last step (the
## floor lift that follows a held-back step), so the next step turns from what was drawn. Nothing before a step.
# native-twin: GSSimTurnLimit.drawn_as
func drawn_as(skeleton: Skeleton3D) -> void:
	if _n != null:
		_n.call(&"drawn_as", skeleton)  # perf-lint: allow dynamic_call the native turn limit is reached by name only


## Whether the last step held a bone back (until it is restored).
# native-twin: GSSimTurnLimit.turned
func turned() -> bool:
	return _n != null and bool(_n.call(&"turned"))  # perf-lint: allow dynamic_call the native turn limit is reached by name only


## Forgets the last drawn pose: the next step draws the pose as it is (a figure rebuilt, respawned or put back in view).
# native-twin: GSSimTurnLimit.clear
func clear() -> void:
	if _n != null:
		_n.call(&"clear")  # perf-lint: allow dynamic_call the native turn limit is reached by name only
