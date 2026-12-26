extends Node3D

## 30 people running in a ring, then four fallen as ragdolls: frame time, draw calls and primitives over 300 frames as `BENCH` lines, then `BENCH DONE`. Main scene of a scratch web export (docs/people.md, "What a crowd costs").
## Args after `--`: `--batch 0|1` (default 0) steps the crowd through [GSHumanoidFigureBatch]; `BENCH` lines say which; `--whole 0` keeps settled figures on the staged passes. A headless run quits after `BENCH DONE`.
## `--split 1` times the figure's animate stages per figure step (`BENCH_SPLIT`) and each sub-step alone on one near runner (`BENCH_FINE`).

var _people: Array[GSHumanoidFigure] = []
var _batch := false
var _camera: Camera3D
var _root: Node3D
var _split := false
## Microseconds over a measure: open, restore, upper, lower, close (drawn steps), drawn count, skipped count, skipped open.
var _split_us := PackedInt64Array()


func _ready() -> void:
	GSLog.set_level(GSLog.Level.ERROR)
	_batch = _arg("batch", 0) == 1
	_split = _arg("split", 0) == 1
	GSHumanoidNativeSteps.whole = _arg("whole", 1) == 1
	_split_us.resize(13)
	_root = self
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("9aa3ad")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.75, 0.8)
	env.environment.ambient_light_energy = 0.6
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(120, 120)
	floor.mesh = plane
	add_child(floor)
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(120, 1, 120)
	shape.shape = box
	shape.position = Vector3(0, -0.5, 0)
	body.add_child(shape)
	add_child(body)
	_camera = Camera3D.new()
	_camera.fov = 70
	add_child(_camera)
	_camera.position = Vector3(0, 1.7, 4)
	_camera.look_at(Vector3(0, 1.0, -12))
	_camera.current = true
	for i in 30:
		var f := GSHumanoidFigure.new()
		add_child(f)
		f.build(GSHumanoidLook.stock(i * 31 + 7), 1.8)
		var ring := 6.0 + float(i % 5) * 6.0
		var angle := float(i) * 0.6
		f.position = Vector3(sin(angle) * ring * 0.6, 0, -ring)
		f.set_hold(GSHumanoidFigure.Hold.GUN)
		_people.append(f)
	_run()


func _arg(name: String, fallback: int) -> int:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--" + name)
	return int(args[at + 1]) if at >= 0 and at + 1 < args.size() else fallback


## One frame's figures: one at a time, or all through [GSHumanoidFigureBatch] with `--batch 1`.
func _animate(speed: float, delta: float) -> void:
	if _split:
		for f in _people:
			if is_instance_valid(f) and f.visible:
				_animate_split(f, speed, delta)
		return
	if not _batch:
		for f in _people:
			if is_instance_valid(f) and f.visible:
				f.animate(speed, delta)
		return
	var live: Array[GSHumanoidFigure] = []
	for f in _people:
		if is_instance_valid(f) and f.visible:
			live.append(f)
	var speeds := PackedFloat64Array()
	speeds.resize(live.size())
	speeds.fill(speed)
	var deltas := PackedFloat64Array()
	deltas.resize(live.size())
	deltas.fill(delta)
	GSHumanoidFigureBatch.animate_all(live, speeds, deltas)


