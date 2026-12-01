extends Node3D

## One first-person view-arms node holding a two-hand grip on a swaying weapon, ticked with a fixed delta. Prints `VIEW_ARMS_BENCH us_per_tick=` (median of rounds)
## and `VIEW_ARMS_DIGEST` (a hash of every bone pose every tick) to prove a change leaves the pose identical. Args after `--`: --frames N --rounds N --native 0|1 (the reach in GameSpice Sim when loaded, default 1; the digest must not change) --at_eye 0|1
## --ab 1 alternates rounds between the native and the script reach on the one node and prints both medians (`VIEW_ARMS_AB`).

const DT := 1.0 / 60.0


func _ready() -> void:
	GSLog.set_level(GSLog.Level.ERROR)
	var frames := _arg("frames", 600)
	var rounds := _arg("rounds", 5)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0, 1.7, 0)
	camera.current = true
	var arms := GSPlayerViewArms.new()
	arms.native_reach = _arg("native", 1) == 1
	add_child(arms)
	var weapon := Node3D.new()
	add_child(weapon)
	arms.build(GSHumanoidLook.stock(3), 1.8)
	arms.set_held(GSViewGrip.two_hand(weapon, Vector3(0.0, -0.08, 0.1), Vector3(-0.03, -0.07, -0.1)))
	# --at_eye 0 steps the figure through the camera distance test as any other figure: the digest must not change.
	(arms.arms() as GSHumanoidFigure).at_eye = _arg("at_eye", 1) == 1
	var skeleton := (arms.arms() as GSHumanoidFigure).skeleton()
	var times: Array[float] = []
	if _arg("parts", 0) == 1:
		var fig := arms.arms() as GSHumanoidFigure
		var tt := [0, 0, 0, 0, 0]
		for f in frames:
			var t := Time.get_ticks_usec()
			fig._frame_tf_on = true
			var ok: bool = fig._step_open(0.0, DT)
			var t1 := Time.get_ticks_usec()
			fig._step_restore(null)
			var t2 := Time.get_ticks_usec()
			fig._step_upper(null)
			var t3 := Time.get_ticks_usec()
			fig._step_lower(null)
			var t4 := Time.get_ticks_usec()
			fig._step_close()
			fig._step_shut()
			var t5 := Time.get_ticks_usec()
			tt[0] += t1 - t; tt[1] += t2 - t1; tt[2] += t3 - t2; tt[3] += t4 - t3; tt[4] += t5 - t4
		print("VIEW_ARMS_PART open/restore/upper/lower/close us=", tt.map(func(x): return x / frames))
	var digest := 0
	var ab := _arg("ab", 0) == 1
	var both: Array[Array] = [[], []]
	var reacher: Object = null
	for r in rounds:
		if ab and r == 1:
			reacher = arms._reacher
		if ab and r >= 1:
			arms._reacher = reacher if r % 2 == 1 else null
		var spent := 0
		for f in frames:
			weapon.position = Vector3(0.08 + 0.02 * sin(f * 0.05), -0.2 + 0.01 * cos(f * 0.07), -0.4)
			var t0 := Time.get_ticks_usec()
			arms.tick(3.0 if f % 200 < 100 else 0.0, DT)
			spent += Time.get_ticks_usec() - t0
			if r == 0:
				for i in skeleton.get_bone_count():
					digest = hash([digest, skeleton.get_bone_pose(i)])
			await get_tree().process_frame
		times.append(float(spent) / frames)
		if ab and r >= 1:
			both[r % 2].append(float(spent) / frames)
	times.sort()
	if ab:
		for list in both:
			list.sort()
		print("VIEW_ARMS_AB native=%.1f script=%.1f" % [both[1][both[1].size() / 2], both[0][both[0].size() / 2]])
	print("VIEW_ARMS_BENCH us_per_tick=%.1f" % times[times.size() / 2])
	print("VIEW_ARMS_DIGEST %d native_reach=%s" % [digest, arms.native_reach and ClassDB.class_has_method(&"GSSimViewArms", &"reach_arm")])
	get_tree().quit()


func _arg(name: String, default: int) -> int:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--" + name)
	return int(args[i + 1]) if i >= 0 and i + 1 < args.size() else default
