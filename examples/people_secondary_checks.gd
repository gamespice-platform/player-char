extends RefCounted

## [GSHumanoidSecondary], the upper body's secondary motion: breath at rest, a lean into acceleration and a lag in a turn,
## a fold on landing and on crouching, a shrug on a hit, no jitter from a steppy network velocity, out while dead, and
## never a leg bone (the legs, their floor IK and turn limit draw the same with it on and off). With GameSpice Sim, also the
## shaping: pelvis with the stride, chest steadied under a gun, head on the aim and no two figures alike.

const DT := 1.0 / 60.0
const LEGS: Array[String] = ["UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]
var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("secondary motion: breath, lean, lag, fold, shrug, no jitter, legs untouched")
	_pure()
	await _on_a_figure()
	await _shaping()


## The springs alone, stepped at 60 Hz.
func _pure() -> void:
	var facing := Basis.IDENTITY
	var s := GSHumanoidSecondary.new()
	for i in 30:
		s.step(DT, Vector3.ZERO, facing, true, 0.0, 0.0, false, 0.0, true)
	var rest := s.lean
	for i in 18:
		s.step(DT, Vector3(0, 0, -6.0 * float(i + 1) / 18.0), facing, true, 0.0, 0.0, false, 0.0, true)
	suite._check(s.lean > rest + 2.0 and s.lean <= s.lean_max_deg, "starting to run leans forward (%.1f degrees from %.1f)" % [s.lean, rest])
	var accel_lean := s.lean
	for i in 90:
		s.step(DT, Vector3(0, 0, -6.0), facing, true, 0.0, 0.0, false, 0.0, true)
	suite._check(s.lean > 1.0 and s.lean < accel_lean, "at a steady run it settles to a smaller lean (%.1f)" % s.lean)
	for i in 18:
		s.step(DT, Vector3(0, 0, -6.0 * (1.0 - float(i + 1) / 18.0)), facing, true, 0.0, 0.0, false, 0.0, true)
	suite._check(s.lean < 0.0, "stopping hard leans back (%.1f)" % s.lean)

	# A network velocity arrives in steps: every other frame 1.5 m/s off, and a sideways flicker.
	var j := GSHumanoidSecondary.new()
	var worst := 0.0
	var last := Vector3.INF
	for i in 240:
		var noise := 1.5 if i % 2 == 0 else -1.5
		j.step(DT, Vector3(noise * 0.5, 0, -5.0 + noise), facing, true, 0.0, 0.0, true, 0.0, true)
		var now := Vector3(j.lean, j.side, j.lag)
		if last.is_finite() and i > 60:
			worst = maxf(worst, (now - last).length())
		last = now
	suite._check(worst < 0.25, "a steppy velocity draws no jitter: at most %.3f degrees a frame" % worst)

	var t := GSHumanoidSecondary.new()
	for i in 40:
		t.step(DT, Vector3.ZERO, Basis(Vector3.UP, deg_to_rad(180.0) * DT * float(i)), true, 0.0, 0.0, false, 0.0, true)
	suite._check(t.lag < -3.0 and t.lag >= -t.turn_lag_max_deg, "turning left, the chest lags right (%.1f degrees)" % t.lag)
	for i in 30:
		t.step(DT, Vector3.ZERO, Basis(Vector3.UP, PI), true, 0.0, 0.0, false, 0.0, true)
	t.step(DT, Vector3.ZERO, Basis(Vector3.UP, 0.0), true, 0.0, 0.0, false, 0.0, true)
	suite._check(absf(t.lag) < 2.0, "a snap (a respawn, a cut) is held, not a whip (%.1f)" % t.lag)

	var l := GSHumanoidSecondary.new()
	for i in 20:
		l.step(DT, Vector3(0, -8.0, 0), facing, false, 0.0, 0.0, false, 0.0, true)
	var peak := 0.0
	for i in 60:
		l.step(DT, Vector3.ZERO, facing, true, 0.0, 0.0, false, 0.0, true)
		peak = maxf(peak, l.fold)
	suite._check(peak > 4.0 and peak <= l.land_max_deg * 1.05, "a hard landing folds the body (%.1f degrees at the peak)" % peak)
	suite._check(absf(l.fold) < 0.5, "and it stands up again within a second (%.2f)" % l.fold)

	var c := GSHumanoidSecondary.new()
	var crouch_peak := 0.0
	for i in 20:
		c.step(DT, Vector3.ZERO, facing, true, minf(1.0, float(i) / 12.0), 0.0, false, 0.0, true)
		crouch_peak = maxf(crouch_peak, c.fold)
	suite._check(crouch_peak > 1.0, "dropping into a crouch folds forward on the way down (%.1f)" % crouch_peak)

	var h := GSHumanoidSecondary.new()
	h.step(DT, Vector3.ZERO, facing, true, 0.0, 0.0, false, 0.0, true)
	h.hit()
	var shrug_peak := 0.0
	for i in 60:
		h.step(DT, Vector3.ZERO, facing, true, 0.0, 0.0, false, 0.0, true)
		shrug_peak = maxf(shrug_peak, h.shrug)
	# GameSpice Sim braces after the flinch; the script and an older library jolt once.
	var braces: bool = h._native != null and h._native.has_method(&"shrug_brace")
	var shrug_want := h.hit_brace_deg if braces else h.hit_shrug_deg
	suite._check(shrug_peak > shrug_want * 0.7 and shrug_peak < shrug_want * 1.2 and absf(h.shrug) < 0.5,
		"a hit shrugs the shoulders (%.1f degrees) and settles (%.2f)" % [shrug_peak, h.shrug])

	var d := GSHumanoidSecondary.new()
	d.step(DT, Vector3.ZERO, facing, true, 0.0, 0.0, false, 0.0, true)
	for i in 30:
		d.step(DT, Vector3.ZERO, facing, true, 0.0, 0.0, false, 0.0, false)
	suite._check(d.weight == 0.0, "out while dead, down or seated: the weight eases to nothing (%.2f)" % d.weight)


## On a built person: the chest breathes at idle, nothing turns at amount 0, and the legs are the same either way.
func _on_a_figure() -> void:
	var on := _figure()
	var off := _figure()
	off.secondary.amount = 0.0
	# The counter-turn alone: the steadied chest is checked in _shaping.
	on.secondary.chest_steady = 0.0
	var off2 := _figure()
	off2.secondary.amount = 0.0
	var base := 0.0
	var chest_on: Array[Quaternion] = []
	var chest_off: Array[Quaternion] = []
	var legs_same := true
	var worst_leg := 0.0
	var strides := PackedFloat32Array()
	var agree := 0.0
	var chest_swing := 0.0
	var moves := [{}, {"velocity": Vector3(0, 0, -2.5)}, {"velocity": Vector3(0, 0, -6.0)}, {"velocity": Vector3(0, 0, -6.0), "crouched": true}]
	for m: Dictionary in moves:
		var motion := {"on_floor": true}
		motion.merge(m)
		var sp := (motion.get("velocity", Vector3.ZERO) as Vector3).length()
		for i in 90:
			on.set_motion(motion)
			off.set_motion(motion)
			off2.set_motion(motion)
			on.animate(sp, DT)
			off.animate(sp, DT)
			off2.animate(sp, DT)
			if m.is_empty():
				chest_on.append(_rot(on, "Torso"))
				chest_off.append(_rot(off, "Torso"))
			elif sp > 5.0 and not motion.has("crouched") and i >= 30:
				var turned := wrapf(_chest_yaw(on) - _chest_yaw(off), -180.0, 180.0)
				strides.append(on.secondary.stride)
				agree += turned * on.secondary.stride
				chest_swing = maxf(chest_swing, absf(turned))
			for name in LEGS:
				var a := _rot(on, name)
				var b := _rot(off, name)
				worst_leg = maxf(worst_leg, rad_to_deg(a.angle_to(b)))
				base = maxf(base, rad_to_deg(b.angle_to(_rot(off2, name))))
	# Two figures alike to the last setting already differ by about 0.1 degrees in a run's leg (the stride's own
	# timing), so the legs are judged against a third figure with it off, not against zero.
	legs_same = worst_leg <= base + 0.01
	var swing_on := _spread(chest_on)
	var swing_off := _spread(chest_off)
	suite._check(swing_on > swing_off + 0.3, "at idle the chest breathes and shifts (%.2f degrees of movement, %.2f without)" % [swing_on, swing_off])
	var differs := rad_to_deg(chest_on[-1].angle_to(chest_off[-1]))
	suite._check(differs > 0.05 and differs < 6.0, "it turns the chest a little, not a lot (%.2f degrees)" % differs)
	var lo := 1.0
	var hi := -1.0
	for v in strides:
		lo = minf(lo, v)
		hi = maxf(hi, v)
	suite._check(lo < -0.15 and hi > 0.15, "a run's stride is read off the thighs and swings both ways (%.2f to %.2f)" % [lo, hi])
	suite._check(agree > 0.0 and chest_swing > 1.5 and chest_swing < on.secondary.stride_counter_deg * 1.2,
		"the chest turns against the stride: left leg forward, right shoulder forward (%.1f degrees at most)" % chest_swing)
	suite._check(legs_same, "the legs and feet are drawn the same with it on and off (%.4f degrees at most, %.4f between two alike)" % [worst_leg, base])
	suite._check(on.describe().has("secondary") and off.secondary.weight > 0.9, "the figure describes it, and amount 0 is what turns it off")
	on.free()
	off.free()
	off2.free()
	await suite.get_tree().process_frame


## A run drawn with the shaping and with the layer off, and two figures with the shaping.
func _shaping() -> void:
	var on := _figure()
	GSHumanoidSecondary.shaped = true
	var twin := _figure()
	var loose := _figure()
	loose.secondary.chest_steady = 0.0
	var off := _figure()
	off.secondary.amount = 0.0
	if on.secondary._native == null:
		for f: GSHumanoidFigure in [on, twin, loose, off]:
			f.free()
		GSHumanoidSecondary.shaped = false
		return
	on.secondary.variation_seed = 11
	twin.secondary.variation_seed = 12
	loose.secondary.variation_seed = 11
	var hips: Array[Quaternion] = []
	var chest := Vector2.ZERO
	var chest_loose := Vector2.ZERO
	var head := 0.0
	var head_off := 0.0
	var apart := 0.0
	var motion := {"on_floor": true, "velocity": Vector3(0, 0, -6.0)}
	for i in 150:
		for f: GSHumanoidFigure in [on, twin, loose, off]:
			f.set_motion(motion)
			f.animate(6.0, DT)
		if i < 60:
			continue
		hips.append(_rot(on, "Hips"))
		var a := _yaw_of(on, "Torso")
		var b := _yaw_of(loose, "Torso")
		chest = Vector2(minf(chest.x, a), maxf(chest.y, a))
		chest_loose = Vector2(minf(chest_loose.x, b), maxf(chest_loose.y, b))
		head = maxf(head, absf(_yaw_of(on, "Head")))
		head_off = maxf(head_off, absf(_yaw_of(off, "Head")))
		apart = maxf(apart, rad_to_deg(_rot(on, "Head").angle_to(_rot(twin, "Head"))))
	suite._check(_spread(hips) > 4.0, "the pelvis turns with the stride at a run (%.1f degrees)" % _spread(hips))
	suite._check(chest.y - chest.x < (chest_loose.y - chest_loose.x) * 0.8,
		"a held gun's chest swings less (%.1f degrees, %.1f without)" % [chest.y - chest.x, chest_loose.y - chest_loose.x])
	suite._check(head < maxf(head_off * 0.5, 3.0), "the head stays on the aim (%.1f degrees off at most, %.1f without)" % [head, head_off])
	suite._check(apart > 0.5, "two figures running alike are not the same (%.1f degrees)" % apart)
	for f: GSHumanoidFigure in [on, twin, loose, off]:
		f.free()
	_elbows()
	GSHumanoidSecondary.shaped = false
	await suite.get_tree().process_frame


## A rifle runner's elbows swing with the stride and the gun does not move for it.
func _elbows() -> void:
	var swung := _figure()
	var still := _figure()
	still.secondary.arm_swing_deg = 0.0
	still.secondary.elbow_swing = 0.0
	for f: GSHumanoidFigure in [swung, still]:
		f.secondary.variation_seed = 11
		f.carry.set_class(&"rifle")
	var ranges: Array[Vector2] = [Vector2(INF, -INF), Vector2(INF, -INF)]
	var gun_off := 0.0
	for i in 150:
		var hands: Array[Vector3] = []
		for k in 2:
			var f: GSHumanoidFigure = [swung, still][k]
			f.set_motion({"on_floor": true, "velocity": Vector3(0, 0, -4.5)})
			f.animate(4.5, DT)
			var elbow := _at(f, "LowerArm.L").z
			hands.append(_at(f, "LowerArm.R", true))
			if i >= 60:
				ranges[k] = Vector2(minf(ranges[k].x, elbow), maxf(ranges[k].y, elbow))
		gun_off = maxf(gun_off, hands[0].distance_to(hands[1]))
	var swing := ranges[0].y - ranges[0].x
	var before := ranges[1].y - ranges[1].x
	suite._check(swing > before * 1.2 and gun_off < 0.01,
		"a rifle runner's elbow swings %.3f m, %.3f without, the gun hand %.4f m off" % [swing, before, gun_off])
	swung.free()
	still.free()


## Where [param bone], or with [param tip] the first bone below it, is in the figure's frame.
static func _at(f: GSHumanoidFigure, bone: String, tip := false) -> Vector3:
	var sk := f.skeleton()
	var at := sk.find_bone(bone)
	if tip:
		at = sk.get_bone_children(at)[0]
	return f.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(at).origin)


