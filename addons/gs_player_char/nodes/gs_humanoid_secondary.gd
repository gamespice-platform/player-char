class_name GSHumanoidSecondary
extends RefCounted

## A person's secondary motion, laid over clip and overlays before aim and carry (so a held gun rides it): breathing, weight shift, lean into acceleration and turn lag, fold on landing or crouch, gun-stance twist, head follow, hit shrug. Turns only waist, chest, neck, head and shoulders
## (never a leg bone), and only bones the clip keys (an unkeyed bone keeps last frame's pose and the turn would add up). Every term is a spring or slow sine over filtered input, so steppy network velocity draws no jitter. [member amount] 0 turns it off; both upper paths read the pose it writes.
## The members from [member hip_twist_deg] down shape the whole upper body (pelvis, strafe, head on the aim, a steady chest under a gun, overlap, per-figure variation); they are GameSpice Sim's alone, so without it none of them draws. 0 turns each off.
## With GameSpice Sim's [code]GSSimSecondary[/code] the springs, filters, clock and bone turns live there (tuned members handed over on change, state members read back); without it, or with [member native] off, the script below does both.

## The bones turned, in this order (parents before children).
const BONES: Array[String] = ["Abdomen", "Torso", "Neck", "Head", "Shoulder.L", "Shoulder.R"]
const _ABDOMEN := 0
const _TORSO := 1
const _NECK := 2
const _HEAD := 3
const _SHOULDER_L := 4
const _SHOULDER_R := 5

## A spring with damping 0.75 kicked at rate v from rest peaks at 0.441 v / w: the kick for a peak of 1 at w = 1.
const _KICK := 1.0 / 0.441

## Longest step a spring integrates at once, in seconds; a longer frame is cut into these.
const SUBSTEP := 1.0 / 120.0
## Most a step may be, in seconds: a figure that was not drawn for a while does not swing on its first frame back.
const MAX_STEP := 0.1
const NATIVE_CLASS := &"GSSimSecondary"

## Keep the motion and turn the bones in GameSpice Sim when it is loaded; off keeps the script. Read when one is made.
static var native := true
## Send the shaping members to GameSpice Sim; off leaves every figure the layer the script draws (a game without it, or a
## check comparing the two). Read when a figure is tuned.
static var shaped := true
static var _native_known := -1

## The native state, null on the script path.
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
var hit_brace_wait := 0.15:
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
## Whether the native library takes the shaping values (an older one does not).
var _shapes := false

## The springs: lean forward, lean right, turn lag, fold, shrug; each a value and a rate.
var lean := 0.0:
	get:
		return _native.value(0) if _native != null else lean
var _lean_v := 0.0
var side := 0.0:
	get:
		return _native.value(1) if _native != null else side
var _side_v := 0.0
var lag := 0.0:
	get:
		return _native.value(2) if _native != null else lag
var _lag_v := 0.0
var fold := 0.0:
	get:
		return _native.value(3) if _native != null else fold
var _fold_v := 0.0
var shrug := 0.0:
	get:
		return _native.value(4) if _native != null else shrug
var _shrug_v := 0.0
## The stance twist and the layer's own weight (out while dead, down, seated, swimming, climbing or wall running), eased.
var twist := 0.0:
	get:
		return _native.value(5) if _native != null else twist
var weight := 0.0:
	get:
		return _native.value(6) if _native != null else weight
## The breath and shift clock, in seconds.
var clock := 0.0:
	get:
		return _native.value(7) if _native != null else clock

var _seeded := false
var _velocity := Vector3.ZERO
var _accel := Vector3.ZERO
var _yaw := 0.0
var _yaw_rate := 0.0
var _crouch := 0.0
var _on_floor := true
var _fall := 0.0
var _pitch := 0.0

## Per clip, the index of each of [constant BONES] in the skeleton, -1 where the clip does not key it.
var _keyed: Dictionary[Animation, PackedInt32Array] = {}
## Per bone of [constant BONES] this frame, the turn in figure space (pitch, yaw, roll in radians); reused.
var _turns: PackedVector3Array = PackedVector3Array()
## The thighs the stride is read from, found once per skeleton.
var _thighs := PackedInt32Array([-1, -1])
var _thighs_of := 0
## The last stride swing read: the left thigh's reach forward less the right's, -1..1.
var stride := 0.0:
	get:
		return _native.value(8) if _native != null else stride


