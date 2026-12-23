class_name GSHumanoidNativeRig
extends RefCounted

## A figure's arms for a frame in GameSpice Sim ([method GSHumanoidFigure._apply_upper] to its eased fingers): one `GSSimFigureRig`
## per figure keeps the figure's objects and its clip's bones, and [GSHumanoidFigureBatch] hands over one row of numbers a figure
## for all of them in one call. Without the class, or with [member native] off, the same steps run as their own calls.

const RIG_CLASS := &"GSSimFigureRig"
const BATCH_CLASS := &"GSSimFigureBatch"

## Draw the arms in one call. Read when a figure is made: one already made keeps the side it started on.
static var native := true
static var _known := -1

## Doubles in a figure's row, and in its answer: the grip (3), the bits and the wrap's weight.
const ROW := 21
const OUT := 5

## The row's bits.
const AIM := 1
const TWIST := 2
const HELD := 4
const RANGE := 8
const DOWNED := 16
const GAME_GRIP := 32
const HANDED := 64
const GIVEN := 128
const TWO_HANDED := 256
const EXPLICIT := 512
const SHORT := 1024
const ON_BONE := 2048
## The answer's bits.
const EASED := 1
const SUPPORTED := 2
## The support arm was already solved again after the ease; a library that never says so leaves that to the figure.
const RESOLVED := 4

## The methods a [GSHumanoidFigure] subclass may override that the rig does not call.
const HOOKS: PackedStringArray = ["_apply_upper", "_upper_done", "_queue_hold", "_hold_done", "_fill_hold", "_support_target",
	"_support_on_node", "_support_node_local", "_game_grip"]

static var _calls: Array = []  # perf-lint: allow untyped_array the native call's list: a rig, then its transform
static var _rows := PackedFloat64Array()
static var _figures: Array[Object] = []


## Whether the loaded library has the class and the batched call; asked once.
static func available() -> bool:
	if _known < 0:
		_known = 1 if ClassDB.class_exists(RIG_CLASS) and ClassDB.class_has_method(BATCH_CLASS, &"rigs") else 0
	return _known == 1


## [param figure]'s rig, or null for the script: also when its script overrides one of [constant HOOKS]. The base is matched by
## name, as in [method GSHumanoidNativeMind.make].
static func make(figure: Object) -> RefCounted:
	if not native or not available():
		return null
	if GSHumanoidNativeSupport.overridden(figure, HOOKS, "figure rig"):
		return null
	return ClassDB.instantiate(RIG_CLASS)


## Adds [param figure] to this frame's call.
static func queue(figure: Object, rig: RefCounted, to_figure: Transform3D, row: PackedFloat64Array) -> void:
	_calls.append(rig)
	_calls.append(to_figure)
	_rows.append_array(row)
	_figures.append(figure)


## Draws every figure queued and tells each what came of it.
static func flush(batch: RefCounted) -> void:
	if _figures.is_empty():
		return
	var out: PackedFloat64Array = batch.call(&"rigs", _calls, _rows)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	for i in _figures.size():
		_figures[i].call(&"_rig_done", out, i * OUT)  # perf-lint: allow dynamic_call naming the figure's class here is a cyclic reference
	_calls.clear()
	_rows.clear()
	_figures.clear()
