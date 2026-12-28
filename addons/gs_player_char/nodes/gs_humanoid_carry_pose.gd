class_name GSHumanoidCarryPose
extends RefCounted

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

## Share of a weapon change at which the other hand leaves the foregrip for the thigh ([method free_hand]); at half, the drop read as a snap.
const FREE_FROM := 0.3

## Seconds of the other hand's reload path: foregrip, magazine well, belt, well, foregrip. A longer one holds there, gun rolled.
const RELOAD_PATH := 1.1
## A reload holds the gun this far under the body's own shoulder at least, metres on a 1.8 m figure.
const RELOAD_UNDER_SHOULDER := 0.05

## Where the other hand hangs while a two-handed gun is changed or slung: beside the left thigh, from the chest,
## metres on a 1.8 m figure. Left in the gun clip's pose it stood out from the body with the hand flat.
const HANG := Vector3(-0.2, -0.44, 0.02)

## The clip whose closed hands a gun is gripped with: the kit's gun clips hold the gun hand half open and the other
## hand flat, which drawn round a stock and a foregrip read as a fanned claw. A body without it keeps the clip's hands.
const GRIP_CLIP := &"ual_idle"
## The forearms whose finger segments close round the gun.
const GRIP_ARMS: Array[String] = ["LowerArm.R", "LowerArm.L"]

var style: GSHumanoidCarry = null  ## The style drawn, or null for none; until [method set_class] a gun is carried as a rifle.
## Whether a game chose the style: only then does the other hand take the foregrip on its own.
var explicit := false:
	set(value):
		if value != explicit:
			explicit = value
			_tell_flags()
## A game's own stance for a class, by [member GSHumanoidCarry.id] (&"rifle", ...): [method set_class] with that class (or a
## name read as it) draws this one instead of [method GSHumanoidCarry.for_class]'s; shared, never written.
var class_styles: Dictionary[StringName, GSHumanoidCarry] = {}

## How far the carry is drawn (0 to 1), and how far each stance is blended in.
var weight := 0.0:
	set(value):
		if value != weight:
			weight = value
			_tell_eases()
var aim := 0.0:
	set(value):
		if value != aim:
			aim = value
			_tell_eases()
var reload := 0.0:
	set(value):
		if value != reload:
			reload = value
			_tell_eases()
var swap := 0.0:
	set(value):
		if value != swap:
			swap = value
			_tell_eases()

## Held raised (aiming down sights), reloading and changing weapon, as the game says.
var raised := false:
	set(value):
		if value != raised:
			raised = value
			_tell_flags()
var reloading := false:
	set(value):
		if value != reloading:
			reloading = value
			_tell_flags()
var switching := false:
	set(value):
		if value != switching:
			switching = value
			_tell_flags()

## How far a wall in front pulls the gun back along its barrel, in metres of the figure's frame (0 for no wall), so the muzzle stops at the wall. The game measures it (a ray from the shoulder along the barrel) and sets it each tick.
var wall_pull := 0.0:
	set(value):
		if value != wall_pull:
			wall_pull = value
			if _state != null:
				_state.call(&"wall", value)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
## Where the other hand goes this frame, in skeleton space; INF for nowhere. The last finite one is kept for [method free_hand], which lowers the hand from there.
var support_grip := Vector3.INF:
	set(value):
		support_grip = value
		if value.is_finite():
			_last_grip = value
var _last_grip := Vector3.INF
var _turns: Array[Quaternion] = []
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
var _native_stale := true
## When true, [method apply] leaves the finger, arm and spine ease to [method ease_due].
var defer_ease := false
## What [method apply] left for [method ease_due]: 0 nothing, 1 the undrawn ease, 2 the drawn one.
var _ease_due := 0
## The same ease in GameSpice Sim ([GSHumanoidNativeEase]), which then owns the last pose and the time left; null in script.
var _ease: RefCounted = null
## [method step] in GameSpice Sim ([GSHumanoidNativeCarry]), which owns the eases and clocks.
var _state: RefCounted = GSHumanoidNativeCarry.make()
## Whether this frame's [method ease_due] (or [method ease_fingers]) turned the spine and gun arm off the pose the support hand was
## solved on: [member support_grip] has moved with the gun hand, and the support arm wants solving again (the figure does it).
var eased := false