func _init() -> void:
	_turns.resize(BONES.size())
	if not native:
		return
	if _native_known < 0:
		_native_known = 1 if ClassDB.class_exists(NATIVE_CLASS) else 0
	if _native_known == 1:
		_native = ClassDB.instantiate(NATIVE_CLASS)
		_shapes = _native.has_method(&"shape")
		variation_seed = posmod(_native.get_instance_id(), 1000003)


## Hands the tuned members to the native state, in its order.
# native-twin: GSSimSecondary.tune
func _tune() -> void:
	_tuned = true
	_native.tune(PackedFloat64Array([
		amount, breath_seconds, breath_deg, shift_seconds, shift_deg, lean_per_accel, lean_per_speed,
		lean_max_deg, side_per_accel, turn_lag_deg, turn_lag_max_deg, head_lead, land_per_mps, land_max_deg,
		crouch_fold_deg, aim_twist_deg, head_aim_share, head_level, stride_counter_deg, stride_full_speed, hit_shrug_deg]))
	if _native.has_method(&"head_snap"):
		_native.head_snap(hit_head_deg)
	if _native.has_method(&"breath_lift"):
		_native.breath_lift(breath_lift_deg)
		_native.shrug_brace(hit_brace_deg, hit_brace_wait, hit_brace_hold)
	if _shapes and shaped:
		_native.shape(PackedFloat64Array([
			variation, variation_seed, hip_twist_deg, hip_sway_m, hip_roll_deg, strafe_hip_deg, strafe_lean_deg,
			head_aim, chest_steady, overlap]))


## Advances it by [param delta]: [param velocity] the world velocity (y the vertical speed), [param facing] the figure's
## world basis (forward -Z), [param on_floor], [param crouch] the drawn crouch 0..1, [param pitch] the aim pitch (up positive),
## [param gun] whether a gun is held, [param sprint] the sprint carry 0..1 and [param active] whether the layer may draw at all.
func step(delta: float, velocity: Vector3, facing: Basis, on_floor: bool, crouch: float, pitch: float, gun: bool,
		sprint: float, active: bool) -> void:
	if _native != null:
		if not _tuned:
			_tune()
		_native.step(delta, velocity, facing, on_floor, crouch, pitch, gun, sprint, active)
		return
	var dt := minf(delta, MAX_STEP)
	if dt <= 0.0:
		return
	if not velocity.is_finite():
		velocity = Vector3.ZERO
	var forward := -facing.z
	var yaw := atan2(-forward.x, -forward.z) if forward.is_finite() and Vector2(forward.x, forward.z).length_squared() > 1e-6 else _yaw
	if not _seeded:
		_seeded = true
		_velocity = velocity
		_yaw = yaw
		_crouch = crouch
		_on_floor = on_floor
		weight = 1.0 if active else 0.0
	clock = fmod(clock + dt, breath_seconds * shift_seconds * 4.0)
	_pitch = pitch if is_finite(pitch) else 0.0
	# Acceleration from the velocity's change, held to what a body can do and low-passed: a network velocity steps.
	var raw := (velocity - _velocity) / maxf(dt, 1.0 / 240.0)
	_velocity = velocity
	raw = raw.limit_length(25.0)
	_accel = _accel.lerp(raw, 1.0 - exp(-dt / 0.12))
	var local := facing.inverse() * _accel if absf(facing.determinant()) > 1e-6 else Vector3.ZERO
	var flat_speed := Vector2(velocity.x, velocity.z).length()
	var lean_to := clampf(-local.z * lean_per_accel + minf(flat_speed, 8.0) * lean_per_speed, -lean_max_deg, lean_max_deg)
	var side_to := clampf(local.x * side_per_accel, -lean_max_deg * 0.6, lean_max_deg * 0.6)
	# The turn rate, unwrapped and low-passed; a snap (a respawn, a spectator cut) is held to two turns a second.
	var rate := clampf(wrapf(yaw - _yaw, -PI, PI) / dt, -4.0 * PI, 4.0 * PI)
	_yaw = yaw
	_yaw_rate = lerpf(_yaw_rate, rate, 1.0 - exp(-dt / 0.1))
	var lag_to := clampf(-rad_to_deg(_yaw_rate) * turn_lag_deg / 100.0, -turn_lag_max_deg, turn_lag_max_deg)
	# A landing's fold, from how fast it was falling; a crouch's from how fast the crouch changes.
	if not on_floor:
		_fall = maxf(_fall, -velocity.y)
	elif not _on_floor and _fall > 1.0:
		_fold_v += minf(_fall * land_per_mps, land_max_deg) * 14.0 * _KICK
	if on_floor:
		_fall = 0.0
	_on_floor = on_floor
	var crouch_rate := (crouch - _crouch) / dt
	_crouch = crouch
	var fold_to := clampf(crouch_rate * crouch_fold_deg * (1.0 if crouch_rate > 0.0 else 0.4), -4.0, 8.0)
	twist = move_toward(twist, aim_twist_deg * (1.0 - clampf(sprint, 0.0, 1.0)) if gun else 0.0, dt * aim_twist_deg * 3.0)
	weight = move_toward(weight, 1.0 if active else 0.0, dt / 0.25)
	var left := dt
	while left > 0.0:
		var h := minf(left, SUBSTEP)
		left -= h
		var r := _spring(lean, _lean_v, lean_to, 8.0, 1.0, h)
		lean = r.x
		_lean_v = r.y
		r = _spring(side, _side_v, side_to, 8.0, 1.0, h)
		side = r.x
		_side_v = r.y
		r = _spring(lag, _lag_v, lag_to, 10.0, 1.0, h)
		lag = r.x
		_lag_v = r.y
		r = _spring(fold, _fold_v, fold_to, 14.0, 0.75, h)
		fold = r.x
		_fold_v = r.y
		r = _spring(shrug, _shrug_v, 0.0, 12.0, 0.75, h)
		shrug = r.x
		_shrug_v = r.y


