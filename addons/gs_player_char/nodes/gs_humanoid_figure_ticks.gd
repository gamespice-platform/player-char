extends Node

## The one node that runs every [GSHumanoidFigure]'s frame when [member GSHumanoidFigure.central_tick] is on: a crowd costs one engine dispatch, not a `_process` each. The figure makes it, hangs it on the root
## and keeps it on the main loop's metadata. GameSpice Sim's `GSSimFigureTicks` holds the list, runs the frame of each figure that has one and poses those due in one `animate_all`;
## a figure whose switch went off leaves the list, so turning the switch off hands every `_process` back. Without the library there is no list.

const NATIVE_CLASS := &"GSSimFigureTicks"

## `GSHumanoidFigure.lift_range`, told by its setter: naming the class here would be a cyclic reference.
static var lift_range := 0.0
## [GSHumanoidFigureBatch], whose `animate_all` poses the due figures: filled by the first figure, for the same reason.
static var batch: Script = null

## Call every figure this frame, due or not: the switch went off and each one has to leave.
var ask_all := false
var _native: RefCounted = null


func _init() -> void:
	if ClassDB.class_exists(NATIVE_CLASS):
		_native = ClassDB.instantiate(NATIVE_CLASS)
	else:
		set_process(false)


func join(figure: Node) -> void:
	var slot: int = _native.join(figure, figure.auto_animate)
	figure._tick_slot = slot
	figure._tick_native = _native
	_native.settle(slot, figure._lift_at)
	figure._tick_follow()


## How many figures are on the list (one told to stop ticking stays on it). For a suite.
func count() -> int:
	return _native.count() if _native != null else 0


# native-twin: GSSimFigureTicks.run
func _process(delta: float) -> void:
	_native.run(Engine.get_process_frames(), delta, lift_range, ask_all, batch)
