class_name GSHumanoidCarryPose
extends RefCounted

## The gun arm of a [GSHumanoidFigure] as others see it: puts the gun hand where a [GSHumanoidCarry] stance
## says, eased between ready, sprint, aim, reload and swap, swaying with the gait, and gives the other hand the
## foregrip. Written over the clip after the legs; drawn only, so hit zones and the shot never follow it.

## The gun arm (upper, lower, hand) and the bone the stance rides on.
const ARM_BONES: Array[String] = ["UpperArm.R", "LowerArm.R", "Middle1.R"]
const CHEST_BONE := "Torso"
## The spine under the arms, eased with them on a clip change: a run into a jump re-posed the waist and chest in
## one frame, and both arms and the held gun, which ride on them, snapped with it.
const EASE_SPINE: Array[String] = ["Abdomen", "Torso"]

## Where the gun arm's elbow points, in the figure's frame: right, down, a little back.
const POLE := Vector3(0.5, -1.0, 0.25)
static var _no_floats := PackedFloat64Array()
const _NO_ARGS: Array = []
const _NO_BONES: Array[int] = []

## The share of the view's pitch the waist and chest already bend ([constant GSHumanoidAim.AIM_BONES]).
const CHEST_PITCH := 0.22

## Seconds to ease the whole carry in or out, a stance (sprint aside, which the figure eases), and the aim.
const EASE := 0.2
const STANCE_EASE := 0.35
const SWAP_DOWN := 0.19  ## Seconds the gun takes down at a weapon change, inside a holster.
const AIM_IN := 0.2
const AIM_OUT := 0.3
## Seconds the fingers ease from the last frame's pose when the clip underneath changes: a clip keys its finger roots and
## another leaves them to the hand, so the two draw different fingers and the switch popped them in one frame.
const FINGER_EASE := 0.15

const AIM_HOLD := 1.2  ## Seconds the gun stays shouldered after a shot.

## Share of a weapon change at which the other hand leaves the foregrip for the thigh ([method free_hand]); at half, the drop read as a snap.
const FREE_FROM := 0.3

## Seconds of the other hand's reload path: foregrip, magazine well, belt, well, foregrip. A longer one holds there, gun rolled.
const RELOAD_PATH := 1.1
## A reload holds the gun this far under the body's own shoulder at least, metres on a 1.8 m figure.
const RELOAD_UNDER_SHOULDER := 0.05

## Where the other hand takes a magazine: the left hip, from the chest, metres on a 1.8 m figure; and the
## magazine well, in the gun's frame.
const BELT := Vector3(-0.12, -0.26, -0.06)
const WELL := Vector3(0.0, -0.10, -0.08)

## Where the other hand hangs while a two-handed gun is changed or slung: beside the left thigh, from the chest,
## metres on a 1.8 m figure. Left in the gun clip's pose it stood out from the body with the hand flat.
const HANG := Vector3(-0.2, -0.44, 0.02)

## The clip whose closed hands a gun is gripped with: the kit's gun clips hold the gun hand half open and the other
## hand flat, which drawn round a stock and a foregrip read as a fanned claw. A body without it keeps the clip's hands.
const GRIP_CLIP := &"ual_idle"
## The forearms whose finger segments close round the gun.
const GRIP_ARMS: Array[String] = ["LowerArm.R", "LowerArm.L"]

const KICK_SECONDS := 0.18  ## Seconds for a shot's kick to settle.
## The kick's rise to full: a few frames, so a shot never jumps the hand and fingers in one frame (the judge's fire snap).
const KICK_RISE := 0.05

const BREATH_SECONDS := 4.0  ## The held aim's breathing: seconds a breath takes, and the sway it draws (metres, degrees).
const BREATH_SWAY := 0.004
const BREATH_TURN := 0.35

var style: GSHumanoidCarry = null  ## The style drawn, or null for none; until [method set_class] a gun is carried as a rifle.
## Whether a game chose the style: only then does the other hand take the foregrip on its own.
var explicit := false:
	set(value):
		if value != explicit:
			explicit = value
			_tell_flags()
## A game's own stance for a class, by [member GSHumanoidCarry.id] (&"rifle", &"smg", ...): [method set_class] with that
## class (or a name read as it, "assault" as a rifle) draws this one instead of [method GSHumanoidCarry.for_class]'s.
## Whoever names the class (the game, a weapon pack's world model) then gets the game's stance; shared, never written.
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
			if _state != null and GSHumanoidNativeCarry.walls():
				_state.call(&"wall", value)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