## A hit: the shoulders lift and the chest jolts back, then settle. [param strength] 1 is [member hit_shrug_deg] at the peak.
func hit(strength: float = 1.0) -> void:
	if _native != null:
		if not _tuned:
			_tune()
		_native.hit(strength)
	elif is_finite(strength):
		# w is the shrug spring's 12.
		_shrug_v += hit_shrug_deg * clampf(strength, 0.0, 2.0) * 12.0 * _KICK


## Forgets the motion it was following (a respawn, a teleport): the next step starts at rest from there.
func forget() -> void:
	if _native != null:
		_native.forget()
		return
	_seeded = false
	lean = 0.0
	_lean_v = 0.0
	side = 0.0
	_side_v = 0.0
	lag = 0.0
	_lag_v = 0.0
	fold = 0.0
	_fold_v = 0.0
	shrug = 0.0
	_shrug_v = 0.0
	_accel = Vector3.ZERO
	_yaw_rate = 0.0
	_fall = 0.0


## Drops what was cached per clip, for a rebuilt body.
func clear() -> void:
	_keyed.clear()
	_thighs_of = 0
	if _native != null:
		_native.clear()


## Turns the bones by what [method step] worked out, scaled by [param fade] (distance), on [param skeleton] under the clip
## [param animation]; [param to_figure] the skeleton-to-figure transform, [param speed] the ground speed. False when it drew nothing.
func apply(skeleton: Skeleton3D, model: Node3D, animation: Animation, to_figure: Transform3D, speed: float, fade: float) -> bool:
	if skeleton == null or animation == null:
		return false
	# The native side works out the strength and turns the same test below itself.
	var w := 0.0
	if _native == null:
		w = amount * weight * clampf(fade, 0.0, 1.0)
		if w <= 0.001 or absf(to_figure.basis.determinant()) < 1e-9:
			return false
	var bones: PackedInt32Array = _keyed.get(animation, PackedInt32Array())
	if bones.is_empty():
		bones = _keyed_of(skeleton, model, animation)
		_keyed[animation] = bones
	if _native != null:
		if not _tuned:
			_tune()
		return _native.apply(skeleton, bones, to_figure, speed, fade)
	var rest := 1.0 - clampf(speed / 1.5, 0.0, 1.0)
	var b := sin(TAU * clock / breath_seconds) * breath_deg * lerpf(0.35, 1.0, rest)
	var s := sin(TAU * clock / shift_seconds) * shift_deg * rest
	# Forward is down (a negative pitch about the figure's right); a right lean a negative roll about its back; a left turn positive yaw.
	var fwd_a := 0.45 * lean + 0.5 * fold + 0.4 * b
	var fwd_t := 0.35 * lean + 0.4 * fold - b - 0.5 * shrug
	var roll_a := 0.5 * side + s
	var roll_t := 0.3 * side - 1.4 * s
	stride = _stride_of(skeleton, into_of(to_figure))
	var counter := stride * stride_counter_deg * clampf(speed / maxf(stride_full_speed, 0.1), 0.0, 1.0)
	var yaw_a := -0.6 * twist + 0.5 * lag + counter / 3.0
	var yaw_t := -0.4 * twist + 0.5 * lag + counter * 2.0 / 3.0
	var body_fwd := fwd_a + fwd_t
	var body_roll := roll_a + roll_t
	var body_yaw := yaw_a + yaw_t
	var lead := -lag * head_lead
	_turns[_ABDOMEN] = Vector3(-fwd_a, yaw_a, -roll_a)
	_turns[_TORSO] = Vector3(-fwd_t, yaw_t, -roll_t)
	_turns[_NECK] = Vector3(body_fwd * head_level * 0.55, -body_yaw * head_level * 0.5 + lead * 0.5, body_roll * head_level * 0.5)
	_turns[_HEAD] = Vector3(body_fwd * head_level * 0.45 + 0.3 * shrug, -body_yaw * head_level * 0.5 + lead * 0.5, body_roll * head_level * 0.5)
	_turns[_SHOULDER_L] = Vector3(0.0, 0.0, -shrug)
	_turns[_SHOULDER_R] = Vector3(0.0, 0.0, shrug)
	var into := into_of(to_figure)
	var out := into.inverse()
	var drew := false
	for k in BONES.size():
		var i := bones[k]
		if i < 0:
			continue
		var e := _turns[k] * (w * PI / 180.0)
		if k == _HEAD:
			e.x += _pitch * head_aim_share * w
		if e.is_zero_approx():
			continue
		# Figure space to skeleton space, then through the parent's frame read off this frame's local poses (get_bone_global_pose is last frame's):
		# the local turn is P^-1 * turn * P applied to the local rotation.
		var turn := out * Quaternion.from_euler(e) * into
		var p := GSHumanoidIk.chain_rotation(skeleton, skeleton.get_bone_parent(i))
		skeleton.set_bone_pose_rotation(i, (p.inverse() * turn * p * skeleton.get_bone_pose_rotation(i)).normalized())
		drew = true
	return drew