func _tell_flags() -> void:
	if _state == null:
		return
	var bits := (GSHumanoidNativeCarry.RAISED if raised else 0) | (GSHumanoidNativeCarry.RELOADING if reloading else 0) \
			| (GSHumanoidNativeCarry.SWITCHING if switching else 0) | (GSHumanoidNativeCarry.STYLED if style != null else 0) \
			| (GSHumanoidNativeCarry.EXPLICIT if explicit else 0)
	_state.call(&"flags", bits)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


func _tell_eases() -> void:
	if _state != null:
		_state.call(&"put", weight, aim, reload, swap)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


## How the gun is carried: a class ([constant GSHumanoidCarry.CLASSES]: &"rifle", &"pistol", &"sniper", ...), a
## [GSHumanoidCarry], or null for the clip's arms alone.
func set_class(kind: Variant) -> void:
	explicit = true
	if kind is StringName or kind is String:
		var stock := GSHumanoidCarry.for_class(StringName(kind))
		_set_style(class_styles.get(stock.id, stock) if stock != null else null)
	else:
		_set_style(kind as GSHumanoidCarry)


func _set_style(p_style: GSHumanoidCarry) -> void:
	# A weapon swap to another class closes the hand on another grip: eased like a new clip, or the third-person
	# fingers snapped at the swap frame (a stock style is made anew each call, so the id says whether it changed).
	if p_style != style and (p_style == null or style == null or p_style.id != style.id):
		if _ease != null:
			_ease.call(&"restyled")
	style = p_style
	_tell_flags()
	_turns.clear()
	_native_stale = true
	if style == null:
		return
	var turns: Array[Vector3] = [style.ready_turn, style.sprint_turn, style.aim_turn, style.reload_turn, style.swap_turn]
	for turn in turns:
		_turns.append(Quaternion.from_euler(turn * (PI / 180.0)))


## A shot: the gun goes to the shoulder, kicks, and stays up for a moment.
func fired() -> void:
	if _state != null:
		_state.call(&"fired", style.bolt if style != null else 0.0)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


var bash_seconds := 0.5  ## Seconds a gun bash ([method bashed]) takes; 0 for none.


# native-twin: GSSimCarryState.bashed
func bashed() -> void:
	if _state != null and _state.has_method(&"bashed"): _state.call(&"bashed", bash_seconds)  # perf-lint: allow dynamic_call an older library has no such method


# hot-script: told when the gun in hand changes: a multiplier on the style's kick, degrees of roll, seconds to settle
func set_kick(strength: float, roll: float, seconds: float) -> void:
	if _state != null and _state.has_method(&"set_kick"):  # perf-lint: allow dynamic_call an older library has no such method
		_state.call(&"set_kick", strength, roll, seconds)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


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


# hot-script: called by GameSpice Sim only on a frame that finds the arm carrying with no style picked, or before its clocks exist
## Eases the blends by [param delta]; [param active] says whether the carry is drawn at all.
func step(delta: float, active: bool) -> void:
	if active and style == null and not explicit:
		_set_style(class_styles.get(&"rifle", GSHumanoidCarry.for_class(&"rifle")))
	if _state == null:
		return
	var told: PackedFloat64Array = _state.call(&"step", delta, active)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	if told.is_empty():
		return
	# Not told back to the state they came from.
	var state := _state
	_state = null
	weight = told[0]
	aim = told[1]
	reload = told[2]
	swap = told[3]
	_state = state


## The style's reload grip, lowered for a body whose shoulder sits under it: the grips are drawn for a 1.8 m
## figure's proportions, and on a big-headed avatar they put the reloading gun across the face.
func _reload_grip(size: float) -> Vector3:
	var grip := style.reload_grip
	grip.y = minf(grip.y, _shoulder_y / size - RELOAD_UNDER_SHOULDER)
	return grip


