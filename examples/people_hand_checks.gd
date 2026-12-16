extends RefCounted

## The suite's real-hands section: GSViewHand's fingers and GSPlayerViewArms closing them on each weapon kind.
## Split out to keep people_selftest under the file-size gate; reports through the suite's `_section` and `_check`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	_check_hand_mesh()
	await _check_hide_until_fitted()

	var arms := GSPlayerViewArms.new()
	arms.finger_rate = 0.0
	suite.add_child(arms)
	arms.build(GSHumanoidLook.stock(3), 1.8)
	var weapon := Node3D.new()
	suite.add_child(weapon)
	weapon.position = Vector3(0.08, -0.2, -0.4)
	var grip := Vector3(0.0, -0.08, 0.1)
	var fore := Vector3(0.0, -0.05, -0.12)
	var rifle := GSViewGrip.two_hand(weapon, grip, fore)
	arms.set_held(rifle)
	await _settle(arms, 8)
	var hands := arms.hands()
	suite._check(hands.size() == 2 and arms.describe()["real_hands"] and hands[0].visible and hands[1].visible, "a two-hand weapon is held in both real hands")
	var material := (arms.arms() as GSHumanoidFigure).mesh().material_override
	suite._check(material != null and hands[0].mesh_instance().material_override == material, "the hands wear the arms' own material (one skin family with the bodies)")
	suite._check(arms.hand_error(rifle) >= 0.0 and arms.hand_error(rifle) < 0.03, "the wrists sit where the hands close on the grips (%.3f m)" % arms.hand_error(rifle))
	var firing: Dictionary = (GSViewHandPoses.table()[GSViewHandPoses.RIFLE] as Dictionary)[&"firing"]
	var held := hands[0].global_transform * (firing[&"centre"] as Vector3)
	suite._check(held.distance_to(rifle.grip_world()) < 0.01, "the grip point is inside the firing hand (%.3f m off)" % held.distance_to(rifle.grip_world()))
	_check_support_seen(weapon, fore, hands[1])
	await _check_hand_axes(arms, rifle, hands)

	var near := Node3D.new()
	suite.add_child(near)
	near.position = Vector3(0.06, -0.12, -0.08)
	var pulled := GSViewGrip.two_hand(near, grip, Vector3(0.0, -0.05, 0.02))
	var to_arms := arms.global_transform.affine_inverse()
	var raw: float = minf(-(to_arms * arms.wrist_targets(pulled)[0]).z, -(to_arms * arms.wrist_targets(pulled)[1]).z)
	arms.hand_min_depth = 0.1
	arms.set_held(pulled)
	await _settle(arms, 8)
	var kept: float = minf(-(to_arms * arms.wrist_targets(pulled)[0]).z, -(to_arms * arms.wrist_targets(pulled)[1]).z)
	suite._check(raw < 0.1 and kept > 0.099 and arms.hand_error(pulled) < 0.03, "hand_min_depth slides a gun pulled to the eye's hands out past it (%.3f m to %.3f m, hands %.3f m off)" % [raw, kept, arms.hand_error(pulled)])
	arms.hand_min_depth = -1.0
	suite._check(is_equal_approx(arms.hand_min_depth, 0.1), "a negative hand_min_depth is refused (kept %.2f)" % arms.hand_min_depth)
	arms.hand_min_depth = 0.0
	await _check_hand_max_life(arms, pulled, hands)
	near.queue_free()

	var worst := 0.0
	var named := ""
	for kind: StringName in [GSViewHandPoses.PISTOL, GSViewHandPoses.SHOTGUN, GSViewHandPoses.LAUNCHER, GSViewHandPoses.SNIPER,
			GSViewHandPoses.GRENADE, GSViewHandPoses.KNIFE, GSViewHandPoses.SWORD, GSViewHandPoses.HAFT, GSViewHandPoses.SHIELD,
			GSViewHandPoses.BOW, GSViewHandPoses.CROSSBOW, &"no_such_kind"]:
		var one := kind in [GSViewHandPoses.GRENADE, GSViewHandPoses.KNIFE, GSViewHandPoses.SWORD]
		var g := GSViewGrip.one_hand(weapon, grip) if one else GSViewGrip.two_hand(weapon, grip, fore)
		g.kind = kind
		arms.set_held(g)
		await _settle(arms, 6)
		var error := arms.hand_error(g)
		var wrong_hands := not hands[0].visible or hands[1].visible == one
		if error < 0.0 or error > worst or wrong_hands:
			worst = maxf(worst, 1.0 if error < 0.0 or wrong_hands else error)
			named = "%s %.3f m, hands %s/%s" % [kind, error, hands[0].visible, hands[1].visible]
	suite._check(worst < 0.03, "every kind (and an unknown one, as a rifle) is held in its hands, one-hand ones in one (worst %s)" % named)

	_check_melee_table()
	await _check_grenade(arms, weapon, grip, hands)
	await _check_knife(arms, weapon, grip, hands)
	await _check_extended_reach(arms, grip)
	await _check_reload(arms, weapon, grip, fore, hands)
	await _check_shoulder_still(arms, weapon, grip, fore)

	arms.real_hands = false
	arms.set_held(rifle)
	await _settle(arms, 3)
	suite._check(not hands[0].visible and not hands[1].visible and arms.hand_error(rifle) < 0.03, "real_hands off draws the kit's own hands again (%.3f m)" % arms.hand_error(rifle))
	arms.real_hands = true
	arms.set_held(null)
	suite._check(not hands[0].visible and not hands[1].visible, "putting the weapon away hides the hands")
	arms.queue_free()
	weapon.queue_free()


