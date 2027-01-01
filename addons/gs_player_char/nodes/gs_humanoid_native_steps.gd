class_name GSHumanoidNativeSteps
extends RefCounted

## [method GSHumanoidFigureBatch.animate_all]'s first loop in GameSpice Sim: `GSSimFigureSteps` owns every figure's step
## counters, looks at all of them from the cameras, and returns only the figures to pose, to stand on the floor or to give
## another body. Figures are animated only with GameSpice Sim.

const STEPS_CLASS := &"GSSimFigureSteps"
## The numbers `read` and `write` take for a figure's counters, in the order `join` takes them.
enum Field { FRAME, STEP, OWED, DRAWN, DISTANCE, SEEN, DETAIL, GRIP_AGE, GRIP_STALE }

static var _steps: RefCounted = null
static var _asked := false


## The shared native list, or null without GameSpice Sim: nothing is animated then.
# hot-script: rules runs once at load or setup: shared native object made or fetched once. Per-tick work here: WRITE IT IN RUST.
static func shared() -> RefCounted:
	if not _asked:
		_asked = true
		if ClassDB.class_exists(STEPS_CLASS):
			_steps = ClassDB.instantiate(STEPS_CLASS)
	return _steps


## Tells the list how the model of the figure in [param slot] was built ([param base]), for its floor plan.
# hot-script: rules runs once per figure. Per-tick work here: WRITE IT IN RUST.
static func stands(slot: int, base: Transform3D) -> void:
	shared().call(&"stand_body", slot, base)



## Forgets the frame's camera ([method GSHumanoidFrames.forget_camera]).
static func forget_camera() -> void:
	if _steps != null:
		_steps.call(&"forget_camera")
