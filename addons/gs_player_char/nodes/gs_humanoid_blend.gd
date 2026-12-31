class_name GSHumanoidBlend
extends RefCounted

## Pose blending on a figure's skeleton: the ease out of a stride-clip cut, and the weighted turn
## an overlay writes.

const SECONDS := 0.15

var rotations: Dictionary = {}
var positions: Dictionary = {}
var left: float = 0.0
var seconds: float = SECONDS


func clear() -> void:
	rotations.clear()
	positions.clear()
	left = 0.0


## [param from] turned [param weight] of the way to [param to], the angle then multiplied by [param gain]; a slerp past 1 flips the long way round and pops.
static func toward(from: Quaternion, to: Quaternion, weight: float, gain: float) -> Quaternion:
	if gain == 1.0:
		return from.slerp(to, weight)
	var d := (from.inverse() * to).normalized()
	if d.w < 0.0:
		d = -d
	var angle := d.get_angle()
	if angle < 0.0001:
		return from
	return from * Quaternion(d.get_axis().normalized(), angle * weight * gain)