## How far [member wall_pull] draws the gun hand back, as a share of the figure's size; the rest raises the muzzle.
const WALL_DRAW := 0.15
const WALL_TILT_PER_M := 150.0  ## Degrees the muzzle rises for each metre of [member wall_pull] past [constant WALL_DRAW].
const WALL_TILT_MAX := 60.0  ## The most it rises.
## Where the other hand goes this frame, in skeleton space; INF for nowhere. The last finite one is kept for [method free_hand], which lowers the hand from there.
var support_grip := Vector3.INF:
	set(value):
		support_grip = value
		if value.is_finite():
			_last_grip = value
var _last_grip := Vector3.INF

var _fire_hold := 0.0
var _was_raised := false
var _stepped := false
var _kick := 0.0
var _kick_rising := false
var _bolt := 0.0
var _clock := 0.0
var _reload_time := 0.0
var _turns: Array[Quaternion] = []
var _bones: Dictionary = {}
## [member _bones] packed for the native carry, per Animation.
var _bones_packed: Dictionary[Variant, PackedInt32Array] = {}
## [method native_args]' answer and its frame, reused each tick: the frame is written in place.
var _native_out: Array[Variant] = [PackedInt32Array(), PackedByteArray(), PackedFloat64Array()]
var _native_frame := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
## [member _native_frame] when [member _state] draws: weight, sprint, phase, pitch, size, speed and the two-handed hold.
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
## The hand's other finger roots (the kit hangs every finger off the forearm, beside the hand bone): each turned
## with the hand, or the stance turned the middle finger alone and the rest fanned out as a claw. Per animation,
## whether the clip keys each ([method _finger_keys]).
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
## The animation the fingers were last drawn for, their pose then, and the seconds left of the ease from it.
var _finger_anim: Animation = null
var _finger_last: Array[Quaternion] = []
## Seconds a gun bash ([method bashed]) takes; 0 for none.
var bash_seconds := 0.5
## When true, [method apply] leaves the finger, arm and spine ease to [method ease_due].
var defer_ease := false
## What [method apply] left for [method ease_due]: 0 nothing, 1 the undrawn ease, 2 the drawn one.
var _ease_due := 0
var _finger_left := 0.0
## Whether the arm was drawn last frame: a carry let go (an overlay holding the arms, a holster) or taken up again
## changes the fingers in one frame too, so it eases like a new clip.
var _finger_drawn := false
## [constant ARM_BONES] on the skeleton (instance id [member _ease_arm_for]), eased after the fingers in [member _finger_last].
var _ease_arm := PackedInt32Array()
var _ease_arm_for := 0
## The same ease in GameSpice Sim ([GSHumanoidNativeEase]), which then owns the last pose and the time left; null in script.
var _ease: RefCounted = null
## Whether a subclass overrides part of the carry ([constant GSHumanoidNativeCarry.HOOKS]): then all of it runs in script.
var scripted := GSNativeHooks.overridden(self, GSHumanoidCarryPose, GSHumanoidNativeCarry.HOOKS, "gun carry")
## [method step] in GameSpice Sim ([GSHumanoidNativeCarry]), which then owns the eases and clocks; null in script.
var _state: RefCounted = GSHumanoidNativeCarry.make() if not scripted else null
## Whether this frame's [method ease_due] (or [method ease_fingers]) turned the spine and gun arm off the pose the support hand was
## solved on: [member support_grip] has moved with the gun hand, and the support arm wants solving again (the figure does it).
var eased := false


## The clocks [member _state] owns, for the script's pose.
func _read_clocks() -> void:
	if _state == null:
		return
	var clocks: PackedFloat64Array = _state.call(&"clocks")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	_kick = clocks[0]
	_bolt = clocks[1]
	_clock = clocks[2]
	_reload_time = clocks[3]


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
		elif not _finger_last.is_empty():
			_finger_left = FINGER_EASE
	style = p_style
	_tell_flags()
	_turns.clear()
	_native_stale = true
	if style == null:
		return
	var turns: Array[Vector3] = [style.ready_turn, style.sprint_turn, style.aim_turn, style.reload_turn, style.swap_turn]
	for turn in turns:
		_turns.append(Quaternion.from_euler(turn * (PI / 180.0)))


