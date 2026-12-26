extends RefCounted

## The people suite's whole-frame section: two rows of figures run one motion script through [method GSHumanoidFigureBatch.animate_all], one by the staged
## native passes, one with settled figures stepped whole ([GSHumanoidFigureFrame]). The script goes in and out of the settled step: a jump, a wall run, a reload,
## a flinch, an action and a camera that looks away. Half the figures hold a gun the game gives a grip point on (a rifle or a pistol). Bone poses may differ by rounding only. No library passes and says so; [code]GS_SIM_REQUIRE_NATIVE=1[/code] (CI) fails instead.

const Motion := preload("people_native_motion.gd")
const DEPTHS: Array[float] = [-2.0, -9.0, -18.0, -35.0, -70.0, 6.0, 30.0]
const COUNTERS: Array[StringName] = [&"_frame", &"anim_step", &"clip", &"state", &"action", &"overlay", &"_landing", &"_on_floor_before", &"_sprint_clip"]
const NUMBERS: Array[StringName] = [&"crouch_amount", &"floor_lift", &"_flight_drop", &"_support_weight", &"_climb", &"_owed"]
const GRIP := Vector3(0.1, 1.35, 0.45)
const ROUNDING := 0.0001

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a settled figure stepped whole is posed as the staged passes pose it")
	var was := GSHumanoidNativeSteps.whole
	GSHumanoidNativeSteps.whole = true
	var native := GSHumanoidNativeSteps.shared() != null and GSHumanoidNativeSteps.frames()
	var required := OS.get_environment("GS_SIM_REQUIRE_NATIVE") == "1"
	var world := Node3D.new()
	suite.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0.0, 1.6, 0.0)
	camera.make_current()
	var staged := _row(world)
	var whole := _row(world)
	var deltas := PackedFloat64Array()
	var speeds := PackedFloat64Array()
	deltas.resize(DEPTHS.size())
	speeds.resize(DEPTHS.size())
	deltas.fill(1.0 / 60.0)
	var differ := {}
	var worst := 0.0
	var first := ""
	var stepped := 0
	var given := 0
	for i in Motion.FRAMES * 2:
		await suite.get_tree().process_frame
		var n := i % Motion.FRAMES
		camera.rotation.y = sin(i * 0.02) * 2.0 if i >= Motion.FRAMES else 0.0
		speeds.fill(Motion.speed(n))
		for k in DEPTHS.size():
			_script(staged[k], i, n, k)
			_script(whole[k], i, n, k)
		GSHumanoidNativeSteps.whole = false
		GSHumanoidFigureBatch.animate_all(staged, speeds, deltas)
		GSHumanoidNativeSteps.whole = true
		GSHumanoidFigureBatch.animate_all(whole, speeds, deltas)
		for k in DEPTHS.size():
			stepped += int(whole[k]._frame_done)
			given += int(whole[k]._frame_done and whole[k].support_point.is_finite())
			for counter in COUNTERS:
				if staged[k].get(counter) != whole[k].get(counter):
					differ[counter] = int(differ.get(counter, 0)) + 1
			for number in NUMBERS:
				if absf(float(staged[k].get(number)) - float(whole[k].get(number))) > ROUNDING:
					differ[number] = int(differ.get(number, 0)) + 1
			var gap := Motion.gap(staged[k].skeleton(), whole[k].skeleton())
			if gap > ROUNDING and first == "":
				first = ", first at frame %d figure %d (%s, whole %s)" % [i, k, whole[k].clip, whole[k]._frame_done]
			worst = maxf(worst, gap)
	GSHumanoidNativeSteps.whole = was
	var joined := stepped > Motion.FRAMES * 2 and given > Motion.FRAMES
	suite._check((native and joined and differ.is_empty() and worst <= ROUNDING) or (not native and not required),
		"%d frames of %d figures: %d steps went whole (%d with a given grip), worst bone gap %.6f%s, what differed %s%s"
		% [Motion.FRAMES * 2, DEPTHS.size(), stepped, given, worst, first, differ, "" if native else "; native half skipped, no library"])
	world.queue_free()
	await suite.get_tree().process_frame


func _script(f: GSHumanoidFigure, i: int, n: int, k: int) -> void:
	var motion := Motion.motion(n)
	Motion.on_wall(motion, n, f.global_position)
	f.set_motion(motion)
	f.aim(sin(i * 0.03) * 0.6)
	f.rotation.y = sin(i * 0.013) * 1.5
	if k % 2 == 0:
		f.set_support_grip(f.global_transform * GRIP)
	f.carry.reloading = i >= 290 and i < 330
	f.carry.wall_pull = maxf(0.0, sin((i - 60) * 0.05) * 0.3) if (i >= 60 and i < 122) or (i >= 400 and i < 462) else 0.0
	f.carry.switching = i >= 180 and i < 184
	if i in [20, 45, 52, 140, 310, 350, 420]:
		f.flinch()
	if i == 262:
		f.play_action(&"wave", true)


func _row(world: Node3D) -> Array[GSHumanoidFigure]:
	var row: Array[GSHumanoidFigure] = []
	for k in DEPTHS.size():
		var f := Motion.figure(world)
		f.position = Vector3(0.0, 0.0, DEPTHS[k])
		f.carry.set_class(&"pistol" if k % 4 == 2 else &"rifle")
		row.append(f)
	return row