## Level 84: a hand's own axes (a bolt handle worked) turn that hand only, still closed on its grip point; INF gives the weapon's back.
## The support hand seen from the eye (FC judge, rifle/LMG/SMG: "no support hand"): its wrist and five fingertips are
## projected through a 75 degree, 16:9 lens at the arms' origin and traced back to the eye past a 44 x 50 mm handguard
## round the fore-end. It fails if the wrist is off screen or more than half the points are hidden behind the gun.
func _check_support_seen(weapon: Node3D, fore: Vector3, hand: GSViewHand) -> void:
	var guard := weapon.global_transform * fore
	var half := Vector3(0.022, 0.025, 0.25)
	var tan_v := tan(deg_to_rad(75.0) * 0.5)
	var points: Array[Vector3] = [hand.global_position]
	for finger in GSViewHand.FINGERS:
		points.append(hand.global_transform * hand.tip(finger))
	var hidden := 0
	for point in points:
		hidden += int(_behind_box(point, guard, half))
	var wrist := points[0]
	var on_screen := wrist.z < 0.0 and absf(wrist.y / -wrist.z) <= tan_v and absf(wrist.x / -wrist.z) <= tan_v * 16.0 / 9.0
	var share := float(hidden) / points.size()
	suite._check(hand.visible and on_screen and share <= 0.5, "the support hand is on screen and at most half hidden behind the handguard (%d of %d points hidden)" % [hidden, points.size()])


## Whether the segment from the eye (the origin) to `point` passes through the box (centre, half extents) before it.
func _behind_box(point: Vector3, centre: Vector3, half: Vector3) -> bool:
	var lo := centre - half
	var hi := centre + half
	var near := 0.0
	var far := 0.985
	for i in 3:
		if absf(point[i]) < 1e-9:
			if 0.0 < lo[i] or 0.0 > hi[i]:
				return false
			continue
		var a := lo[i] / point[i]
		var b := hi[i] / point[i]
		near = maxf(near, minf(a, b))
		far = minf(far, maxf(a, b))
		if near > far:
			return false
	return true


