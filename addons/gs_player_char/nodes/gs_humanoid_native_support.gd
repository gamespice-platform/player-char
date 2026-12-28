class_name GSHumanoidNativeSupport
extends RefCounted

## A figure's support hand on its gun ([method GSHumanoidFigure._apply_support]) and overlay clips' bones ([method GSHumanoidFigure._apply_overlays]) in GameSpice Sim: one `GSSimSupportHand` and
## `GSSimFigureOverlay` per figure own the measured hand, stretched arm, clips' first frames and last drawn rotations. The figure says where the hand goes and which clip plays; [GSHumanoidFigureBatch] puts every hand of a frame
## on its gun, and eases the fingers after it, in one call.

const HAND_CLASS := &"GSSimSupportHand"
const OVERLAY_CLASS := &"GSSimFigureOverlay"

## Doubles in one figure's row: target, pole and up, then the reach, wrap and seat weights and the bits below.
const VALUES := 13
## The target is the grip the carry solves this tick.
const AT_GRIP := 1
## No reach, or no palm seat, unless that grip is finite.
const REACH_ON_GRIP := 2
const SEAT_ON_GRIP := 4
## The carry drew the arm this tick.
const HELD := 8


## One figure's native support hand.
static func hand() -> RefCounted:
	return ClassDB.instantiate(HAND_CLASS)


## One figure's native overlay.
static func overlay() -> RefCounted:
	return ClassDB.instantiate(OVERLAY_CLASS)
