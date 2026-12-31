class_name GSHumanoidCarryPose
extends GSSimCarryPose

## The gun arm of a [GSHumanoidFigure] as others see it: the gun hand where a [GSHumanoidCarry] stance says, eased between
## stances and swaying with the gait, the other hand on the foregrip. Written after the legs; hit zones never follow it.

## The gun arm (upper, lower, hand) and the bone the stance rides on.
const ARM_BONES: Array[String] = ["UpperArm.R", "LowerArm.R", "Middle1.R"]
const CHEST_BONE := "Torso"
## The spine under the arms, eased with them on a clip change: a run into a jump re-posed the waist and chest in
## one frame, and both arms and the held gun, which ride on them, snapped with it.
const EASE_SPINE: Array[String] = ["Abdomen", "Torso"]
static var _no_floats := PackedFloat64Array()
const _NO_ARGS: Array = []
const _NO_BONES: Array[int] = []

## Share of a weapon change at which the other hand leaves the foregrip for the thigh; at half, the drop read as a snap.
const FREE_FROM := 0.3

## Seconds of the other hand's reload path: foregrip, magazine well, belt, well, foregrip. A longer one holds there, gun rolled.
const RELOAD_PATH := 1.1
## A reload holds the gun this far under the body's own shoulder at least, metres on a 1.8 m figure.
const RELOAD_UNDER_SHOULDER := 0.05

## The clip whose closed hands a gun is gripped with: the kit's gun clips hold the gun hand half open and the other
## hand flat, which drawn round a stock and a foregrip read as a fanned claw. A body without it keeps the clip's hands.
const GRIP_CLIP := &"ual_idle"
## The forearms whose finger segments close round the gun.
const GRIP_ARMS: Array[String] = ["LowerArm.R", "LowerArm.L"]

var style: GSHumanoidCarry = null  ## The style drawn, or null for none; until [method set_class] a gun is carried as a rifle.
## A game's own stance for a class, by [member GSHumanoidCarry.id] (&"rifle", ...): [method set_class] with that class (or a
## name read as it) draws this one instead of [method GSHumanoidCarry.for_class]'s; shared, never written.
var class_styles: Dictionary[StringName, GSHumanoidCarry] = {}

var _bones: Dictionary = {}
## [member _bones] packed for the native carry, per Animation.
var _bones_packed: Dictionary[Variant, PackedInt32Array] = {}
## [method native_args]' answer and its frame, reused each tick: the frame is written in place.
var _native_out: Array[Variant] = [PackedInt32Array(), PackedByteArray(), PackedFloat64Array()]
## [method native_args]' frame: weight, sprint, phase, pitch, size, speed and the two-handed hold.
var _native_short := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _chest := -1
## The bones from the root to [member _chest], for [method GSHumanoidIk.chain_pose] every frame.
var _chest_chain := PackedInt32Array()
var _shoulder := -1
var _hand_frame := Transform3D.IDENTITY
var _hand_frame_inv := Transform3D.IDENTITY
var _chest_ref := Transform3D.IDENTITY
## The held pose's gun shoulder over the feet, metres: what [method _reload_grip] stays under.
var _shoulder_y := INF
var _skeleton_id := 0
## The hand's other finger roots (the kit hangs every finger off the forearm), each turned with the hand, or the rest
## fanned out as a claw. Per animation, whether the clip keys each ([method _finger_keys]).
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
func step(delta: float, active: bool) -> void:
	if GSHumanoidNativeCarry.words != null:
		GSHumanoidNativeCarry.words.step_pose(self, delta, active, GSHumanoidCarry)


## The style's reload grip, lowered for a body whose shoulder sits under it: the grips are drawn for a 1.8 m
## figure's proportions, and on a big-headed avatar they put the reloading gun across the face.
func _reload_grip(size: float) -> Vector3:
	var grip := style.reload_grip
	grip.y = minf(grip.y, _shoulder_y / size - RELOAD_UNDER_SHOULDER)
	return grip


func _weight_under(under: float) -> float:
	return weight * (1.0 - clampf(under, 0.0, 1.0))


## The arm's bones this frame after the carry's checks (measuring a new skeleton, which reads only rests and
## clips, never the pose); empty, with [member support_grip] cleared, when no arm is drawn.
func _arm_bones(skeleton: Skeleton3D, model: Node3D, anim: AnimationPlayer, to_figure: Transform3D, animation: Animation,
		under: float) -> Array[int]:
	support_grip = Vector3.INF
	var none: Array[int] = _NO_BONES
	if _weight_under(under) <= 0.001 or style == null or _turns.is_empty() or animation == null:
		return none
	if skeleton.get_instance_id() != _skeleton_id:
		_measure(skeleton, model, anim, to_figure)
	if not _bones.has(animation):
		_bones[animation] = GSHumanoidIk.keyed_bones(skeleton, model, animation, ARM_BONES)
	var bones: Array[int] = _bones[animation]
	return none if bones.is_empty() or _chest < 0 else bones


