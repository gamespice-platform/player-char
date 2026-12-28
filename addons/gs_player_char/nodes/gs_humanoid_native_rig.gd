class_name GSHumanoidNativeRig
extends RefCounted

## A figure's arms for a frame in GameSpice Sim (the aim to its eased fingers): one `GSSimFigureRig`
## per figure keeps the figure's objects and its clip's bones, and [GSHumanoidFigureBatch] hands over one row of numbers a figure
## for all of them in one call.

const RIG_CLASS := &"GSSimFigureRig"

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
## What a slot keeps of a hold, and what a told figure says of this frame.
const HOLD_TWO_HANDED := 1
const HOLD_SHORT := 2
const HOLD_PLAN := 4
const HOLD_ARM := 8
const NOW_SEEN := 1
const NOW_NEAR := 2
const NOW_IN_RANGE := 4
const NOW_DOWNED := 8
const NOW_AIMS := 16
const NOW_EXPLICIT := 32
const NOW_GIVEN := 64
const NOW_TWISTED := 128
## The answer's bits.
const EASED := 1
const SUPPORTED := 2
## The support arm was already solved again after the ease; a library that never says so leaves that to the figure.
const RESOLVED := 4

static var _calls: Array = []  # perf-lint: allow untyped_array the native call's list: a rig, then its transform
static var _rows := PackedFloat64Array()
static var _figures: Array[Object] = []
## The figures whose slot keeps the hold, and their fifteen numbers each.
static var _steps: RefCounted = null
static var _told := PackedFloat64Array()
static var _told_figures: Array[Object] = []


## One figure's rig.
static func make() -> RefCounted:
	return ClassDB.instantiate(RIG_CLASS)


## Adds [param figure] to this frame's call.
static func queue(figure: Object, rig: RefCounted, to_figure: Transform3D, row: PackedFloat64Array) -> void:
	_calls.append(rig)
	_calls.append(to_figure)
	_rows.append_array(row)
	_figures.append(figure)


## Adds [param figure], whose slot in [param steps] keeps its hold, to this frame's call.
static func queue_told(figure: Object, steps: RefCounted, slot: int, now: int, pitch: float, twist: float, up: Vector3, under: float,
		speed: float, last: Vector3, grip: Vector3) -> void:
	_steps = steps
	_told_figures.append(figure)
	var at := _told.size()
	_told.resize(at + 15)
	_told[at] = slot
	_told[at + 1] = now
	_told[at + 2] = pitch
	_told[at + 3] = twist
	_told[at + 4] = up.x
	_told[at + 5] = up.y
	_told[at + 6] = up.z
	_told[at + 7] = under
	_told[at + 8] = speed
	_told[at + 9] = last.x
	_told[at + 10] = last.y
	_told[at + 11] = last.z
	_told[at + 12] = grip.x
	_told[at + 13] = grip.y
	_told[at + 14] = grip.z


## Draws every figure queued and tells each what came of it.
static func flush(batch: RefCounted) -> void:
	if not _told_figures.is_empty():
		var drawn: PackedFloat64Array = _steps.call(&"rigs", _told)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		for i in _told_figures.size():
			var at := i * (OUT + 1)
			_told_figures[i].set(&"_st_held", drawn[at + OUT] != 0.0)
			_told_figures[i].call(&"_rig_done", drawn, at)  # perf-lint: allow dynamic_call naming the figure's class here is a cyclic reference
		_told.clear()
		_told_figures.clear()
		_steps = null
	if _figures.is_empty():
		return
	var out: PackedFloat64Array = batch.call(&"rigs", _calls, _rows)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	for i in _figures.size():
		_figures[i].call(&"_rig_done", out, i * OUT)  # perf-lint: allow dynamic_call naming the figure's class here is a cyclic reference
	_calls.clear()
	_rows.clear()
	_figures.clear()
