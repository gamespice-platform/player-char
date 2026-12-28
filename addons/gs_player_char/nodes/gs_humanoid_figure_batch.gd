class_name GSHumanoidFigureBatch
extends RefCounted

## Steps many [GSHumanoidFigure]s in one frame in GameSpice Sim: each native step (counters, minds, clips, upper body, legs)
## is one call for all of them. [method GSHumanoidFigure.animate] is this for a list of one. One thread: a figure's nodes
## stay on the caller's. Without GameSpice Sim nothing is animated.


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
	var steps := GSHumanoidNativeSteps.shared()
	if batch == null or steps == null:
		return
	var live: Array[GSHumanoidFigure] = []
	_open(steps, figures, speeds, deltas, n, batch, live)
	if live.is_empty():
		return
	_restore(live)
	_clips(live)
	_upper(batch, live)
	_lower(live)
	_close(live)


## Undoes every figure's last limits and legs, by slot.
static func _restore(live: Array[GSHumanoidFigure]) -> void:
	var slots := PackedInt32Array()
	for f in live:
		slots.append(f._step_slot)
	GSHumanoidNativeSteps.shared().restore(slots)


## Ends every figure's step, the native counters of all in one call.
static func _close(live: Array[GSHumanoidFigure]) -> void:
	var slots := PackedInt32Array()
	for f in live:
		f._step_close()
		slots.append(f._step_slot)
		f._frame_tf_on = false
		f._frame_tf_ok = false
	GSHumanoidNativeSteps.shared().shut_all(slots)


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


## Counts every figure's entries in GameSpice Sim and starts the step of those due, into [param live]: script runs only for
## those, for the ones whose floor is looked for (a ray) and for the ones given another body.
static func _open(steps: RefCounted, figures: Array, speeds: PackedFloat64Array, deltas: PackedFloat64Array, n: int, batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:  # perf-lint: allow untyped_array the callers' lists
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
	var values := PackedFloat64Array()
	var framed: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a call
	var frame_rows := PackedFloat64Array()
	var due := GSHumanoidFigureFrame.crowd(steps, figures, told.slice(3, lifts), batch, live)
	for i in range(0, due.size(), 5):
		var f: GSHumanoidFigure = figures[int(due[i])]
		f._frame_done = false
		f._speed = due[i + 2]
		f._st_speed = due[i + 2]
		f._frame_tf_on = true
		f._st_delta = due[i + 1]
		f._st_seen = due[i + 3] != 0.0 or f._anim == null
		f._st_far = due[i + 4] if f._anim != null else 0.0
		f._count_action(f._st_delta)
		f._mind_bind(steps)
		if GSHumanoidFigureFrame.take(steps, f, framed, frame_rows):
			continue
		values.append(f._step_slot)
		values.append(f._st_delta)
		values.append(f._st_speed)
		values.append(f._mind_told())
	GSHumanoidFigureFrame.run(steps, framed, frame_rows, batch, live)
	if values.is_empty():
		return
	var width := GSHumanoidNativeMind.Out.COUNT + GSHumanoidNativeCarry.EASES
	var minds: PackedFloat64Array = steps.call(&"minds", values)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	var row := 0
	for i in range(0, due.size(), 5):
		var f: GSHumanoidFigure = figures[int(due[i])]
		if f._frame_done:
			continue
		var facing := f.global_transform.basis if f.is_inside_tree() else f.transform.basis
		if f._mind_done(minds, row * width, facing):
			f._own.unshrink(f._skeleton, true)
			live.append(f)
		else:
			f._step_shut()
		row += 1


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
	for f in live:
		f._step_upper()
	GSHumanoidNativeRig.flush(batch)


static func _lower(live: Array[GSHumanoidFigure]) -> void:
	var steps := GSHumanoidNativeSteps.shared()
	var planned: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a frame
	var plan_slots := PackedInt32Array()
	var plan_rows := PackedFloat64Array()
	var told: Array[GSHumanoidFigure] = []  # perf-lint: allow alloc one list a frame
	var told_slots := PackedInt32Array()
	var told_rows := PackedFloat64Array()
	for f in live:
		f._step_lower()
		if f._lower_short:
			told.append(f)
			told_slots.append(f._step_slot)
			told_rows.append_array(f._told_args)
		else:
			planned.append(f)
			plan_slots.append(f._step_slot)
			plan_rows.append_array(f._lower_args)
			plan_rows.append_array(f._plan_args)
	if not planned.is_empty():
		var answers: PackedFloat64Array = steps.lower_plan(plan_slots, plan_rows)
		for i in planned.size():
			planned[i]._plan_done(int(answers[i * 2]), answers[i * 2 + 1])
	if not told.is_empty():
		var answers: PackedFloat64Array = steps.lower_told(told_slots, told_rows)
		for i in told.size():
			told[i]._plan_done(int(answers[i * 2]), answers[i * 2 + 1])