## Writes the gun arm over the pose. [param to_figure] is the skeleton's frame in the figure's; [param animation] the clip playing; [param phase] how far through its stride (0 to 1, or negative for none); [param pitch] the
## view's, radians; [param size] the figure's height over 1.8; [param sprint] the sprint blend; [param speed] m/s; [param under] how much an overlay (a swing, a flinch, a gesture) holds the arms instead.
func apply(skeleton: Skeleton3D, model: Node3D, anim: AnimationPlayer, to_figure: Transform3D, animation: Animation,
		phase: float, pitch: float, size: float, sprint: float, speed: float, under: float, native: RefCounted = null) -> void:
	var drawn := false
	if native != null and _state != null:
		var args := native_args(native, skeleton, model, anim, to_figure, animation, phase, pitch, size, sprint, speed, under)
		if not args.is_empty():
			support_grip = native.call(&"carry", skeleton, args[0], args[1], to_figure, args[2])
			drawn = true
	_ease_due = 2 if drawn else 1
	if not defer_ease:
		ease_due(skeleton, animation)


## The ease [method apply] left for later when [member defer_ease] is set: run it once the support hand is drawn too, as
## the fused native call does (the eased chest carries both arms, so the order changes the support hand's solve).
func ease_due(skeleton: Skeleton3D, animation: Animation) -> void:
	eased = false
	if _ease_due == 2:
		ease_fingers(skeleton, animation)
	elif _ease_due == 1:
		ease_fingers_undrawn(skeleton)
	_ease_due = 0


## Eases the fingers from the last frame's pose for a moment after [param animation] replaced the clip they
## were drawn for, then remembers this frame's. Run after the arm is drawn, by [method apply] or by whoever ran it fused.
func ease_fingers(skeleton: Skeleton3D, animation: Animation) -> void:
	eased = false
	if _ease != null:
		_ease_native(skeleton, true, animation.get_instance_id() if animation != null else 0)


## The frame [method apply] (or whoever ran it fused) drew no arm: the fingers ease from the carry's last pose to the
## clip's for a moment instead of landing in one frame. Costs nothing once the carry has eased out.
func ease_fingers_undrawn(skeleton: Skeleton3D) -> void:
	eased = false
	if _ease != null:
		_ease_native(skeleton, false, 0)


func _ease_native(skeleton: Skeleton3D, drawn: bool, animation: int) -> void:
	var out: Vector4 = _ease.call(&"ease", skeleton, drawn, animation, support_grip)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	ease_done(out)


## What `GSSimFingerEase` answered: the grip after the ease, and above 0 in w when that turned the arm ([member eased]).
func ease_done(out: Vector4) -> void:
	eased = out.w > 0.0
	if eased and support_grip.is_finite():
		support_grip = Vector3(out.x, out.y, out.z)


func _weight_under(under: float) -> float:
	return weight * (1.0 - clampf(under, 0.0, 1.0))


## The arm's bones this frame after [method apply]'s checks (measuring a new skeleton, which reads only rests and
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


## [method apply]'s arm in GameSpice Sim: `GSSimFigurePose.carry`'s bones, finger keys and frame (`upper` takes the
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


## How much the other arm is posed through a change of a two-handed gun: whole from its start, so the hand
## leaves the foregrip for [method free_hand] and never drops into the gun clip's splayed arm on the way.
func free_weight() -> float:
	if style == null or not style.two_handed or not explicit or swap <= 0.0:
		return 0.0
	return weight


## Where the free hand goes, in skeleton space: from the gun down to [constant HANG] off the posed chest, from [constant
## FREE_FROM] of the swap on; INF for a body not measured. Reads the pose: call it after the clip and before the carry.
func free_hand(skeleton: Skeleton3D, to_figure: Transform3D, size: float) -> Vector3:
	if _chest < 0 or skeleton.get_instance_id() != _skeleton_id:
		return Vector3.INF
	var chest := to_figure * GSHumanoidIk.chain_pose(skeleton, _chest_chain)
	var hang := to_figure.affine_inverse() * (chest.origin + HANG * size)
	return _last_grip.lerp(hang, clampf(inverse_lerp(FREE_FROM, 1.0, swap), 0.0, 1.0)) if _last_grip.is_finite() else hang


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
