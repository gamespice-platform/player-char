class_name GSPlayerAnimDriver
extends GSPlayerComponent

## Decides what should be playing, and tells every sink under it.
## The decision is pure ([GSPlayerAnimState] then [GSPlayerAnimSet]) and a sink plays it, so a
## headless server runs the same state machine as a client and a suite needs no rig.

## Not [code]CHANNEL[/code]: [GSPlayerComponent] already declares one.
const ANIM_CHANNEL := "player.anim"

## The locomotion state changed.
signal state_changed(from: StringName, to: StringName)

## A one-shot action started.
signal action_started(action: StringName)

## A one-shot action finished, or was interrupted.
signal action_finished(action: StringName, interrupted: bool)

## A clip event fired: a footstep, a muzzle flash, a shell ejecting.
## Emitted from the clip's own timeline, not a [Timer], which drifts when the frame rate changes.
signal clip_event(event: StringName, elapsed: float)

@export var anim_set: GSPlayerAnimSet = null

## Whether to run the state machine from the player's body every frame.
## Off for a game that computes its own motion and calls [method drive], as a replaying server does.
@export var auto_drive: bool = true

## The state machine. Exposed so a game can retune the thresholds.
var states: GSPlayerAnimState = null

var _clip: GSPlayerAnimClip = null
var _elapsed: float = 0.0
var _action: StringName = &""
var _action_clip: GSPlayerAnimClip = null
var _action_elapsed: float = 0.0
var _facing: float = 0.0
var _native: Variant = ClassDB.instantiate(&"GSSimAnimDrive") if ClassDB.class_exists(&"GSSimAnimDrive") else null


func _ready() -> void:
	if states == null:
		_make_states()

	super()


# native-twin: GSSimAnimDrive.frame
func _process(delta: float) -> void:
	if _native != null:
		_native.frame(self, delta)


## One frame. [param motion] is whatever the caller knows; see [GSPlayerAnimState].
##
## Returns the clip that is playing, which a caller can ignore. Needs GameSpice Sim.
# native-twin: GSSimAnimDrive.drive
func drive(motion: Dictionary, delta: float) -> GSPlayerAnimClip:
	if _native != null:
		_native.drive(self, motion, delta)
	return _clip


func _make_states() -> void:
	states = GSPlayerAnimState.new()


## Starts a one-shot: an attack, a reload, a gesture.
## Fails for an action the set has no clip for, because a clip that never plays is invisible.
func play_action(action: StringName) -> GSResult:
	if anim_set == null or not anim_set.has_clip(action):
		return GSResult.fail(
			GSError.CODE_INVALID,
			"No animation clip called '%s'." % String(action),
			"Known: %s" % ", ".join(_ids())
		)

	if _action != &"":
		action_finished.emit(_action, true)

	_action = action
	_action_clip = anim_set.clip(action)
	_action_elapsed = 0.0

	for sink in sinks():
		if sink.is_ready_to_play():
			sink.play(_action_clip, 0.0)

	action_started.emit(action)
	return GSResult.success(action)


func cancel_action() -> void:
	if _action == &"":
		return

	var was := _action
	_action = &""
	_action_clip = null
	_action_elapsed = 0.0
	action_finished.emit(was, true)


## Which way the character is pointing. Passed to any sink that can use it.
func set_facing(angle: float) -> void:
	if is_equal_approx(angle, _facing):
		return

	_facing = angle

	# Duck-typed through the sink, for the same reason the sprite sink itself is: this
	# driver does not depend on [GSPlayerSpriteVisual], and a sink whose target happens
	# to understand a facing angle should get one.
	for sink in sinks():
		if not sink.has_method("target"):
			continue

		var node: Variant = sink.call("target")

		if node is Node and (node as Node).has_method("set_facing_angle"):
			(node as Node).call("set_facing_angle", angle)


func forget_state() -> void:
	if states != null:
		states.forget_state()

	_clip = null
	_action = &""
	_action_clip = null
	_elapsed = 0.0
	_action_elapsed = 0.0

	for sink in sinks():
		sink.stop()


func state() -> StringName:
	return states.state() if states != null else &""


func clip() -> GSPlayerAnimClip:
	return _clip


func elapsed() -> float:
	return _elapsed


func action() -> StringName:
	return _action


func sinks() -> Array[GSPlayerAnimSink]:
	var out: Array[GSPlayerAnimSink] = []

	for child in get_children():
		var s := child as GSPlayerAnimSink
		if s != null:
			out.append(s)

	return out


func describe_lines() -> PackedStringArray:
	var out := PackedStringArray()
	out.append("animation: %s%s, %.2fs in" % [
		String(state()),
		"" if _action == &"" else " + %s" % String(_action),
		_elapsed,
	])

	for sink in sinks():
		out.append_array(sink.describe_lines())

	return out


func _ids() -> PackedStringArray:
	var out := PackedStringArray()

	if anim_set != null:
		for i in anim_set.ids():
			out.append(String(i))

	return out
