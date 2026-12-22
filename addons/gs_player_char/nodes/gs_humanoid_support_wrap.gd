extends RefCounted

## The support hand closed round a held gun's fore-end, after the support arm's two-bone IK has put the wrist there.
## The IK turns the arm the least way to reach, so the hand kept the clip's roll (palm toward the body, the fingers
## pointing past the barrel) and the grip clip's half-closed fingers: from outside the hand hung beside the fore-end
## instead of round it (FC third-person carry judge D1). This rolls the forearm about its own line (the wrist does not
## move) until the palm faces up into the gun, and curls the fingers past the grip clip's pose along the same axes.
## One per figure; measured once per skeleton. Preloaded by path (no `class_name`).

## How far past the grip clip's own bend the fingers close (1 is the grip clip's pose).
const CURL := 1.7
## The most a finger segment is bent from rest, radians: past it a finger folds through the palm.
const CURL_MAX := 1.75
## The most the forearm is rolled, radians, either way: past it the skin twists at the elbow.
const ROLL_MAX := 1.6
## How much of the way each finger's tip is turned toward the palm finger's, 0 to 1. The grip clip's fingers close
## fanned out (the pinky's tip 80 degrees from the index's, wider than the hand hangs open): the glove look. Turned
## together they lie side by side across the fore-end.
const CLOSE_FAN := 0.8
## How far the whole hand is turned at the wrist, about the palm's normal, away from the thumb (radians): the fingers cross
## under the fore-end and close up its far flank, the thumb on the near one. The kit has no hand bone, so the fingers ran
## along the forearm's line, along the bore, and curled up behind the gun: from outside only the flat back of the hand
## showed under the fore-end (FC judge, B5a round 1: shotgun D1, launcher D2, revolver D3, "open flat palm").
const HAND_ACROSS := 0.75
## How much reach the arm must have left, metres, for the whole [constant HAND_ACROSS] turn; less turns it less, none at
## all past the reach. Turned at full stretch the palm swung 0.018 m further off a fore-end the arm already could not
## reach (FC headless_figure_support_seat, the launcher stood).
const ACROSS_SLACK := 0.05
## The forearm, and the root of the finger whose bend says which way the palm faces.
const ARM := "LowerArm.L"
const PALM_FINGER := "Middle1.L"
## How many times [method reseat] solves the arm, each against the palm offset the last solve left.
const RESEAT_PASSES := 3

var _for := 0
var _arm := -1
var _upper := -1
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
## The share of [constant HAND_ACROSS] turned, from the reach [method reseat] last found.
var _across := 1.0


## Rolls and curls the support hand of [param skeleton] by [param weight] (0 to 1), facing the palm toward
## [param palm_up] (skeleton space). [param anim] holds [param grip_clip], the closed hands; [param model] is the
## node the clips' paths start from.
func apply(skeleton: Skeleton3D, model: Node, anim: AnimationPlayer, grip_clip: StringName, palm_up: Vector3, weight: float) -> void:
	if weight <= 0.0 or skeleton == null:
		return
	if skeleton.get_instance_id() != _for:
		_measure(skeleton, model, anim, grip_clip)
	if _arm < 0:
		return
	var w := clampf(weight, 0.0, 1.0)
	var upper := GSHumanoidIk.chain_pose(skeleton, _chain)
	var lower := upper * skeleton.get_bone_pose(_arm)
	var root := lower * skeleton.get_bone_pose(_palm_root)
	var axis := root.origin - lower.origin
	if axis.length_squared() < 1e-8 or palm_up.length_squared() < 1e-8:
		return
	axis = axis.normalized()
	var palm := root.basis.get_rotation_quaternion() * _palm
	var have := palm - axis * palm.dot(axis)
	var want := palm_up - axis * palm_up.dot(axis)
	if have.length_squared() > 1e-8 and want.length_squared() > 1e-8:
		have = have.normalized()
		want = want.normalized()
		var angle := clampf(have.signed_angle_to(want, axis), -ROLL_MAX, ROLL_MAX) * w
		var lower_rot := lower.basis.get_rotation_quaternion()
		var rolled := (Quaternion(axis, angle) * lower_rot).normalized()
		var local := (upper.basis.get_rotation_quaternion().inverse() * rolled).normalized()
		skeleton.set_bone_pose_rotation(_arm, local)
	for i in _bones.size():
		var bone := _bones[i]
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(_curled[i], w))
	_close_fan(skeleton, upper, w)
	_turn_across(skeleton, upper, w)


