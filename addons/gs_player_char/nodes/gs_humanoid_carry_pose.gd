class_name GSHumanoidCarryPose
extends GSSimCarryPose

## The gun arm of a [GSHumanoidFigure] as others see it: the gun hand where a [GSHumanoidCarry] stance says, eased between
## stances and swaying with the gait, the other hand on the foregrip. Written after the legs; hit zones never follow it.
## A subclass may answer for the arm itself: a `native_args(native, skeleton, model, anim, space, animation, phase, pitch,
## size, sprint, speed, overlay)` returning [bones, finger keys, frame] is asked instead of GameSpice Sim.

## The gun arm (upper, lower, hand) and the bone the stance rides on.
const ARM_BONES: Array[String] = ["UpperArm.R", "LowerArm.R", "Middle1.R"]
const CHEST_BONE := "Torso"
## The spine under the arms, eased with them on a clip change: a run into a jump re-posed the waist and chest in
## one frame, and both arms and the held gun, which ride on them, snapped with it.
const EASE_SPINE: Array[String] = ["Abdomen", "Torso"]

## Seconds of the other hand's reload path: foregrip, magazine well, belt, well, foregrip. A longer one holds there, gun rolled.
const RELOAD_PATH := 1.1

## The clip whose closed hands a gun is gripped with: the kit's gun clips hold the gun hand half open and the other
## hand flat, which drawn round a stock and a foregrip read as a fanned claw. A body without it keeps the clip's hands.
const GRIP_CLIP := &"ual_idle"
## The forearms whose finger segments close round the gun.
const GRIP_ARMS: Array[String] = ["LowerArm.R", "LowerArm.L"]

var style: GSHumanoidCarry = null  ## The style drawn, or null for none; until [method set_class] a gun is carried as a rifle.
## A game's own stance for a class, by [member GSHumanoidCarry.id] (&"rifle", ...): [method set_class] with that class (or a
## name read as it) draws this one instead of [method GSHumanoidCarry.for_class]'s; shared, never written.
var class_styles: Dictionary[StringName, GSHumanoidCarry] = {}

## The gun arm's bones each Animation turns, empty for one that leaves the arm alone; GameSpice Sim fills it.
var _bones_packed: Dictionary[Variant, PackedInt32Array] = {}
var _chest := -1
## The bones from the root to [member _chest], which GameSpice Sim walks every frame.
var _chest_chain := PackedInt32Array()
var _shoulder := -1
var _hand_frame := Transform3D.IDENTITY
var _hand_frame_inv := Transform3D.IDENTITY
var _chest_ref := Transform3D.IDENTITY
## The held pose's gun shoulder over the feet, metres: what a reload's grip stays under.
var _shoulder_y := INF
var _skeleton_id := 0
## The hand's other finger roots (the kit hangs every finger off the forearm), each turned with the hand, or the rest
## fanned out as a claw. Per animation, whether the clip keys each (filled by GameSpice Sim).
var _fingers := PackedInt32Array()
var _hand_bone := -1
var _finger_rest: Array[Quaternion] = []
var _finger_keyed: Dictionary = {}
## Every finger segment past the roots, both hands, and its closed pose from [constant GRIP_CLIP].
var _grip_bones := PackedInt32Array()
var _grip_pose: Array[Quaternion] = []
## The `GSSimFigurePose` that last drew the arm natively, and whether it still needs the body and style.
var _native: RefCounted = null
## The same ease in GameSpice Sim ([GSHumanoidNativeEase]), which then owns the last pose and the time left; null in script.
var _ease: RefCounted = null
## Whether this frame's native finger ease turned the spine and gun arm off the pose the support hand was
## solved on: [member support_grip] has moved with the gun hand, and the support arm wants solving again (the figure does it).
var eased := false


## The eases snapped to where they are heading, the next [method step] seeded like a first one: for a figure drawn again
## after frames it was not animated ([method GSHumanoidFigure.resume]).
func resume() -> void:
	if _state != null:
		_state.call(&"resume")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	aim = 1.0 if raised else 0.0
	reload = 1.0 if reloading else 0.0
	swap = 1.0 if switching else 0.0
	if _ease != null:
		_ease.call(&"reset")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


