extends RefCounted
## A dash, a launch and a wall jump as others see them: a short pose of the hips, chest, legs and free arms laid over the clip, eased in and out.
## gs-sim advances and draws it with the figure; without gs-sim no pose is drawn.
## Drawn only, and the body's tip is kept small so the head stays near the hit zones, which do not move.

const DASH := &"dash"
const LAUNCH := &"launch"
const WALL_JUMP := &"wall_jump"
## Seconds each move is drawn for, ease out included.
const SECONDS: Dictionary[StringName, float] = {DASH: 0.4, LAUNCH: 0.6, WALL_JUMP: 0.45}

## Scales how far the body tips and drops in a move; 0 draws none.
var strength := 1.0
## The move being drawn, or empty.
var kind := &""
## The drawn share, 0 to 1, as the last frame drew it.
var weight := 0.0
## The travel in the figure's frame (x right, -z forward), flat and of length 1; taken from the motion's velocity on the move's first step.
var direction := Vector3.ZERO
var _time := 0.0
var _left := 0.0
var _native: RefCounted  # the GSSimMove that holds what was written; made by gs-sim
## Whether bones are written that the next frame has to give back.
var posed := false


## Starts [param named] ([constant DASH], [constant LAUNCH] or [constant WALL_JUMP]) from where the body is posed now. False for any other name.
func play(named: StringName) -> bool:
	if not SECONDS.has(named):
		return false
	kind = named
	direction = Vector3.ZERO
	_time = 0.0
	_left = SECONDS[named]
	return true


func clear() -> void:
	kind = &""
	weight = 0.0
