extends "gs_player_ragdoll_push.gd"

## [GSPlayerRagdoll]'s tick and fade as one GameSpice Sim call each: a falling body's passes after its step
## and the fade of a dying one.

const FADE_CLASS := &"GSSimRagdollFade"
const YARD_CLASS := &"GSSimRagdollYard"
## False leaves every body to its own script's tick and draw ; a body the yard
## holds goes back to its script at the next step.
static var yarded := true
# This body's native fade, made at its first faded tick; dropped when the parts change.
var _fade: Object = null


## The native yard that ticks and draws the bodies under [param parent], made there; null with an older library.
static func open_yard(parent: Node) -> Node:
	if not ClassDB.class_exists(YARD_CLASS):
		return null
	var yard: Node = ClassDB.instantiate(YARD_CLASS)
	yard.name = "RagdollYard"
	yard.call(&"open", GSPlayerRagdoll, GSFrameCost)
	# Last among the children, so it runs after the bodies' own ticks, and internal: no game lists it as a body.
	parent.add_child(yard, false, Node.INTERNAL_MODE_BACK)
	return yard


## The yard asks this of a body: whether it ticks and draws it. A toppling body moves by itself.
# hot-script: hook a game may override it: native yard check unless overridden. Per-tick work here: WRITE IT IN RUST.
func can_yard() -> bool:
	return style != GSPlayerRagdollRules.Style.TOPPLE and native_step_available()


# hot-script: rules runs once, at a body's first faded tick. Per-tick work here: WRITE IT IN RUST.
func _plan_fade() -> void:
	GSSimRagdollBodies.plan_fade(self)


func _drop_poser() -> void:
	super()
	_fade = null
