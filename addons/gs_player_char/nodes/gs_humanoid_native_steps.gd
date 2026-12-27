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
static var _plans := -1
static var _tells := -1
static var _minds := -1
static var _holds := -1

## What a planned lower does without calling: a figure whose class overrides one keeps its floor plan in script.
const PLAN_HOOKS: PackedStringArray = ["_floor_plan", "_drop_flight", "_model_transform", "_lower_native", "_on_a_floor", "_plan_row", "_plan_bits", "_told_row"]
const PLAN_LEG_HOOKS: PackedStringArray = ["holding"]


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



## Whether the list also keeps what a figure holds (`hold_rig`), so its arms take fifteen numbers a frame (`rigs`).
static func holds() -> bool:
	if _holds < 0:
		_holds = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"hold_rig") else 0
	return native and _holds == 1 and GSHumanoidNativeClips.steps()


## Whether the list also decides what the feet do on the floor (`lower_plan`); an older library is told it, figure by figure.
static func plans() -> bool:
	if _plans < 0:
		_plans = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"lower_plan") else 0
	return native and _plans == 1


## Whether the list keeps what only a setting changes of a planned lower (`limits_body`), so a step tells it seven values
## (`lower_told`) and not thirty.
static func tells() -> bool:
	if _tells < 0:
		_tells = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"lower_told") else 0
	return native and _tells == 1


## Whether the list also steps the minds of its figures by slot (`bind_mind`, `minds`), with their carries; an older library
## is handed mind, motion and transform every step.
static func minds() -> bool:
	if _minds < 0:
		_minds = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"minds") else 0
	return native and _minds == 1


## Whether a settled figure's whole step may run there in one call ([GSHumanoidFigureFrame]); can be switched off apart.
static var whole := true
static var _frames := -1
static var _overs := -1
static var _eases := -1


## Whether the list takes a settled figure's whole step (`frames`); an older library is called pass by pass.
static func frames() -> bool:
	if _frames < 0:
		_frames = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"frames") else 0
	return native and whole and _frames == 1


## Whether settled figures may be read, stepped and written back there in one call ([method GSHumanoidFigureFrame.crowd]);
## can be switched off apart.
static var crowded := true
static var _crowds := -1


## Whether the list steps settled figures off their nodes (`crowd`); an older library is handed a row each.
static func crowds() -> bool:
	if _crowds < 0:
		_crowds = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"crowd") else 0
	return crowded and _crowds == 1 and frames()


## Whether a whole step can play a flinch over the arms (`frame_over`).
static func overs() -> bool:
	if _overs < 0:
		_overs = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"frame_over") else 0
	return _overs == 1


## Whether the whole step eases a figure out of a clip cut (GameSpice Sim level 169).
static func eases() -> bool:
	if _eases < 0:
		_eases = 1 if ClassDB.class_exists(STEPS_CLASS) and ClassDB.class_has_method(STEPS_CLASS, &"frame_ease") else 0
	return _eases == 1


## Tells the list how the model of the figure in [param slot] was built ([param base]), for its floor plan; false when the
## plan stays in script.
static func stands(figure: Object, legs: GSHumanoidLegs, slot: int, base: Transform3D) -> bool:
	if not plans() or GSHumanoidNativeSupport.overridden(figure, PLAN_HOOKS, "floor plan") \
			or GSNativeHooks.overridden(legs, GSHumanoidLegs, PLAN_LEG_HOOKS, "floor plan"):
		return false
	shared().call(&"stand_body", slot, base)
	return true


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
