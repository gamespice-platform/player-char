class_name GSHumanoidPoseRecord
extends RefCounted

## A figure's drawn pose as a flat float array, for replay: [bone count, the model's basis and
## origin (12), every bone's rotation (4 each), the root bones' positions (3 each)].

const NATIVE_CLASS := &"GSSimPoseBlend"

static var _native_known := -1
static var _poser: RefCounted


## The pose as drawn now, for a replay: bone count, the model's transform, every bone's rotation
## and the root bones' positions. Includes overlays, aim, swim tilt; [method apply] puts it back.
static func record(skeleton: Skeleton3D, model: Node3D) -> PackedFloat32Array:
	if skeleton == null or model == null or not native_available():
		return PackedFloat32Array()
	return _poser.record(skeleton, model, _root_bones(skeleton))


## Draws the pose between two [method pose_record]s, [param alpha] of the way to [param b]. False
## (and nothing changed) when either is from another skeleton, or without GameSpice Sim, whose GSSimPoseBlend does it.
static func apply(skeleton: Skeleton3D, model: Node3D, a: PackedFloat32Array, b: PackedFloat32Array, alpha: float) -> bool:
	if skeleton == null or model == null or not native_available():
		return false
	return _poser.apply(skeleton, model, a, b, alpha, _root_bones(skeleton))


## Whether the gs_sim extension provides [constant NATIVE_CLASS]; asked once.
static func native_available() -> bool:
	if _native_known < 0:
		_native_known = 1 if ClassDB.class_exists(NATIVE_CLASS) else 0
		if _native_known == 1:
			_poser = ClassDB.instantiate(NATIVE_CLASS)
	return _native_known == 1


## Bones whose position a clip moves: those without a parent and their children (the hips). Found
## once per skeleton and bone count (kept in its meta), since a rig's parents do not change.
static func _root_bones(skeleton: Skeleton3D) -> PackedInt32Array:
	var count := skeleton.get_bone_count()
	if skeleton.has_meta(&"pose_roots") and int(skeleton.get_meta(&"pose_roots_n", -1)) == count:
		return skeleton.get_meta(&"pose_roots")
	var out := PackedInt32Array()
	for i in count:
		var parent := skeleton.get_bone_parent(i)
		if parent < 0 or skeleton.get_bone_parent(parent) < 0:
			out.append(i)
	skeleton.set_meta(&"pose_roots", out)
	skeleton.set_meta(&"pose_roots_n", count)
	return out
