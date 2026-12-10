extends Node3D

## One first-person view-arms node holding a two-hand grip on a swaying weapon, ticked with a fixed delta. Prints `VIEW_ARMS_BENCH us_per_tick=` (median of rounds)
## and `VIEW_ARMS_DIGEST` (a hash of every bone pose every tick) to prove a change leaves the pose identical. Args after `--`: --frames N --rounds N --native 0|1 (the reach in GameSpice Sim when loaded, default 1; the digest must not change) --at_eye 0|1
## --ab 1 alternates rounds between the native and the script reach on the one node and prints both medians (`VIEW_ARMS_AB`);
## --ab 2 alternates the stride tables read natively and in script ([member GSHumanoidNativeClips.strides]). --strides 0|1 sets it (default 1; the digest must not change).
## --parts 1|2|3 profiles: 1 times the figure's animate steps, 2 their sub-steps and the arms' own steps, 3 runs the timed rounds through a staged copy of tick
## (`VIEW_ARMS_STAGES`, `VIEW_ARMS_UPPER`). --await 0 skips the frame wait, which keeps the per-frame caches warm and so reads low; profile with the default 1.
## --held_each 1 hands the grip over with set_held before every tick, as GSHeldViewArms.present does in a game (timed; the digest must not change).
## Prints `VIEW_ARMS_NATIVE` (which GameSpice Sim kernels loaded); --need_native 1 exits 1 without reach_arm and the stride kernels, so a
## number is never read off the script fallback by mistake (a released gs-sim without reach_arm runs the script reach).
## --ab 3 alternates rounds between that hand-over and re-applying the mode each tick (what set_held cost before it skipped the same grip) and prints both (`VIEW_ARMS_AB_HELD`).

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
	arms.native_reach = _arg("native", 1) == 1
	GSHumanoidNativeClips.strides = _arg("strides", 1) == 1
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
	if _arg("parts", 0) == 1:
		_parts(arms.arms() as GSHumanoidFigure, frames)
	if _arg("parts", 0) == 2:
		_fine(arms.arms() as GSHumanoidFigure, frames)
		_fine_arms(arms, frames)
	var digest := 0
	var ab := _arg("ab", 0) == 1
	var ab_strides := _arg("ab", 0) == 2
	var ab_held := _arg("ab", 0) == 3
	var both: Array[Array] = [[], []]
	var reacher: Object = null
	var staged := _arg("parts", 0) == 3
	var stage_us := PackedInt64Array(); stage_us.resize(16)
	for r in rounds:
		if ab and r == 1:
			reacher = arms._reacher
		if ab and r >= 1:
			arms._reacher = reacher if r % 2 == 1 else null
		if ab_strides and r >= 1:
			GSHumanoidNativeClips.strides = r % 2 == 1
		var spent := 0
		for f in frames:
			weapon.position = Vector3(0.08 + 0.02 * sin(f * 0.05), -0.2 + 0.01 * cos(f * 0.07), -0.4)
			var t0 := Time.get_ticks_usec()
			if ab_held and r % 2 == 0:
				arms._apply_mode()
			elif held_each or ab_held:
				arms.set_held(grip)
			if staged:
				_staged_tick(arms, 3.0 if f % 200 < 100 else 0.0, stage_us)
			else:
				arms.tick(3.0 if f % 200 < 100 else 0.0, DT)
			spent += Time.get_ticks_usec() - t0
			if r == 0:
				for i in skeleton.get_bone_count():
					digest = hash([digest, skeleton.get_bone_pose(i)])
			if _arg("await", 1) == 1:
				await get_tree().process_frame
		times.append(float(spent) / frames)
		if (ab or ab_strides or ab_held) and r >= 1:
			both[r % 2].append(float(spent) / frames)
			print("VIEW_ARMS_ROUND %d %s %.1f" % [r, ("once" if ab_held else "native") if r % 2 == 1 else ("reapply" if ab_held else "script"), float(spent) / frames])
	times.sort()
	if ab or ab_strides or ab_held:
		_print_ab(both, "_HELD" if ab_held else "_STRIDES" if ab_strides else "")
	if staged:
		_print_stages(stage_us, float(rounds * frames))
	print("VIEW_ARMS_BENCH us_per_tick=%.1f" % times[times.size() / 2])
	print("VIEW_ARMS_DIGEST %d native_reach=%s native_strides=%s" % [digest, arms.native_reach and ClassDB.class_has_method(&"GSSimViewArms", &"reach_arm"),
		_arg("strides", 1) == 1 and GSHumanoidNativeClips.steps()])
	get_tree().quit()


## Prints the median of the odd rounds against the even ones for an --ab run (kind "" / "_STRIDES" / "_HELD").
func _print_ab(both: Array[Array], kind: String) -> void:
	for list in both:
		list.sort()
	var odd: float = both[1][both[1].size() / 2]
	var even: float = both[0][both[0].size() / 2]
	if kind == "_HELD":
		print("VIEW_ARMS_AB_HELD once=%.1f reapply=%.1f" % [odd, even])
	else:
		print("VIEW_ARMS_AB%s native=%.1f script=%.1f" % [kind, odd, even])


