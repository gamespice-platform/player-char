class_name GSHumanoidSecondary
extends RefCounted

## A person's secondary motion, laid over clip and overlays before aim and carry (so a held gun rides it): breathing, weight shift, lean into acceleration and turn lag, fold on landing or crouch, gun-stance twist, head follow, hit shrug. Turns only waist, chest, neck, head and shoulders
## (never a leg bone), and only bones the clip keys (an unkeyed bone keeps last frame's pose and the turn would add up). Every term is a spring or slow sine over filtered input, so steppy network velocity draws no jitter. [member amount] 0 turns it off; both upper paths read the pose it writes.
## The members from [member hip_twist_deg] down shape the whole upper body (pelvis, strafe, head on the aim, a steady chest under a gun, overlap, per-figure variation). 0 turns each off.
## The springs, filters, clock and bone turns live in GameSpice Sim's [code]GSSimSecondary[/code] (tuned members handed over on change, state members read back); without it nothing is drawn.

## The bones turned, in this order (parents before children).
const BONES: Array[String] = ["Abdomen", "Torso", "Neck", "Head", "Shoulder.L", "Shoulder.R"]


const NATIVE_CLASS := &"GSSimSecondary"

## Send the shaping members to GameSpice Sim; off leaves every figure without variation or shaping, so a check can compare two.
## Read when a figure is tuned.
static var shaped := true
static var _native_known := -1

## The native state, null without GameSpice Sim.
var _native: RefCounted
## Whether [member _native] holds the tuned members as they are now.
var _tuned := false

## How much of it is drawn: 0 off, 1 as tuned. Multiplies every term.
var amount := 1.0:
	set(v):
		amount = v
		_tuned = false
## Seconds per breath, and how far the chest rises on one, in degrees (at rest; a third of it while moving).
var breath_seconds := 3.8:
	set(v):
		breath_seconds = v
		_tuned = false
var breath_deg := 2.0:
	set(v):
		breath_deg = v
		_tuned = false
## Degrees a breath in lifts both shoulders of a figure that stands still; a carried gun stays put. 0 is off. Only GameSpice Sim draws it (API 241).
var breath_lift_deg := 14.0:
	set(v):
		breath_lift_deg = v
		_tuned = false
## 0..1: how much a standing figure lives: weight settles on one leg and then the other (about [member shift_seconds] each), no two breaths alike, and looks aside of up to [member idle_glance_deg] (less with a gun). 0 is a plain sine. Only GameSpice Sim draws it (API 319).
var idle_life := 1.0:
	set(v):
		idle_life = v
		_tuned = false
var idle_glance_deg := 14.0:
	set(v):
		idle_glance_deg = v
		_tuned = false
## Degrees the arms of a standing figure with empty hands come down from where the clip holds them out; an arm that hangs stays. 0 is off (API 319).
var arm_rest_deg := 40.0:
	set(v):
		arm_rest_deg = v
		_tuned = false
## Degrees a hit throws the chest back, round and aside, its own way every time and less within a burst. 0 is off (API 319).
var hit_jolt_deg := 14.0:
	set(v):
		hit_jolt_deg = v
		_tuned = false
## Seconds per side-to-side weight shift at rest, and how far the waist rolls on one, in degrees (the chest rolls back).
var shift_seconds := 7.5:
	set(v):
		shift_seconds = v
		_tuned = false
var shift_deg := 2.0:
	set(v):
		shift_deg = v
		_tuned = false
## Degrees of forward lean per m/s² of acceleration along the facing (back when slowing), and per m/s of speed; the most of both.
var lean_per_accel := 0.9:
	set(v):
		lean_per_accel = v
		_tuned = false
var lean_per_speed := 0.5:
	set(v):
		lean_per_speed = v
		_tuned = false
var lean_max_deg := 9.0:
	set(v):
		lean_max_deg = v
		_tuned = false