static func into_of(to_figure: Transform3D) -> Quaternion:
	return to_figure.basis.get_rotation_quaternion()


## How far the left thigh reaches forward of the right in figure space (-1..1), off this frame's clip pose; 0 without thighs.
func _stride_of(skeleton: Skeleton3D, into: Quaternion) -> float:
	if _thighs_of != skeleton.get_instance_id():
		_thighs_of = skeleton.get_instance_id()
		_thighs = PackedInt32Array([skeleton.find_bone("UpperLeg.L"), skeleton.find_bone("UpperLeg.R")])
	if _thighs[0] < 0 or _thighs[1] < 0:
		return 0.0
	# A bone points along its +Y; a thigh reaching forward points its knee toward the figure's -Z.
	var l := into * (GSHumanoidIk.chain_rotation(skeleton, _thighs[0]) * Vector3.UP)
	var r := into * (GSHumanoidIk.chain_rotation(skeleton, _thighs[1]) * Vector3.UP)
	var v := r.z - l.z
	return clampf(v, -1.0, 1.0) if is_finite(v) else 0.0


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


## One step [param h] of a damped spring at [param x] moving at [param v] toward [param to]: angular frequency [param w],
## damping ratio [param zeta] (1 critical). Semi-implicit, so stable at [constant SUBSTEP] for any w here.
static func _spring(x: float, v: float, to: float, w: float, zeta: float, h: float) -> Vector2:
	v += (w * w * (to - x) - 2.0 * zeta * w * v) * h
	return Vector2(x + v * h, v)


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