## The carried arm in GameSpice Sim: `GSSimFigurePose.carry`'s bones, finger keys and frame (`upper` takes the
## same three), or empty when no arm is drawn ([member support_grip] cleared). The body and style are handed over
## when they change, the frame's state packed in its order. Reads no pose, so it may run before the bones are posed.
func native_args(native: RefCounted, skeleton: Skeleton3D, model: Node3D, anim: AnimationPlayer, to_figure: Transform3D,
		animation: Animation, phase: float, pitch: float, size: float, sprint: float, speed: float, under: float) -> Array:
	var bones := _arm_bones(skeleton, model, anim, to_figure, animation, under)
	if bones.is_empty():
		return _NO_ARGS
	var w := _weight_under(under)
	if native != _native or _native_stale:
		_native = native
		_native_stale = false
		if _state != null:
			native.call(&"set_carry_state", _state)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
			if _state.has_method(&"set_shot_raise"): _state.call(&"set_shot_raise", style.shot_raise)  # perf-lint: allow dynamic_call optional GameSpice Sim, once per style change
		var finger_rest := PackedFloat32Array()
		for q in _finger_rest:
			finger_rest.append_array([q.x, q.y, q.z, q.w])
		var grip_pose := PackedFloat32Array()
		for q in _grip_pose:
			grip_pose.append_array([q.x, q.y, q.z, q.w])
		var hand_rest := skeleton.get_bone_rest(_hand_bone).basis.get_rotation_quaternion() if _hand_bone >= 0 else Quaternion.IDENTITY
		native.call(&"carry_body", _chest_chain, _shoulder, _hand_frame, _hand_frame_inv, _chest_ref, hand_rest,
				_fingers, finger_rest, _grip_bones, grip_pose)
		var turns := PackedFloat32Array()
		for q in _turns:
			turns.append_array([q.x, q.y, q.z, q.w])
		native.call(&"carry_style", PackedVector3Array([style.ready_grip, style.sprint_grip, style.aim_grip, _reload_grip(size), style.swap_grip]),
				turns, PackedFloat64Array([style.follow, style.kick, style.kick_climb, style.bolt, style.bolt_back, style.bolt_roll] + ([style.body_kick, style.grip_pitch_up, style.look_raise] if ClassDB.class_has_method(GSHumanoidNativeCarry.POSE_CLASS, &"carry_kicks_body") else [])),
				style.walk_sway, style.run_sway, style.support)
		if style.reload_kind != 0 and native.has_method(&"carry_reload"): native.call(&"carry_reload", style.reload_kind)  # perf-lint: allow dynamic_call optional GameSpice Sim, once per style change
	var keyed: PackedByteArray = _finger_keys(skeleton, model, animation) if not _fingers.is_empty() else PackedByteArray()
	var two := 1.0 if style.two_handed and explicit and swap < FREE_FROM else 0.0
	var packed: Variant = _bones_packed.get(animation)
	if packed == null:
		packed = PackedInt32Array(bones)
		_bones_packed[animation] = packed
	# Let go of last tick's frame first, so writing it does not copy it (a caller still holding it keeps its own).
	_native_out[0] = packed
	_native_out[1] = keyed
	_native_out[2] = _no_floats
	_native_short[0] = w
	_native_short[1] = sprint
	_native_short[2] = phase
	_native_short[3] = pitch
	_native_short[4] = size
	_native_short[5] = speed
	_native_short[6] = two
	_native_out[2] = _native_short
	return _native_out


## Whether [param animation] keys each finger root's rotation, cached per animation.
func _finger_keys(skeleton: Skeleton3D, model: Node3D, animation: Animation) -> PackedByteArray:
	if _finger_keyed.has(animation):
		return _finger_keyed[animation]
	var prefix := String(model.get_path_to(skeleton))
	var keys := PackedByteArray()
	for bone in _fingers:
		var path := NodePath("%s:%s" % [prefix, skeleton.get_bone_name(bone)])
		keys.append(1 if animation.find_track(path, Animation.TYPE_ROTATION_3D) >= 0 else 0)
	_finger_keyed[animation] = keys
	return keys


## The chest and shoulder bones, and the hand's and chest's frames at the held-gun pose, once per body. A body
## whose gun arm does not hang off its chest by one shoulder bone gets no carry.
func _measure(skeleton: Skeleton3D, model: Node3D, anim: AnimationPlayer, to_figure: Transform3D) -> void:
	_skeleton_id = skeleton.get_instance_id()
	_last_grip = Vector3.INF
	_bones.clear()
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
