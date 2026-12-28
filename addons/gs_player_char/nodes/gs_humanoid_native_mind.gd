class_name GSHumanoidNativeMind
extends RefCounted

## What a figure decides each step before posing ([method GSHumanoidFigure._step_state], [method GSHumanoidFigure._clip_for], [method GSHumanoidLegs.update]) in GameSpice Sim: one `GSSimFigureMind` per figure owns movement state,
## stance and hold blends and legs' turn, reads motion and casts wall rays. The figure pushes changed settings; [GSHumanoidFigureBatch] steps every figure of a frame in one call.
## The carry's and arms' own easing stay in script, told what the step decided. Without the class or with [member native] off the figure decides in script.

const MIND_CLASS := &"GSSimFigureMind"
const BATCH_CLASS := &"GSSimFigureBatch"

## Decide natively. Read when a figure is made: one already made keeps the side it started on.
static var native := true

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

## The methods a [GSHumanoidFigure] subclass may override that a native mind does not call.
const HOOKS: PackedStringArray = ["_step_state", "_clip_for", "_zombie_clip_for", "_sprint_clip_for", "_ease_stance",
	"_end_action_if_moved", "_gun_at_wall", "_tuck_in_air"]

## The states and clips by the library's numbers.
const STATES: Array[StringName] = [GSPlayerAnimState.IDLE, GSPlayerAnimState.WALK, GSPlayerAnimState.RUN,
	GSPlayerAnimState.CROUCH_IDLE, GSPlayerAnimState.CROUCH_WALK, GSPlayerAnimState.JUMP, GSPlayerAnimState.FALL,
	GSPlayerAnimState.LAND, GSPlayerAnimState.CLIMB, GSPlayerAnimState.SWIM, GSPlayerAnimState.DEAD]
const CLIPS: Array[StringName] = [GSHumanoidClips.IDLE, GSHumanoidClips.IDLE_GUN, GSHumanoidClips.WALK,
	GSHumanoidClips.WALK_GUN, GSHumanoidClips.RUN, GSHumanoidClips.RUN_GUN, GSHumanoidClips.CROUCH,
	GSHumanoidClips.CROUCH_WALK, GSHumanoidClips.JUMP, GSHumanoidClips.FALL, GSHumanoidClips.LAND, GSHumanoidClips.DEATH,
	GSHumanoidClips.CRAWL, GSHumanoidClips.SIT, GSHumanoidClips.DRIVE, GSHumanoidClips.CLIMB, GSHumanoidClips.SWIM,
	GSHumanoidClips.SPRINT, GSHumanoidClips.SLIDE, GSHumanoidClips.ZOMBIE_IDLE, GSHumanoidClips.ZOMBIE_WALK, GSHumanoidClips.AIR_TUCK]


## Whether the loaded library has the class and its batched step, and decides as the script does: below `API` 3 it lacks the
## hold over the touch between two hops ([method GSPlayerAnimState._hop_touch]), so the figure decides in script.
static func available() -> bool:
	return ClassDB.class_exists(MIND_CLASS) and ClassDB.class_has_method(BATCH_CLASS, &"mind") \
		and ClassDB.class_get_integer_constant(MIND_CLASS, &"API") >= 3


## Whether the loaded mind also picks the clips of a body off the floor ([method GSHumanoidFigure._tuck_in_air]): every [method available] one does.
static var tucks := available()


## [param figure]'s native mind, or null for the script: also when its script overrides one of [constant HOOKS]. The base is
## matched by name: naming [GSHumanoidFigure]'s class here would be a cyclic reference.
static func make(figure: Object) -> RefCounted:
	if not native or not available():
		return null
	var base: Script = figure.get_script()
	while base != null and base.get_global_name() != &"GSHumanoidFigure":
		base = base.get_base_script()
	if base != null and GSNativeHooks.overridden(figure, base, HOOKS, "figure mind"):
		return null
	return ClassDB.instantiate(MIND_CLASS)