## Degrees of side lean per m/s² of sideways acceleration.
var side_per_accel := 0.6:
	set(v):
		side_per_accel = v
		_tuned = false
## Degrees the chest lags a turn per 100 degrees a second of turning, and the most; the head leads it by [member head_lead] of that.
var turn_lag_deg := 4.0:
	set(v):
		turn_lag_deg = v
		_tuned = false
var turn_lag_max_deg := 9.0:
	set(v):
		turn_lag_max_deg = v
		_tuned = false
var head_lead := 0.5:
	set(v):
		head_lead = v
		_tuned = false
## Degrees of fold forward per m/s of a landing's fall speed, and the most.
var land_per_mps := 1.3:
	set(v):
		land_per_mps = v
		_tuned = false
var land_max_deg := 10.0:
	set(v):
		land_max_deg = v
		_tuned = false
## Degrees of fold per unit a second the crouch changes (going down folds forward, standing up a little back).
var crouch_fold_deg := 1.6:
	set(v):
		crouch_fold_deg = v
		_tuned = false
## Degrees the waist turns the chest toward the gun side holding a gun (the stance blades), less at a sprint.
var aim_twist_deg := 4.0:
	set(v):
		aim_twist_deg = v
		_tuned = false
## The head's own share of the aim pitch, over the neck's in [constant GSHumanoidClips.AIM_BONES].
var head_aim_share := 0.12:
	set(v):
		head_aim_share = v
		_tuned = false
## How much of the torso's procedural turn the neck and head take back, so the gaze stays where the aim is.
var head_level := 0.8:
	set(v):
		head_level = v
		_tuned = false
## Degrees the chest turns against the stride at a run (the shoulder over the back leg comes forward), read off the clip's
## thighs so it keeps the gait's phase; the waist takes a third, the head holds its heading. Less at a walk, none at rest.
var stride_counter_deg := 12.0:
	set(v):
		stride_counter_deg = v
		_tuned = false
## Ground speed in m/s at which the stride counter-turn is full.
var stride_full_speed := 4.0:
	set(v):
		stride_full_speed = v
		_tuned = false
## Degrees a hit lifts the shoulders at its peak, and jolts the chest back by half of.
var hit_shrug_deg := 7.0:
	set(v):
		hit_shrug_deg = v
		_tuned = false
## Degrees a hit pulls the shoulders up in a brace that follows the flinch, in place of `hit_shrug_deg`'s jolt; seconds until it starts, seconds it holds.
## 0 degrees is the jolt. Only GameSpice Sim draws it (API 241).
var hit_brace_deg := 22.0:
	set(v):
		hit_brace_deg = v
		_tuned = false
var hit_brace_wait := 0.06:
	set(v):
		hit_brace_wait = v
		_tuned = false
var hit_brace_hold := 0.3:
	set(v):
		hit_brace_hold = v
		_tuned = false

## Degrees a hit snaps the head and neck back at its peak, on top of the shrug; nothing below the neck moves, so a carried gun stays put.
## 0 is off. Only GameSpice Sim draws it (API 231).
var hit_head_deg := 20.0:
	set(v):
		hit_head_deg = v
		_tuned = false

## Degrees the pelvis turns with the leading leg at a run (the chest turns the other way), and rolls onto the standing leg.
var hip_twist_deg := 7.0:
	set(v):
		hip_twist_deg = v
		_tuned = false
var hip_roll_deg := 3.0:
	set(v):
		hip_roll_deg = v
		_tuned = false
## Metres the pelvis shifts over the standing leg (and side to side with the weight shift at rest). Only a rig whose legs
## do not hang from its Hips bone moves its pelvis at all.
var hip_sway_m := 0.025:
	set(v):
		hip_sway_m = v
		_tuned = false
## Degrees a strafe turns the pelvis toward the way it travels, the chest staying on the aim, and leans the body into it.
var strafe_hip_deg := 14.0:
	set(v):
		strafe_hip_deg = v
		_tuned = false
