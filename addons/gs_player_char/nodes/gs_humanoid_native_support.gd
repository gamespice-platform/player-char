class_name GSHumanoidNativeSupport
extends RefCounted

## A figure's support hand on its gun ([method GSHumanoidFigure._reach_support], [method GSHumanoidFigure._wrap_support]) and overlay clips' bones ([method GSHumanoidFigure._apply_overlays]) in GameSpice Sim: one `GSSimSupportHand` and
## `GSSimFigureOverlay` per figure own the measured hand, stretched arm, clips' first frames and last drawn rotations. The figure says where the hand goes and which clip plays; [GSHumanoidFigureBatch] puts every hand of a frame
## on its gun, and eases the fingers after it, in one call. Without the classes or with [member native] off it is done in script.

const HAND_CLASS := &"GSSimSupportHand"
const OVERLAY_CLASS := &"GSSimFigureOverlay"
const BATCH_CLASS := &"GSSimFigureBatch"

## Draw them natively. Read when a figure is made: one already made keeps the side it started on.
static var native := true

## Doubles in one figure's row: target, pole and up, then the reach, wrap and seat weights and the bits below.
const VALUES := 13
## The target is the grip the carry solves this tick.
const AT_GRIP := 1
## No reach, or no palm seat, unless that grip is finite.
const REACH_ON_GRIP := 2
const SEAT_ON_GRIP := 4
## The carry drew the arm this tick.
const HELD := 8

## The methods a [GSHumanoidFigure] subclass may override that a native support hand does not call.
const HOOKS: PackedStringArray = ["_apply_support", "_close_support", "_reach_support", "_wrap_support", "_reach_weight",
	"_wrap_weight", "_cup"]


## Whether the loaded library has the classes and the batched hold.
static func available() -> bool:
	return ClassDB.class_exists(HAND_CLASS) and ClassDB.class_exists(OVERLAY_CLASS) \
		and ClassDB.class_has_method(BATCH_CLASS, &"hold")


## One figure's native support hand, or null for the script: also when [param figure]'s script overrides one of [constant HOOKS].
static func hand(figure: Object) -> RefCounted:
	if not native or not available() or overridden(figure, HOOKS, "support hand"):
		return null
	return ClassDB.instantiate(HAND_CLASS)


## Whether [param figure]'s script overrides one of [param hooks] of [GSHumanoidFigure], matched by name: naming the class here
## would be a cyclic reference.
static func overridden(figure: Object, hooks: PackedStringArray, system: String) -> bool:
	var base: Script = figure.get_script()
	while base != null and base.get_global_name() != &"GSHumanoidFigure":
		base = base.get_base_script()
	return base != null and GSNativeHooks.overridden(figure, base, hooks, system)


## One figure's native overlay, or null for the script.
static func overlay() -> RefCounted:
	return ClassDB.instantiate(OVERLAY_CLASS) if native and available() else null
