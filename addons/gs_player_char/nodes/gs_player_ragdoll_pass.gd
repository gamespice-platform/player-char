extends "gs_player_ragdoll_push.gd"

## [GSPlayerRagdoll]'s tick and fade as one GameSpice Sim call each: a falling body's passes after its step
## ([method _after_step_native]) and the fade of a dying one.

const FADE_CLASS := &"GSSimRagdollFade"
## [code]after_step[/code]'s flag bits.
const PASS_REACH := 1
const PASS_JOIN := 2
const PASS_WALLS := 4
const PASS_DRIVE := 8
const PASS_BRAKE := 16
const PASS_CONES := 32
const PASS_CAP := 64
const PASS_NOTE := 128
const YARD_CLASS := &"GSSimRagdollYard"
## False leaves every body to its own script's tick and draw ; a body the yard
## holds goes back to its script at the next step.
static var yarded := true
# This body's native fade, made at its first faded tick; dropped when the parts change.
var _fade: Object = null


## Runs this tick's passes in one call: parts held out of walls, joints tied back, the clip drive, the brakes on
## bends, cones and spin. 1: the step is still to be noted; 2: it is noted.
# native-twin: GSSimRagdollPose.after_step
func _after_step_native(delta: float) -> int:
	if _poser == null:
		_plan_native()
	_offer_limbs()
	var flags := 0
	var walls := rules.hold_walls and is_inside_tree()
	if reach and walls and _reach_turns_native:
		flags |= PASS_REACH
	if keep_joined:
		if _tied_to != _poser:
			_tie_native()
		if _ties_native:
			flags |= PASS_JOIN | (PASS_WALLS if walls else 0)
	if brake and delta > 0.0 and not _bends.is_empty():
		if _brake_poser != _poser:
			_brake_poser = _poser
			_brakes_native = _hand_bends()
		if _brakes_native:
			flags |= PASS_BRAKE
	if cone_brake and delta > 0.0 and _cones_native:
		flags |= PASS_CONES
	if not _driven.is_empty() and _driven_to != _poser:
		_hand_driven()
	var grip := _drive_grip(delta)
	if grip >= 0.0 and _drives_native:
		flags |= PASS_DRIVE
	if flags & PASS_REACH:
		_reach_turn = 1 - _reach_turn
	flags |= PASS_CAP
	var noted := 1
	if not settled and _keeper != null and _keeper == _poser and is_processing():
		flags |= PASS_NOTE
		_steps_noted += 1
		noted = 2
	_poser.after_step(_skel, _skel_base.affine_inverse() if _skel != null else Transform3D.IDENTITY, flags,
		_reach_turn, rules.collision_mask, delta, age, grip,
		LIMB_SPIN_CEILING if age >= LIMB_SPIN_FREE_SECONDS else LIMB_SPIN_START_CEILING)
	return noted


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
func can_yard() -> bool:
	return style != GSPlayerRagdollRules.Style.TOPPLE and native_step_available()


## Fades every mesh to [param left], shrunk by [param about], in one call.
# native-twin: GSSimRagdollFade.fade
func _fade_native(left: float, about: Transform3D) -> void:
	if _fade == null:
		_plan_fade()
	if _fade != null:
		_fade.fade(left, about)


# hot-script: runs once, at a body's first faded tick
func _plan_fade() -> void:
	_fade = ClassDB.instantiate(FADE_CLASS)
	if _fade == null:
		return
	for part in _parts:
		_fade.part(part.body, part.copies, part.copy_rest)
	if _skel != null:
		_fade.skin(_skel, _skel_base, _skinned)


func _drop_poser() -> void:
	super()
	_fade = null
