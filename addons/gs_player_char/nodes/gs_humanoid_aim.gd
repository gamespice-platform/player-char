class_name GSHumanoidAim
extends RefCounted

## The figure's tuning base, by path: naming GSHumanoidFigure here closed a parser cycle Godot 4.7 never frees.
const Tuning := preload("gs_humanoid_figure_tuning.gd")

## The view pitch bent into a figure's waist and chest, and its arms when it holds a gun.


## The bones the native aim bends for [param animation]: per keyed bone its index, its parent, its
## share and whether it is the arm, flat. Depends only on the rig and the clip, so a figure keeps one
## per clip instead of a path format and a track search per bone per frame.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func plan(skeleton: Skeleton3D, model: Node3D, animation: Animation, arm: bool) -> Array:
	var out := []
	var prefix := String(model.get_path_to(skeleton))
	var shares: Dictionary = GSHumanoidClips.AIM_BONES
	if arm:
		shares = shares.merged(GSHumanoidClips.AIM_ARM)
	for bone: String in shares:
		var i := skeleton.find_bone(bone)
		if i < 0 or animation.find_track(NodePath("%s:%s" % [prefix, bone]), Animation.TYPE_ROTATION_3D) < 0:
			continue
		out.append_array([i, skeleton.get_bone_parent(i), float(shares[bone]), GSHumanoidClips.AIM_ARM.has(bone)])
	return out
