extends RefCounted

## The people suite's native legs section: two figures of one look run one motion script, one posing legs and capping limb turn in script, one in GameSpice Sim's [code]GSSimLegs[/code] and [code]GSSimTurnLimit[/code] ([GSHumanoidNativeLegs]); bone poses compared each frame
## (within [constant TOLERANCE]), then cost per [method GSHumanoidFigure.animate]. With no library it says the native half was skipped and passes; [code]GS_SIM_REQUIRE_NATIVE=1[/code] (CI) fails instead. A third figure makes one native call per step
## ([member GSHumanoidNativeLegs.fused] off) and two more are stepped together through [GSHumanoidFigureBatch]; all must pose to the bit like the fused one. Then a game's own legs: six checks.

const Motion := preload("people_native_motion.gd")
## The native kernels do the script's f32 vector maths in its order; a float step of slack keeps a
## compiler's fused multiply-add from failing the suite.
const TOLERANCE := 1e-5

var suite: Node


class OwnLegs extends GSHumanoidLegs:
	var asked := 0

	func feet_on_legs(skeleton: Skeleton3D) -> void:
		asked += 1
		super(skeleton)


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("native legs and turn limit pose a figure like the scripts")
	var native := GSHumanoidNativeLegs.available()
	var required := OS.get_environment("GS_SIM_REQUIRE_NATIVE") == "1"
	if not native:
		suite._line("  gs-sim's figure module is not loaded: the native half is skipped")
	var world := Node3D.new()
	suite.add_child(world)
	var was := GSHumanoidNativeLegs.native
	GSHumanoidNativeLegs.native = false
	var by_script := Motion.figure(world, false)  # The scripts solve an arm from the clip's pose.
	GSHumanoidNativeLegs.native = true
	var by_native := Motion.figure(world, false)
	var by_steps := Motion.figure(world, false)
	var batched: Array[GSHumanoidFigure] = [Motion.figure(world, false), Motion.figure(world, false)]
	GSHumanoidNativeLegs.native = was
	var on_native: bool = by_native.legs._n != null and by_native._turn_limit._n != null
	var worst := 0.0
	var differ := 0
	var legs_posed := 0
	var held := 0
	var limited := 0
	var walled := 0
	var carried := 0
	var supported := 0
	var split := 0.0
	var apart := 0.0
	var where := ""
	# A sniper, chosen by the game: the carry gives the other hand the foregrip, and its shots work the bolt.
	for f: GSHumanoidFigure in [by_script, by_native, by_steps] + batched:
		f.carry.set_class(&"sniper")
		f.stand_step_distance = 0.0  # The standing planter is native only.
	for i in Motion.FRAMES:
		var motion := Motion.motion(i)
		for f: GSHumanoidFigure in [by_script, by_native, by_steps] + batched:
			GSHumanoidNativeLegs.fused = f != by_steps
			_carry_script(f.carry, i)
			f.position += (motion["velocity"] as Vector3) / 60.0
			Motion.on_wall(motion, i, f.position)
			f.aim(sin(i * 0.07) * 0.5)
			f.set_motion(motion)
			if not batched.has(f):
				f.animate(Motion.speed(i), 1.0 / 60.0)
		GSHumanoidNativeLegs.fused = true
		apart = maxf(apart, _batch_gap(by_native, batched, Motion.speed(i)))
		split = maxf(split, Motion.gap(by_native.skeleton(), by_steps.skeleton()))
		var d := _pair_gap(by_script, by_native)
		if by_script.carry.support_grip.is_finite() or by_native.carry.support_grip.is_finite():
			supported += 1
		if by_script.carry.weight > 0.001:
			carried += 1
		worst = maxf(worst, d)
		if d > TOLERANCE:
			differ += 1
			where = _first_gap(i, by_script, by_native) if where == "" else where
		if not by_script.legs._saved.is_empty():
			legs_posed += 1
		if by_script.legs.holding():
			held += 1
		if by_script._turn_limit.turned() or by_script._stride_limit.turned():
			limited += 1
		if by_script.legs.wall_weight > 0.0:
			walled += 1
	suite._check((native and on_native and differ == 0 and legs_posed > Motion.FRAMES / 4 and held > 0 and walled > 0
		and carried > Motion.FRAMES / 2 and supported > 0 and (by_native._carry_n != null) == GSHumanoidNativeLegs.carries())
		or (not native and not required),
		"%d frames of stand, walk, sprint, crouch, jump and wall run, aiming, firing and reloading a carried sniper, match the scripts: worst bone gap %s (%d frames over %s; legs posed %d, feet held %d, limbs held back %d, on a wall %d, gun carried %d, foregrip held %d, carry native %s)%s%s"
		% [Motion.FRAMES, String.num_scientific(worst), differ, String.num_scientific(TOLERANCE), legs_posed, held, limited, walled,
			carried, supported, by_native._carry_n != null, where,
			"" if native else "; skipped, no library"])
	suite._check(by_script.legs._n == null and by_script._turn_limit._n == null and by_script._pose_n == null and by_script._carry_n == null,
		"native off keeps the scripts posing the legs, aim and support hand")
	var script_us := Motion.cost(by_script)
	var native_us := Motion.cost(by_native) if on_native else 0.0
	suite._line("  per figure: animate with script legs %.2f us, native legs %.2f us" % [script_us, native_us])
	suite._check(not native or on_native, "native on gives a figure GameSpice Sim's legs and turn limits")
	_check_split(native, split, apart)
	_check_own()
	world.queue_free()
	await suite.get_tree().process_frame