## A shot: the gun goes to the shoulder, kicks, and stays up for [constant AIM_HOLD] seconds.
func fired() -> void:
	_fire_hold = AIM_HOLD
	_kick_rising = true
	_bolt = style.bolt if style != null else 0.0
	if _state != null:
		_state.call(&"fired", _bolt)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


# hot-script: a gun bash, once per strike; played by GameSpice Sim's carry, nothing without it
func bashed() -> void:
	if _state != null and _state.has_method(&"bashed"):  # perf-lint: allow dynamic_call an older library has no such method
		_state.call(&"bashed", bash_seconds)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


# hot-script: told when the gun in hand changes: a multiplier on the style's kick, degrees of roll, seconds to settle
func set_kick(strength: float, roll: float, seconds: float) -> void:
	if _state != null and _state.has_method(&"set_kick"):  # perf-lint: allow dynamic_call an older library has no such method
		_state.call(&"set_kick", strength, roll, seconds)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


## The eases snapped to where they are heading, the next [method step] seeded like a first one: for a figure drawn again
## after frames it was not animated ([method GSHumanoidFigure.resume]).
func resume() -> void:
	_stepped = false
	if _state != null:
		_state.call(&"resume")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	aim = 1.0 if raised else 0.0
	reload = 1.0 if reloading else 0.0
	swap = 1.0 if switching else 0.0
	_finger_left = 0.0
	_finger_last.clear()
	if _ease != null:
		_ease.call(&"reset")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


## Eases the blends by [param delta]; [param active] says whether the carry is drawn at all. Every frame, LOD or not.
func step(delta: float, active: bool) -> void:
	if active and style == null and not explicit:
		_set_style(class_styles.get(&"rifle", GSHumanoidCarry.for_class(&"rifle")))
	if _state != null:
		var told: PackedFloat64Array = _state.call(&"step", delta, active)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		stepped(delta, told, 0 if not told.is_empty() else -1)
		return
	if not _stepped:
		# A figure that appears already holding a gun is not seen raising it: the first frame is the held pose, not the bind
		# pose the carry then eases out of (the judge's frame-0 snap).
		_stepped = true
		if active and style != null:
			weight = 1.0
	weight = move_toward(weight, 1.0 if active and style != null else 0.0, delta / EASE)
	# Letting go of aim ends the post-shot hold, so the body lowers with the view.
	if _was_raised and not raised:
		_fire_hold = 0.0
	_was_raised = raised
	_fire_hold = maxf(_fire_hold - delta, 0.0)
	var up := raised or _fire_hold > 0.0
	aim = move_toward(aim, 1.0 if up else 0.0, delta / (AIM_IN if up else AIM_OUT))
	reload = move_toward(reload, 1.0 if reloading else 0.0, delta / STANCE_EASE)
	swap = move_toward(swap, 1.0 if switching else 0.0, delta / (SWAP_DOWN if switching else STANCE_EASE))
	_reload_time = _reload_time + delta if reloading else 0.0
	if _kick_rising:
		_kick = move_toward(_kick, 1.0, delta / KICK_RISE)
		_kick_rising = _kick < 1.0
	else:
		_kick = move_toward(_kick, 0.0, delta / KICK_SECONDS)
	_bolt = maxf(_bolt - delta, 0.0)
	_clock = fmod(_clock + delta, 1000.0)
	if _ease != null:
		_ease.call(&"step", delta, weight <= 0.001)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		return
	_count_fingers(delta)


## [member _state] stepped (here, or for the whole crowd in one call): the eases it changed are at [param at] in
## [param out], weight, aim, reload and swap, or -1 when none did. It has stepped the native finger ease too.
func stepped(delta: float, out: PackedFloat64Array, at: int) -> void:
	if at >= 0:
		# Not told back to the state they came from.
		var state := _state
		_state = null
		weight = out[at]
		aim = out[at + 1]
		reload = out[at + 2]
		swap = out[at + 3]
		_state = state
	if _ease == null:
		_count_fingers(delta)


## The style's reload grip, lowered for a body whose shoulder sits under it: the grips are drawn for a 1.8 m
## figure's proportions, and on a big-headed avatar they put the reloading gun across the face.
func _reload_grip(size: float) -> Vector3:
	var grip := style.reload_grip
	grip.y = minf(grip.y, _shoulder_y / size - RELOAD_UNDER_SHOULDER)
	return grip


