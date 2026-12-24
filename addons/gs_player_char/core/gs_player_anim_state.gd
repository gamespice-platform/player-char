class_name GSPlayerAnimState
extends GSAnimationLocomotion

## Which locomotion state a character is in, as a pure function of how it is moving.
##
## The state machine and its hysteresis moved to GameSpice Animation ([GSAnimationLocomotion]); this keeps the name games and this addon's [GSPlayerAnimDriver] use. The vocabulary constants and thresholds are inherited unchanged; [method advance] adds the hold over a hop's touch.

## How long feet on the floor may last and still be the touch between two hops, in seconds.
const HOP_TOUCH := 0.05

var _touch := 0.0


## [method GSAnimationLocomotion.advance], but the air state is held while [method _hop_touch] says so.
# native-twin: GSSimFigureMind.step
func advance(motion: Dictionary, delta: float, speed_now: float = NAN) -> StringName:  # perf-lint: allow untyped_array GSAnimationLocomotion's own signature
	if _hop_touch(motion, delta, speed_now):
		return _state
	return super.advance(motion, delta, speed_now)


## Whether this is still the touch between two hops: moving, on the floor for less than [constant HOP_TOUCH] out of a
## jump or fall. The run clip showed once a hop. GameSpice Sim's figure mind holds it the same way.
# native-twin: GSSimFigureMind.step
func _hop_touch(motion: Dictionary, delta: float, speed_now: float) -> bool:  # perf-lint: allow untyped_array the mixed-key motion, read only
	# Air with no rise or fall in it was not a hop: a wall run skims level, and its end draws the run at once.
	var touching := (_state == JUMP or _state == FALL) and _air_vertical != 0.0 and bool(motion.get("on_floor", true)) and bool(motion.get("alive", true)) \
			and not bool(motion.get("swimming", false)) and not bool(motion.get("climbing", false))
	var speed := float(motion.get("speed", 0.0)) if is_nan(speed_now) else speed_now
	_touch = _touch + delta if touching and speed > move_speed else 0.0
	return _touch > 0.0 and _touch < HOP_TOUCH


## [method GSAnimationLocomotion.forget_state], the hop's touch with it.
# native-twin: GSSimFigureMind.forget
func forget_state() -> void:
	super.forget_state()
	_touch = 0.0


func _to_string() -> String:
	return "GSPlayerAnimState(%s)" % describe()
