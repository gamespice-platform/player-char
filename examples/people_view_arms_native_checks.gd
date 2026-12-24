extends RefCounted

## The people suite's native first-person arms sections: arms GameSpice Sim leans, stretches, holds and eases stand as the
## script's do through cuts between grips, a native hand's fingers as the script's, and a game's own arms still take effect
## with native on. The first two fail without the native classes outside CI.

const Motion := preload("people_native_motion.gd")
const FRAMES := 120

var suite: Node


class OwnGap extends GSPlayerViewArms:
	var asked := 0

	func _gap(skeleton: Skeleton3D, bones: Array[int], target: Vector3) -> float:
		asked += 1
		return super(skeleton, bones, target)


class OwnStage extends GSPlayerViewArms:
	var asked := 0

	func _stretch_upper(_skeleton: Skeleton3D, _bones: Array[int], _target: Vector3) -> float:
		asked += 1
		return 0.0


class OwnSize extends GSPlayerViewArms:
	var asked := 0

	func _most_hand_size(at: Vector3) -> float:
		asked += 1
		return super(at)


class OwnEase extends GSViewReload:
	static func _ease(_t: float, _from: float, _to: float) -> float:
		return 0.0


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("first-person arms posed natively")
	var there := ClassDB.class_has_method(&"GSSimViewArms", &"stretch") and ClassDB.class_has_method(&"GSSimViewHand", &"pose")
	suite._check(there or OS.has_environment("CI"), "GSSimViewArms.stretch and GSSimViewHand.pose are loaded (library %s)" % there)
	await _pair(there)
	await _hands_pair()
	_hands(there)
	_reloads()
	suite._section("a game's own first-person arms take effect with native on")
	await _overrides()


func _arms(arms: GSPlayerViewArms, native: bool) -> GSPlayerViewArms:
	arms.native_reach = native
	suite.add_child(arms)
	arms.build(GSHumanoidLook.stock(3), 1.8)
	return arms


## Both sides through near, far and one-hand grips, swapped every 20 frames (longer than some eases, shorter than others).
func _pair(there: bool) -> void:
	var pair: Array[GSPlayerViewArms] = [_arms(GSPlayerViewArms.new(), false), _arms(GSPlayerViewArms.new(), true)]
	var weapon := Node3D.new()
	suite.add_child(weapon)
	var grip := Vector3(0.0, -0.08, 0.1)
	var grips: Array[GSViewGrip] = [GSViewGrip.two_hand(weapon, grip, Vector3(-0.03, -0.07, -0.1)), GSViewGrip.one_hand(weapon, grip),
		GSViewGrip.two_hand(weapon, grip, Vector3(0.0, -0.05, -0.6)), null]
	var gaps := 0
	var binds := 0
	var stretched := 0
	for i in FRAMES:
		if i % 20 == 0:
			for arms in pair:
				arms.set_held(grips[(i / 20) % grips.size()])
		weapon.position = Vector3(0.08 + 0.02 * sin(i * 0.05), -0.2 + 0.05 * cos(i * 0.07), -0.4 - 0.2 * sin(i * 0.11))
		for arms in pair:
			arms.tick(3.0 if i % 40 < 20 else 0.0, 1.0 / 60.0)
		gaps += int(Motion.gap((pair[0].arms() as GSHumanoidFigure).skeleton(), (pair[1].arms() as GSHumanoidFigure).skeleton()) != 0.0)
		binds += int(_binds(pair[0]) != _binds(pair[1]) or pair[0]._leaned != pair[1]._leaned or pair[0].reach_extended_left != pair[1].reach_extended_left)
		stretched += int(not pair[0]._stretched_binds.is_empty())
		await suite.get_tree().process_frame
	var whole := ClassDB.class_has_method(&"GSSimViewArms", &"reach_pass")
	suite._check(pair[0]._pass == null and (pair[1]._pass != null) == whole, "the whole reach runs in one call (library %s)" % whole)
	suite._check(binds == 0 and stretched > 0, "%d of %d frames' skin binds or lean differ, %d stretched" % [binds, FRAMES, stretched])
	suite._check(pair[0]._poser == null and (pair[1]._poser != null) == there, "the switch picks the side")
	suite._check(gaps == 0, "%d of %d frames' poses differ" % [gaps, FRAMES])
	for arms in pair:
		arms.queue_free()
	weapon.queue_free()