func _count_fingers(delta: float) -> void:
	_finger_left = maxf(_finger_left - delta, 0.0)
	if weight <= 0.001:
		_finger_last.clear()


## Writes the gun arm over the pose. [param to_figure] is the skeleton's frame in the figure's; [param animation] the clip playing; [param phase] how far through its stride (0 to 1, or negative for none); [param pitch] the
## view's, radians; [param size] the figure's height over 1.8; [param sprint] the sprint blend; [param speed] m/s; [param under] how much an overlay (a swing, a flinch, a gesture) holds the arms instead.
func apply(skeleton: Skeleton3D, model: Node3D, anim: AnimationPlayer, to_figure: Transform3D, animation: Animation,
		phase: float, pitch: float, size: float, sprint: float, speed: float, under: float, native: RefCounted = null) -> void:
	var drawn := false
	if native != null and not scripted and not GSHumanoidNativeCarry.walled(self):
		var args := native_args(native, skeleton, model, anim, to_figure, animation, phase, pitch, size, sprint, speed, under)
		if not args.is_empty():
			support_grip = native.call(&"carry", skeleton, args[0], args[1], to_figure, args[2])
			drawn = true
	else:
		var bones := _arm_bones(skeleton, model, anim, to_figure, animation, under)
		if not bones.is_empty():
			_apply_script(skeleton, model, bones, animation, to_figure, _weight_under(under), phase, pitch, size, sprint, speed)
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


## Eases the fingers from the last frame's pose for [constant FINGER_EASE] after [param animation] replaced the clip they
## were drawn for, then remembers this frame's. Run after the arm is drawn, by [method apply] or by whoever ran it fused.
func ease_fingers(skeleton: Skeleton3D, animation: Animation) -> void:
	eased = false
	if _ease != null:
		_ease_native(skeleton, true, animation.get_instance_id() if animation != null else 0)
		return
	if animation != _finger_anim or not _finger_drawn:
		_finger_left = FINGER_EASE if not _finger_last.is_empty() else 0.0
		_finger_anim = animation
	_finger_drawn = true
	_ease_fingers_from_last(skeleton)
	_record_fingers(skeleton)


## The frame [method apply] (or whoever ran it fused) drew no arm: the fingers ease from the carry's last pose to the
## clip's for [constant FINGER_EASE] instead of landing in one frame. Costs nothing once the carry has eased out.
func ease_fingers_undrawn(skeleton: Skeleton3D) -> void:
	eased = false
	if _ease != null:
		_ease_native(skeleton, false, 0)
		return
	if _finger_last.is_empty() or _finger_last.size() != _fingers.size() + _grip_bones.size() + _ease_arm_bones(skeleton).size():
		_finger_drawn = false
		return
	if _finger_drawn:
		_finger_drawn = false
		_finger_left = FINGER_EASE
	_ease_fingers_from_last(skeleton)
	_record_fingers(skeleton)


func _ease_native(skeleton: Skeleton3D, drawn: bool, animation: int) -> void:
	var out: Vector4 = _ease.call(&"ease", skeleton, drawn, animation, support_grip)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	ease_done(out)


## What `GSSimFingerEase` answered: the grip after the ease, and above 0 in w when that turned the arm ([member eased]).
func ease_done(out: Vector4) -> void:
	eased = out.w > 0.0
	if eased and support_grip.is_finite():
		support_grip = Vector3(out.x, out.y, out.z)


func _ease_fingers_from_last(skeleton: Skeleton3D) -> void:
	var count := _fingers.size() + _grip_bones.size()
	var arm := _ease_arm_bones(skeleton)
	if _finger_left > 0.0 and _finger_last.size() == count + arm.size():
		# Smoothstep, not linear: a linear ease starts at full speed, and its first frame read as a snap of its own.
		var t := smoothstep(0.0, 1.0, 1.0 - _finger_left / FINGER_EASE)
		# The spine and gun arm turn under a support hand already solved on the uneased gun: the grip rides the gun hand
		# from where it was to where it is eased, and the figure solves the support arm again ([member eased]). Without it
		# the support hand stood up to 0.3 m off the fore-end for the ease's ten frames after every clip change.
		var hand_ok := _hand_bone >= 0 and _hand_bone < skeleton.get_bone_count()
		var from := GSHumanoidIk.global_pose(skeleton, _hand_bone) if hand_ok else Transform3D.IDENTITY
		for i in count + arm.size():
			var bone := _eased_bone(i, arm)
			skeleton.set_bone_pose_rotation(bone, _finger_last[i].slerp(skeleton.get_bone_pose_rotation(bone), t))
		eased = not arm.is_empty()
		if hand_ok and support_grip.is_finite():
			support_grip = GSHumanoidIk.global_pose(skeleton, _hand_bone) * (from.affine_inverse() * support_grip)


