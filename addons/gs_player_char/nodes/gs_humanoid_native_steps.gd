class_name GSHumanoidNativeSteps
extends RefCounted

## [method GSHumanoidFigureBatch.animate_all]'s first loop in GameSpice Sim: `GSSimFigureSteps` owns every batched
## figure's step counters, looks at all of them from the cameras, and returns only the figures to pose, to stand on the
## floor or to give another body. Without the class or with [member native] off the batch asks each figure in script.

const STEPS_CLASS := &"GSSimFigureSteps"
## The numbers `read` and `write` take for a figure's counters, in the order `join` takes them.
enum Field { FRAME, STEP, OWED, DRAWN, DISTANCE, SEEN, DETAIL, GRIP_AGE, GRIP_STALE }

## Count the batch's figures natively. Read every call, so it can be switched while figures are drawn.
static var native := true
static var _steps: RefCounted = null
static var _asked := false
static var _revision := -1
static var _binds := -1


## The shared native list, or null for the script loop.
static func shared() -> RefCounted:
	if not native:
		return null
	if not _asked:
		_asked = true
		if ClassDB.class_exists(STEPS_CLASS):
			_steps = ClassDB.instantiate(STEPS_CLASS)
	return _steps


## Whether the list also keeps each figure's skeleton, legs and limits (`bind_body`), so a frame's restore and lower take slots;
## an older library is handed them figure by figure.
static func binds() -> bool:
	if _binds < 0:
		_binds = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"bind_body") else 0
	return native and _binds == 1


## Whether the list has not been told the ranges of tuning [param revision] yet; the caller tells it now.
static func stale(revision: int) -> bool:
	if revision == _revision:
		return false
	_revision = revision
	return true


## Forgets the frame's camera ([method GSHumanoidFrames.forget_camera]).
static func forget_camera() -> void:
	if _steps != null:
		_steps.call(&"forget_camera")
