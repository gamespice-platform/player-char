extends Node3D

## One view-arms node holding a two-hand grip on a swaying weapon, fixed delta. Prints `VIEW_ARMS_BENCH us_per_tick=` (median) and `VIEW_ARMS_DIGEST` (hash of every bone pose).
## Args after `--`: --frames N --rounds N --at_eye 0|1 (digest must not change) --ab 3 (set_held once vs re-applying the mode each tick, `VIEW_ARMS_AB_HELD`) --await 0 (no frame wait: reads low)
## --held_each 1 (set_held before every tick, as GSHeldViewArms.present does; digest must not change) --need_native 1 (exit 1 without GameSpice Sim's reach) --build 1 (time each build step).

const DT := 1.0 / 60.0


func _ready() -> void:
	GSLog.set_level(GSLog.Level.ERROR)
	var frames := _arg("frames", 600)
	var rounds := _arg("rounds", 5)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 1.7, 0)
	camera.current = true
	if _arg("build", 0) == 1:
		await _build_stages(camera)
		get_tree().quit()
		return
	var arms := GSPlayerViewArms.new()
	if not _natives_ok():
		get_tree().quit(1)
		return
	add_child(arms)
	var weapon := Node3D.new()
	add_child(weapon)
	arms.build(GSHumanoidLook.stock(3), 1.8)
	var grip := GSViewGrip.two_hand(weapon, Vector3(0.0, -0.08, 0.1), Vector3(-0.03, -0.07, -0.1))
	arms.set_held(grip)
	var held_each := _arg("held_each", 0) == 1
	# --at_eye 0 steps the figure through the camera distance test as any other figure: the digest must not change.
	(arms.arms() as GSHumanoidFigure).at_eye = _arg("at_eye", 1) == 1
	var skeleton := (arms.arms() as GSHumanoidFigure).skeleton()
	var times: Array[float] = []
	var digest := 0
	var ab_held := _arg("ab", 0) == 3
	var both: Array[Array] = [[], []]
	for r in rounds:
		var spent := 0
		for f in frames:
			weapon.position = Vector3(0.08 + 0.02 * sin(f * 0.05), -0.2 + 0.01 * cos(f * 0.07), -0.4)
			var t0 := Time.get_ticks_usec()
			if ab_held and r % 2 == 0:
				arms._apply_mode()
			elif held_each or ab_held:
				arms.set_held(grip)
			arms.tick(3.0 if f % 200 < 100 else 0.0, DT)
			spent += Time.get_ticks_usec() - t0
			if r == 0:
				for i in skeleton.get_bone_count():
					digest = hash([digest, skeleton.get_bone_pose(i)])
			if _arg("await", 1) == 1:
				await get_tree().process_frame
		times.append(float(spent) / frames)
		if ab_held and r >= 1:
			both[r % 2].append(float(spent) / frames)
			print("VIEW_ARMS_ROUND %d %s %.1f" % [r, "once" if r % 2 == 1 else "reapply", float(spent) / frames])
	times.sort()
	if ab_held:
		for list in both:
			list.sort()
		print("VIEW_ARMS_AB_HELD once=%.1f reapply=%.1f" % [both[1][both[1].size() / 2], both[0][both[0].size() / 2]])
	print("VIEW_ARMS_BENCH us_per_tick=%.1f" % times[times.size() / 2])
	print("VIEW_ARMS_DIGEST %d" % digest)
	get_tree().quit()


## Prints whether GameSpice Sim's reach is loaded; false when --need_native 1 asks for it and it is not.
func _natives_ok() -> bool:
	var reach_on := ClassDB.class_has_method(&"GSSimViewArms", &"reach_pass")
	print("VIEW_ARMS_NATIVE reach_pass=%s" % reach_on)
	if _arg("need_native", 0) == 1 and not reach_on:
		push_error("view_arms_bench: --need_native 1 but GameSpice Sim's reach_pass did not load (link addons/gs_sim to a build that has it)")
		return false
	return true


## --build 1: the cost of each build_step of a first build (cold: nothing cached), then of a second rig of the same body (warm), in ms.
## Prints `VIEW_ARMS_BUILD` rows: pass, begin, then one ms per stage; the longest stage is what a host's frame stalls on.
func _build_stages(_camera: Camera3D) -> void:
	for pass_index in 3:
		var arms := GSPlayerViewArms.new()
		add_child(arms)
		var t0 := Time.get_ticks_usec()
		arms.build_begin(GSHumanoidLook.stock(3), 1.8)
		var row: Array[String] = ["pass=%d" % pass_index, "begin=%.1f" % ((Time.get_ticks_usec() - t0) / 1000.0)]
		var done := false
		while not done:
			var t := Time.get_ticks_usec()
			done = arms.build_step()
			row.append("%.1f" % ((Time.get_ticks_usec() - t) / 1000.0))
			await get_tree().process_frame
		print("VIEW_ARMS_BUILD ", " ".join(row))
		arms.queue_free()
		await get_tree().process_frame


func _arg(name: String, default: int) -> int:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--" + name)
	return int(args[i + 1]) if i >= 0 and i + 1 < args.size() else default