func _record_fingers(skeleton: Skeleton3D) -> void:
	var arm := _ease_arm_bones(skeleton)
	_finger_last.resize(_fingers.size() + _grip_bones.size() + arm.size())
	for i in _finger_last.size():
		_finger_last[i] = skeleton.get_bone_pose_rotation(_eased_bone(i, arm))


func _eased_bone(i: int, arm: PackedInt32Array) -> int:
	if i < _fingers.size():
		return _fingers[i]
	i -= _fingers.size()
	return _grip_bones[i] if i < _grip_bones.size() else arm[i - _grip_bones.size()]


## The spine ([constant EASE_SPINE]) and the gun arm's chain ([constant ARM_BONES]: the hand is a bone beside the
## finger roots, so the roots eased while the hand landed at once on the next style's grip and the hand snapped instead), eased with the fingers.
func _ease_arm_bones(skeleton: Skeleton3D) -> PackedInt32Array:
	var id := skeleton.get_instance_id()
	if id != _ease_arm_for:
		_ease_arm_for = id
		_ease_arm.clear()
		for named in EASE_SPINE + ARM_BONES:
			var bone := skeleton.find_bone(named)
			if bone >= 0:
				_ease_arm.append(bone)
			# The shoulder between the chest and the upper arm too: left to the next clip, a cut from the idle into the
			# sprint turned the eased arm, hand and rifle 10.7 degrees in one frame (FC footage: the rifle snapped forward).
			if named == ARM_BONES[0] and bone >= 0:
				var shoulder := skeleton.get_bone_parent(bone)
				if shoulder >= 0 and not _ease_arm.has(shoulder):
					_ease_arm.append(shoulder)
	return _ease_arm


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


