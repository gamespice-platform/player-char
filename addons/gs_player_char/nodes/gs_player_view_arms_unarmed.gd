extends "gs_player_view_arms_fold.gd"

## The empty-handed half of [GSPlayerViewArms]: a [GSViewHandPoses] FISTS grip shows both fists, the left mirroring the
## right's resting place, both breathing with the sway, and in a sprint they pump in turn with the stride. Before it the
## fists were one long right arm and a left fist that only came up mid-stride.

## Both fists up on a FISTS grip; off keeps a fists grip a one-hand weapon (the free arm hidden, pumping only in a sprint).
@export var unarmed_guard := true
## How far each fist swings at a full sprint, metres in this node's space (+y up, -z ahead), the left on the far stride.
@export var unarmed_pump := Vector3(0.0, 0.08, -0.14)
## How fast the left fist's resting place follows the right's, per second: a punch moves the right alone.
@export var unarmed_follow_rate := 1.5

var _unarmed_rest := Vector3.INF
var _unarmed_grip: GSViewGrip
var _unarmed_left := Vector3.INF


## Holding a FISTS grip with [member unarmed_guard] on.
func _unarmed() -> bool:
	return unarmed_guard and _holding() and not _grip.is_two_hand() and _grip.kind == GSViewHandPoses.FISTS


func _left_hidden() -> bool:
	return false if _unarmed() else super()


func _runs_left() -> bool:
	return false if _unarmed() else super()


## The right wrist's target [param right] with the pump and breath added (unchanged unless [method _unarmed]); sets
## [member _unarmed_left] to the left's.
# native-twin: GSSimViewArms.aim_hands
func _unarmed_right(right: Vector3) -> Vector3:
	if not _unarmed():
		return right
	var to_local := global_transform.affine_inverse()
	var local := to_local * right
	if _unarmed_grip != _grip or not _unarmed_rest.is_finite():
		_unarmed_grip = _grip
		_unarmed_rest = local
	else:
		_unarmed_rest = _unarmed_rest.lerp(local, 1.0 - exp(-maxf(unarmed_follow_rate, 0.0) * _delta))
	var r := clampf(run, 0.0, 1.0) if is_finite(run) else 0.0
	var swing := (-sin(TAU * run_phase) if is_finite(run_phase) else 0.0) * r
	var breath := _sway * 0.5
	var mirrored := Vector3(-_unarmed_rest.x, _unarmed_rest.y, _unarmed_rest.z)
	_unarmed_left = global_transform * (mirrored + unarmed_pump * swing + breath)
	return global_transform * (local - unarmed_pump * swing + breath)


## Where the free (left) wrist goes when it is not on the weapon: the unarmed guard, or the one-hand sprint's pumping fist
## at [member run_left], dropping toward the hip as [member run] eases off.
# native-twin: GSSimViewArms.aim_hands
func _free_left_target() -> Vector3:
	if _unarmed():
		return _unarmed_left
	if _free_left.is_finite():
		return _free_left
	var r := clampf(run, 0.0, 1.0)
	var swing := -sin(TAU * run_phase) if is_finite(run_phase) else 0.0
	return global_transform * (run_left + run_left_pump * swing * r + RUN_LEFT_DROP * (1.0 - r))
