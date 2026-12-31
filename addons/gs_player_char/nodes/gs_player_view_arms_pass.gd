extends "gs_player_view_arms_unarmed.gd"

## What the native reach of [GSPlayerViewArms] is handed once per skeleton (its six bones), and the debug lines of a pass.


## The six bones a pass takes, right then left (-1 without a left arm); empty when an arm is not three bones the skeleton has.
func _pack_pass_bones() -> void:
	_pass_bones.clear()
	if _right.size() != 3 or not (_left.is_empty() or _left.size() == 3) or _right.has(-1) or _left.has(-1):
		return
	_pass_bones.append_array(PackedInt32Array(_right))
	_pass_bones.append_array(PackedInt32Array(_left) if _left.size() == 3 else PackedInt32Array([-1, -1, -1]))