var strafe_lean_deg := 16.0:
	set(v):
		strafe_lean_deg = v
		_tuned = false
## 0..1 of the head's turn off the facing (from the clip and this layer) taken back, so the eyes stay on the aim.
var head_aim := 0.9:
	set(v):
		head_aim = v
		_tuned = false
## 0..1 of the clip's own chest swing taken back while a gun is held, so the gun is not waved about.
var chest_steady := 0.65:
	set(v):
		chest_steady = v
		_tuned = false
## Degrees a full stride swings the shoulders against the legs while a gun is held, and how far it swings the elbows
## fore and aft of their pull down (1 is 45 degrees), so the arms run although [member chest_steady] holds the chest and
## the gun still; 0 is off. Only GameSpice Sim draws them (API 304).
var arm_swing_deg := 20.0:
	set(v):
		arm_swing_deg = v
		_tuned = false
var elbow_swing := 1.0:
	set(v):
		elbow_swing = v
		_tuned = false
## 0..1: chest and head on their own springs, starting after the pelvis and settling after it.
var overlap := 1.0:
	set(v):
		overlap = v
		_tuned = false
## 0..1: how far [member variation_seed] bends this figure's breathing and shift periods, amplitudes, timing and posture.
var variation := 1.0:
	set(v):
		variation = v
		_tuned = false
## What makes this figure's own variation; a game may set it to something stable, such as the player's id.
var variation_seed := 0:
	set(v):
		variation_seed = v
		_tuned = false
## The springs: lean forward, lean right, turn lag, fold, shrug; each a value and a rate.
var lean := 0.0:
	get:
		return _native.value(0) if _native != null else 0.0
var side := 0.0:
	get:
		return _native.value(1) if _native != null else 0.0
var lag := 0.0:
	get:
		return _native.value(2) if _native != null else 0.0
var fold := 0.0:
	get:
		return _native.value(3) if _native != null else 0.0
var shrug := 0.0:
	get:
		return _native.value(4) if _native != null else 0.0
## The stance twist and the layer's own weight (out while dead, down, seated, swimming, climbing or wall running), eased.
var twist := 0.0:
	get:
		return _native.value(5) if _native != null else 0.0
var weight := 0.0:
	get:
		return _native.value(6) if _native != null else 0.0
## The breath and shift clock, in seconds.
var clock := 0.0:
	get:
		return _native.value(7) if _native != null else 0.0

## Per clip, the index of each of [constant BONES] in the skeleton, -1 where the clip does not key it.
var _keyed: Dictionary[Animation, PackedInt32Array] = {}
## The last stride swing read: the left thigh's reach forward less the right's, -1..1.
var stride := 0.0:
	get:
		return _native.value(8) if _native != null else 0.0


func _init() -> void:
	if _native_known < 0:
		_native_known = 1 if ClassDB.class_exists(NATIVE_CLASS) else 0
	if _native_known == 1:
		_native = ClassDB.instantiate(NATIVE_CLASS)
		variation_seed = posmod(_native.get_instance_id(), 1000003)


## Hands the tuned members to the native state, in its order.
# native-twin: GSSimSecondary.tune
func _tune() -> void:
	_tuned = true
	_native.tune(PackedFloat64Array([
		amount, breath_seconds, breath_deg, shift_seconds, shift_deg, lean_per_accel, lean_per_speed,
		lean_max_deg, side_per_accel, turn_lag_deg, turn_lag_max_deg, head_lead, land_per_mps, land_max_deg,
		crouch_fold_deg, aim_twist_deg, head_aim_share, head_level, stride_counter_deg, stride_full_speed, hit_shrug_deg]))
	_native.head_snap(hit_head_deg)
	_native.breath_lift(breath_lift_deg)
	_native.shrug_brace(hit_brace_deg, hit_brace_wait, hit_brace_hold)
	# A library older than level 304 has no arm swing.
	if _native.has_method(&"arm_swing"):
		_native.arm_swing(arm_swing_deg if shaped else 0.0, elbow_swing if shaped else 0.0)
	# A library older than level 319 has neither.
	if _native.has_method(&"idle_life"):
		_native.idle_life(idle_life if shaped else 0.0, idle_glance_deg)
		_native.arm_rest(arm_rest_deg if shaped else 0.0)
		_native.hit_jolt(hit_jolt_deg if shaped else 0.0)
	if shaped:
		_native.shape(PackedFloat64Array([
			variation, variation_seed, hip_twist_deg, hip_sway_m, hip_roll_deg, strafe_hip_deg, strafe_lean_deg,
			head_aim, chest_steady, overlap]))


