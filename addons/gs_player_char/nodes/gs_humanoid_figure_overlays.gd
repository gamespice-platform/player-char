extends "gs_humanoid_figure_body.gd"

## [GSHumanoidFigure]'s overlays (swing, flinch, gesture and the held-gun arms) over the locomotion pose, split out to
## keep each file small.

const STRIKE_CLASS := &"GSSimFigureStrike"

## Blows and throws (slash, stab, punch, a knife and a grenade leaving the hand) pose both arms and the chest in
## GameSpice Sim, stepped there; off, or without the class, the clip's arms and the arm pose's release are drawn.
@export var native_strikes := true
## Whether what is thrown next is a blade (a flick from the ear) rather than a grenade (a long lob).
var throws_blade := true

var _strike_n: RefCounted
## A native stroke is playing: it writes the arms instead of the overlay clip and the arm pose's throw.
var _struck := false


## Starts the native stroke [param which] (a GSSimFigureStrike constant), [param entry] of its first pose drawn already.
# hot-script: hook a strike, once per use
func _begin_strike(which: String, entry: float) -> void:
	if not native_strikes or hold == Hold.GUN or downed or not ClassDB.class_exists(STRIKE_CLASS) \
			or not ClassDB.class_has_integer_constant(STRIKE_CLASS, which):
		return
	if _strike_n == null:
		_strike_n = ClassDB.instantiate(STRIKE_CLASS)
	_strike_n.call(&"begin", ClassDB.class_get_integer_constant(STRIKE_CLASS, which), entry)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	_struck = true
	arms.struck = true


## [param source]'s upper-body bones as [index, track] pairs, looked up once per clip.
func _overlay_pairs(source: Animation) -> PackedInt32Array:
	var known: Variant = _overlay_tracks.get(source)
	if known != null:
		return known
	var pairs := PackedInt32Array()
	for bone: String in _upper:
		var track := source.find_track(_upper_paths[bone], Animation.TYPE_ROTATION_3D)
		if track >= 0:
			pairs.append(_upper[bone])
			pairs.append(track)
	_overlay_tracks[source] = pairs
	return pairs
