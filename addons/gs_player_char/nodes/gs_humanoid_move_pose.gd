extends RefCounted
## A dash, a launch and a wall jump as others see them: a short pose of the hips, chest, legs and free arms laid over the clip, eased in and out.
## Drawn only, and the body's tip is kept small so the head stays near the hit zones, which do not move.

const DASH := &"dash"
const LAUNCH := &"launch"
const WALL_JUMP := &"wall_jump"
## Seconds each move is drawn for, ease out included.
const SECONDS: Dictionary[StringName, float] = {DASH: 0.4, LAUNCH: 0.6, WALL_JUMP: 0.45}
## The moves in the order [code]GSSimMove[/code] numbers them.
const KINDS: Array[StringName] = [DASH, LAUNCH, WALL_JUMP]
const EASE_IN := 0.08
const EASE_OUT := 0.18
## A launch or wall jump found on the floor after this long has landed, so its pose eases out.
const LAND_AFTER := 0.15

## Scales how far the body tips and drops in a move; 0 draws none.
var strength := 1.0
## The move being drawn, or empty.
var kind := &""
## The drawn share, 0 to 1, after [method step].
var weight := 0.0
## The travel in the figure's frame (x right, -z forward), flat and of length 1; taken from the motion's velocity on the move's first step.
var direction := Vector3.ZERO
var _time := 0.0
var _left := 0.0
var _native: RefCounted
## Whether bones are written that the next [method apply] has to give back.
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


## Advances the move by [param delta] under [param motion], the figure facing [param facing]; [param live] false drops it. Returns the weight.
func step(motion: Dictionary, facing: Basis, delta: float, live: bool) -> float:
	if kind == &"":
		return 0.0
	if not live or bool(motion.get("wall_running", false)) or not bool(motion.get("alive", true)):
		clear()
		return 0.0
	if direction == Vector3.ZERO:
		var velocity: Vector3 = motion.get("velocity", Vector3.ZERO)
		var local := facing.orthonormalized().inverse() * velocity
		local.y = 0.0
		direction = local.normalized() if local.length() > 0.5 else Vector3.FORWARD
	var dt := maxf(delta, 0.0)
	_time += dt
	_left -= dt
	if kind != DASH and _time > LAND_AFTER and bool(motion.get("on_floor", false)):
		_left = minf(_left, EASE_OUT)
	if _left <= 0.0:
		clear()
		return 0.0
	weight = smoothstep(0.0, 1.0, minf(_time / EASE_IN, _left / EASE_OUT))
	return weight


## Poses [param skeleton] at [member weight] (native, gs-sim 196; no pose without it). [param to_figure] is skeleton space to the figure's frame; a free arm ([param free_right], [param free_left]) is posed too.
# native-twin: GSSimMove.apply
func apply(skeleton: Skeleton3D, to_figure: Transform3D, free_right: bool, free_left: bool) -> void:
	if skeleton == null or weight <= 0.0 or kind == &"" or strength <= 0.0:
		release(skeleton)
		return
	if _native == null:
		if not ClassDB.class_exists(&"GSSimMove"):
			return
		_native = ClassDB.instantiate(&"GSSimMove") as RefCounted
	posed = true
	_native.call(&"apply", skeleton, to_figure, KINDS.find(kind), _time, weight, direction, strength, free_right, free_left)  # perf-lint: allow dynamic_call the native pose is reached by name only


## Gives back the bones the last pose wrote, where nothing has written over them since.
func release(skeleton: Skeleton3D) -> void:
	if not posed or skeleton == null:
		return
	posed = false
	_native.call(&"apply", skeleton, Transform3D.IDENTITY, 0, 0.0, 0.0, Vector3.ZERO, 0.0, false, false)  # perf-lint: allow dynamic_call
