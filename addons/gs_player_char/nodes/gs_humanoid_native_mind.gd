class_name GSHumanoidNativeMind
extends RefCounted

## What a figure decides each step before posing, in GameSpice Sim: one `GSSimFigureMind` per figure owns movement state, stance and hold blends,
## the clip and the legs' turn, reads motion and casts wall rays. The figure pushes changed settings; [GSHumanoidFigureBatch] steps every
## figure of a frame in one call.

const MIND_CLASS := &"GSSimFigureMind"

## `flags`' bits, in order.
enum Flag { DOWNED, PROPPED, SEATED, DRIVING, SPRINTING, ZOMBIE_GAIT, OVERLAY, OVERLAY_LOOP, ACTION, ACTION_FULL, ON_SPRINT,
	ANIM, HAS_DRIVE, HAS_SLIDE, HAS_ZOMBIE_IDLE, HAS_ZOMBIE_WALK, HAS_SPRINT, AIR, HAS_AIR_TUCK, SLUNG }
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
	GSHumanoidClips.SPRINT, GSHumanoidClips.SLIDE, GSHumanoidClips.ZOMBIE_IDLE, GSHumanoidClips.ZOMBIE_WALK, GSHumanoidClips.AIR_TUCK]


## One figure's native mind.
static func make() -> RefCounted:
	return ClassDB.instantiate(MIND_CLASS)