## --parts 1: the figure's animate steps timed one by one (no frame wait, so per-frame caches stay warm).
func _parts(fig: GSHumanoidFigure, frames: int) -> void:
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


## --parts 3: the stage totals _staged_tick gathered, per tick.
func _print_stages(us: PackedInt64Array, n: float) -> void:
	print("VIEW_ARMS_STAGES animate=%.1f sway=%.1f scale_left=%.1f reach=%.1f place_hands=%.1f draw_depth=%.1f (open=%.1f restore+upper=%.1f lower=%.1f close=%.1f)" % [
		us[0] / n, us[1] / n, us[2] / n, us[3] / n, us[4] / n, us[5] / n, us[6] / n, us[7] / n, us[8] / n, us[9] / n])
	print("VIEW_ARMS_UPPER restore=%.1f play=%.1f rate=%.1f advance=%.1f overlays=%.1f apply_upper=%.1f" % [
		us[10] / n, us[11] / n, us[12] / n, us[13] / n, us[14] / n, us[15] / n])


## Prints which GameSpice Sim kernels this run has (the numbers only match a game's when the same ones load); false
## when --need_native 1 asks for reach_arm and the stride kernels and one is missing.
func _natives_ok() -> bool:
	var reach_on := ClassDB.class_exists(&"GSSimViewArms") and ClassDB.class_has_method(&"GSSimViewArms", &"reach_arm")
	var strides_on := GSHumanoidNativeClips.steps()
	print("VIEW_ARMS_NATIVE sim=%s reach_arm=%s strides=%s" % [ClassDB.class_exists(&"GSSimViewArms"), reach_on, strides_on])
	if _arg("need_native", 0) == 1 and not (reach_on and strides_on):
		push_error("view_arms_bench: --need_native 1 but GameSpice Sim's reach_arm or stride kernels did not load (link addons/gs_sim to a build that has them)")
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


# Each animate sub-step called alone over [param frames] frames on a warmed figure: an estimate of its share, not a pose.
func _fine(fig: GSHumanoidFigure, frames: int) -> void:
	for f in 30:
		fig.animate(0.0, DT)
	var names: Array[String] = []
	var steps: Array[Callable] = [
		func() -> void: fig._skip_frame(DT),
		func() -> void: fig._step_state(DT, 0.0),
		func() -> void: fig._machine.advance(fig._motion, DT, 0.0),
		func() -> void: fig.carry.step(DT, true),
		func() -> void: fig.arms.step(DT, false, 0.0, fig._stride_fraction()),
		func() -> void: fig.legs.update(fig.global_basis, Vector3.ZERO, DT),
		func() -> void: fig._clip_for(fig.state, 0.0),
		func() -> void: fig._skeleton_up(),
		func() -> void: fig._step_restore(null),
		func() -> void: fig._play(fig._st_wanted[0], fig._st_wanted[1]),
		func() -> void: fig._matched_rate(0.0, DT),
		func() -> void: fig._advance_clip(DT),
		func() -> void: _stride_step(fig),
		func() -> void: fig._apply_overlays(),
		func() -> void: fig._aim_plan(),
		func() -> void: fig._carry_args(),
		func() -> void: fig._apply_upper(true, 0.0, fig._st_up, null),
		func() -> void: fig._apply_swim(DT),
		func() -> void: fig._apply_crawl_feet(0.0, DT),
		func() -> void: fig._floor_plan(true, DT),
		func() -> void: fig._lower_native(true, DT, 0.0, Vector3.UP, 1.0, -1.0, null),
		func() -> void: fig._step_close(),
		func() -> void: fig._to_figure(),
		func() -> void: fig.animate(0.0, DT),
	]
	names.assign(["skip", "state", "machine", "carry", "arms", "legs.update", "clip_for", "skel_up", "restore", "play", "matched",
		"advance", "stride_step", "overlays", "aim_plan", "carry_args", "apply_upper", "swim", "crawl", "floor_plan", "lower_native", "close", "to_figure", "ANIMATE"])
	var out := PackedStringArray()
	for k in steps.size():
		fig._frame_tf_on = true
		var t := Time.get_ticks_usec()
		for f in frames:
			steps[k].call()
		out.append("%s=%.1f" % [names[k], float(Time.get_ticks_usec() - t) / frames])
	print("VIEW_ARMS_FINE ", " ".join(out))


