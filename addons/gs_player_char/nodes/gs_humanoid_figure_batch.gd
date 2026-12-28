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
	_open(steps, figures, speeds, deltas, n, live)
	if live.is_empty():
		return
	_upper(batch, live)
	steps.lower_all(live, GSHumanoidNativeMind.STATES)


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


# native-twin: GSSimFigureSteps.open
## Counts every figure's entries and starts the step of those due, into [param live], their minds run and clips stepped, in GameSpice Sim: script runs only for a
## figure whose action ended, whose grip changed or that may have settled ([method GSHumanoidFigureFrame.settle]).
static func _open(steps: RefCounted, figures: Array, speeds: PackedFloat64Array, deltas: PackedFloat64Array, n: int, live: Array[GSHumanoidFigure]) -> void:  # perf-lint: allow untyped_array the callers' lists are Array
	live.assign(steps.open(figures, speeds, deltas, n, GSHumanoidAssets.lod_distances, _watchers(steps), GSHumanoidFigureFrame,
			GSHumanoidClips.HIT, GSHumanoidFigure.BLEND_OUT, GSHumanoidNativeClips.threads, GSHumanoidNativeMind.STATES))


static func _upper(batch: RefCounted, live: Array[GSHumanoidFigure]) -> void:
	for f in live:
		f._step_upper()
	GSHumanoidNativeRig.flush(batch)