## Where the wrists aim, how they sway and how the hands are seated, on a rifle, one hand (sprinting) and both fists, under an eye that turns.
func _hands_pair() -> void:
	var there := ClassDB.class_has_method(&"GSSimViewArms", &"aim_hands")
	var pair: Array[GSPlayerViewArms] = [_arms(GSPlayerViewArms.new(), false), _arms(GSPlayerViewArms.new(), true)]
	var weapon := Node3D.new()
	suite.add_child(weapon)
	var grip := Vector3(0.0, -0.08, 0.1)
	var fists := GSViewGrip.one_hand(weapon, grip)
	fists.kind = GSViewHandPoses.FISTS
	var grips: Array[GSViewGrip] = [GSViewGrip.two_hand(weapon, grip, Vector3(-0.03, -0.07, -0.1)), GSViewGrip.one_hand(weapon, grip), fists]
	var aims := 0
	var seats := 0
	var shrunk := 0
	for i in FRAMES:
		weapon.position = Vector3(0.08, -0.2, -0.3 - 0.2 * sin(i * 0.11))
		for arms in pair:
			if i % 20 == 0:
				arms.set_held(grips[(i / 20) % grips.size()])
			arms.rotation = Vector3(0.0, i * 0.02, 0.0)
			arms.run = 0.5 + 0.5 * sin(i * 0.09)
			arms.run_phase = i * 0.03
			arms.hand_min_depth = 0.25 if i > 60 else 0.0
			arms.hand_max_life = 0.8 if i > 60 else 0.0
			arms.real_hands = i < 110
			arms.tick(3.0, 1.0 / 60.0)
		aims += int(pair[0]._sway != pair[1]._sway or pair[0]._wrists != pair[1]._wrists or pair[0]._unarmed_left != pair[1]._unarmed_left)
		for h in pair[0].hands().size():
			seats += int(pair[0].hands()[h].global_transform != pair[1].hands()[h].global_transform)
		shrunk += int(pair[0]._hand_too_big)
		await suite.get_tree().process_frame
	suite._check(pair[0]._hander == null and (pair[1]._hander != null) == there, "the hands are aimed and seated natively (library %s)" % there)
	suite._check(aims == 0, "%d of %d frames' sway or wrists differ" % [aims, FRAMES])
	suite._check(seats == 0 and pair[0].hands().size() == 2 and shrunk > 0, "%d hands seated elsewhere, %d frames drawn smaller" % [seats, shrunk])
	for arms in pair:
		arms.queue_free()
	weapon.queue_free()


## The magazine change through every mark and past both ends, from a hand on the gun and from none; an own ease keeps the script.
func _reloads() -> void:
	var there := ClassDB.class_exists(&"GSSimViewReload")
	var was := GSViewReload.native
	var pair: Array[GSViewReload] = [GSViewReload.for_magazine(Vector3(0.01, -0.1, -0.06), 0.12), GSViewReload.for_magazine(Vector3(0.01, -0.1, -0.06), 0.12)]
	var gaps := 0
	for home: Vector3 in [Vector3(-0.03, -0.07, -0.25), Vector3.INF]:
		for i in 221:
			for side in 2:
				GSViewReload.native = side == 1
				pair[side].out_dir = Vector3(0.1, -1.0, 0.2) if i % 2 == 0 else Vector3.ZERO
				pair[side].sample((i - 10) / 200.0, home)
			gaps += int(pair[0].hand != pair[1].hand or pair[0].offset != pair[1].offset or pair[0].fresh != pair[1].fresh or pair[0].holding != pair[1].holding)
	GSViewReload.native = true
	var own := OwnEase.new()
	own.sample(0.2, Vector3.ZERO)
	GSViewReload.native = was
	suite._check(gaps == 0 and (GSViewReload._twin() != null) == there, "%d of 442 reload samples differ (library %s)" % [gaps, there])
	suite._check(own.offset == Vector3.ZERO, "a reload's own ease is asked with native on")


## Every bind pose of the drawn arms' skin.
func _binds(arms: GSPlayerViewArms) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	var skin := (arms.arms() as GSHumanoidFigure).mesh().skin
	for b in skin.get_bind_count() if skin != null else 0:
		out.append(skin.get_bind_pose(b))
	return out


func _hands(there: bool) -> void:
	var was := GSViewHand.native
	var pair: Array[GSViewHand] = []
	for native: bool in [false, true]:
		GSViewHand.native = native
		var hand := GSViewHand.new()
		suite.add_child(hand)
		pair.append(hand)
	GSViewHand.native = was
	suite._check(pair[0]._native == null and (pair[1]._native != null) == there, "the hand's switch picks the side")
	var gaps := 0
	var kinds := GSViewHandPoses.table().keys()
	for i in kinds.size() * 6:
		var row: Dictionary = GSViewHandPoses.table()[kinds[i / 6]]  # a kind holds one hand or both
		var curls: Dictionary = row.get(&"firing", row.get(&"support", {}))
		for hand in pair:
			hand.pose(curls, 0.3)
		gaps += int(Motion.gap(pair[0]._skeleton, pair[1]._skeleton) != 0.0 or pair[0].curls() != pair[1].curls())
	suite._check(gaps == 0, "%d of %d finger poses differ" % [gaps, kinds.size() * 6])
	for hand in pair:
		hand.queue_free()


func _overrides() -> void:
	var own := OwnGap.new()
	var stage := OwnStage.new()
	var size := OwnSize.new()
	var weapon := Node3D.new()
	suite.add_child(weapon)
	weapon.position = Vector3(0.08, -0.2, -0.4)
	for arms: GSPlayerViewArms in [own, stage, size]:
		_arms(arms, true)
		arms.set_held(GSViewGrip.two_hand(weapon, Vector3(0.0, -0.08, 0.1), Vector3(-0.03, -0.07, -0.1)))
	for i in 10:
		own.tick(0.0, 1.0 / 60.0)
		stage.tick(0.0, 1.0 / 60.0)
		size.tick(0.0, 1.0 / 60.0)
		await suite.get_tree().process_frame
	suite._check(own._reacher == null and own.asked >= 10, "an overridden hand gap was asked %d times in 10 frames" % own.asked)
	suite._check(own._pass == null and stage._pass == null, "an override keeps the reach out of the one call")
	suite._check(stage.asked >= 10, "an overridden stretch was asked %d times in 10 frames" % stage.asked)
	suite._check(size._hander == null and size.asked >= 10, "an overridden hand size was asked %d times in 10 frames" % size.asked)
	size.queue_free()
	own.queue_free()
	stage.queue_free()
	weapon.queue_free()
