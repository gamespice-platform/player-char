class_name GSHumanoidAim
extends RefCounted

## The figure's tuning base, by path: naming GSHumanoidFigure here closed a parser cycle Godot 4.7 never frees.
const Tuning := preload("gs_humanoid_figure_tuning.gd")

## The view pitch bent into a figure's waist and chest, and its arms when it holds a gun.


## The bones the native aim bends for [param animation]: per keyed bone its index, its parent, its
## share and whether it is the arm, flat. Depends only on the rig and the clip, so a figure keeps one
## per clip instead of a path format and a track search per bone per frame.
# native-twin: GSSimClipPose.aim_plan
static func plan(skeleton: Skeleton3D, model: Node3D, animation: Animation, arm: bool) -> Array:
	var shares: Dictionary[Variant, Variant] = {}
	shares.merge(GSHumanoidClips.AIM_BONES)
	if arm:
		shares.merge(GSHumanoidClips.AIM_ARM)
	return ClassDB.class_call_static(&"GSSimClipPose", &"aim_plan", skeleton, animation, String(model.get_path_to(skeleton)), shares, GSHumanoidClips.AIM_ARM)