## [method apply]'s arm in script: the stance blended, ridden on the chest, swayed, pitched and kicked, then the
## arm bent to put the hand there. The specification `GSSimFigurePose.carry` matches.
func _apply_script(skeleton: Skeleton3D, model: Node3D, bones: Array[int], animation: Animation, to_figure: Transform3D,
		w: float, phase: float, pitch: float, size: float, sprint: float, speed: float) -> void:
	_read_clocks()
	var s := style
	# The stance, blended: sprint over ready, the aim over both, reload and swap over all.
	var grip := s.ready_grip.lerp(s.sprint_grip, sprint)
	var turn := _turns[0].slerp(_turns[1], sprint)
	var eased := smoothstep(0.0, 1.0, aim)
	grip = grip.lerp(s.aim_grip, eased)
	turn = turn.slerp(_turns[2], eased)
	grip = grip.lerp(_reload_grip(size), reload)
	turn = turn.slerp(_turns[3], reload)
	grip = grip.lerp(s.swap_grip, swap)
	turn = turn.slerp(_turns[4], swap)
	# Ride the chest as the clip moves it: all of its travel, part of its turn (less when aiming).
	# One walk from the root: the arm hangs off the chest (Torso, Shoulder, UpperArm, LowerArm, hand).
	var chest_global := GSHumanoidIk.chain_pose(skeleton, _chest_chain)
	var shoulder_global := chest_global * skeleton.get_bone_pose(_shoulder)
	var chest := to_figure * chest_global
	var chest_ref := to_figure * _chest_ref
	var lean := chest.basis.get_rotation_quaternion() * chest_ref.basis.get_rotation_quaternion().inverse()
	var follow := Quaternion.IDENTITY.slerp(lean, lerpf(s.follow, 0.25, aim))
	grip = chest.origin + follow * (grip * size - chest_ref.origin)
	turn = follow * turn
	# Gait sway: a bob twice a stride, side sway and a turn once, less at an aim or a reload.
	if phase >= 0.0:
		var amount := clampf(speed / 1.2, 0.0, 1.0) * (1.0 - 0.75 * aim) * (1.0 - 0.5 * reload)
		var amp := s.walk_sway.lerp(s.run_sway, clampf((speed - 2.0) / 3.0, 0.0, 1.0)) * amount
		var a := TAU * phase
		grip += Vector3(amp.y * sin(a), amp.x * sin(2.0 * a), 0.0) * size
		var deg := amp.z * (PI / 180.0)
		turn = Quaternion.from_euler(Vector3(0.4 * deg * sin(2.0 * a), deg * sin(a), -0.6 * deg * sin(a))) * turn
	# A held aim breathes: a slow rise and settle and a hair of drift, so the gun is never a statue.
	if aim > 0.0:
		var b := TAU * _clock / BREATH_SECONDS
		grip += Vector3(sin(b * 0.5) * 0.5, sin(b), 0.0) * (BREATH_SWAY * size * eased)
		turn = Quaternion.from_euler(Vector3(deg_to_rad(BREATH_TURN) * sin(b), deg_to_rad(BREATH_TURN) * 0.6 * sin(b * 0.5), 0.0) * eased) * turn
	# The view's pitch, about the shoulder: in full when aiming, half at the ready, little at a sprint.
	var shoulder := to_figure * (shoulder_global * skeleton.get_bone_pose(bones[0])).origin
	var share := lerpf(0.5, 1.0, aim) * (1.0 - 0.7 * sprint * (1.0 - aim)) - CHEST_PITCH * lerpf(s.follow, 0.25, aim)
	var tilt := Quaternion(Vector3.RIGHT, pitch * share)
	grip = shoulder + tilt * (grip - shoulder)
	turn = tilt * turn
	# A wall ahead: the whole gun drawn back along its barrel so the muzzle stops at the wall.
	# The hand folds back at most WALL_DRAW of the figure's size; past that the muzzle is raised (a high port) instead.
	if wall_pull > 0.0:
		var draw := minf(wall_pull, WALL_DRAW * size)
		grip += turn * Vector3(0.0, 0.0, draw)
		if wall_pull > draw:
			turn = turn * Quaternion(Vector3.RIGHT, minf((wall_pull - draw) * deg_to_rad(WALL_TILT_PER_M), deg_to_rad(WALL_TILT_MAX)))
	# The kick: back along the barrel and the muzzle up.
	if _kick > 0.0:
		grip += turn * Vector3(0.0, 0.0, s.kick * _kick * size)
		turn = turn * Quaternion(Vector3.RIGHT, deg_to_rad(s.kick_climb) * _kick)
	# The action worked after a shot: the gun rolls and draws back, then settles.
	if _bolt > 0.0 and s.bolt > 0.0:
		var t := 1.0 - _bolt / s.bolt
		var work := sin(PI * smoothstep(0.1, 1.0, t))
		grip += turn * Vector3(0.0, 0.0, s.bolt_back * work * size)
		turn = turn * Quaternion(Vector3.BACK, deg_to_rad(s.bolt_roll) * work)
	# The hand bone that puts the gun's frame there, in skeleton space.
	var hand := to_figure.affine_inverse() * Transform3D(Basis(turn), grip) * _hand_frame_inv
	GSHumanoidIk.two_bone_under(skeleton, bones, shoulder_global, hand.origin, to_figure.basis.inverse() * POLE, w)
	var upper_global := shoulder_global * skeleton.get_bone_pose(bones[0])
	var lower_global := upper_global * skeleton.get_bone_pose(bones[1])
	var lower := lower_global.basis.get_rotation_quaternion()
	var wanted := (lower.inverse() * hand.basis.get_rotation_quaternion()).normalized()
	var was := skeleton.get_bone_pose_rotation(bones[2])
	var now := was.slerp(wanted, w)
	skeleton.set_bone_pose_rotation(bones[2], now)
	_turn_fingers(skeleton, animation, model, was, now)
	for i in _grip_bones.size():
		var bone := _grip_bones[i]
		skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_pose_rotation(bone).slerp(_grip_pose[i], w))
	if s.two_handed and explicit and swap < FREE_FROM:
		support_grip = _support(lower_global * skeleton.get_bone_pose(bones[2]), to_figure, chest.origin, size)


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
		var s := style
		native.call(&"carry_style", PackedVector3Array([s.ready_grip, s.sprint_grip, s.aim_grip, _reload_grip(size), s.swap_grip]),
				turns, PackedFloat64Array([s.follow, s.kick, s.kick_climb, s.bolt, s.bolt_back, s.bolt_roll] + ([s.body_kick] if ClassDB.class_has_method(GSHumanoidNativeCarry.POSE_CLASS, &"carry_kicks_body") else [])),
				s.walk_sway, s.run_sway, s.support)
		if s.reload_kind != 0 and native.has_method(&"carry_reload"): native.call(&"carry_reload", s.reload_kind)  # perf-lint: allow dynamic_call optional GameSpice Sim, once per style change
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
	if _state != null:
		_native_short[0] = w
		_native_short[1] = sprint
		_native_short[2] = phase
		_native_short[3] = pitch
		_native_short[4] = size
		_native_short[5] = speed
		_native_short[6] = two
		_native_out[2] = _native_short
		return _native_out
	_native_frame[0] = w
	_native_frame[1] = aim
	_native_frame[2] = reload
	_native_frame[3] = swap
	_native_frame[4] = sprint
	_native_frame[5] = phase
	_native_frame[6] = pitch
	_native_frame[7] = size
	_native_frame[8] = speed
	_native_frame[9] = _kick
	_native_frame[10] = _bolt
	_native_frame[11] = _clock
	_native_frame[12] = _reload_time
	_native_frame[13] = two
	_native_out[2] = _native_frame
	return _native_out


