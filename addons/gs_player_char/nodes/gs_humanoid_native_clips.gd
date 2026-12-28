class_name GSHumanoidNativeClips
extends RefCounted

## [GSHumanoidFigure]'s clip playback in GameSpice Sim: `GSSimClipPlayer` plays, seeks, advances and cross-fades as the figure's [AnimationPlayer] does and writes the posed bones straight into the skeleton,
## so the mixer stays inactive (kept for its library). A library with a clip it does not do (scale tracks, eased or cubic keys) stays on the
## [AnimationPlayer]. Reached through [ClassDB] by name.

const SET_CLASS := &"GSSimClipSet"
const PLAYER_CLASS := &"GSSimClipPlayer"
## The clips' skeleton path from the player's root, as their tracks name it ([GSHumanoidFigure] renames other exporters' to it).
const SKELETON_PATH := "CharacterArmature/Skeleton3D"

## Threads that call steps the clips on (0 or 1: the calling thread, which the web build always is). Bones are written on the
## calling thread either way, and a figure's pose does not depend on the count. Read every frame.
static var threads := 0
const GROUP_CLASS := &"GSSimClipBatch"
## Baked sets by library and skeleton size, shared by every figure of a body: [code]{key: GSSimClipSet or null}[/code].
static var _sets := {}


## The `GSSimClipBatch` that steps one frame's figures.
static func group() -> RefCounted:
	return ClassDB.instantiate(GROUP_CLASS)


## A clip player for [param anim]'s library on [param skeleton], or null for the [AnimationPlayer]
## path. Plays nothing yet.
static func player_for(anim: AnimationPlayer, skeleton: Skeleton3D) -> RefCounted:
	if anim == null or skeleton == null or not ClassDB.class_exists(SET_CLASS):
		return null
	if not anim.has_animation_library(&""):
		return null
	var library := anim.get_animation_library(&"")
	var key := "%d:%d:%d" % [library.get_instance_id(), skeleton.get_bone_count(), library.get_animation_list().size()]
	if not _sets.has(key):
		var made: RefCounted = ClassDB.instantiate(SET_CLASS)
		var baked: bool = made.call(&"bake", library, skeleton, SKELETON_PATH)
		if not baked:
			GSLog.info("figure", "clips stay on the AnimationPlayer", {"why": String(made.call(&"failure"))})
		_sets[key] = made if baked else null
	var set_for: RefCounted = _sets[key]
	if set_for == null:
		return null
	var player: RefCounted = ClassDB.instantiate(PLAYER_CLASS)
	var ok: bool = player.call(&"setup", set_for, skeleton)
	return player if ok else null


## Forgets the baked sets (a test that rebuilds libraries).
static func clear() -> void:
	_sets.clear()
