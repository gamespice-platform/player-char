extends "gs_player_ragdoll_push.gd"

## [GSPlayerRagdoll]'s tick and fade as one GameSpice Sim call each: a falling body's passes after its step
## ([method _after_step_native]) and the fade of a dying one. An older library, or a game's subclass that
## overrides a pass, keeps [method GSPlayerRagdoll.advance]'s script chain.

const FADE_CLASS := &"GSSimRagdollFade"
## Overriding any of these keeps a subclass's passes in script.
const PASS_HOOKS: PackedStringArray = ["_hold_together", "_hold_reach", "_keep_joined", "_pose_bones",
	"_drive_to_clip", "_brake_bends", "_brake_cones", "_cap_limb_spin", "_note_step"]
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
## Overriding any of these, or of [constant PASS_HOOKS], keeps a subclass's bodies out of the native yard.
const YARD_HOOKS: PackedStringArray = ["advance", "_physics_process", "_process", "draw_between", "_led",
	"_keep_tipping", "_step_native", "_ask_native", "_after_step_native", "_drive_grip", "_fade_native",
	"_fade_script", "_plan_fade"]
## False runs each pass and the fade from script (what a suite compares with).
static var fused := true
## False leaves every body to its own script's tick and draw (what a suite compares with); a body the yard
## holds goes back to its script at the next step.
static var yarded := true
static var _pass_known := -1
static var _fade_known := -1

# Whether this body's script keeps the passes (decided once): -1 not yet, 0 script, 1 native.
var _fusable := -1
# Whether the native yard may tick this body (decided once): -1 not yet, 0 no, 1 yes.
var _yardable := -1
# This body's native fade, made at its first faded tick; dropped when the parts change.
var _fade: Object = null


## Runs this tick's passes in one call. 0: not run, the caller runs each; 1: run, the step still to be noted;
## 2: run and noted.
# hot-script: gathers the flags of one GSSimRagdollPose.after_step
func _after_step_native(delta: float) -> int:
	if _fusable < 0:
		_fusable = 1 if _can_fuse() else 0
	if _fusable == 0 or not fused or not native_pose_on() or _poser == null:
		return 0
	_offer_limbs()
	var flags := 0
	if reach and rules.hold_walls and is_inside_tree():
		if not _reach_turns_native:
			return 0
		flags |= PASS_REACH
	if keep_joined:
		if _tied_to != _poser:
			_tie_native()
		if not _ties_native:
			return 0
		flags |= PASS_JOIN
		if rules.hold_walls and is_inside_tree():
			flags |= PASS_WALLS
	if brake and delta > 0.0 and not _bends.is_empty():
		if _brake_poser != _poser:
			_brake_poser = _poser
			_brakes_native = _hand_bends()
		if not _brakes_native:
			return 0
		flags |= PASS_BRAKE
	if cone_brake and delta > 0.0:
		if not _cones_native:
			return 0
		flags |= PASS_CONES
	if not _driven.is_empty() and _driven_to != _poser:
		_hand_driven()
		if not _drives_native:
			return 0
	# Nothing answers 0 from here: the two below move state on.
	var grip := _drive_grip(delta)
	if grip >= 0.0:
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


## Whether the library has the fused step and this body's script leaves every pass alone.
func _can_fuse() -> bool:
	if _pass_known < 0:
		_pass_known = 1 if native_pose_available() and ClassDB.class_has_method(NATIVE_POSE_CLASS, &"after_step") else 0
	return _pass_known == 1 and not GSNativeHooks.overridden(self, GSPlayerRagdoll, PASS_HOOKS, "ragdoll step")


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


## The yard asks this once a body: whether its script leaves the whole tick and draw alone. A toppling body
## moves by script.
func can_yard() -> bool:
	if _yardable < 0:
		var own := style != GSPlayerRagdollRules.Style.TOPPLE and _can_fuse() \
			and not GSNativeHooks.overridden(self, GSPlayerRagdoll, YARD_HOOKS, "ragdoll yard")
		_yardable = 1 if own else 0
	return _yardable == 1


## Fades every mesh to [param left], shrunk by [param about], in one call; false when the script must.
# hot-script: hands one GSSimRagdollFade.fade, planned once a body
func _fade_native(left: float, about: Transform3D) -> bool:
	if _fade_known < 0:
		_fade_known = 1 if ClassDB.class_exists(FADE_CLASS) else 0
	if _fade_known == 0 or not fused or not native_pose_on():
		return false
	if _fade == null:
		_plan_fade()
	_fade.fade(left, about)
	return true


# hot-script: runs once, at a body's first faded tick
func _plan_fade() -> void:
	_fade = ClassDB.instantiate(FADE_CLASS)
	for part in _parts:
		_fade.part(part.body, part.copies, part.copy_rest)
	if _skel != null:
		_fade.skin(_skel, _skel_base, _skinned)


## [member GSPlayerRagdoll.native_pose], read through the class that declares it.
static func native_pose_on() -> bool:
	return GSPlayerRagdoll.native_pose


func _drop_poser() -> void:
	super()
	_fade = null
