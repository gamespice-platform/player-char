class_name GSHumanoidNativeCarry
extends RefCounted

## [method GSHumanoidCarryPose.step] in GameSpice Sim: one `GSSimCarryState` per carry owns the weight, aim, reload and swap
## eases and the kick, bolt and sway clocks. [GSHumanoidFigureBatch] steps every figure's in the call that steps its mind.
## The carry pushes what changed ([method GSHumanoidCarryPose.fired], `raised`, ...) and mirrors the eases for its readers.

const STATE_CLASS := &"GSSimCarryState"
const BATCH_CLASS := &"GSSimFigureBatch"
const POSE_CLASS := &"GSSimFigurePose"

## Step natively. Read when a carry is made: one already made keeps the side it started on.
static var native := true
static var _known := -1
static var _walls := -1

## `flags`' bits.
const RAISED := 1
const RELOADING := 2
const SWITCHING := 4
const STYLED := 8
const EXPLICIT := 16

## What `GSSimFigureBatch.mind_carry` adds to a mind's row: these `BITS`, and the four eases after its `COUNT`.
const OUT_STEPPED := 64
const OUT_CHANGED := 128
const EASES := 4

## The methods a [GSHumanoidCarryPose] subclass may override that the native carry does not call.
const HOOKS: PackedStringArray = ["step", "apply", "ease_due", "ease_fingers", "ease_fingers_undrawn", "_apply_script",
	"_support", "_turn_fingers", "_ease_fingers_from_last", "_record_fingers", "free_weight", "ease_done"]


## Whether the loaded library steps a carry, alone and batched, and draws from what it stepped; asked once.
static func available() -> bool:
	if _known < 0:
		var all := ClassDB.class_has_method(STATE_CLASS, &"clocks") and ClassDB.class_has_method(BATCH_CLASS, &"mind_carry") \
				and ClassDB.class_has_method(POSE_CLASS, &"set_carry_state")
		_known = 1 if all else 0
	return _known == 1


## Whether the native state draws the gun back from a wall (`wall`); an older library leaves a walled gun to the script's arm.
static func walls() -> bool:
	if _walls < 0:
		_walls = 1 if ClassDB.class_has_method(STATE_CLASS, &"wall") else 0
	return _walls == 1


## Whether a wall pulls [param carry]'s gun back that its native state cannot draw.
static func walled(carry: GSHumanoidCarryPose) -> bool:
	return carry.wall_pull > 0.0 and (carry._state == null or not walls())


## One carry's native state, or null for the script.
static func make() -> RefCounted:
	if not native or not available():
		return null
	return ClassDB.instantiate(STATE_CLASS)
