class_name GSHumanoidFigureBatch
extends RefCounted

## Steps many [GSHumanoidFigure]s in one frame with each native bone step made once for all of them: every figure's script
## runs up to its restore, then one `GSSimFigureBatch` call restores them all, and the same for the upper body and the legs.
## Each figure's own steps keep their order, so the pose is the one [method GSHumanoidFigure.animate] makes figure by
## figure; what it saves is the engine's dispatch of a native call per figure and step. Without
## [method GSHumanoidNativeLegs.batches] it is that loop. One thread: a figure's nodes stay on the caller's.


## A queue for a game that poses a crowd one figure at a time: [method add] each figure (or pass this batch to
## [method GSPlayerFigure.pose]), then [method flush] once a frame. The queue's arrays are kept between frames.
var _figures: Array[GSHumanoidFigure] = []
var _speeds := PackedFloat64Array()
var _deltas := PackedFloat64Array()
var _count := 0


## Queues [param figure] to be animated at [param speed] over [param delta] on the next [method flush].
func add(figure: GSHumanoidFigure, speed: float, delta: float) -> void:
	if _count == _figures.size():
		_figures.append(figure)
		_speeds.append(speed)
		_deltas.append(delta)
	else:
		_figures[_count] = figure
		_speeds[_count] = speed
		_deltas[_count] = delta
	_count += 1


## How many figures are queued.
func queued() -> int:
	return _count


## Animates every queued figure ([method animate_all]) and empties the queue. Returns how many there were.
func flush() -> int:
	var count := _count
	if count == 0:
		return 0
	_count = 0
	animate_all(_figures, _speeds, _deltas, count)
	for i in count:
		_figures[i] = null
	return count


## [method GSHumanoidFigure.animate] for each of [param figures] at its entry of [param speeds] over its entry of
## [param deltas] (a figure posed through [method GSHumanoidFigure.pose] takes [method GSHumanoidFigure.frame_delta]).
## [param count] limits it to the first that many (-1: all of them). A figure listed more than once (a game that carried
## its step over) counts each entry against its step rate but is posed once, over their summed time at the last speed:
## only the last pose would be drawn.
static func animate_all(figures: Array, speeds: PackedFloat64Array, deltas: PackedFloat64Array, count: int = -1) -> void:
	var n := figures.size() if count < 0 else mini(count, figures.size())
	var due: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a call
	for i in n:
		var f: GSHumanoidFigure = figures[i]
		f._frame_tf_on = true
		if f._step_count(speeds[i], deltas[i]):
			if not f._due:
				f._due = true
				due.append(f)
		elif not f._due:
			f._step_shut()
	var batch := GSHumanoidNativeLegs.batch()
	var live: Array[GSHumanoidFigure] = []
	for f in due:
		f._due = false
		# A later skipped entry may have shut the frame's cached transform.
		f._frame_tf_on = true
		if not f._step_due():
			f._step_shut()
		elif batch != null:
			live.append(f)
		else:
			f._step_restore(null)
			f._step_upper(null)
			f._step_lower(null)
			f._step_close()
			f._step_shut()
	if live.is_empty():
		return
	var calls: Array = []
	for f in live:
		f._step_restore(calls)
	if not calls.is_empty():
		batch.call(&"restore", calls)
	_clips(live)
	_upper(batch, live)
	_lower(batch, live)
	for f in live:
		f._step_close()
		f._step_shut()


## Every figure's clip step in one `GSSimClipBatch` call (stepped on [member GSHumanoidNativeClips.threads] threads, the
## skeletons written here in order); a figure without the native player steps its clip itself.
static func _clips(live: Array[GSHumanoidFigure]) -> void:
	var group := GSHumanoidNativeClips.group()
	if group == null:
		return
	var calls: Array = []  # perf-lint: allow all one flat call list a frame
	var queued: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a frame
	for f in live:
		var at := calls.size()
		f._step_clip(calls)
		if calls.size() > at:
			queued.append(f)
	if queued.is_empty():
		return
	var matched: PackedFloat64Array = group.call(&"step", calls, GSHumanoidNativeClips.threads)  # perf-lint: allow dynamic_call the native player is reached by name only
	for i in queued.size():
		queued[i]._clip_done(matched[i])


static func _upper(batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:
	var calls: Array = []
	var queued: Array[GSHumanoidFigure] = []
	for f in live:
		var at := calls.size()
		f._step_upper(calls)
		if calls.size() > at:
			queued.append(f)
	if queued.is_empty():
		return
	var grips: PackedVector3Array = batch.call(&"upper", calls)
	for i in queued.size():
		queued[i]._upper_done(grips[i])


static func _lower(batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:
	var calls: Array = []
	var queued: Array[GSHumanoidFigure] = []
	for f in live:
		var at := calls.size()
		f._step_lower(calls)
		if calls.size() > at:
			queued.append(f)
	if queued.is_empty():
		return
	var held: PackedByteArray = batch.call(&"lower", calls)
	for i in queued.size():
		queued[i]._lower_done(held[i] != 0)
