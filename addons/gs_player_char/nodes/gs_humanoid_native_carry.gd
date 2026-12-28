class_name GSHumanoidNativeCarry
extends RefCounted

## [method GSHumanoidCarryPose.step] in GameSpice Sim: one `GSSimCarryState` per carry owns the weight, aim, reload and swap
## eases and the kick, bolt and sway clocks. [GSHumanoidFigureBatch] steps every figure's in the call that steps its mind.
## The carry pushes what changed ([method GSHumanoidCarryPose.fired], `raised`, ...) and mirrors the eases for its readers.

const STATE_CLASS := &"GSSimCarryState"
const POSE_CLASS := &"GSSimFigurePose"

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


## `GSSimCarryWords`, for [method GSHumanoidCarryPose.step]; null without GameSpice Sim.
static var words: RefCounted = ClassDB.instantiate(&"GSSimCarryWords") if ClassDB.class_exists(&"GSSimCarryWords") else null


## One carry's native state.
static func make() -> RefCounted:
	return ClassDB.instantiate(STATE_CLASS)
