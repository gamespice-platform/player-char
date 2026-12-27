extends RefCounted

## The people suite's one-call arms sections: a batched figure whose arms GameSpice Sim draws in one call stands as one drawn by
## the separate calls, and a game's own support hand still takes effect with native on. It fails without the native class
## outside CI.

const Motion := preload("people_native_motion.gd")
const Carried := preload("people_carry_native_checks.gd")
const Gripped := preload("people_support_grip_checks.gd")
## The furthest a support arm bone may turn in a frame of a still pose when a finger ease starts or stops (degrees).
const MAX_FLIP := 10.0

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
	if there:
		suite._section("a support arm on the gun's own node keeps its roll")
		await _still_roll()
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


## The gun's fore-end node rides on the gun hand, which the carry moves. A finger ease solves the support arm a second time:
## a first solve toward where the node stood before the carry left the arm in another roll, so it flipped as the ease began and ended.
func _still_roll() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	for name: String in ["stand", "crouch", "jump"]:
		var f := Motion.figure(world)
		f.carry.set_class(&"rifle")
		var skeleton := f.skeleton()
		var fore: Node3D = null
		var arms: Array[int] = [skeleton.find_bone("UpperArm.L"), skeleton.find_bone("LowerArm.L")]
		var last: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
		var worst := 0.0
		for i in 120:
			await suite.get_tree().process_frame
			f.set_motion({"on_floor": name != "jump", "vertical": 0.0, "velocity": Vector3.ZERO, "crouched": name == "crouch"})
			if fore != null:
				(fore.get_parent() as Node3D).transform = f.carry._hand_frame
			if i == 80 and f.carry._ease != null:
				f.carry._ease.call(&"restyled")
			Carried._batch([f], 0.0)
			if fore == null:
				fore = Gripped._socket(f)
				f.set_support_node(fore)
			for k in arms.size():
				var q := skeleton.get_bone_pose_rotation(arms[k])
				if i > 70:
					worst = maxf(worst, rad_to_deg(last[k].angle_to(q)))
				last[k] = q
		suite._check(f._rig != null and worst < MAX_FLIP, "%s: a support arm bone turns %.1f degrees at most in a frame" % [name, worst])
		f.queue_free()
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
