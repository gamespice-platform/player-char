extends Node

## The one node that runs every [GSHumanoidFigure]'s frame when [member GSHumanoidFigure.central_tick] is on: a crowd
## of thirty-three costs one engine dispatch and one loop instead of a `_process` each. The figure makes it, hangs it at
## the end of the root and keeps it on the main loop's metadata. Each figure answers whether it stays on the list, so
## turning the switch off hands every figure its own `_process` back.
##
## With GameSpice Sim's `GSSimFigureTicks` loaded (reached through [ClassDB] by name only) the ticker asks it which
## figures have a frame to run: one still drawn where its floor was last found has none, and is not called. The places
## compared are the native side's own, written by the figure when it finds its floor. Without it every figure is called.

const NATIVE_CLASS := &"GSSimFigureTicks"

## Ask GameSpice Sim when it is loaded; read when the ticker is made. Off calls every figure, the fallback.
static var native := true

## Call every figure this frame, due or not: the switch went off and each one has to leave.
var ask_all := false
## By slot with the native list (null: a free slot), else packed.
var _figures: Array = []
var _native: RefCounted = null
var _count := 0


func _init() -> void:
	if native and ClassDB.class_exists(NATIVE_CLASS):
		_native = ClassDB.instantiate(NATIVE_CLASS)


func join(figure: Node) -> void:
	_count += 1
	if _native == null:
		_figures.append(figure)
		return
	var slot: int = _native.call(&"join", figure, figure.auto_animate)
	if slot == _figures.size():
		_figures.append(figure)
	else:
		_figures[slot] = figure
	figure._tick_slot = slot
	figure._tick_native = _native
	_native.call(&"settle", slot, figure._lift_at)


## How many figures are on the list (one told to stop ticking stays on it). For a suite.
func count() -> int:
	return _count


## Whether GameSpice Sim says which figures are due. For a suite.
func is_native() -> bool:
	return _native != null


func _process(delta: float) -> void:
	var frame := Engine.get_process_frames()
	if _native != null:
		_process_native(frame, delta)
		return
	var kept := 0
	for i in _figures.size():
		var figure: Variant = _figures[i]
		if is_instance_valid(figure) and figure._central_step(frame, delta):
			_figures[kept] = figure
			kept += 1
	_figures.resize(kept)
	_count = kept


func _process_native(frame: int, delta: float) -> void:
	var due: PackedInt32Array = PackedInt32Array(range(_figures.size())) if ask_all else _native.call(&"due")
	for slot in due:
		var figure: Variant = _figures[slot]
		if is_instance_valid(figure):
			if figure._central_step(frame, delta):
				continue
			figure._tick_slot = -1
			figure._tick_native = null
		elif typeof(figure) == TYPE_NIL:
			continue
		_figures[slot] = null
		_native.call(&"leave", slot)
		_count -= 1
