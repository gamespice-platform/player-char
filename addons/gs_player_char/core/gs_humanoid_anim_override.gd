class_name GSHumanoidAnimOverride
extends RefCounted

## A cosmetic animation set played over a body's own clips (a swagger walk, a bouncier idle), when both the avatar base
## and the game allow it. Gameplay clips stay the game's: the gun, melee, hit and death clips are never replaced, so an
## override cannot change what a shot or a death reads as. Libraries are made once per pair and shared, because native
## clips are baked per library instance.

## Clips an override never replaces.
const GAME_OWNED := [
	GSHumanoidClips.IDLE_GUN, GSHumanoidClips.WALK_GUN, GSHumanoidClips.RUN_GUN, GSHumanoidClips.SLASH,
	GSHumanoidClips.STAB, GSHumanoidClips.PUNCH, GSHumanoidClips.HIT, GSHumanoidClips.DEATH,
]

## "base library id:override key" to the merged [AnimationLibrary].
static var _made: Dictionary = {}


## Whether an override plays at all: the base's [code]animOverride[/code] and the game's policy must both say yes.
static func allowed(base_allows: bool, game_allows: bool) -> bool:
	return base_allows and game_allows


static func is_game_owned(clip_id: StringName) -> bool:
	return GAME_OWNED.has(clip_id)


## [param base] with every clip [param cosmetic] has (gameplay clips excepted) put in its place, made once per
## [param key] and shared. The base library is never changed. Clips the base lacks are added, so a cosmetic set can
## fill a family the base falls back on.
static func library_for(base: AnimationLibrary, cosmetic: AnimationLibrary, key: String) -> AnimationLibrary:
	if base == null or cosmetic == null or key == "":
		return base
	var id := "%d:%s" % [base.get_instance_id(), key]
	var made: AnimationLibrary = _made.get(id)
	if made != null:
		return made
	made = AnimationLibrary.new()
	for clip_id: StringName in base.get_animation_list():
		var _e := made.add_animation(clip_id, base.get_animation(clip_id))
	for clip_id: StringName in cosmetic.get_animation_list():
		if is_game_owned(clip_id):
			continue
		if made.has_animation(clip_id):
			made.remove_animation(clip_id)
		var _e := made.add_animation(clip_id, cosmetic.get_animation(clip_id))
	_made[id] = made
	return made


## The clips [param cosmetic] would replace in [param base] (sorted), for logs and tests.
static func replaced(base: AnimationLibrary, cosmetic: AnimationLibrary) -> PackedStringArray:
	var out := PackedStringArray()
	if base == null or cosmetic == null:
		return out
	for clip_id: StringName in cosmetic.get_animation_list():
		if not is_game_owned(clip_id) and base.has_animation(clip_id):
			out.append(String(clip_id))
	out.sort()
	return out


## Forgets the merged libraries (a test, or a content reload).
static func clear() -> void:
	_made.clear()