func _check_hand_axes(arms: GSPlayerViewArms, rifle: GSViewGrip, hands: Array) -> void:
	var firing_was: Basis = (hands[0] as Node3D).global_basis
	var support_was: Basis = (hands[1] as Node3D).global_basis
	var turned := Basis(Vector3.FORWARD.cross(Vector3.UP).normalized(), deg_to_rad(50.0))
	rifle.grip_forward = turned * rifle.forward
	rifle.grip_up = turned * rifle.up
	await _settle(arms, 6)
	var firing_turn := rad_to_deg(firing_was.get_rotation_quaternion().angle_to((hands[0] as Node3D).global_basis.get_rotation_quaternion()))
	var support_turn := rad_to_deg(support_was.get_rotation_quaternion().angle_to((hands[1] as Node3D).global_basis.get_rotation_quaternion()))
	suite._check(firing_turn > 40.0 and support_turn < 1.0 and arms.hand_error(rifle) < 0.03, "the firing hand's own axes turn it alone (%.1f deg, support %.1f deg), still on its grip (%.3f m)" % [firing_turn, support_turn, arms.hand_error(rifle)])
	rifle.grip_forward = Vector3.INF
	rifle.grip_up = Vector3.INF
	await _settle(arms, 6)
	var back := rad_to_deg(firing_was.get_rotation_quaternion().angle_to((hands[0] as Node3D).global_basis.get_rotation_quaternion()))
	suite._check(back < 1.0, "INF axes close the hand round the weapon's again (%.1f deg off)" % back)


## A grip at the eye: its hand is drawn no bigger than hand_max_life allows, with one error; off, drawn whole.
func _check_hand_max_life(arms: GSPlayerViewArms, pulled: GSViewGrip, hands: Array) -> void:
	var errors: Array[String] = []
	var sink := func(record: Dictionary) -> void:
		if int(record.get("level", -1)) == GSLog.Level.ERROR and str(record.get("channel", "")) == "gs_player_char":
			errors.append(str(record.get("message", "")))
	var to_arms := arms.global_transform.affine_inverse()
	arms.hand_min_depth = 0.1
	arms.hand_max_life = 0.0
	await _settle(arms, 4)
	var whole := (hands[0] as Node3D).global_transform.basis.get_scale().y
	GSLog.add_sink(sink)
	arms.hand_max_life = 1.0
	await _settle(arms, 4)
	GSLog.remove_sink(sink)
	var hand := hands[0] as Node3D
	var depth := (to_arms * hand.global_position).length()
	var life := hand.global_transform.basis.get_scale().y * GSPlayerViewArms.HAND_LIFE_DEPTH / depth
	suite._check(life < 1.01 and life * depth / GSPlayerViewArms.HAND_LIFE_DEPTH < whole and errors.size() == 1,
		"hand_max_life draws a hand at the eye smaller (%.2f to %.2f of life size at %.3f m) and logs one error (%d)" % [whole * GSPlayerViewArms.HAND_LIFE_DEPTH / depth, life, depth, errors.size()])
	arms.hand_max_life = -1.0
	suite._check(is_equal_approx(arms.hand_max_life, 1.0), "a negative hand_max_life is refused (kept %.2f)" % arms.hand_max_life)
	arms.hand_max_life = 2.0
	arms.hand_min_depth = 0.0


