extends "gs_player_view_arms_pole.gd"

## The native object behind [GSPlayerViewArms]'s reach, hands, trunk hold and swap ease, and putting back what a reach stretched.


## How far under the view's bottom edge a stretched shoulder joint stays, in the kit's metres: about the upper arm's girth.
const SHOULDER_HIDE_MARGIN := 0.06


## Makes the native arms once; without GameSpice Sim the held arms do not reach.
# hot-script: hook a game may override it: called only when a subclass overrides it. Per-tick work here: WRITE IT IN RUST.
func _native_arms() -> void:
	if _reacher_tried:
		return
	_reacher_tried = true
	if not ClassDB.class_exists(&"GSSimViewArms"):
		return
	_pass = ClassDB.instantiate(&"GSSimViewArms")
	_poser = _pass
	_hander = _pass