## A game's [GSHumanoidLegs] with its own [method GSHumanoidLegs.feet_on_legs] is asked with native on.
func _check_own() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	var figure := Motion.figure(world)
	var own := OwnLegs.new()
	figure.legs = own
	for i in 10:
		figure.set_motion(Motion.motion(i))
		figure.animate(Motion.speed(i), 1.0 / 60.0)
	suite._check(own.asked > 0, "a game's own feet_on_legs runs with native on (%d calls)" % own.asked)
	world.queue_free()
	_check_followed()


## Followed legs ([member GSHumanoidFigure.limb_turn_accel]) pose the same alone and in a batch, and unlike the capped ones.
func _check_followed() -> void:
	if not Motion.follows():
		suite._line("  gs-sim does not follow the legs (level 224): skipped")
		return
	var world := Node3D.new()
	suite.add_child(world)
	var alone := Motion.figure(world, false, true)
	var capped := Motion.figure(world, false)
	var batched: Array[GSHumanoidFigure] = [Motion.figure(world, false, true), Motion.figure(world, false, true)]
	var last := {}
	var apart := 0.0
	var differ := 0.0
	var jerk := [0.0, 0.0]
	for i in Motion.FRAMES:
		for f: GSHumanoidFigure in [alone, capped] + batched:
			var motion := Motion.motion(i)
			f.position += (motion["velocity"] as Vector3) / 60.0
			f.set_motion(motion)
			if not batched.has(f):
				f.animate(Motion.speed(i), 1.0 / 60.0)
		apart = maxf(apart, _batch_gap(alone, batched, Motion.speed(i)))
		differ = maxf(differ, Motion.gap(alone.skeleton(), capped.skeleton()))
		for k in 2:
			var sk: Skeleton3D = [alone, capped][k].skeleton()
			for bone: String in GSHumanoidTurnLimit.LEG_BONES:
				var b := sk.find_bone(bone)
				var q := sk.get_bone_pose_rotation(b)
				var key := "%d%s" % [k, bone]
				if last.has(key):
					jerk[k] = maxf(jerk[k], rad_to_deg((last[key] as Quaternion).angle_to(q)))
				last[key] = q
	suite._check(apart == 0.0 and differ > 0.001, "followed legs pose alike alone and in a batch (gap %s) and unlike the capped ones (%.3f)"
		% [String.num_scientific(apart), differ])
	suite._line("  most a leg bone turns in a frame: followed %.1f degrees, capped %.1f" % [jerk[0], jerk[1]])
	world.queue_free()


