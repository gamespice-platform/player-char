class_name GSHumanoidFigureBatch
extends RefCounted

## Steps many [GSHumanoidFigure]s in one frame with each native bone step made once for all: every figure's script runs up to its restore, then one `GSSimFigureBatch` call restores all, likewise for upper body and legs.
## Each figure's steps keep their order, so the pose matches figure-by-figure [method GSHumanoidFigure.animate]; it saves the native call dispatch per figure and step.
## Without [method GSHumanoidNativeLegs.batches] it is that loop. One thread: a figure's nodes stay on the caller's.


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


## [method GSHumanoidFigure.animate] for each of [param figures] at its entry of [param speeds] over its entry of [param deltas] (a figure posed through [method GSHumanoidFigure.pose] takes [method GSHumanoidFigure.frame_delta]).
## [param count] limits it to the first that many (-1: all). A figure listed more than once (a game that carried its step over) counts each entry against its step rate
## but is posed once, over their summed time at the last speed: only the last pose would be drawn.
static func animate_all(figures: Array, speeds: PackedFloat64Array, deltas: PackedFloat64Array, count: int = -1) -> void:
	var n := figures.size() if count < 0 else mini(count, figures.size())
	var batch := GSHumanoidNativeLegs.batch()
	var live: Array[GSHumanoidFigure] = []
	var steps := GSHumanoidNativeSteps.shared()
	if steps != null:
		_open_native(steps, figures, speeds, deltas, n, batch, live)
	else:
		_open(figures, speeds, deltas, n, batch, live)
	if live.is_empty():
		return
	_restore(batch, live)
	_clips(live)
	_upper(batch, live)
	_lower(batch, live)
	_close(live)