## Turns every finger root (the thumb too: the hand turns as one) about the palm's normal by [constant HAND_ACROSS], the
## palm finger's way away from the thumb.
func _turn_across(skeleton: Skeleton3D, upper: Transform3D, w: float) -> void:
	if _thumb < 0 or HAND_ACROSS <= 0.0:
		return
	var lower := upper * skeleton.get_bone_pose(_arm)
	var lower_rot := lower.basis.get_rotation_quaternion()
	var root := lower * skeleton.get_bone_pose(_palm_root)
	var normal := root.basis.get_rotation_quaternion() * _palm
	if normal.length_squared() < 1e-8:
		return
	normal = normal.normalized()
	# Set against the forearm's line, not added: [method apply] runs twice a tick (before and after the reseat).
	var forearm := root.origin - lower.origin
	forearm -= normal * forearm.dot(normal)
	var along := _tip(skeleton, lower, _palm_root)
	along -= normal * along.dot(normal)
	var thumb := _tip(skeleton, lower, _thumb)
	thumb -= normal * thumb.dot(normal)
	thumb -= forearm.normalized() * thumb.dot(forearm.normalized()) if forearm.length_squared() > 1e-10 else Vector3.ZERO
	if forearm.length_squared() < 1e-10 or along.length_squared() < 1e-8 or thumb.length_squared() < 1e-8:
		return
	forearm = forearm.normalized()
	var want := HAND_ACROSS * w * _across
	if (Quaternion(normal, want) * forearm).dot(thumb) > 0.0:
		want = -want
	var have := forearm.signed_angle_to(along.normalized(), normal)
	var turn := Quaternion(normal, want - have)
	for finger in skeleton.get_bone_children(_arm):
		var global := lower_rot * skeleton.get_bone_pose_rotation(finger)
		skeleton.set_bone_pose_rotation(finger, (lower_rot.inverse() * turn * global).normalized())


## Turns each finger root so its tip points [constant CLOSE_FAN] of the way to the palm finger's tip.
func _close_fan(skeleton: Skeleton3D, upper: Transform3D, w: float) -> void:
	var lower := upper * skeleton.get_bone_pose(_arm)
	var lower_rot := lower.basis.get_rotation_quaternion()
	var target := _tip(skeleton, lower, _palm_root)
	if target.length_squared() < 1e-8:
		return
	for root in _fingers:
		var tip := _tip(skeleton, lower, root)
		if tip.length_squared() < 1e-8:
			continue
		var turn := Quaternion(tip, target).slerp(Quaternion.IDENTITY, 1.0 - CLOSE_FAN * w)
		var global := lower_rot * skeleton.get_bone_pose_rotation(root)
		skeleton.set_bone_pose_rotation(root, (lower_rot.inverse() * turn * global).normalized())


## From the wrist (the palm finger's root, where the arm's IK puts the fore-end) to the middle of the palm, [param share]
## of the way to the palm finger's knuckle, in skeleton space as drawn now; zero before [method apply] measured.
## The kit has no hand bone: the finger roots start at the wrist, so with the wrist on the fore-end the palm and the
## closed fingers reached past it, open ahead of the handguard (FC third-person judge D2).
func seat(skeleton: Skeleton3D, share: float) -> Vector3:
	if _arm < 0 or skeleton == null or skeleton.get_instance_id() != _for:
		return Vector3.ZERO
	var kids := skeleton.get_bone_children(_palm_root)
	if kids.is_empty():
		return Vector3.ZERO
	var root := GSHumanoidIk.chain_pose(skeleton, _chain) * skeleton.get_bone_pose(_arm) * skeleton.get_bone_pose(_palm_root)
	return root.basis * skeleton.get_bone_pose_position(kids[0]) * share