# native-twin: GSSimCarryWords.step_pose
## Eases the blends by [param delta]; [param active] says whether the carry is drawn at all.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
func step(delta: float, active: bool) -> void:
	if GSHumanoidNativeCarry.words != null:
		GSHumanoidNativeCarry.words.step_pose(self, delta, active, GSHumanoidCarry)


## The chest and shoulder bones, and the hand's and chest's frames at the held-gun pose, once per body. A body
## whose gun arm does not hang off its chest by one shoulder bone gets no carry.
# hot-script: rules runs when a figure or look is built or changes. Per-tick work here: WRITE IT IN RUST.
func _measure(skeleton: Skeleton3D, model: Node3D, anim: AnimationPlayer, to_figure: Transform3D) -> void:
	_skeleton_id = skeleton.get_instance_id()
	_last_grip = Vector3.INF
	_bones_packed.clear()
	_native_stale = true
	_chest = skeleton.find_bone(CHEST_BONE)
	var upper := skeleton.find_bone(ARM_BONES[0])
	_shoulder = skeleton.get_bone_parent(upper) if upper >= 0 else -1
	var lower := skeleton.find_bone(ARM_BONES[1])
	var hand := skeleton.find_bone(ARM_BONES[2])
	if _chest < 0 or _shoulder < 0 or skeleton.get_bone_parent(_shoulder) != _chest or lower < 0 or hand < 0 \
			or skeleton.get_bone_parent(lower) != upper or skeleton.get_bone_parent(hand) != lower:
		_chest = -1
		return
	_hand_bone = hand
	_fingers.clear()
	_finger_rest.clear()
	_finger_keyed.clear()
	var hand_origin := skeleton.get_bone_rest(hand).origin
	for child in skeleton.get_bone_children(lower):
		if child != hand and skeleton.get_bone_rest(child).origin.distance_to(hand_origin) < 0.01:
			_fingers.append(child)
			_finger_rest.append(skeleton.get_bone_rest(child).basis.get_rotation_quaternion())
	_measure_grip(skeleton, model, anim)
	_hand_frame = GSHumanoidFrames.hand_frame(skeleton, anim, model, to_figure)
	_hand_frame_inv = _hand_frame.affine_inverse()
	_chest_ref = GSHumanoidFrames.held_pose(skeleton, anim, model, _chest)
	_shoulder_y = (to_figure * GSHumanoidFrames.held_pose(skeleton, anim, model, upper)).origin.y
	_chest_chain = GSHumanoidIk.chain_to(skeleton, _chest)
	if _ease == null:
		_ease = GSHumanoidNativeEase.make(EASE_SPINE + ARM_BONES, EASE_SPINE.size())
	if _ease != null:
		_ease.call(&"measured", _hand_bone, _fingers, _grip_bones)
		if _state != null:
			_state.call(&"set_ease", _ease)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


## The finger segments (each finger root's descendants, both hands) and their closed pose in [constant GRIP_CLIP].
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
func _measure_grip(skeleton: Skeleton3D, model: Node3D, anim: AnimationPlayer) -> void:
	_grip_bones.clear()
	_grip_pose.clear()
	var library := anim.get_animation_library(&"")
	if library == null or not library.has_animation(GRIP_CLIP):
		return
	var clip := library.get_animation(GRIP_CLIP)
	var prefix := String(model.get_path_to(skeleton))
	for arm_name in GRIP_ARMS:
		var arm := skeleton.find_bone(arm_name)
		if arm < 0:
			continue
		var todo: Array[int] = []
		for root in skeleton.get_bone_children(arm):
			todo.append_array(Array(skeleton.get_bone_children(root)))
		while not todo.is_empty():
			var bone: int = todo.pop_back()
			todo.append_array(Array(skeleton.get_bone_children(bone)))
			var track := clip.find_track(NodePath("%s:%s" % [prefix, skeleton.get_bone_name(bone)]), Animation.TYPE_ROTATION_3D)
			if track >= 0:
				_grip_bones.append(bone)
				_grip_pose.append(clip.rotation_track_interpolate(track, 0.0))


func describe() -> Dictionary:
	return {
		"style": String(style.id) if style != null else "",
		"weight": snappedf(weight, 0.01),
		"aim": snappedf(aim, 0.01),
		"reload": snappedf(reload, 0.01),
		"swap": snappedf(swap, 0.01),
		"support": support_grip.is_finite(),
		"fingers": _fingers.size(),
		"grip": _grip_bones.size(),
	}
