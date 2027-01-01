class_name GSHumanoidNativeLegs
extends RefCounted

## Makes the GameSpice Sim objects that pose a figure's bones: `GSSimLegs` ([GSHumanoidLegs]) turns root and hips, holds and steps the feet
## and sets them on a wall; `GSSimTurnLimit` ([GSHumanoidTurnLimit]) caps limb turn; `GSSimFigurePose` bends the spine, draws the carry and
## puts the support hand on the foregrip. Reached through [ClassDB] by name; null without the extension, and a figure is then not posed.

const LEGS_CLASS := &"GSSimLegs"
const TURN_CLASS := &"GSSimTurnLimit"
const POSE_CLASS := &"GSSimFigurePose"
const BATCH_CLASS := &"GSSimFigureBatch"


## A `GSSimLegs` for one [GSHumanoidLegs].
static func legs() -> RefCounted:
	return ClassDB.instantiate(LEGS_CLASS)


## A `GSSimTurnLimit` over [param names], those in [param arm_names] at the arm rate.
static func turn_limit(names: Array[String], arm_names: Array[String]) -> RefCounted:
	var made: RefCounted = ClassDB.instantiate(TURN_CLASS)
	if made != null:
		made.call(&"setup", PackedStringArray(names), PackedStringArray(arm_names))
	return made


## A `GSSimFigurePose` for one [GSHumanoidFigure]'s aim, carry and support hand.
# hot-script: rules runs once per figure. Per-tick work here: WRITE IT IN RUST.
static func pose() -> RefCounted:
	return ClassDB.instantiate(POSE_CLASS)


## The `GSSimFigureBatch` that makes a frame's calls once for all its figures.
static func batch() -> RefCounted:
	return ClassDB.instantiate(BATCH_CLASS)
