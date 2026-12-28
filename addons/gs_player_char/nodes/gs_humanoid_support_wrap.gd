extends RefCounted

## The support hand's own measure on one skeleton: which way its palm faces, its finger bones and the pose they close to round a fore-end.
## GameSpice Sim's GSSimSupportHand takes it once and closes the hand each step. One per figure. Preloaded by path (no `class_name`).

## How far past the grip clip's own bend the fingers close (1 is the grip clip's pose).
const CURL := 1.7
## The most a finger segment is bent from rest, radians: past it a finger folds through the palm.
const CURL_MAX := 1.75
## The forearm, and the root of the finger whose bend says which way the palm faces.
const ARM := "LowerArm.L"
const PALM_FINGER := "Middle1.L"

var _for := 0
var _arm := -1
var _palm_root := -1
## The palm's normal in the palm finger root's frame.
var _palm := Vector3.ZERO
## The bones from the skeleton root to the upper arm.
var _chain := PackedInt32Array()
## Every finger segment past the roots, and its curled pose.
var _bones := PackedInt32Array()
var _curled: Array[Quaternion] = []
## The finger roots but the thumb and the palm finger: the ones turned toward its tip.
var _fingers := PackedInt32Array()
## The thumb's root, -1 without one.
var _thumb := -1


## Hands the hand measured on [param skeleton] to `GSSimSupportHand` [param to], once per skeleton.
func tell(to: RefCounted, skeleton: Skeleton3D, model: Node, anim: AnimationPlayer, grip_clip: StringName) -> void:
	if skeleton.get_instance_id() == _for:
		return
	_measure(skeleton, model, anim, grip_clip)
	var curled := PackedFloat32Array()
	for q in _curled:
		curled.append(q.x)
		curled.append(q.y)
		curled.append(q.z)
		curled.append(q.w)
	to.call(&"measured", skeleton, _arm, _palm_root, _palm, _chain, _bones, curled, _fingers, _thumb)


func _measure(skeleton: Skeleton3D, model: Node, anim: AnimationPlayer, grip_clip: StringName) -> void:
	_for = skeleton.get_instance_id()
	_arm = -1
	_bones.clear()
	_fingers.clear()
	_curled.clear()
	_thumb = -1
	var arm := skeleton.find_bone(ARM)
	var palm_root := skeleton.find_bone(PALM_FINGER)
	var library := anim.get_animation_library(&"") if anim != null else null
	if arm < 0 or palm_root < 0 or skeleton.get_bone_parent(palm_root) != arm or library == null or not library.has_animation(grip_clip):
		return
	var clip := library.get_animation(grip_clip)
	var prefix := String(model.get_path_to(skeleton))
	# The palm faces where the closed fingers' tips go: the middle finger's tip, closed against at rest, in its root's frame.
	var rest_tip := Transform3D.IDENTITY
	var closed_tip := Transform3D.IDENTITY
	var walk := palm_root
	while true:
		var kids := skeleton.get_bone_children(walk)
		if kids.is_empty():
			break
		walk = kids[0]
		var rest := skeleton.get_bone_rest(walk)
		rest_tip = rest_tip * rest
		closed_tip = closed_tip * Transform3D(Basis(_closed(clip, prefix, skeleton, walk)), rest.origin)
	# The last segment's own length, along its +Y, so its bend counts too.
	var reach := Vector3(0.0, skeleton.get_bone_rest(walk).origin.length(), 0.0)
	var palm := closed_tip * reach - rest_tip * reach
	var along := rest_tip * reach
	along = along.normalized() if along.length_squared() > 1e-10 else Vector3.UP
	palm -= along * palm.dot(along)
	if palm.length_squared() < 1e-10:
		return
	_palm = palm.normalized()
	for finger in skeleton.get_bone_children(arm):
		if finger != palm_root and not skeleton.get_bone_name(finger).begins_with("Thumb"):
			_fingers.append(finger)
		if skeleton.get_bone_name(finger).begins_with("Thumb"):
			_thumb = finger
		var todo: Array[int] = []
		todo.append_array(Array(skeleton.get_bone_children(finger)))
		while not todo.is_empty():
			var bone: int = todo.pop_back()
			todo.append_array(Array(skeleton.get_bone_children(bone)))
			var rest_q := skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
			var bend := (rest_q.inverse() * _closed(clip, prefix, skeleton, bone)).normalized()
			var angle := bend.get_angle()
			if angle < 0.001:
				continue
			_bones.append(bone)
			_curled.append((rest_q * Quaternion(bend.get_axis(), minf(angle * CURL, CURL_MAX))).normalized())
	_chain = GSHumanoidIk.chain_to(skeleton, skeleton.get_bone_parent(arm))
	_arm = arm
	_palm_root = palm_root


## [param bone]'s rotation in [param clip]'s first frame, else its rest.
static func _closed(clip: Animation, prefix: String, skeleton: Skeleton3D, bone: int) -> Quaternion:
	var track := clip.find_track(NodePath("%s:%s" % [prefix, skeleton.get_bone_name(bone)]), Animation.TYPE_ROTATION_3D)
	if track < 0:
		return skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	return clip.rotation_track_interpolate(track, 0.0)