func _check_hand_mesh() -> void:
	suite._section("your own real hands, a grip per weapon")
	var hand := GSViewHand.new()
	suite.add_child(hand)
	var verts := (hand.mesh_instance().mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	suite._check(verts > 400, "a hand is one skinned mesh with five jointed fingers (%d vertices)" % verts)
	var open := hand.tip(&"index").distance_to(Vector3(0.0, 0.05, 0.03))
	hand.pose((GSViewHandPoses.table()[GSViewHandPoses.FISTS] as Dictionary)[&"firing"])
	var fist := hand.tip(&"index").distance_to(Vector3(0.0, 0.05, 0.03))
	suite._check(fist < open - 0.03, "a fist pose closes the fingers into the palm (index tip %.3f m from it, open %.3f m)" % [fist, open])
	var left := GSViewHand.new()
	left.right = false
	suite.add_child(left)
	suite._check(hand.tip(&"thumb").x > 0.0 and left.tip(&"thumb").x < 0.0, "a left hand is the right one mirrored (thumb x %.3f / %.3f)" % [hand.tip(&"thumb").x, left.tip(&"thumb").x])
	_check_hand_shape(hand)
	_check_finger_gaps()
	_check_grip_wrap(hand)
	hand.queue_free()
	left.queue_free()


## API 58: the glove has knuckle heads on its back and a wrist narrower than the palm, not a flat-ended block.
func _check_hand_shape(hand: GSViewHand) -> void:
	var arrays := hand.mesh_instance().mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var wrist := 0.0
	var palm := 0.0
	var proud: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for v in verts.size():
		if bones[v * 4] != 0:
			continue
		var p := verts[v]
		if p.y < GSViewHand.CUFF_Y:
			wrist = maxf(wrist, absf(p.x))
		elif p.y > 0.02 and p.y < 0.07:
			palm = maxf(palm, absf(p.x))
		for f in range(1, 5):
			var at: Vector3 = GSViewHand.KNUCKLES[f]
			if absf(p.x - at.x) < 0.006 and absf(p.y - at.y) < 0.008:
				proud[f - 1] = maxf(proud[f - 1], -p.z)
	suite._check(wrist > 0.0 and wrist < palm * 0.7, "the glove tapers to a wrist (half width %.3f m against the palm's %.3f m)" % [wrist, palm])
	# The cuff is a shape: its strap stands proud of the glove's waist just above it (a colour band on a smooth tube read as
	# a painted stripe, Lane B glove judge 2026-12-16).
	var strap := 0.0
	var waist := INF
	for section: Vector3 in GSViewHand.PALM:
		if section.x < GSViewHand.CUFF_Y:
			strap = maxf(strap, section.y)
		elif section.x < 0.0:
			waist = minf(waist, section.y)
	suite._check(strap >= waist + 0.0015, "the cuff's strap stands proud of the glove's waist above it (half width %.4f m against %.4f m)" % [strap, waist])
	suite._check(proud.min() > 0.018, "four knuckle heads stand out of the back of the hand (least %.3f m behind the palm's centre)" % proud.min())


## Neighbouring fingers stand apart at the knuckles (radii summed plus FINGER_GAP within the knuckle spacing), and the
## palm just covers the outer two: overlapping bases drew the support hand as one flat paddle.
func _check_finger_gaps() -> void:
	var worst := INF
	for f in range(1, 4):
		var spacing := absf((GSViewHand.KNUCKLES[f] as Vector3).x - (GSViewHand.KNUCKLES[f + 1] as Vector3).x)
		worst = minf(worst, spacing - (GSViewHand.RADII[f] as Vector2).x - (GSViewHand.RADII[f + 1] as Vector2).x)
	suite._check(worst >= GSViewHand.FINGER_GAP, "neighbouring fingers stand apart at the knuckles (least gap %.1f mm, at least %.1f)" % [worst * 1000.0, GSViewHand.FINGER_GAP * 1000.0])
	var widest := 0.0
	for section: Vector3 in GSViewHand.PALM:
		widest = maxf(widest, section.y)
	var edge := (GSViewHand.KNUCKLES[1] as Vector3).x + (GSViewHand.RADII[1] as Vector2).x
	suite._check(widest <= edge + 0.002, "the palm is no wider than the fingers it carries (half width %.3f m, index edge %.3f m)" % [widest, edge])


## API 58: the trigger hand's other three fingers wrap the grip, each tip on its far side and none through it.
func _check_grip_wrap(hand: GSViewHand) -> void:
	var firing: Dictionary = (GSViewHandPoses.table()[GSViewHandPoses.RIFLE] as Dictionary)[&"firing"]
	hand.pose(firing)
	var centre: Vector3 = firing[&"centre"]
	var half := Vector2(0.0225, 0.015)
	var worst := ""
	var ok := true
	for finger: StringName in [&"middle", &"ring", &"pinky"]:
		var t := hand.tip(finger)
		var d := Vector2(absf(t.y - centre.y) - half.x, absf(t.z - centre.z) - half.y)
		var gap := Vector2(maxf(d.x, 0.0), maxf(d.y, 0.0)).length() + minf(maxf(d.x, d.y), 0.0)
		if gap < 0.004 or gap > 0.02 or t.z < centre.z:
			ok = false
			worst = "%s tip %.3f m from it" % [finger, gap]
	suite._check(ok, "the trigger hand's fingers wrap a 45 x 30 mm grip to its far side, tips on its skin (%s)" % (worst if worst != "" else "all within 4 to 20 mm"))
	# The thumb closes over the grip's near side, its tip forward of the palm across the grip's depth, and the four fingers
	# sit apart at the tips: a thumb standing off it and fingers laid together read as an open, flat glove (FC judge, SMG
	# round 4, #22266).
	var thumb := hand.tip(&"thumb")
	suite._check(thumb.z > centre.z, "the trigger hand's thumb closes over the grip (tip %.3f m out of the palm, the grip's centre %.3f m)" % [thumb.z, centre.z])
	var apart := INF
	for f in range(2, 4):
		apart = minf(apart, hand.tip(GSViewHandPoses.FINGERS[f]).distance_to(hand.tip(GSViewHandPoses.FINGERS[f + 1])))
	suite._check(apart > 0.012, "the trigger hand's wrapped fingertips stand apart (least %.1f mm between neighbours)" % (apart * 1000.0))


## The melee and missile grips: a one-hand sword, the rest held in both hands, each hand a proper frame, the left
## ones written for the left (palm toward the right).
func _check_melee_table() -> void:
	var table := GSViewHandPoses.table()
	var bad := []
	for kind: StringName in [GSViewHandPoses.SWORD, GSViewHandPoses.HAFT, GSViewHandPoses.SHIELD, GSViewHandPoses.BOW, GSViewHandPoses.CROSSBOW]:
		var entry: Dictionary = table.get(kind, {})
		var two := kind != GSViewHandPoses.SWORD
		if not entry.has(&"firing") or entry.has(&"support") != two:
			bad.append(kind)
			continue
		for side: StringName in entry:
			var hand: Dictionary = entry[side]
			var b := GSViewHandPoses.frame(hand, Vector3.UP, Vector3.BACK)
			var palm: Vector3 = hand[&"palm"]
			if not b.is_conformal() or (kind != GSViewHandPoses.CROSSBOW and side == &"support" and palm.x <= 0.0):
				bad.append("%s/%s" % [kind, side])
	suite._check(bad.is_empty(), "a sword is held in one fist; a haft, shield, bow and crossbow in both, the left hand written for the left %s" % [bad])


func _check_grenade(arms: GSPlayerViewArms, weapon: Node3D, grip: Vector3, hands: Array) -> void:
	var grenade := GSViewGrip.one_hand(weapon, grip)
	grenade.kind = GSViewHandPoses.GRENADE
	arms.set_held(grenade)
	await _settle(arms, 3)
	suite._check(hands[0].visible and arms.describe()["real_hands"], "a grenade is held in a hand you can see (it was drawn with none)")
	var pose: Dictionary = GSViewHandPoses.table()[GSViewHandPoses.GRENADE][&"firing"]
	var tilt_a := GSViewHandPoses.frame(pose, Vector3.UP, Vector3(0.0002, 1.0, 0.0))
	var tilt_b := GSViewHandPoses.frame(pose, Vector3.UP, Vector3(-0.0002, 1.0, 0.0001))
	suite._check(tilt_a.is_equal_approx(tilt_b) and tilt_a.is_conformal(), "an up along the forward (a grenade's) gives one steady hand frame, not noise")


func _check_knife(arms: GSPlayerViewArms, weapon: Node3D, grip: Vector3, hands: Array) -> void:
	var knife := GSViewGrip.one_hand(weapon, grip)
	knife.kind = GSViewHandPoses.KNIFE
	arms.set_held(knife)
	await _settle(arms, 3)
	var fist_index: Vector3 = hands[0].curls()[&"index"]
	var fist_size: float = hands[0].global_transform.basis.get_scale().y
	var rifle_size: float = hands[1].global_transform.basis.get_scale().y
	suite._check(fist_size < rifle_size * 0.9, "a knife's fist is drawn smaller than the arms' hand so its handle fills it (%.3f against %.3f)" % [fist_size, rifle_size])
	arms.throw_grip = 1.0
	await _settle(arms, 3)
	var pinch_index: Vector3 = hands[0].curls()[&"index"]
	suite._check(pinch_index.y < fist_index.y - 30.0, "a knife wound back to throw opens to a pinch (index %.0f to %.0f degrees)" % [fist_index.y, pinch_index.y])
	arms.throw_grip = 0.0
	arms.run = 1.0
	await _settle(arms, 3)
	suite._check(hands[0].visible and hands[1].visible, "sprinting with a knife pumps the free hand too, a fist")
	arms.run = 0.0


func _check_extended_reach(arms: GSPlayerViewArms, grip: Vector3) -> void:
	var far := Node3D.new()
	suite.add_child(far)
	far.position = Vector3(0.1, -0.2, -0.45)
	var long := GSViewGrip.two_hand(far, grip, Vector3(-0.02, -0.04, -0.5))
	long.kind = GSViewHandPoses.SNIPER
	var errors := []
	for extend in [false, true]:
		arms.extend_reach = extend
		arms.set_held(long)
		await _settle(arms, 10)
		errors.append(arms.hand_error(long))
	suite._check(errors[0] > 0.05, "a long forend is out of the arm's plain reach (%.3f m short; the check can fail)" % errors[0])
	suite._check(errors[1] < 0.03 and arms.describe()["reach_extended"] > 0.0, "extend_reach moves the shoulder out so the support hand lands on it (%.3f m, moved %.3f)" % [errors[1], arms.describe()["reach_extended"]])
	far.queue_free()


## The held arms' shoulder stays put for one grip: the body's breath and weight shift (GSHumanoidSecondary) turned the
## chest under it, so the same launcher drawn again after a pistol reached from a shoulder 3 cm off (FC swap suite).
func _check_shoulder_still(arms: GSPlayerViewArms, weapon: Node3D, grip: Vector3, fore: Vector3) -> void:
	var skeleton := (arms.get("_arms") as GSHumanoidFigure).skeleton()
	var bone := skeleton.find_bone("UpperArm.R")
	var rifle := GSViewGrip.two_hand(weapon, grip, fore)
	var at: Array[Vector3] = []
	for frames: int in [10, 28, 29, 30]:  # 0.9 to 1 s apart: a quarter of the breath and an eighth of the shift between
		arms.set_held(rifle)
		await _settle(arms, frames)
		at.append(skeleton.get_bone_global_pose(bone).origin)
		arms.set_held(GSViewGrip.one_hand(weapon, grip))
		await _settle(arms, 4)
	var worst := 0.0
	for p in at:
		worst = maxf(worst, p.distance_to(at[0]))
	suite._check(worst < 0.002, "the held arms' shoulder holds still for one grip, drawn again after another (%.1f mm apart)" % (worst * 1000.0))
	arms.set_held(rifle)
	await _settle(arms, 4)


## GSViewReload: the support hand clasps the magazine, which leaves the well and comes back fresh; then all is put back.
func _check_reload(arms: GSPlayerViewArms, weapon: Node3D, grip: Vector3, fore: Vector3, hands: Array) -> void:
	var well := Vector3(0.0, -0.1, -0.06)
	var mag := Node3D.new()
	weapon.add_child(mag)
	mag.position = well
	var reload := GSViewReload.for_magazine(well, 0.12, mag)
	var rifle := GSViewGrip.two_hand(weapon, grip, fore)
	arms.set_held(rifle)
	var errors := []
	var kinds := []
	var drops := []
	for t: float in [0.25, 0.37, 0.65]:
		reload.apply(rifle, t)
		await _settle(arms, 8)
		errors.append(snappedf(arms.hand_error(rifle), 0.001))
		kinds.append(rifle.support_kind)
		drops.append(snappedf(well.y - mag.position.y, 0.01))
	var fresh := reload.fresh
	reload.sample(0.54, Vector3.INF)
	var lined := reload.offset
	reload.sample(0.6, Vector3.INF)
	suite._check(is_zero_approx(lined.x) and is_zero_approx(lined.z) and lined.y < -0.12 * 1.5 and reload.offset.is_equal_approx(Vector3.DOWN * 0.12 * 1.15), "the fresh magazine lines up under the well before it goes in (%s, then %s)" % [lined, reload.offset])
	suite._check(errors.max() < 0.03 and kinds.count(GSViewHandPoses.MAGAZINE) == 3, "a reload's support hand clasps the magazine all the way (hand off %s m, poses %s)" % [errors, kinds])
	suite._check(drops[0] > 0.05 and drops[1] > drops[0] and drops[2] > 0.05 and fresh, "the magazine leaves the well and a fresh one comes up into it (%s m below)" % [drops])
	reload.apply(rifle, 1.0)
	suite._check(rifle.support == fore and rifle.support_kind == &"" and mag.position == well and not reload.is_running(), "the end of the reload puts the hand back on the handguard and seats the magazine")
	var pistol := GSViewGrip.one_hand(weapon, grip)
	pistol.kind = GSViewHandPoses.PISTOL
	arms.set_held(pistol)
	reload.apply(pistol, 0.37)
	await _settle(arms, 8)
	var both: bool = hands[1].visible and arms.hand_error(pistol) < 0.03
	reload.finish(pistol)
	await _settle(arms, 3)
	suite._check(both and not hands[1].visible and not pistol.is_two_hand(), "a pistol's free hand comes up for its magazine and goes again (%.3f m)" % arms.hand_error(pistol))
	mag.queue_free()


## hide_until_fitted: undrawn after a change of mode until fitted and posed; off, drawn at once.
func _check_hide_until_fitted() -> void:
	var arms := GSPlayerViewArms.new()
	arms.hide_until_fitted = true
	suite.add_child(arms)
	arms.build(GSHumanoidLook.stock(3), 1.8)
	arms.set_downed(true)
	var drawn: Array[bool] = []
	for i in 6:
		arms.tick(0.0, 1.0 / 30.0)
		drawn.append(arms.arms().visible)
	suite._check(drawn == [false, false, false, true, true, true], "hide_until_fitted: undrawn for the first 3 ticks after the mode change, drawn from the 4th" + " " + str(drawn))
	arms.set_downed(false)
	arms.set_downed(true)
	suite._check(not arms.arms().visible, "a new mode hides the arms again until they are refitted")
	var plain := GSPlayerViewArms.new()
	suite.add_child(plain)
	plain.build(GSHumanoidLook.stock(3), 1.8)
	plain.set_downed(true)
	suite._check(plain.arms().visible, "off by default: drawn the moment the mode is set")
	arms.queue_free()
	plain.queue_free()


func _settle(arms: GSPlayerViewArms, frames: int) -> void:
	for i in frames:
		arms.tick(0.0, 1.0 / 30.0)
		await suite.get_tree().process_frame
