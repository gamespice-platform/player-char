class_name GSPlayerAnimPlayerSink
extends GSPlayerAnimSink

## Drives an [AnimationPlayer]. The 3D sink.

const SINK_CHANNEL := "player.anim"

## Where the [AnimationPlayer] is. Empty searches this node's descendants and siblings.
@export var player_ref: GSNodeRef = null

## Whether a clip the [AnimationPlayer] does not have is reported.
## On: a missing clip leaves the character playing whatever it was, which looks like a broken animation system.
## Once per clip is cheap because [member _warned] remembers.
@export var warn_on_missing: bool = true

var _player: AnimationPlayer = null
var _playing: StringName = &""
var _warned: Dictionary = {}


var _drive := GSSimAnimDrive.new()


func _ready() -> void:
	_resolve()


func player() -> AnimationPlayer:
	if _player == null or not is_instance_valid(_player):
		_resolve()

	return _player


func is_ready_to_play() -> bool:
	return player() != null


func play(clip: GSPlayerAnimClip, elapsed: float) -> void:
	_drive.play(self, clip, elapsed)


func advance_to(_clip: GSPlayerAnimClip, _elapsed: float) -> void:
	# An AnimationPlayer advances itself. The driver still calls this every frame,
	# because a sprite sink needs it — and a sink that only some callers drove would be
	# a contract nobody could rely on.
	pass


func stop() -> void:
	var p := player()

	if p != null:
		p.stop()

	_playing = &""


func playing() -> StringName:
	return _playing


func _resolve() -> void:
	if player_ref != null:
		_player = player_ref.resolve_or_null(self, SINK_CHANNEL) as AnimationPlayer
		return

	_player = _find(self)

	if _player == null and get_parent() != null:
		# Direct siblings only: a recursive search upward finds another player's AnimationPlayer in a scene
		# holding several, and one character drives somebody else's animation.
		# Anything further away is what player_ref is for.
		for sibling in get_parent().get_children():
			if sibling is AnimationPlayer:
				_player = sibling as AnimationPlayer
				break


func _find(root: Node) -> AnimationPlayer:
	for child in root.get_children():
		if child is AnimationPlayer:
			return child as AnimationPlayer

		var deeper := _find(child)

		if deeper != null:
			return deeper

	return null


func describe_lines() -> PackedStringArray:
	return PackedStringArray(["AnimationPlayer sink: %s, playing '%s'" % [
		"connected" if player() != null else "NOT FOUND", String(_playing)
	]])
