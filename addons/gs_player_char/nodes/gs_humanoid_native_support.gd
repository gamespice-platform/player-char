class_name GSHumanoidNativeSupport
extends RefCounted

## A figure's support hand on its gun ([method GSHumanoidFigure._reach_support], [method GSHumanoidFigure._wrap_support]) and
## its overlay clips' bones ([method GSHumanoidFigure._apply_overlays]) in GameSpice Sim: one `GSSimSupportHand` and one
## `GSSimFigureOverlay` per figure own the measured hand, the stretched arm, the clips' first frames and the rotations last
## drawn. The figure says where the hand goes and which clip plays; [GSHumanoidFigureBatch] puts every hand of a frame on its
## gun, and eases the fingers after it, in one call. Without the classes or with [member native] off it is done in script.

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


## Whether the loaded library has the classes and the batched hold.
static func available() -> bool:
	return ClassDB.class_exists(HAND_CLASS) and ClassDB.class_exists(OVERLAY_CLASS) \
		and ClassDB.class_has_method(BATCH_CLASS, &"hold")


## One figure's native support hand, or null for the script.
static func hand() -> RefCounted:
	return ClassDB.instantiate(HAND_CLASS) if native and available() else null


## One figure's native overlay, or null for the script.
static func overlay() -> RefCounted:
	return ClassDB.instantiate(OVERLAY_CLASS) if native and available() else null