## Each view-arms stage of [method GSPlayerViewArms.tick] alone; "anim+reach" pays the skeleton update the animate dirties.
func _fine_arms(arms: GSPlayerViewArms, frames: int) -> void:
	for f in 30:
		arms.tick(0.0, DT)
	var fig := arms.arms() as GSHumanoidFigure
	var skeleton := fig.skeleton()
	var steps: Array[Callable] = [
		func() -> void: arms._advance_sway(0.0, DT),
		func() -> void: arms._scale_left(skeleton, arms._fore),
		func() -> void: arms._reach(skeleton),
		func() -> void:
			fig.animate(0.0, DT)
			arms._reach(skeleton),
		func() -> void:
			fig.animate(0.0, DT)
			skeleton.get_bone_global_pose(0),
		func() -> void: arms._place_hands(skeleton),
		func() -> void: arms._apply_draw_depth(),
		func() -> void: arms.tick(0.0, DT),
	]
	var names: Array[String] = ["sway", "scale_left", "reach", "anim+reach", "anim+skel", "place_hands", "draw_depth", "TICK"]
	var out := PackedStringArray()
	for k in steps.size():
		var t := Time.get_ticks_usec()
		for f in frames:
			steps[k].call()
		out.append("%s=%.1f" % [names[k], float(Time.get_ticks_usec() - t) / frames])
	print("VIEW_ARMS_FINE_ARMS ", " ".join(out))


## [method GSPlayerViewArms.tick]'s stages one by one, each timed into [param us] (a real frame between ticks, so the
## per-frame caches are cold as in a game). Mirrors tick's order; the bone scales are already written after warm up.
func _staged_tick(arms: GSPlayerViewArms, speed: float, us: PackedInt64Array) -> void:
	var fig := arms.arms() as GSHumanoidFigure
	var t0 := Time.get_ticks_usec()
	fig._frame_tf_on = true
	var ta := t0
	var tb := t0
	var tc := t0
	if fig._step_open(0.0 if arms._holding() else speed, DT):
		ta = Time.get_ticks_usec()
		fig._step_restore(null)
		us[10] += Time.get_ticks_usec() - ta
		_staged_upper(fig, us)
		tb = Time.get_ticks_usec()
		fig._step_lower(null)
		tc = Time.get_ticks_usec()
		fig._step_close()
	fig._step_shut()
	var t1 := Time.get_ticks_usec()
	us[6] += ta - t0; us[7] += tb - ta; us[8] += tc - tb; us[9] += t1 - tc
	arms._ticks += 1
	arms._hands_tick = true
	arms._hands_for = null
	arms._advance_sway(speed, DT)
	var skeleton := fig.skeleton()
	var t2 := Time.get_ticks_usec()
	arms._scale_left(skeleton, arms._fore)
	arms._delta = DT
	var t3 := Time.get_ticks_usec()
	arms._reach(skeleton)
	var t4 := Time.get_ticks_usec()
	arms._place_hands(skeleton)
	arms._arm_frame_end()
	arms._hands_tick = false
	arms._hands_for = null
	var t5 := Time.get_ticks_usec()
	arms._apply_draw_depth()
	var t6 := Time.get_ticks_usec()
	us[0] += t1 - t0; us[1] += t2 - t1; us[2] += t3 - t2; us[3] += t4 - t3; us[4] += t5 - t4; us[5] += t6 - t5


## The fused native stride step alone, where the figure has it (else nothing, timed as nothing).
func _stride_step(fig: GSHumanoidFigure) -> void:
	if fig._clips != null and GSHumanoidNativeClips.steps():
		fig._stride_step(0.0, DT)


## [method GSHumanoidFigure._step_upper] on the native path, its parts timed into [param us] 11 to 15.
func _staged_upper(fig: GSHumanoidFigure, us: PackedInt64Array) -> void:
	var t0 := Time.get_ticks_usec()
	fig._play(fig._st_wanted[0], fig._st_wanted[1])
	var t1 := Time.get_ticks_usec()
	var speed := fig.legs.along_speed if fig._motion.has("velocity") else fig._st_speed
	var t2 := t1
	if fig._clips != null and GSHumanoidNativeClips.steps():
		fig._set_clip_detail(fig._st_far > GSHumanoidFigure.ANIM_FAR)
		t2 = Time.get_ticks_usec()
		fig._stride_step(speed, fig._st_delta)
	else:
		var matched := fig._matched_rate(speed, fig._st_delta)
		if not is_nan(matched):
			fig._set_clip_rate(matched)
		fig._set_clip_detail(fig._st_far > GSHumanoidFigure.ANIM_FAR)
		t2 = Time.get_ticks_usec()
		fig._advance_clip(fig._st_delta)
	var t3 := Time.get_ticks_usec()
	fig._apply_overlays()
	var t4 := Time.get_ticks_usec()
	var native := fig._apply_upper(fig._st_seen, fig._st_far, fig._st_up, null)
	assert(native)
	var t5 := Time.get_ticks_usec()
	us[11] += t1 - t0; us[12] += t2 - t1; us[13] += t3 - t2; us[14] += t4 - t3; us[15] += t5 - t4