## [method GSHumanoidFigure.animate] with its stages timed into [member _split_us].
func _animate_split(f: GSHumanoidFigure, speed: float, delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	f._frame_tf_on = true
	if not _open_split(f, speed, delta):
		f._step_shut()
		_split_us[7] += Time.get_ticks_usec() - t0
		_split_us[6] += 1
		return
	var t1 := Time.get_ticks_usec()
	f._step_restore(null)
	var t2 := Time.get_ticks_usec()
	f._step_upper(null)
	var t3 := Time.get_ticks_usec()
	f._step_lower(null)
	var t4 := Time.get_ticks_usec()
	f._step_close()
	f._step_shut()
	var t5 := Time.get_ticks_usec()
	_split_us[0] += t1 - t0
	_split_us[1] += t2 - t1
	_split_us[2] += t3 - t2
	_split_us[3] += t4 - t3
	_split_us[4] += t5 - t4
	_split_us[5] += 1


## [method GSHumanoidFigure._step_open] as written there, its parts timed into [member _split_us] 8 to 12.
func _open_split(f: GSHumanoidFigure, speed: float, p_delta: float) -> bool:
	f._speed = speed
	f._st_speed = speed
	var t0 := Time.get_ticks_usec()
	if f._anim != null and f._skip_frame(p_delta):
		return false
	var t1 := Time.get_ticks_usec()
	var delta := p_delta + f._owed
	f._owed = 0.0
	f._st_delta = delta
	f._st_seen = GSHumanoidFrames.last_seen if f._anim != null else true
	f._st_far = GSHumanoidFrames.last_distance if f._anim != null else 0.0
	f._step_state(delta, speed)
	if f._anim == null:
		return false
	var t2 := Time.get_ticks_usec()
	f._st_facing = f.global_basis if f.is_inside_tree() else f.basis
	f.legs.update(f._st_facing, f._motion.get("velocity", Vector3.ZERO), delta)
	var t3 := Time.get_ticks_usec()
	f._st_wanted = f._clip_for(f.state, speed)
	if f.overlay != &"":
		f._overlay_time += delta * f._overlay_rate
		if f._overlay_stopping:
			f._stop_time += delta
	var t4 := Time.get_ticks_usec()
	f._st_up = f._skeleton_up()
	var t5 := Time.get_ticks_usec()
	_split_us[8] += t1 - t0
	_split_us[9] += t2 - t1
	_split_us[10] += t3 - t2
	_split_us[11] += t4 - t3
	_split_us[12] += t5 - t4
	return true


func _print_split(label: String) -> void:
	var drawn := maxf(float(_split_us[5]), 1.0)
	var skipped := maxf(float(_split_us[6]), 1.0)
	print("BENCH_SPLIT %s: drawn=%d skipped=%d | per drawn step us open=%.2f restore=%.2f upper=%.2f lower=%.2f close=%.2f | per skipped step us=%.2f" % [
		label, _split_us[5], _split_us[6], float(_split_us[0]) / drawn, float(_split_us[1]) / drawn, float(_split_us[2]) / drawn,
		float(_split_us[3]) / drawn, float(_split_us[4]) / drawn, float(_split_us[7]) / skipped])
	print("BENCH_SPLIT_OPEN %s: per drawn step us skip_frame=%.2f state=%.2f legs=%.2f clip_for=%.2f skel_up=%.2f" % [label,
		float(_split_us[8]) / drawn, float(_split_us[9]) / drawn, float(_split_us[10]) / drawn, float(_split_us[11]) / drawn,
		float(_split_us[12]) / drawn])
	_split_us.fill(0)


## Each animate sub-step alone, [param frames] times, on the nearest runner: an estimate of its share, not a pose.
func _fine(fig: GSHumanoidFigure, frames: int) -> void:
	const DT := 1.0 / 60.0
	for f in 30:
		fig.animate(5.0, DT)
	var steps: Array[Callable] = [
		func() -> void: GSHumanoidFrames.step_for_distance(fig, fig._mesh),
		func() -> void: fig._step_state(DT, 5.0),
		func() -> void: fig.legs.update(fig.global_basis, Vector3.ZERO, DT),
		func() -> void: fig._clip_for(fig.state, 5.0),
		func() -> void: fig._skeleton_up(),
		func() -> void: fig._step_restore(null),
		func() -> void: fig._play(fig._st_wanted[0], fig._st_wanted[1]),
		func() -> void: fig._stride_step(5.0, DT) if fig._clips != null and GSHumanoidNativeClips.steps() else fig._advance_clip(DT),
		func() -> void: fig._apply_overlays(),
		func() -> void: fig._aim_plan(),
		func() -> void: fig._carry_args(),
		func() -> void: fig._apply_upper(true, 0.0, fig._st_up, null),
		func() -> void: fig._apply_swim(DT),
		func() -> void: fig._floor_plan(true, DT),
		func() -> void: fig._lower_native(true, DT, 0.0, Vector3.UP, 1.0, -1.0, null),
		func() -> void: fig._step_close(),
		func() -> void: fig.animate(5.0, DT),
	]
	var names: Array[String] = ["step_for_distance", "state", "legs.update", "clip_for", "skel_up", "restore", "play", "advance", "overlays",
		"aim_plan", "carry_args", "apply_upper", "swim", "floor_plan", "lower_native", "close", "ANIMATE"]
	var out := PackedStringArray()
	for k in steps.size():
		fig._frame_tf_on = true
		var t := Time.get_ticks_usec()
		for f in frames:
			steps[k].call()
		out.append("%s=%.2f" % [names[k], float(Time.get_ticks_usec() - t) / frames])
	fig._step_shut()
	print("BENCH_FINE native_clips=%s strides=%s " % [GSHumanoidNativeClips.native, GSHumanoidNativeClips.steps()], " ".join(out))


func _measure(label: String, frames: int) -> String:
	var script_us := 0
	var draw := 0.0
	var prims := 0.0
	var worst := 0
	var start := Time.get_ticks_usec()
	var last := start
	for i in frames:
		var t0 := Time.get_ticks_usec()
		_animate(5.0, 1.0 / 60.0)
		script_us += Time.get_ticks_usec() - t0
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxi(worst, now - last)
		last = now
		draw += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var total_ms := float(Time.get_ticks_usec() - start) / 1000.0 / frames
	var line := "BENCH %s (batch=%s): %.1f ms a frame (worst %.1f), %.1f us script per person, %.0f draw calls, %.0f primitives, %s" % [
		label, _batch and GSHumanoidNativeLegs.batches(), total_ms, worst / 1000.0, float(script_us) / frames / _people.size(), draw / frames, prims / frames,
		RenderingServer.get_video_adapter_name()]
	print(line)
	if _split:
		_print_split(label)
	return line


func _run() -> void:
	for i in 60:
		await get_tree().process_frame
	var a := await _measure("30 people", 300)
	if _split:
		_fine(_people[0], 2000)
	# Four of the nearest fall as skeletal ragdolls (the zombie-zone horde case), and stay down.
	var reactions := GSPlayerDeathReactions.stock()
	for i in 4:
		var death := GSPlayerDeath.new()
		death.reaction = &"limp"
		death.roll_seed = 99 + i
		death.direction = Vector3(1, 0, 0)
		death.damage = 100.0
		var rules := GSPlayerRagdollRules.new()
		rules.collision_mask = 1
		var _doll := GSPlayerRagdoll.build(_people[i], self, rules, reactions.find(&"limp"), death)
	var b := await _measure("30 people, 4 ragdolls falling", 300)
	DisplayServer.window_set_title("DONE")
	print("BENCH DONE")
	if DisplayServer.get_name() == "headless":
		get_tree().quit()