## The middle of the palm on the fore-end, not the wrist: the arm [param bones] solved again with the wrist back by the
## palm's offset ([method seat] of [param share]), true when it was, so the caller rolls and closes the hand again (the
## curl is already there; the roll moves a little with the new elbow).
## Back from the grip, not from where the first solve left the wrist: at full stretch (a run's swung chest) that wrist
## was short of the grip already, and the palm's offset pulled it a further 0.08 m off (FC headless_figure_fit).
func reseat(skeleton: Skeleton3D, bones: Array[int], chain: PackedInt32Array, grip: Vector3, share: float,
		pole: Vector3, weight: float) -> bool:
	var offset := seat(skeleton, share)
	if offset.length_squared() < 1e-8 or not grip.is_finite():
		return false
	# Out of reach even stretched (a run's swung chest), the first solve's straight arm at the grip may already put the
	# palm nearest it; pulled back by the seat, the palm once fell 0.083 m short of the fore-end (FC headless_figure_carry).
	# So past the reach the solve is kept only when it brings the palm nearer.
	var shoulder := GSHumanoidIk.global_pose(skeleton, bones[0]).origin
	var elbow := GSHumanoidIk.global_pose(skeleton, bones[1]).origin
	var wrist := GSHumanoidIk.global_pose(skeleton, bones[2]).origin
	var slack := shoulder.distance_to(elbow) + elbow.distance_to(wrist) - (grip - offset).distance_to(shoulder)
	var past := slack <= 0.002
	_across = clampf(slack / ACROSS_SLACK, 0.0, 1.0)
	var was_gap := (wrist + offset).distance_to(grip)
	var was_upper := skeleton.get_bone_pose_rotation(bones[0])
	var was_lower := skeleton.get_bone_pose_rotation(bones[1])
	# The palm rides the forearm: solved once, the elbow's new angle turned the offset with it and the palm stayed
	# 0.07 m off the fore-end on every two-handed gun (FC headless_figure_support_seat). A few solves, each with the
	# offset as the last one left it, settle it.
	var parent := GSHumanoidIk.chain_pose(skeleton, chain)
	for i in RESEAT_PASSES:
		GSHumanoidIk.two_bone_under(skeleton, bones, parent, grip - offset, pole, weight)
		offset = seat(skeleton, share)
	if past and (GSHumanoidIk.global_pose(skeleton, bones[2]).origin + offset).distance_to(grip) >= was_gap:
		skeleton.set_bone_pose_rotation(bones[0], was_upper)
		skeleton.set_bone_pose_rotation(bones[1], was_lower)
		return false
	return true


## The direction from finger [param root]'s joint to its last segment's joint, in the space [param lower] is in.
static func _tip(skeleton: Skeleton3D, lower: Transform3D, root: int) -> Vector3:
	var t := lower * skeleton.get_bone_pose(root)
	var start := t.origin
	var walk := root
	while true:
		var kids := skeleton.get_bone_children(walk)
		if kids.is_empty():
			break
		walk = kids[0]
		t = t * skeleton.get_bone_pose(walk)
	return (t.origin - start).normalized()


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
	_upper = skeleton.get_bone_parent(arm)
	_chain = GSHumanoidIk.chain_to(skeleton, _upper)
	_arm = arm
	_palm_root = palm_root


## [param bone]'s rotation in [param clip]'s first frame, else its rest.
static func _closed(clip: Animation, prefix: String, skeleton: Skeleton3D, bone: int) -> Quaternion:
	var track := clip.find_track(NodePath("%s:%s" % [prefix, skeleton.get_bone_name(bone)]), Animation.TYPE_ROTATION_3D)
	if track < 0:
		return skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()
	return clip.rotation_track_interpolate(track, 0.0)