## [param bone]'s rotation in the skeleton's space from the poses as they are now.
static func _chain_rotation(skeleton: Skeleton3D, bone: int) -> Quaternion:
	var q := Quaternion.IDENTITY
	while bone >= 0:
		q = skeleton.get_bone_pose_rotation(bone) * q
		bone = skeleton.get_bone_parent(bone)
	return q


## [param bone]'s turn from rest about the figure's up, degrees.
static func _yaw_of(f: GSHumanoidFigure, bone: String) -> float:
	var sk := f.skeleton()
	var i := sk.find_bone(bone)
	var into := (f.global_basis.inverse() * sk.global_basis).get_rotation_quaternion()
	var since := _chain_rotation(sk, i) * sk.get_bone_global_rest(i).basis.get_rotation_quaternion().inverse()
	var fwd := (into * since * into.inverse()) * Vector3.FORWARD
	return rad_to_deg(atan2(-fwd.x, -fwd.z))


func _figure() -> GSHumanoidFigure:
	var f := GSHumanoidFigure.new()
	suite.add_child(f)
	f.build(GSHumanoidLook.stock(12), 1.8)
	f.set_hold(GSHumanoidFigure.Hold.GUN)
	return f


static func _rot(f: GSHumanoidFigure, bone: String) -> Quaternion:
	var sk := f.skeleton()
	return sk.get_bone_pose_rotation(sk.find_bone(bone))


## The chest's heading in the figure's frame, degrees (left positive).
static func _chest_yaw(f: GSHumanoidFigure) -> float:
	var sk := f.skeleton()
	var into := (f.global_basis.inverse() * sk.global_basis).get_rotation_quaternion()
	var back := into * (_chain_rotation(sk, sk.find_bone("Torso")) * Vector3.BACK)
	return rad_to_deg(atan2(back.x, back.z))


## The largest angle between any of [param qs] and the first, in degrees.
static func _spread(qs: Array[Quaternion]) -> float:
	var most := 0.0
	for q in qs:
		most = maxf(most, rad_to_deg(q.angle_to(qs[0])))
	return most