## Hands the native state the carry state whose elbows swing with the stride, null for none.
func elbows_of(carry: RefCounted) -> void:
	if _native != null and _native.has_method(&"elbows_of"):
		_native.elbows_of(carry)


## Advances it by [param delta]: [param velocity] the world velocity (y the vertical speed), [param facing] the figure's
## world basis (forward -Z), [param on_floor], [param crouch] the drawn crouch 0..1, [param pitch] the aim pitch (up positive),
## [param gun] whether a gun is held, [param sprint] the sprint carry 0..1 and [param active] whether the layer may draw at all.
func step(delta: float, velocity: Vector3, facing: Basis, on_floor: bool, crouch: float, pitch: float, gun: bool,
		sprint: float, active: bool) -> void:
	if _native == null:
		return
	if not _tuned:
		_tune()
	_native.step(delta, velocity, facing, on_floor, crouch, pitch, gun, sprint, active)


## A hit: the shoulders lift and the chest jolts back, then settle. [param strength] 1 is [member hit_shrug_deg] at the peak.
func hit(strength: float = 1.0) -> void:
	if _native == null:
		return
	if not _tuned:
		_tune()
	_native.hit(strength)


## Forgets the motion it was following (a respawn, a teleport): the next step starts at rest from there.
func forget() -> void:
	if _native != null:
		_native.forget()


## Drops what was cached per clip, for a rebuilt body.
func clear() -> void:
	_keyed.clear()
	if _native != null:
		_native.clear()


## Turns the bones by what [method step] worked out, scaled by [param fade] (distance), on [param skeleton] under the clip
## [param animation]; [param to_figure] the skeleton-to-figure transform, [param speed] the ground speed. False when it drew nothing.
func apply(skeleton: Skeleton3D, model: Node3D, animation: Animation, to_figure: Transform3D, speed: float, fade: float) -> bool:
	if _native == null or skeleton == null or animation == null:
		return false
	var bones: PackedInt32Array = _keyed.get(animation, PackedInt32Array())
	if bones.is_empty():
		bones = _keyed_of(skeleton, model, animation)
		_keyed[animation] = bones
	if not _tuned:
		_tune()
	return _native.apply(skeleton, bones, to_figure, speed, fade)


func describe() -> Dictionary:
	return {
		"amount": amount,
		"weight": snappedf(weight, 0.01),
		"lean": snappedf(lean, 0.01),
		"side": snappedf(side, 0.01),
		"lag": snappedf(lag, 0.01),
		"fold": snappedf(fold, 0.01),
		"shrug": snappedf(shrug, 0.01),
		"twist": snappedf(twist, 0.01),
		"stride": snappedf(stride, 0.01),
	}


## [constant BONES]' indices in [param skeleton], -1 for one [param animation] does not rotate; never empty.
static func _keyed_of(skeleton: Skeleton3D, model: Node3D, animation: Animation) -> PackedInt32Array:
	var out := PackedInt32Array()
	var prefix := String(model.get_path_to(skeleton)) if model != null else "."
	for name in BONES:
		var i := skeleton.find_bone(name)
		if i >= 0 and animation.find_track(NodePath("%s:%s" % [prefix, name]), Animation.TYPE_ROTATION_3D) < 0:
			i = -1
		out.append(i)
	return out
