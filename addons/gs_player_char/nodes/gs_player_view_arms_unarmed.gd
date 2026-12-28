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
