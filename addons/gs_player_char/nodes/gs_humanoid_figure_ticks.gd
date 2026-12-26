extends Node

## The one node that runs every [GSHumanoidFigure]'s frame when [member GSHumanoidFigure.central_tick] is on: a crowd costs one engine dispatch and loop, not a `_process` each. The figure makes it, hangs it at the root's end
## and keeps it on the main loop's metadata. Each figure answers whether it stays listed, so turning the switch off hands every `_process` back. With GameSpice Sim's `GSSimFigureTicks` (reached by [ClassDB] name only) the ticker asks which
## figures have a frame to run (one still drawn where its floor was last found has none; places are written natively by the figure as it finds its floor). Without it every figure is called.

const NATIVE_CLASS := &"GSSimFigureTicks"

## Ask GameSpice Sim when it is loaded; read when the ticker is made. Off calls every figure, the fallback.
static var native := true
## `GSHumanoidFigure.lift_range`, told by its setter: naming the class here would be a cyclic reference.
static var lift_range := 0.0

## Call every figure this frame, due or not: the switch went off and each one has to leave.
var ask_all := false
## By slot with the native list (null: a free slot), else packed.
var _figures: Array = []
var _native: RefCounted = null
## Whether the list also leaves out figures too far or unseen to look for their floor; an older library calls them.
var _between := false
var _count := 0


func _init() -> void:
	if native and ClassDB.class_exists(NATIVE_CLASS):
		_native = ClassDB.instantiate(NATIVE_CLASS)
		_between = _native.has_method(&"due_between")


func join(figure: Node) -> void:
	_count += 1
	if _native == null:
		_figures.append(figure)
		return
	var slot: int = _native.join(figure, figure.auto_animate)
	if slot == _figures.size():
		_figures.append(figure)
	else:
		_figures[slot] = figure
	figure._tick_slot = slot
	figure._tick_native = _native
	_native.settle(slot, figure._lift_at)
	figure._tick_follow()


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


## The slots to call this frame.
# native-twin: GSSimFigureTicks.due_between
func _due() -> PackedInt32Array:
	if ask_all:
		return PackedInt32Array(range(_figures.size()))
	return _native.due_between(lift_range) if _between else _native.due()


func _process_native(frame: int, delta: float) -> void:
	for slot in _due():
		var figure: Variant = _figures[slot]
		if is_instance_valid(figure):
			if figure._central_step(frame, delta):
				continue
			figure._tick_slot = -1
			figure._tick_native = null
		elif typeof(figure) == TYPE_NIL:
			continue
		_figures[slot] = null
		_native.leave(slot)
		_count -= 1