## Undoes every figure's last limits and legs: by slot for those the native list has the bones of, else by their own rows.
static func _restore(batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:
	var calls: Array = []  # perf-lint: allow all one flat call list a frame
	var slots := PackedInt32Array()
	var by_slot := GSHumanoidNativeSteps.binds() and GSHumanoidNativeLegs.restores()
	for f in live:
		if by_slot and f._step_bound:
			slots.append(f._step_slot)
		else:
			f._step_restore(calls)
	if not slots.is_empty():
		GSHumanoidNativeSteps.shared().restore(slots)
	if not calls.is_empty():
		batch.call(&"restore", calls)  # perf-lint: allow dynamic_call the native batch is reached by name only


## Ends every figure's step, the native counters of all in one call when the list takes slots.
static func _close(live: Array[GSHumanoidFigure]) -> void:
	var slots := PackedInt32Array()
	var by_slot := GSHumanoidNativeSteps.binds()
	for f in live:
		f._step_close()
		if by_slot and f._step_slot >= 0:
			slots.append(f._step_slot)
			f._frame_tf_on = false
			f._frame_tf_ok = false
		else:
			f._step_shut()
	if not slots.is_empty():
		GSHumanoidNativeSteps.shared().shut_all(slots)


## Counts each figure's entries and starts the step of those due, into [param live] when there is a [param batch].
static func _open(figures: Array, speeds: PackedFloat64Array, deltas: PackedFloat64Array, n: int, batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:  # perf-lint: allow untyped_array the callers' lists are Array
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
	for f in due:
		f._due = false
		# A later skipped entry may have shut the frame's cached transform.
		f._frame_tf_on = true
		_start(f, f._step_due(), batch, live)


# hot-script: the ids of the one or two cameras watching, which the library takes
## The cameras figures are drawn for, by instance id, after giving [param steps] tuning that changed since the last call.
static func _watchers(steps: RefCounted) -> PackedInt64Array:
	if GSHumanoidNativeSteps.stale(GSHumanoidFigure.tuning_revision):
		steps.tune(GSHumanoidFigure.shadow_range, GSHumanoidFigure.draw_range, GSHumanoidFigure.lift_range,
				GSHumanoidFigure.anim_near_range, GSHumanoidFigure.anim_far_range, GSHumanoidFigure.offscreen_step,
				GSHumanoidFigure.unseen_step, GSHumanoidFigure.lazy_unseen, GSHumanoidFigure.lod_bias)
	var watchers := PackedInt64Array()
	for camera: Variant in GSHumanoidFrames.watchers:
		if is_instance_valid(camera):
			watchers.append((camera as Camera3D).get_instance_id())
	return watchers


## [method _open] with the counting done in GameSpice Sim ([GSHumanoidNativeSteps]): script runs only for the figures due,
## those whose floor is looked for (a ray) and those given another body.
static func _open_native(steps: RefCounted, figures: Array, speeds: PackedFloat64Array, deltas: PackedFloat64Array, n: int, batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:  # perf-lint: allow untyped_array the callers' lists are Array
	var watchers := _watchers(steps)
	var told: PackedFloat64Array = steps.run(figures, speeds, deltas, n, GSHumanoidAssets.lod_distances, watchers)
	if told[0] < 0.0:
		for i in range(1, told.size()):
			var f: GSHumanoidFigure = figures[int(told[i])]
			if f._step_slot < 0:
				f._step_join(steps)
				f._bound_mind = null
		told = steps.run(figures, speeds, deltas, n, GSHumanoidAssets.lod_distances, watchers)
	var lifts := 3 + int(told[0]) * 5
	var details := lifts + int(told[1])
	for i in range(details, told.size(), 2):
		var f: GSHumanoidFigure = figures[int(told[i])]
		f._mesh.mesh = f._details[int(told[i + 1])]
	for i in range(lifts, details):
		(figures[int(told[i])] as GSHumanoidFigure)._lift_body()
	var calls: Array = []  # perf-lint: allow all one flat call list a frame
	var values := PackedFloat64Array()
	var carried := batch != null and GSHumanoidNativeCarry.available()
	var by_slot := carried and GSHumanoidNativeSteps.minds()
	var whole := by_slot and GSHumanoidNativeSteps.frames()
	var framed: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a call
	var frame_rows := PackedFloat64Array()
	var due := GSHumanoidFigureFrame.crowd(steps, figures, told.slice(3, lifts), batch, live) if whole else told.slice(3, lifts)
	for i in range(0, due.size(), 5):
		var f: GSHumanoidFigure = figures[int(due[i])]
		f._frame_done = false
		f._speed = due[i + 2]
		f._st_speed = due[i + 2]
		f._frame_tf_on = true
		if batch == null or f._mind == null:
			_start(f, f._step_go(due[i + 1], due[i + 3] != 0.0, due[i + 4]), batch, live)
			continue
		f._st_delta = due[i + 1]
		f._st_seen = due[i + 3] != 0.0 or f._anim == null
		f._st_far = due[i + 4] if f._anim != null else 0.0
		f._count_action(f._st_delta)
		if by_slot:
			f._mind_bind(steps)
			if whole and GSHumanoidFigureFrame.take(steps, f, framed, frame_rows):
				continue
			values.append(f._step_slot)
			values.append(f._st_delta)
			values.append(f._st_speed)
			values.append(f._mind_told())
			continue
		calls.append(f._mind)
		calls.append(f._motion)
		calls.append(f.global_transform if f.is_inside_tree() else f.transform)
		if carried:
			calls.append(f.carry._state)
		values.append(f._st_delta)
		values.append(f._st_speed)
		values.append(f._mind_told())
	GSHumanoidFigureFrame.run(steps, framed, frame_rows, batch, live)
	if values.is_empty():
		return
	var stride := 4 if carried else 3
	var width := GSHumanoidNativeMind.Out.COUNT + (GSHumanoidNativeCarry.EASES if carried else 0)
	var minds: PackedFloat64Array
	if by_slot:
		minds = steps.call(&"minds", values)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	else:
		minds = batch.call(&"mind_carry" if carried else &"mind", calls, values)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	var row := 0
	for i in range(0, due.size(), 5):
		var f: GSHumanoidFigure = figures[int(due[i])]
		if f._mind != null and not f._frame_done:
			var at: Transform3D = calls[row * stride + 2] if not by_slot else (f.global_transform if f.is_inside_tree() else f.transform)
			_start(f, f._mind_done(minds, row * width, at.basis), batch, live)
			row += 1


## Goes on with a figure whose step [param opened]: into [param live], or posed here without a [param batch].
static func _start(f: GSHumanoidFigure, opened: bool, batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:
	if not opened:
		f._step_shut()
	elif batch != null:
		live.append(f)
	else:
		f._step_restore(null)
		f._step_upper(null)
		f._step_lower(null)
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
	GSHumanoidNativeRig.flush(batch)
	if queued.is_empty():
		return
	var grips: PackedVector3Array = batch.call(&"upper", calls)
	if not GSHumanoidNativeSupport.available():
		for i in queued.size():
			queued[i]._upper_done(grips[i])
		return
	var hands: Array = []  # perf-lint: allow all one list a frame, handed to the native call as it is
	var rows := PackedFloat64Array()
	for f in queued:
		rows = f._queue_hold(hands, rows)
	var held: PackedVector4Array = batch.call(&"hold", hands, rows, grips)  # perf-lint: allow dynamic_call the native batch is reached by name only
	for i in queued.size():
		queued[i]._hold_done(grips[i], held[i])


static func _lower(batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:
	var calls: Array = []
	var queued: Array[GSHumanoidFigure] = []
	var bound: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a frame
	var slots := PackedInt32Array()
	var rows := PackedFloat64Array()
	var planned: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a frame
	var plan_slots := PackedInt32Array()
	var plan_rows := PackedFloat64Array()
	var told: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a frame
	var told_slots := PackedInt32Array()
	var told_rows := PackedFloat64Array()
	for f in live:
		var at := calls.size()
		f._lower_queued = false
		f._step_lower(calls)
		if f._lower_queued and f._lower_planned and f._lower_short:
			told.append(f)
			told_slots.append(f._step_slot)
			told_rows.append_array(f._told_args)
		elif f._lower_queued and f._lower_planned:
			planned.append(f)
			plan_slots.append(f._step_slot)
			plan_rows.append_array(f._lower_args)
			plan_rows.append_array(f._plan_args)
		elif f._lower_queued:
			bound.append(f)
			slots.append(f._step_slot)
			rows.append_array(f._lower_args)
		elif calls.size() > at:
			queued.append(f)
	if not bound.is_empty():
		var kept: PackedByteArray = GSHumanoidNativeSteps.shared().lower(slots, rows)
		for i in bound.size():
			bound[i]._lower_done(kept[i] != 0)
	if not planned.is_empty():
		var answers: PackedFloat64Array = GSHumanoidNativeSteps.shared().lower_plan(plan_slots, plan_rows)
		for i in planned.size():
			planned[i]._plan_done(int(answers[i * 2]), answers[i * 2 + 1])
	if not told.is_empty():
		var answers: PackedFloat64Array = GSHumanoidNativeSteps.shared().lower_told(told_slots, told_rows)
		for i in told.size():
			told[i]._plan_done(int(answers[i * 2]), answers[i * 2 + 1])
	if queued.is_empty():
		return
	var held: PackedByteArray = batch.call(&"lower", calls)
	for i in queued.size():
		queued[i]._lower_done(held[i] != 0)
