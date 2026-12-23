extends RefCounted

## The people suite's one-call arms sections: a batched figure whose arms GameSpice Sim draws in one call stands as one drawn by
## the separate calls, and a game's own support hand still takes effect with native on. It fails without the native class
## outside CI.

const Motion := preload("people_native_motion.gd")
const Carried := preload("people_carry_native_checks.gd")

var suite: Node


class OwnTarget extends GSHumanoidFigure:
	var asked := 0

	func _support_target() -> Vector3:
		asked += 1
		return super()


class OwnReach extends GSHumanoidFigure:
	var asked := 0

	func _reach_weight() -> float:
		asked += 1
		return super()


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a figure's arms in one native call")
	var there := GSHumanoidNativeRig.available()
	suite._check(there or OS.has_environment("CI"), "GSSimFigureRig and GSSimFigureBatch.rigs are loaded (library %s)" % there)
	await _pair(there)
	suite._section("a game's own support hand takes effect with native on")
	await _overrides()


func _pair(there: bool) -> void:
	var was := GSHumanoidNativeRig.native
	var world := Node3D.new()
	suite.add_child(world)
	var pair: Array[GSHumanoidFigure] = []
	for native: bool in [false, true]:
		GSHumanoidNativeRig.native = native
		pair.append(Motion.figure(world))
	GSHumanoidNativeRig.native = was
	suite._check(pair[0]._rig == null and (pair[1]._rig != null) == there, "the switch picks the side")
	var gaps := 0
	for i in Motion.FRAMES * 2:
		await suite.get_tree().process_frame
		var frame := i % Motion.FRAMES
		for f in pair:
			Carried._events(f.carry, i)
			f.set_motion(Motion.motion(frame))
			if i == Motion.FRAMES:
				f.set_support_grip(f.global_position + Vector3(-0.1, 1.3, -0.5))
		Carried._batch(pair, Motion.speed(frame))
		gaps += int(Motion.gap(pair[0].skeleton(), pair[1].skeleton()) != 0.0)
	suite._check(gaps == 0, "%d of %d frames' poses differ" % [gaps, Motion.FRAMES * 2])
	world.queue_free()
	await suite.get_tree().process_frame


func _overrides() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	var target := OwnTarget.new()
	var reach := OwnReach.new()
	var figures: Array[GSHumanoidFigure] = [target, reach]
	for f in figures:
		world.add_child(f)
		f.build(GSHumanoidLook.stock(21), 1.8)
		f.set_hold(GSHumanoidFigure.Hold.GUN)
	for i in 10:
		await suite.get_tree().process_frame
		for f in figures:
			f.set_motion(Motion.motion(40))
			f.set_support_grip(f.global_position + Vector3(-0.1, 1.3, -0.5))
		Carried._batch(figures, 2.2)
	suite._check(target._rig == null and target.asked >= 10, "an overridden support target was asked %d times in 10 frames" % target.asked)
	suite._check(reach._hold_n == null and reach.asked >= 10, "an overridden reach weight was asked %d times in 10 frames" % reach.asked)
	world.queue_free()
	await suite.get_tree().process_frame
