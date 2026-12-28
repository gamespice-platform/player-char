extends RefCounted

## The people suite's gun carry sections: a gun's own shove, an arm's roll through a clip change, a support arm on the gun's own
## node, running hops, and a figure posed in a batch against one posed alone. They need GameSpice Sim's library: without it a
## figure is not posed, so only the first check runs, and it fails outside CI.

const Motion := preload("people_native_motion.gd")
const Gripped := preload("people_support_grip_checks.gd")
const DELTA := 1.0 / 60.0
## The furthest a support arm bone may turn in a frame of a still pose when a finger ease starts or stops (degrees).
const MAX_FLIP := 10.0
## The furthest a bone of a batched figure may stand from the same figure posed alone.
const TOLERANCE := 1e-5

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a figure is posed by GameSpice Sim")
	var there := ClassDB.class_exists(&"GSSimCarryState") and ClassDB.class_exists(&"GSSimFigureRig") and ClassDB.class_exists(&"GSSimFigureBatch")
	suite._check(there or OS.has_environment("CI"), "GSSimCarryState, GSSimFigureRig and GSSimFigureBatch are loaded (%s)" % there)
	if not there:
		return
	suite._section("a gun's own shove")
	await _shove()
	suite._section("an arm holds its roll through a clip change")
	await _roll()
	suite._section("a support arm on the gun's own node keeps its roll")
	await _still_roll()
	suite._section("running hops stay in the air state")
	await _hops()
	suite._section("a batched figure is posed like one posed alone")
	await _batched()


## A shot of a gun told to shove hard ([method GSHumanoidCarryPose.set_kick]) moves the figure further than a plain one's, and
## both are drawn alike again once it has settled.
func _shove() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	var pair: Array[GSHumanoidFigure] = [Motion.figure(world), Motion.figure(world), Motion.figure(world)]
	pair[1].carry.set_kick(3.0, 4.0, 0.3)
	var plain := 0.0
	var hard := 0.0
	for i in 160:
		await suite.get_tree().process_frame
		if i == 60:
			pair[0].carry.fired()
			pair[1].carry.fired()
		for f in pair:
			f.carry.raised = true
			f.set_motion(Motion.motion(0))
		_batch(pair, 0.0)
		plain = maxf(plain, Motion.gap(pair[0].skeleton(), pair[2].skeleton()))
		hard = maxf(hard, Motion.gap(pair[1].skeleton(), pair[2].skeleton()))
	var left := Motion.gap(pair[0].skeleton(), pair[1].skeleton())
	suite._check(plain > 0.0 and hard > plain * 1.5, "a harder gun moves the arms %.3f, a plain one %.3f" % [hard, plain])
	suite._check(left < 0.001, "both settle to the same hold (%.5f apart)" % left)
	world.queue_free()
	await suite.get_tree().process_frame


## Drawn from its held-gun pose ([member GSHumanoidFigure.hold_arm_roll]), a carrying arm never rolls further in a frame
## than half as far as one solved from the clip's pose.
func _roll() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	var pair: Array[GSHumanoidFigure] = [Motion.figure(world, false), Motion.figure(world)]
	for f in pair:
		f.carry.set_class(&"sniper")
	var worst := PackedFloat64Array([0.0, 0.0])
	var last: Array[Quaternion] = []
	for i in Motion.FRAMES:
		await suite.get_tree().process_frame
		var at := 0
		for f in pair:
			f.set_motion(Motion.motion(i))
			f.animate(Motion.speed(i), DELTA)
			var side := pair.find(f)
			for bone: String in ["UpperArm.L", "UpperArm.R", "LowerArm.L", "LowerArm.R"]:
				var q := f.skeleton().get_bone_pose_rotation(f.skeleton().find_bone(bone))
				if i == 0:
					last.append(q)
				else:
					var turn := last[at].inverse() * q
					worst[side] = maxf(worst[side], absf(wrapf(2.0 * atan2(turn.y, turn.w), -PI, PI)))
					last[at] = q
				at += 1
	var held := rad_to_deg(worst[1])
	var posed := rad_to_deg(worst[0])
	suite._check(held < posed * 0.5, "worst arm roll in a frame %.1f degrees held, %.1f solved from the clip" % [held, posed])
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
			_batch([f], 0.0)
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


## Running hops with one tick on the floor between jumps: the figure may not leave the air state there (the run clip showed
## once a hop), and it lands once the floor is stayed on.
func _hops() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	var f := Motion.figure(world)
	var grounded := 0
	for i in 90:
		await suite.get_tree().process_frame
		var on_floor := i < 5 or i % 20 == 5 or i >= 60
		var vertical := 0.0 if on_floor else (3.0 if i % 20 < 14 else -3.0)
		f.set_motion({"on_floor": on_floor, "vertical": vertical, "speed": 5.0, "velocity": Vector3(0.0, vertical, -5.0)})
		f.animate(5.0, DELTA)
		if i >= 15 and i < 60:
			grounded += int(not f.state in [GSPlayerAnimState.JUMP, GSPlayerAnimState.FALL])
	var landed := f.state == GSPlayerAnimState.RUN
	suite._check(grounded == 0 and landed, "hops: %d ticks out of the air state, landed %s" % [grounded, landed])
	world.queue_free()
	await suite.get_tree().process_frame


## One figure posed alone and two in a batch through the shared motion; the clips step on the calling thread one frame and on
## four the next: the pose is the same.
func _batched() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	var alone := Motion.figure(world)
	var pair: Array[GSHumanoidFigure] = [Motion.figure(world), Motion.figure(world)]
	var was := GSHumanoidNativeClips.threads
	var worst := 0.0
	for i in Motion.FRAMES:
		await suite.get_tree().process_frame
		for f: GSHumanoidFigure in [alone] + pair:
			f.carry.raised = i >= 30 and i < 60
			f.carry.reloading = i >= 160 and i < 232
			f.carry.switching = i >= 234
			if i in [45, 120, 190]:
				f.carry.fired()
			f.set_motion(Motion.motion(i))
		alone.animate(Motion.speed(i), DELTA)
		GSHumanoidNativeClips.threads = 4 if i % 2 == 0 else 0
		_batch(pair, Motion.speed(i))
		for f in pair:
			worst = maxf(worst, Motion.gap(alone.skeleton(), f.skeleton()))
	GSHumanoidNativeClips.threads = was
	suite._check(worst <= TOLERANCE, "worst bone gap between batched and alone %s" % String.num_scientific(worst))
	world.queue_free()
	await suite.get_tree().process_frame


static func _batch(figures: Array[GSHumanoidFigure], speed: float) -> void:
	var speeds := PackedFloat64Array()
	var deltas := PackedFloat64Array()
	speeds.resize(figures.size())
	speeds.fill(speed)
	deltas.resize(figures.size())
	deltas.fill(DELTA)
	GSHumanoidFigureBatch.animate_all(figures, speeds, deltas)