func _check_split(native: bool, split: float, apart: float) -> void:
	suite._check(split == 0.0 or not native, "one native call per step poses like the fused calls (restore %s, wall and stride %s, upper body %s, legs below %s): gap %s"
		% [GSHumanoidNativeLegs.restores(), GSHumanoidNativeLegs.fuses(), GSHumanoidNativeLegs.chains(), GSHumanoidNativeLegs.lowers(),
			String.num_scientific(split)])
	suite._check(apart == 0.0,
		"two figures stepped together through GSHumanoidFigureBatch (one native call a step for both: %s) pose like one stepped alone: gap %s"
		% [GSHumanoidNativeLegs.batches(), String.num_scientific(apart)])


## How far apart two figures are drawn: the worst bone, or the support grip (INF when only one holds it).
static func _pair_gap(a: GSHumanoidFigure, b: GSHumanoidFigure) -> float:
	var d := Motion.gap(a.skeleton(), b.skeleton())
	var grip_a := a.carry.support_grip
	var grip_b := b.carry.support_grip
	if grip_a.is_finite() or grip_b.is_finite():
		var g := (grip_a - grip_b).abs()
		d = maxf(d, maxf(g.x, maxf(g.y, g.z)) if grip_a.is_finite() and grip_b.is_finite() else INF)
	return d


## Where two figures first part, for the failure line: the frame, the bone, and what the library supports.
static func _first_gap(i: int, a: GSHumanoidFigure, b: GSHumanoidFigure) -> String:
	return "; first at frame %d, %s (library frees legs %s, air stride %s)" % [i, _worst_bone(a.skeleton(), b.skeleton()),
		GSHumanoidNativeLegs.frees_legs(), GSHumanoidNativeLegs.frees_air_stride()]


## The bone two skeletons pose furthest apart, by name, and how far (or the support grip, when the bones agree).
static func _worst_bone(a: Skeleton3D, b: Skeleton3D) -> String:
	var worst := 0.0
	var named := "the support grip"
	for i in a.get_bone_count():
		var d := maxf(a.get_bone_pose_rotation(i).angle_to(b.get_bone_pose_rotation(i)),
			a.get_bone_pose_position(i).distance_to(b.get_bone_pose_position(i)))
		if d > worst:
			worst = d
			named = "%s by %.3f" % [a.get_bone_name(i), d]
	return named


static var _rounds := 0


## Steps [param batched] together at [param speed], then the worst bone gap between [param alone] and each, or INF when a
## support grip differs.
static func _batch_gap(alone: GSHumanoidFigure, batched: Array[GSHumanoidFigure], speed: float) -> float:
	# The clips step on the calling thread one frame and on four the next: the pose is the same.
	_rounds += 1
	var was := GSHumanoidNativeClips.threads
	GSHumanoidNativeClips.threads = 4 if _rounds % 2 == 0 else 0
	GSHumanoidFigureBatch.animate_all(batched, PackedFloat64Array([speed, speed]), PackedFloat64Array([1.0 / 60.0, 1.0 / 60.0]))
	GSHumanoidNativeClips.threads = was
	var worst := 0.0
	for f in batched:
		worst = maxf(worst, Motion.gap(alone.skeleton(), f.skeleton()))
		var a := alone.carry.support_grip
		var b := f.carry.support_grip
		if a != b and (a.is_finite() or b.is_finite()):
			worst = INF
	return worst


## The game's side of the carry on frame [param i]: raised a while, shots (the kick and the bolt), a whole reload
## path over the wall run and a weapon change at the end.
static func _carry_script(carry: GSHumanoidCarryPose, i: int) -> void:
	carry.raised = i >= 30 and i < 60
	if i == 45 or i == 120 or i == 190:
		carry.fired()
	carry.reloading = i >= 160 and i < 232
	carry.switching = i >= 234
