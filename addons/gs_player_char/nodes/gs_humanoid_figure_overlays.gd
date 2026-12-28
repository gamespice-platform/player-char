extends "gs_humanoid_figure_body.gd"

## [GSHumanoidFigure]'s overlays (swing, flinch, gesture and the held-gun arms) over the locomotion pose, split out to
## keep each file small.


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
