extends RefCounted

## The people suite's native step section: two rows of figures at the same places, near to far and behind the camera, run one motion script through [method GSHumanoidFigureBatch.animate_all],
## one row counted in script, one by GameSpice Sim's [code]GSSimFigureSteps[/code] ([GSHumanoidNativeSteps]). Every counter must be equal each frame and every bone pose the same.
## With a library that keeps the figures' bones the native row's restore and lower go by slot, the other's by their own rows.
## With no library it says so and passes; [code]GS_SIM_REQUIRE_NATIVE=1[/code] (CI) fails instead.

const Motion := preload("people_native_motion.gd")
const DEPTHS: Array[float] = [-2.0, -9.0, -18.0, -35.0, -70.0, 6.0, 30.0]
const COUNTERS: Array[StringName] = [&"_frame", &"anim_step", &"_owed", &"_drawn", &"_step_distance", &"_step_seen",
	&"_detail", &"_grip_age", &"_grip_stale"]

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("native step counters pose the figures the script loop poses")
	var was := GSHumanoidNativeSteps.native
	GSHumanoidNativeSteps.native = true
	var native := GSHumanoidNativeSteps.shared() != null
	var required := OS.get_environment("GS_SIM_REQUIRE_NATIVE") == "1"
	var world := Node3D.new()
	suite.add_child(world)
	var camera := Camera3D.new()
	world.add_child(camera)
	camera.position = Vector3(0.0, 1.6, 0.0)
	camera.make_current()
	var by_script := _row(world)
	var by_native := _row(world)
	var deltas := PackedFloat64Array()
	var speeds := PackedFloat64Array()
	deltas.resize(DEPTHS.size())
	speeds.resize(DEPTHS.size())
	deltas.fill(1.0 / 60.0)
	var differ := {}
	var gaps := 0
	var skipped := 0
	for i in Motion.FRAMES:
		await suite.get_tree().process_frame
		camera.rotation.y = sin(i * 0.02) * 2.0
		speeds.fill(Motion.speed(i))
		for f: GSHumanoidFigure in by_script + by_native:
			f.set_motion(Motion.motion(i))
		GSHumanoidNativeSteps.native = false
		GSHumanoidFigureBatch.animate_all(by_script, speeds, deltas)
		GSHumanoidNativeSteps.native = true
		GSHumanoidFigureBatch.animate_all(by_native, speeds, deltas)
		for n in DEPTHS.size():
			for counter in COUNTERS:
				if by_script[n].get(counter) != by_native[n].get(counter):
					differ[counter] = int(differ.get(counter, 0)) + 1
			skipped += int(by_script[n]._owed > 0.0)
			gaps += int(Motion.gap(by_script[n].skeleton(), by_native[n].skeleton()) != 0.0)
	var joined := by_native.all(func(f: GSHumanoidFigure) -> bool: return f._step_slot >= 0 and f._step_bound == GSHumanoidNativeSteps.binds())
	GSHumanoidNativeSteps.native = was
	suite._check((native and joined and differ.is_empty() and gaps == 0 and skipped > 0) or (not native and not required),
		"%d frames of %d figures: counters that differed %s, %d poses differ, %d figure frames skipped%s"
		% [Motion.FRAMES, DEPTHS.size(), differ, gaps, skipped, "" if native else "; native half skipped, no library"])
	world.queue_free()
	await suite.get_tree().process_frame


func _row(world: Node3D) -> Array[GSHumanoidFigure]:
	var row: Array[GSHumanoidFigure] = []
	for depth in DEPTHS:
		var f := Motion.figure(world)
		f.position = Vector3(0.0, 0.0, depth)
		row.append(f)
	return row
