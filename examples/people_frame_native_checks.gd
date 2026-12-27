extends RefCounted

## The people suite's whole-frame section: rows of figures run one motion script through [method GSHumanoidFigureBatch.animate_all], one by the staged
## native passes, one with settled figures stepped whole ([GSHumanoidFigureFrame]). A third has them read and written back in GameSpice Sim too ([method GSHumanoidFigureFrame.crowd]) and must keep every plain variable of the second. The script goes in and out of the settled step: a jump, a wall run, a reload,
## a flinch, an action and a camera that looks away. Half the figures hold a gun the game gives a grip point on (a rifle or a pistol). Bone poses may differ by rounding only. No library passes and says so; [code]GS_SIM_REQUIRE_NATIVE=1[/code] (CI) fails instead.

const Motion := preload("people_native_motion.gd")
const DEPTHS: Array[float] = [-2.0, -9.0, -18.0, -35.0, -70.0, 6.0, 30.0]
const COUNTERS: Array[StringName] = [&"_frame", &"anim_step", &"clip", &"state", &"action", &"overlay", &"_landing", &"_on_floor_before", &"_sprint_clip"]
const NUMBERS: Array[StringName] = [&"crouch_amount", &"floor_lift", &"_flight_drop", &"_support_weight", &"_climb", &"_owed"]
const GRIP := Vector3(0.1, 1.35, 0.45)
const ROUNDING := 0.0001
## Variables that name a figure's own place in a list, never the same on two figures.
const OWN: Array[StringName] = [&"_skeleton_id", &"_step_slot", &"_tick_slot", &"_told_slot"]
const PLAIN_TYPES: Array[int] = [TYPE_BOOL, TYPE_INT, TYPE_FLOAT, TYPE_STRING_NAME, TYPE_VECTOR3, TYPE_VECTOR4, TYPE_BASIS]

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a settled figure stepped whole is posed as the staged passes pose it")
	var was := GSHumanoidNativeSteps.whole
	var crowded := GSHumanoidNativeSteps.crowded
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
	var crowd := _row(world)
	var strayed := {}
	var by_crowd := 0
	var crowd_gap := 0.0
	var plain := _plain(whole[0])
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
	var eased := 0
	for i in Motion.FRAMES * 2:
		await suite.get_tree().process_frame
		var n := i % Motion.FRAMES
		camera.rotation.y = sin(i * 0.02) * 2.0 if i >= Motion.FRAMES else 0.0
		speeds.fill(Motion.speed(n))
		var easing: Array[bool] = []
		for k in DEPTHS.size():
			easing.append(whole[k]._ease.left > 0.0)
			_script(staged[k], i, n, k)
			_script(whole[k], i, n, k)
			_script(crowd[k], i, n, k)
		GSHumanoidNativeSteps.whole = false
		GSHumanoidFigureBatch.animate_all(staged, speeds, deltas)
		GSHumanoidNativeSteps.whole = true
		GSHumanoidNativeSteps.crowded = false
		GSHumanoidFigureBatch.animate_all(whole, speeds, deltas)
		GSHumanoidNativeSteps.crowded = true
		GSHumanoidFigureFrame.stepped = 0
		GSHumanoidFigureBatch.animate_all(crowd, speeds, deltas)
		by_crowd += GSHumanoidFigureFrame.stepped
		for k in DEPTHS.size():
			stepped += int(whole[k]._frame_done)
			eased += int(whole[k]._frame_done and easing[k])
			if not _same_ease(staged[k], whole[k], crowd[k]):
				differ["ease left"] = int(differ.get("ease left", 0)) + 1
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
			crowd_gap = maxf(crowd_gap, Motion.gap(whole[k].skeleton(), crowd[k].skeleton()))
			_strays(plain, whole[k], crowd[k], i, strayed)
	GSHumanoidNativeSteps.whole = was
	GSHumanoidNativeSteps.crowded = crowded
	var joined := stepped > Motion.FRAMES * 2 and given > Motion.FRAMES
	suite._check((native and joined and differ.is_empty() and worst <= ROUNDING) or (not native and not required),
		"%d frames of %d figures: %d steps went whole (%d with a given grip), worst bone gap %.6f%s, what differed %s%s"
		% [Motion.FRAMES * 2, DEPTHS.size(), stepped, given, worst, first, differ, "" if native else "; native half skipped, no library"])
	_check_ease(native, required, eased)
	_check_crowd(native, required, by_crowd, stepped, crowd_gap, strayed)
	world.queue_free()
	await suite.get_tree().process_frame


func _check_ease(native: bool, required: bool, eased: int) -> void:
	var eases := native and GSHumanoidNativeSteps.eases()
	suite._check((eases and eased > 0) or (not eases and not required),
		"%d of those steps eased out of a clip cut natively%s" % [eased, "" if eases else "; skipped, no library"])


func _check_crowd(native: bool, required: bool, by_crowd: int, stepped: int, crowd_gap: float, strayed: Dictionary) -> void:
	var crowds := native and GSHumanoidNativeSteps.crowds()
	suite._check((crowds and by_crowd > stepped / 2 and strayed.is_empty() and crowd_gap == 0.0) or (not crowds and not required),
		"%d of those steps read and written back natively, worst bone gap %.6f, variables that strayed (first frame, figure) %s%s"
		% [by_crowd, crowd_gap, strayed, "" if crowds else "; skipped, no library"])


func _same_ease(staged: GSHumanoidFigure, whole: GSHumanoidFigure, crowd: GSHumanoidFigure) -> bool:
	return absf(staged._ease.left - whole._ease.left) <= ROUNDING and whole._ease.left == crowd._ease.left


## The plain script variables of a figure and of the parts a step writes, by part ("" the figure itself).
func _plain(f: GSHumanoidFigure) -> Dictionary:
	var out := {}
	for part: String in ["", "carry", "arms", "legs"]:
		var names: Array[StringName] = []
		var owner: Object = f if part == "" else f.get(part)
		for property in owner.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE != 0 and property.type in PLAIN_TYPES and not StringName(property.name) in OWN:
				names.append(property.name)
		out[part] = names
	return out


## Adds to [param strayed] each variable of [param plain] that [param b] does not hold exactly as [param a] does.
func _strays(plain: Dictionary, a: GSHumanoidFigure, b: GSHumanoidFigure, frame: int, strayed: Dictionary) -> void:
	for part: String in plain:
		var one: Object = a if part == "" else a.get(part)
		var two: Object = b if part == "" else b.get(part)
		for key: StringName in plain[part]:
			var was: Variant = one.get(key)
			var now: Variant = two.get(key)
			if was != now and not (str(was).contains("nan") and str(was) == str(now)) and not strayed.has(part + "." + key):
				strayed[part + "." + key] = [frame, a.name, was, now]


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
