extends RefCounted

## The people suite's native-carry sections: a figure whose gun carry GameSpice Sim steps is drawn as the scripted one, one at
## a time and batched, and a game's own script still takes effect with native on. It fails without the native class outside CI.

const Motion := preload("people_native_motion.gd")
const DELTA := 1.0 / 60.0

var suite: Node


class OwnCarry extends GSHumanoidCarryPose:
	var steps := 0

	func step(delta: float, active: bool) -> void:
		steps += 1
		super(delta, active)


class OwnFigure extends GSHumanoidFigure:
	var asked := 0
	## The first drawn step's second ease, which jumps to the held stance.
	var seeds := 0

	func _ease_stance(delta: float) -> void:
		if is_finite(delta):
			asked += 1
		else:
			seeds += 1
		super(delta)


class OwnBones extends GSHumanoidLegs:
	func holds(up: Vector3) -> bool:
		return super(up)


class OwnTurn extends GSHumanoidLegs:
	var turns := 0

	func update(facing: Basis, velocity: Vector3, dt: float) -> void:
		turns += 1
		super(facing, velocity, dt)


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("native gun carry steps what the script steps")
	var there := GSHumanoidNativeCarry.available()
	suite._check(there or OS.has_environment("CI"), "GSSimCarryState and GSSimFigureBatch.mind_carry are loaded (library %s)" % there)
	await _pair(false, there)
	await _pair(true, there)
	if there:
		suite._section("a gun's own shove")
		await _shove()
		suite._section("an arm holds its roll through a clip change")
		await _roll()
	suite._section("a game's own figure scripts take effect with native on")
	await _overrides()


func _pair(batched: bool, there: bool) -> void:
	var was := GSHumanoidNativeCarry.native
	var world := Node3D.new()
	suite.add_child(world)
	var pair: Array[GSHumanoidFigure] = []
	for native: bool in [false, true]:
		GSHumanoidNativeCarry.native = native
		pair.append(Motion.figure(world))
	GSHumanoidNativeCarry.native = was
	var sides := pair[0].carry._state == null and (pair[1].carry._state != null) == there
	var gaps := 0
	var eases := 0
	for i in Motion.FRAMES * 2:
		await suite.get_tree().process_frame
		var frame := i % Motion.FRAMES
		for f in pair:
			_events(f.carry, i)
			f.set_motion(Motion.motion(frame))
			if not batched:
				f.animate(Motion.speed(frame), DELTA)
		if batched:
			_batch(pair, Motion.speed(frame))
		gaps += int(Motion.gap(pair[0].skeleton(), pair[1].skeleton()) != 0.0)
		eases += int(_eases(pair[0].carry) != _eases(pair[1].carry))
	suite._check(sides and gaps == 0 and eases == 0, "%s: %d frames: %d poses and %d eases differ"
			% ["batched" if batched else "one at a time", Motion.FRAMES * 2, gaps, eases])
	world.queue_free()
	await suite.get_tree().process_frame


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


static func _batch(figures: Array[GSHumanoidFigure], speed: float) -> void:
	var speeds := PackedFloat64Array()
	var deltas := PackedFloat64Array()
	speeds.resize(figures.size())
	speeds.fill(speed)
	deltas.resize(figures.size())
	deltas.fill(DELTA)
	GSHumanoidFigureBatch.animate_all(figures, speeds, deltas)


static func _eases(c: GSHumanoidCarryPose) -> PackedFloat64Array:
	return PackedFloat64Array([c.weight, c.aim, c.reload, c.swap])


static func _events(c: GSHumanoidCarryPose, i: int) -> void:
	c.raised = i % 160 >= 40 and i % 160 < 90
	c.reloading = i % 200 >= 100 and i % 200 < 170
	c.switching = i % 130 >= 115
	if i % 37 == 0:
		c.fired()
	match i:
		210:
			c.reload = 0.5
		300:
			c.set_class(&"pistol")
		380:
			c.resume()


## One batch of figures each with one of a game's scripts: each runs, and only its own part leaves native.
func _overrides() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	var own := OwnFigure.new()
	world.add_child(own)
	own.build(GSHumanoidLook.stock(21), 1.8)
	own.set_hold(GSHumanoidFigure.Hold.GUN)
	var figures: Array[GSHumanoidFigure] = [Motion.figure(world), Motion.figure(world), Motion.figure(world), own]
	var carry := OwnCarry.new()
	figures[0].carry = carry
	figures[1].legs = OwnBones.new()
	var turn := OwnTurn.new()
	figures[2].legs = turn
	for i in 10:
		await suite.get_tree().process_frame
		for f in figures:
			f.set_motion(Motion.motion(40))
		_batch(figures, 2.2)
	suite._check(carry.scripted and carry._state == null and carry.steps == 10, "an overridden carry step ran %d of 10 frames" % carry.steps)
	suite._check(own._mind == null and own.asked == 10 and own.seeds == 1,
			"an overridden stance ease ran %d of 10 frames, and %d of 1 to seed the first" % [own.asked, own.seeds])
	suite._check(figures[1].legs._n == null, "an overridden foot hold poses that figure's legs in script")
	suite._check(figures[2]._mind == null and turn.turns == 10, "an overridden leg turn ran %d of 10 frames" % turn.turns)
	world.queue_free()
	await suite.get_tree().process_frame
