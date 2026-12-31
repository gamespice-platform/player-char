class_name GSHumanoidFigureBatch
extends GSSimFigureQueue

## Steps many [GSHumanoidFigure]s in one frame in GameSpice Sim: each native step (counters, minds, clips, upper body, legs)
## is one call for all of them. [method GSHumanoidFigure.animate] is this for a list of one. One thread: a figure's nodes
## stay on the caller's. Without GameSpice Sim nothing is animated.


## A queue for a game that poses a crowd one figure at a time: [method add] each figure (or pass this batch to
## [method GSPlayerFigure.pose]), then [method flush] once a frame. The queue's arrays are kept between frames.
var _figures: Array[GSHumanoidFigure] = []
var _speeds := PackedFloat64Array()
var _deltas := PackedFloat64Array()
var _count := 0
var _queue_driver: GSSimFigureBatch = driver()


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


## [method GSHumanoidFigure.animate] for each of [param figures] at its entry of [param speeds] over its entry of [param deltas] (a figure posed through [method GSHumanoidFigure.pose] takes [method GSHumanoidFigure.frame_delta]).
## [param count] limits it to the first that many (-1: all). A figure listed more than once (a game that carried its step over) counts each entry against its step rate
## but is posed once, over their summed time at the last speed: only the last pose would be drawn.
static func animate_all(figures: Array, speeds: PackedFloat64Array, deltas: PackedFloat64Array, count: int = -1) -> void:
	driver().animate(figures, speeds, deltas, count)


static var _driver: GSSimFigureBatch


static func driver() -> GSSimFigureBatch:
	if _driver == null:
		_driver = GSSimFigureBatch.new()
		_driver.configure(GSHumanoidNativeSteps.shared(), GSHumanoidFigure, GSHumanoidAssets,
				GSHumanoidFrames, GSHumanoidFigureFrame, GSHumanoidNativeClips, GSHumanoidNativeRig,
				GSHumanoidNativeMind.STATES, GSHumanoidClips.HIT, GSHumanoidFigure.BLEND_OUT)
	return _driver
