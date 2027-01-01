## Pose maths for [GSHumanoidFigure]: a two-bone IK and skeleton-space bone transforms.
class_name GSHumanoidIk
extends RefCounted


## Bone [param bone]'s transform in skeleton space from the local poses as they are now (the skeleton's own
## global poses are last frame's).
static func global_pose(skeleton: Skeleton3D, bone: int) -> Transform3D:
	# Same product, same order as [method chain_pose] over [method chain_to], over a reused scratch (no array made per call).
	var n := 0
	while bone >= 0:
		if n == _scratch.size():
			_scratch.resize(n + 8)
		_scratch[n] = bone
		n += 1
		bone = skeleton.get_bone_parent(bone)
	var out := Transform3D.IDENTITY
	while n > 0:
		n -= 1
		out = out * skeleton.get_bone_pose(_scratch[n])
	return out


static var _scratch := PackedInt32Array()


## The bones from the root down to [param bone], for [method chain_pose] (a caller posing every frame keeps it).
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func chain_to(skeleton: Skeleton3D, bone: int) -> PackedInt32Array:
	var chain := PackedInt32Array()
	while bone >= 0:
		chain.append(bone)
		bone = skeleton.get_bone_parent(bone)
	chain.reverse()
	return chain


## The indices of [param names] in [param skeleton], or empty when one is missing or (all but the last) is not rotated by a track of [param animation].
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func keyed_bones(skeleton: Skeleton3D, model: Node, animation: Animation, names: Array[String]) -> Array[int]:
	var bones: Array[int] = []
	if animation == null:
		return bones
	var prefix := String(model.get_path_to(skeleton))
	for name in names:
		var i := skeleton.find_bone(name)
		if i < 0 or (name != names[names.size() - 1] and animation.find_track(NodePath("%s:%s" % [prefix, name]), Animation.TYPE_ROTATION_3D) < 0):
			bones.clear()
			return bones
		bones.append(i)
	return bones
