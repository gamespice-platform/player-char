class_name GSHumanoidNativeMind
extends RefCounted

## What a figure decides each step before it is posed ([method GSHumanoidFigure._step_state], [method GSHumanoidFigure._clip_for]
## and [method GSHumanoidLegs.update]) in GameSpice Sim: one `GSSimFigureMind` per figure owns the movement state, the stance
## and hold blends and the legs' turn, reads the motion and casts the wall rays. The figure pushes its settings when one
## changes; [GSHumanoidFigureBatch] steps every figure of a frame in one call. The carry's and the arms' own easing stay in
## script, told what the step decided. Without the class or with [member native] off the figure decides in script.

const MIND_CLASS := &"GSSimFigureMind"
const BATCH_CLASS := &"GSSimFigureBatch"

## Decide natively. Read when a figure is made: one already made keeps the side it started on.
static var native := true

## `flags`' bits, in order.
enum Flag { DOWNED, PROPPED, SEATED, DRIVING, SPRINTING, ZOMBIE_GAIT, OVERLAY, OVERLAY_LOOP, ACTION, ACTION_FULL, ON_SPRINT,
	ANIM, HAS_DRIVE, HAS_SLIDE, HAS_ZOMBIE_IDLE, HAS_ZOMBIE_WALK, HAS_SPRINT }
## `step`'s bits.
const IN_TREE := 1
const GRIP := 2
const TWO_HANDED := 4
const ON_WALL := 8
## What a step returns for a figure, in order; `BITS` holds the `OUT_` bits below.
enum Out { STATE, BITS, CROUCH, FOLD, SPRINT, CLIMB, SUPPORT, TWIST, ALONG, CLIP, RATE, COUNT }
const OUT_STOP := 1
const OUT_CARRYING := 2
const OUT_PUMPING := 4
const OUT_STANDING := 8
const OUT_BACKWARD := 16
const OUT_SPRINT_CLIP := 32
## Clip numbers that are not in [constant CLIPS]: the figure's full-body action, and its own propped and crawl clips.
const CLIP_ACTION := -1
const CLIP_PROPPED := -2

## The states and clips by the library's numbers.
const STATES: Array[StringName] = [GSPlayerAnimState.IDLE, GSPlayerAnimState.WALK, GSPlayerAnimState.RUN,
	GSPlayerAnimState.CROUCH_IDLE, GSPlayerAnimState.CROUCH_WALK, GSPlayerAnimState.JUMP, GSPlayerAnimState.FALL,
	GSPlayerAnimState.LAND, GSPlayerAnimState.CLIMB, GSPlayerAnimState.SWIM, GSPlayerAnimState.DEAD]
const CLIPS: Array[StringName] = [GSHumanoidClips.IDLE, GSHumanoidClips.IDLE_GUN, GSHumanoidClips.WALK,
	GSHumanoidClips.WALK_GUN, GSHumanoidClips.RUN, GSHumanoidClips.RUN_GUN, GSHumanoidClips.CROUCH,
	GSHumanoidClips.CROUCH_WALK, GSHumanoidClips.JUMP, GSHumanoidClips.FALL, GSHumanoidClips.LAND, GSHumanoidClips.DEATH,
	GSHumanoidClips.CRAWL, GSHumanoidClips.SIT, GSHumanoidClips.DRIVE, GSHumanoidClips.CLIMB, GSHumanoidClips.SWIM,
	GSHumanoidClips.SPRINT, GSHumanoidClips.SLIDE, GSHumanoidClips.ZOMBIE_IDLE, GSHumanoidClips.ZOMBIE_WALK]


## Whether the loaded library has the class and its batched step.
static func available() -> bool:
	return ClassDB.class_exists(MIND_CLASS) and ClassDB.class_has_method(BATCH_CLASS, &"mind")


## One figure's native mind, or null for the script.
static func make() -> RefCounted:
	if not native or not available():
		return null
	return ClassDB.instantiate(MIND_CLASS)