## Turns the hand's other finger roots by the turn the stance gave the hand bone, from [param was] to [param now]
## (all hang off the forearm at the wrist, so the hand stays one piece). A root the clip does not key keeps last
## frame's pose, so it is set from its rest against the hand instead of turned again.
func _turn_fingers(skeleton: Skeleton3D, animation: Animation, model: Node3D, was: Quaternion, now: Quaternion) -> void:
	if _fingers.is_empty():
		return
	var keyed: PackedByteArray = _finger_keys(skeleton, model, animation)
	var delta := (now * was.inverse()).normalized()
	var hand_rest := skeleton.get_bone_rest(_hand_bone).basis.get_rotation_quaternion()
	for i in _fingers.size():
		var bone := _fingers[i]
		if keyed[i] == 1:
			skeleton.set_bone_pose_rotation(bone, (delta * skeleton.get_bone_pose_rotation(bone)).normalized())
		else:
			skeleton.set_bone_pose_rotation(bone, (now * hand_rest.inverse() * _finger_rest[i]).normalized())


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


## The other hand's point in skeleton space: the foregrip of the gun as drawn, or along the reload path.
func _support(hand_global: Transform3D, to_figure: Transform3D, chest: Vector3, size: float) -> Vector3:
	var gun := hand_global * _hand_frame
	var fore := gun * (style.support * size)
	if reload <= 0.0:
		return fore
	var well := gun * (WELL * size)
	var belt := to_figure.affine_inverse() * (chest + BELT * size)
	var t := _reload_time / RELOAD_PATH
	var path := fore
	if t < 0.15:
		path = fore.lerp(well, smoothstep(0.0, 0.15, t))
	elif t < 0.4:
		path = well.lerp(belt, smoothstep(0.15, 0.4, t))
	elif t < 0.7:
		path = belt.lerp(well, smoothstep(0.4, 0.7, t))
	elif t < 0.85:
		path = well
	elif t < 1.0:
		path = well.lerp(fore, smoothstep(0.85, 1.0, t))
	return fore.lerp(path, reload)


## How much the other arm is posed through a change of a two-handed gun: whole from its start, so the hand
## leaves the foregrip for [method free_hand] and never drops into the gun clip's splayed arm on the way.
func free_weight() -> float:
	if style == null or not style.two_handed or not explicit or swap <= 0.0:
		return 0.0
	return weight


## Where the free hand goes, in skeleton space: from where it last held the gun down to [constant HANG] off the
## chest as the clip has posed it, from [constant FREE_FROM] of the swap on; INF for a body not measured. Reads the pose,
## so call it after the clip and before the carry.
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
	# A carry already easing in script stays there: the last pose lives on one side.
	if _ease == null and _finger_last.is_empty() and not scripted:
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
