extends "res://examples/people_selftest_part.gd"

## Exercises the family's people: the look, the clip set on every body, and the figure choosing clips
## from how it moves. What a person LOOKS like is `tools/people_sheet.gd`'s contact sheets.
## godot --headless --path . res://examples/people_selftest.tscn

const SECTIONS := 77
const CHECKS := 792
## Sections and checks that only run with gs-sim's library, which this repository's CI does not build.
const NATIVE_SECTIONS := 3
const NATIVE_CHECKS := 14


func _ready() -> void:
	GSLog.set_level(GSLog.Level.ERROR)
	# Most sections compare two figures or native with script, to the bit: the shaping is checked by the secondary ones.
	GSHumanoidSecondary.shaped = false
	_run()


func _run() -> void:
	_line("gs-player-char people self-test")
	_test_look()
	_test_site()
	_test_clips()
	await _test_figure()
	_test_zombie_gait()
	await _test_hand_and_aim()
	_test_actions()
	_test_materials()
	await _test_prepared_libraries()
	_test_arm_swatches()
	await _test_break()
	_test_unimported()
	await GSPeopleViewChecks.new(self).run()
	await GSPeopleLegsChecks.new(self).run()
	await preload("people_stance_checks.gd").new(self).run()
	await GSPeopleCarryChecks.new(self).run()
	await preload("people_throw_checks.gd").new(self).run()
	await preload("people_unarmed_view_checks.gd").new(self).run()
	await preload("people_swing_checks.gd").new(self).run()
	await preload("people_registered_checks.gd").new(self).run()
	await preload("people_hand_checks.gd").new(self).run()
	await preload("people_pose_native_checks.gd").new(self).run()
	await preload("people_clips_native_checks.gd").new(self).run()
	await preload("people_steps_native_checks.gd").new(self).run()
	await preload("people_frame_native_checks.gd").new(self).run()
	await preload("people_ease_native_checks.gd").new(self).run()
	await preload("people_mind_native_checks.gd").new(self).run()
	await preload("people_support_native_checks.gd").new(self).run()
	await preload("people_carry_native_checks.gd").new(self).run()
	await preload("people_rig_native_checks.gd").new(self).run()
	await preload("people_view_arms_native_checks.gd").new(self).run()
	preload("people_skin_native_checks.gd").new(self).run()
	await preload("people_legs_native_checks.gd").new(self).run()
	var held := GSPeopleHeldChecks.new(self)
	await held.run_arms()
	await held.run_arms_dress()
	await preload("people_held_view_checks.gd").new(self).run()
	await preload("people_unwind_checks.gd").new(self).run()
	await preload("people_pole_checks.gd").new(self).run()
	await preload("people_wall_run_checks.gd").new(self).run()
	await preload("people_move_pose_checks.gd").new(self).run()
	await preload("people_ankle_checks.gd").new(self).run()
	await preload("people_body_scale_checks.gd").new(self).run()
	await preload("people_proportion_checks.gd").new(self).run()
	await preload("people_ticks_checks.gd").new(self).run()
	await preload("people_player_figure_checks.gd").new(self).run()
	await preload("people_secondary_checks.gd").new(self).run()
	await preload("people_support_grip_checks.gd").new(self).run()
	await preload("people_rail_carry_checks.gd").new(self).run()
	await preload("people_squared_feet_checks.gd").new(self).run()
	await preload("people_run_flight_checks.gd").new(self).run()
	await preload("people_side_step_checks.gd").new(self).run()
	preload("people_run_stride_checks.gd").new(self).run()
	await preload("people_air_checks.gd").new(self).run()
	await held.run_gun_steady()
	await held.run_full_body_action()
	await held.run_pose_record()
	await preload("people_upload_checks.gd").new(self).run()
	await preload("people_worn_checks.gd").new(self).run()
	preload("people_swatch_checks.gd").new(self).run()

	_line("")
	_line("%d sections, %d passed, %d failed" % [_section_count, _passed, _failed])
	var native := GSHumanoidNativeCarry.available()
	var sections := SECTIONS - (0 if native else NATIVE_SECTIONS)
	var checks := CHECKS - (0 if native else NATIVE_CHECKS)
	var missing := _missing_natives()
	sections -= missing.x
	checks -= missing.y
	if _section_count != sections:
		_line("ERROR: %d of %d sections ran." % [_section_count, sections])
		get_tree().quit(1)
		return
	if _passed + _failed != checks:
		_line("ERROR: %d checks ran, %d expected. A section aborted part-way." % [_passed + _failed, checks])
		get_tree().quit(1)
		return
	get_tree().quit(1 if _failed > 0 else 0)


## A body the project never imported still loads. user:// is never imported, so a copy of a body
## there is a .glb with no imported scene: the state of a project run straight after a pull.
func _test_unimported() -> void:
	_section("a body that was never imported")
	var source := GSHumanoidFigure.body_path(&"lis")
	var copy := "user://people_selftest_unimported.glb"
	var file := FileAccess.open(copy, FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(source))
	file.close()
	_check(not ResourceLoader.exists(copy), "the copy has no import")
	var imported := (load(source) as PackedScene).instantiate()
	var loaded := GSHumanoidFigure.load_model(copy)
	var read := loaded.instantiate() if loaded != null else null
	var bones := func(root: Node) -> int:
		var found := root.find_children("*", "Skeleton3D", true, false) if root != null else []
		return (found.front() as Skeleton3D).get_bone_count() if not found.is_empty() else -1
	_check(read != null and bones.call(read) == bones.call(imported) and bones.call(read) > 0,
		"read from the file: the importer's skeleton (%d bones)" % bones.call(read))
	var atlas := GSHumanoidFigure.load_texture("user://nothing_here.png")
	_check(atlas == null and GSHumanoidFigure.load_model("user://nothing_here.glb") == null, "and a file that is not there is nothing")
	imported.free()
	if read != null:
		read.free()
	DirAccess.remove_absolute(copy)


func _test_look() -> void:
	_section("a look")
	var a := GSHumanoidLook.stock(42)
	var b := GSHumanoidLook.stock(42)
	_check(a.key() == b.key(), "the same seed dresses the same person")
	var keys := {}
	var bodies := {}
	for i in range(40):
		var l := GSHumanoidLook.stock(i * 7919)
		keys[l.key()] = true
		bodies[l.body] = true
	_check(keys.size() >= 35 and bodies.size() == 4, "forty seeds: %d looks on %d bodies" % [keys.size(), bodies.size()])
	var round := GSHumanoidLook.from_dict(a.to_dict())
	_check(round != null and round.key() == a.key(), "a look survives a dictionary")
	_check(GSHumanoidLook.from_dict({"skin": "zz"}) == null, "a dictionary that is not a look is refused")
	var odd := GSHumanoidLook.from_dict({"body": "retired", "skin": "ffffff", "hair": "000000", "top": "ff0000", "bottom": "0000ff"})
	_check(odd != null and odd.body == GSHumanoidLook.BODIES[0], "a retired body draws the first body, not nobody")
	var red := a.with_side(Color.RED, 1.0)
	_check(red.top == Color.RED and red.skin == a.skin and a.top != Color.RED, "a side's colour goes on the top of a copy")


func _test_site() -> void:
	_section("the site's avatar")
	var doc := _SiteDoc.new()
	doc.parts = {&"face": &"face.skin-b", &"top": &"top.skin-n", &"legs": &"legs.skin-q"}
	var look := GSHumanoidLook.from_site(doc)
	_check(look != null, "a builtin document becomes a look")
	_check(look.skin == Color(GSHumanoidLook.SITE_SKINS["b"][0]) and look.hair == Color(GSHumanoidLook.SITE_SKINS["b"][1]),
		"the face gives skin and hair")
	_check(look.top == Color(GSHumanoidLook.SITE_SKINS["n"][2]) and look.bottom == Color(GSHumanoidLook.SITE_SKINS["q"][3]),
		"the top and the legs give the clothes")
	var bare := _SiteDoc.new()
	bare.parts = {&"top": &"skin-k"}
	var only_top := GSHumanoidLook.from_site(bare)
	_check(only_top != null and only_top.top == Color(GSHumanoidLook.SITE_SKINS["k"][2]) and only_top.bottom == Color(GSHumanoidLook.SITE_SKINS["k"][3]),
		"a bare part id is read, and one slot dresses the rest")
	var other := _SiteDoc.new()
	other.schema_id = &"zz_people"
	other.parts = doc.parts
	_check(GSHumanoidLook.from_site(other) == null and GSHumanoidLook.from_site(null) == null, "another schema, or nothing, is no look")
	var junk := _SiteDoc.new()
	junk.parts = {&"top": &"top.hat-3"}
	_check(GSHumanoidLook.from_site(junk) == null, "a part this table does not know is no look")
	var kit := GSHumanoidLook.from_letter("res://assets/kenney/characters/Textures/texture-k.png")
	_check(kit != null and kit.top == Color(GSHumanoidLook.SITE_SKINS["k"][2]) and GSHumanoidLook.from_letter("k").key() == kit.key(),
		"a blocky atlas path or its letter is that skin's person")
	_check(GSHumanoidLook.from_letter("texture-z.png") == null and GSHumanoidLook.from_letter("") == null, "and nothing else is")


func _test_clips() -> void:
	_section("the clip set on every body")
	var everywhere := true
	var missing := []
	var libraries := {}
	for id in GSHumanoidLook.BODIES:
		var f := GSHumanoidFigure.new()
		add_child(f)
		f.build(GSHumanoidLook.make(id, Color.WHITE, Color.BLACK, Color.RED, Color.BLUE), 1.8)
		var player := f.body_node().find_child("AnimationPlayer", true, false) as AnimationPlayer
		libraries[id] = player.get_animation_library(&"")
		for clip in GSHumanoidClips.ALL:
			if not player.has_animation(clip):
				everywhere = false
				missing.append("%s/%s" % [id, clip])
		f.free()
	_check(everywhere, "all %d clips on all four bodies %s" % [GSHumanoidClips.ALL.size(), str(missing)])
	var matt: AnimationLibrary = libraries[&"matt"]
	_check(matt.get_animation(GSHumanoidClips.WALK).loop_mode == Animation.LOOP_LINEAR
		and matt.get_animation(GSHumanoidClips.DEATH).loop_mode == Animation.LOOP_NONE, "walks loop, a death does not")
	_check(libraries[&"lis"] != matt and libraries[&"sam"] != matt, "the other bodies play a retargeted copy, not the clip body's own")
	_check(libraries[&"lis"] == _library_of(&"lis"), "and that copy is made once per body and shared")

	var idle := matt.get_animation(GSHumanoidClips.IDLE)
	var crouch := matt.get_animation(GSHumanoidClips.CROUCH)
	_check(_body_y(crouch, 0.0) < _body_y(idle, 0.0) - 0.05, "the made crouch is lower than standing (%.2f against %.2f)" % [_body_y(crouch, 0.0), _body_y(idle, 0.0)])
	var highest := -INF
	var fall := matt.get_animation(GSHumanoidClips.FALL)
	for i in range(11):
		highest = maxf(highest, _body_y(fall, fall.length * i / 10.0))
	_check(highest <= _body_y(idle, 0.0) + 0.001, "the fall does not lift the body above standing: the game lifts it")
	_check(matt.has_animation(GSHumanoidClips.SLIDE), "the real slide clip is on the clip body")
	var slider := GSHumanoidFigure.new()
	add_child(slider)
	slider.build(GSHumanoidLook.stock(1), 1.8)
	for i in range(30):
		slider.set_motion({"on_floor": true, "alive": true, "crouched": true, "sliding": true, "velocity": Vector3(0, 0, -6)})
		slider.animate(6.0, 1.0 / 30.0)
	_check(slider.clip == GSHumanoidClips.SLIDE, "a sliding motion plays the slide (%s)" % slider.clip)
	for i in range(15):
		slider.set_motion({"on_floor": false, "alive": true, "sliding": true, "vertical": -3.0, "velocity": Vector3(0, -3, -6)})
		slider.animate(6.0, 1.0 / 30.0)
	_check(slider.clip != GSHumanoidClips.SLIDE, "a slide in the air is a fall, not a slide (%s)" % slider.clip)
	# The kit's fall held the thighs about 140 degrees apart (a split, FC judge round 23); GSHumanoidClips.FALL_TUCK draws them nearer a stride.
	var spread := 0.0
	var sk := slider.skeleton()
	for i in range(30):
		slider.set_motion({"on_floor": false, "alive": true, "vertical": -3.0, "velocity": Vector3(0, -3, -6)})
		slider.animate(6.0, 1.0 / 30.0)
		var thighs: Array[Vector3] = []
		for side in ["L", "R"]:
			thighs.append(sk.get_bone_global_pose(sk.find_bone("LowerLeg." + side)).origin - sk.get_bone_global_pose(sk.find_bone("UpperLeg." + side)).origin)
		spread = maxf(spread, rad_to_deg(thighs[0].angle_to(thighs[1])))
	_check(slider.clip == GSHumanoidClips.FALL and spread < 100.0, "a fall holds the thighs under 100 degrees apart, not a split (%s, %.0f)" % [slider.clip, spread])
	slider.free()


func _test_zombie_gait() -> void:
	_section("the zombie gait")
	var f := GSHumanoidFigure.new()
	add_child(f)
	f.build(GSHumanoidLook.stock(9), 1.8)
	f.zombie_gait = true
	f.animate(0.0, 0.1)
	_check(f.clip == GSHumanoidClips.ZOMBIE_IDLE, "standing: the zombie idle (%s)" % f.clip)
	f.animate(1.3, 0.1)
	_check(f.clip == GSHumanoidClips.ZOMBIE_WALK, "walking: the zombie walk (%s)" % f.clip)
	_check(f._anim.get_animation(GSHumanoidClips.ZOMBIE_WALK).loop_mode == Animation.LOOP_LINEAR, "and it loops")
	f.animate(5.0, 0.1)
	_check(f.clip == GSHumanoidClips.SPRINT, "running: the real sprint (%s)" % f.clip)
	f.zombie_gait = false
	f.animate(1.5, 0.1)
	_check(f.clip == GSHumanoidClips.WALK, "off again, the person's own walk (%s)" % f.clip)
	f.free()


func _test_figure() -> void:
	_section("a figure picks its clip")
	var f := GSHumanoidFigure.new()
	add_child(f)
	f.build(GSHumanoidLook.stock(9), 1.8)
	_check(f.from_art and f.skeleton() != null and f.mesh() != null, "the body loaded: a skeleton and one mesh")
	var head := f.skeleton().find_bone("Head")
	var top_y := (f.skeleton().global_transform * f.skeleton().get_bone_global_pose(head)).origin.y
	_check(top_y > 0.8 and top_y < 1.6, "built to the height asked for (head bone at %.2f m of 1.8)" % top_y)

	f.animate(0.0, 0.1)
	_check(f.clip == GSHumanoidClips.IDLE, "standing: idle")
	f.animate(1.5, 0.1)
	_check(f.clip == GSHumanoidClips.WALK, "walking: walk")
	f.animate(5.0, 0.1)
	_check(f.clip == GSHumanoidClips.RUN, "running: run")
	f.animate(6.0, 0.1)
	_check(f.clip == GSHumanoidClips.SPRINT, "above the run clip's pace: the grounded sprint clip, not a hovering run")
	f.set_hold(GSHumanoidFigure.Hold.GUN)
	f.animate(4.0, 0.1)
	_check(f.clip == GSHumanoidClips.RUN_GUN, "running with a gun: the gun run")
	for _i in 5:
		f.animate(6.0, 0.1)
	_check(f._sprint > 0.99, "a game that never sends `sprinting` still carries the gun sprinting when it runs (%.2f)" % f._sprint)
	f.set_motion({"sprinting": false})
	for _i in 5:
		f.animate(6.0, 0.1)
	_check(f._sprint < 0.01, "an explicit sprinting=false wins over the run state (%.2f)" % f._sprint)
	_check(f.clip == GSHumanoidClips.SPRINT, "sprinting=false does not bring the hovering run clip back above its pace (%s)" % f.clip)
	var hold_anim: Animation = f._anim.get_animation(GSHumanoidClips.IDLE_GUN)
	var track := hold_anim.find_track(NodePath("%s:LowerArm.L" % f._model.get_path_to(f.skeleton())), Animation.TYPE_ROTATION_3D)
	var arm_now := f.skeleton().get_bone_pose_rotation(f.skeleton().find_bone("LowerArm.L"))
	_check(rad_to_deg(arm_now.angle_to(hold_anim.rotation_track_interpolate(track, 0.0))) < 8.0, "a gun held at sprint pace keeps its arms on the gun (the idle-gun overlay)")
	f.animate(4.5, 0.1)
	_check(f.clip == GSHumanoidClips.RUN_GUN, "sprinting=false below the run clip's pace: the gun run (%s)" % f.clip)
	f.set_motion({"crouched": true})
	f.animate(0.0, 0.1)
	_check(f.clip == GSHumanoidClips.CROUCH, "crouched: the crouch")
	f.animate(1.5, 0.1)
	_check(f.clip == GSHumanoidClips.CROUCH_WALK, "crouched and moving: the crouch walk")
	f.set_motion({"on_floor": false, "vertical": 4.0})
	f.animate(1.0, 0.2)
	_check(f.clip == GSHumanoidClips.JUMP, "rising: the jump")
	f.set_motion({"on_floor": false, "vertical": -4.0})
	f.animate(1.0, 0.2)
	_check(f.clip == GSHumanoidClips.FALL, "dropping: the fall")
	f.set_motion({"downed": true})
	f.animate(0.5, 0.1)
	_check(f.clip == GSHumanoidClips.CRAWL, "down: crawling")
	f.set_motion({"swimming": true})
	f.animate(2.0, 0.1)
	_check(f.state == GSPlayerAnimState.SWIM and f.clip == GSHumanoidClips.SWIM, "swimming: the made front crawl, not the run")
	_check_swim_stroke(f)
	f.set_motion({"alive": false})
	f.animate(0.0, 0.1)
	_check(f.clip == GSHumanoidClips.DEATH, "dead: the death")

	f.set_motion({})
	f.set_hold(GSHumanoidFigure.Hold.MELEE)
	f.animate(5.0, 0.1)
	f.swing()
	_check(f.overlay == GSHumanoidClips.SLASH and f.clip == GSHumanoidClips.RUN, "a swing plays over the run: the legs keep running")
	for i in range(20):
		f.animate(6.0, 0.1)
	_check(f.overlay == &"", "and ends")

	_check_planted_foot(2.0, GSHumanoidClips.WALK, "a walker's")
	_check_run_slide_vs_limit(4.76)
	_check_stop_slide(4.3, 0.4)
	_check_landing_slide(0.0, true)
	_check_landing_slide(0.0, false)
	_check_landing_slide(3.0, true)
	_check_sprint_pop(9.0)
	_check_handover_slide(7.0)
	_check_handover_slide(7.5)
	await _test_figure_mounts(f)


## Through one swim cycle each hand is over its shoulder and under it, in the clip's own upright frame.
func _check_swim_stroke(f: GSHumanoidFigure) -> void:
	var sk := f.skeleton()
	var hand_l := sk.find_bone("Middle1.L") if sk != null else -1
	var shoulder_l := sk.find_bone("UpperArm.L") if sk != null else -1
	var over := false
	var under := false
	for i in 8:
		f.animate(2.5, GSHumanoidClips.SWIM_CYCLE / 8.0)
		if hand_l < 0 or shoulder_l < 0:
			break
		sk.force_update_all_bone_transforms()
		var rise := sk.get_bone_global_pose(hand_l).origin.y - sk.get_bone_global_pose(shoulder_l).origin.y
		over = over or rise > 0.1
		under = under or rise < -0.1
	_check(over and under, "and the arm goes round: the hand over the shoulder and under it in one stroke")


## A sprinter sampled at 15 fps, as the filmstrip captures, keeps every bone under the pop limit.
func _check_sprint_pop(pace: float) -> void:
	var g := GSHumanoidFigure.new()
	add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	g.set_run_speeds(6.84, 6.04)
	g.sprint_speed = 6.0
	var m := GSClipMetrics.new()
	var dt := 1.0 / 15.0
	var v := 0.0
	for i in 42:
		v = minf(pace, v + pace / 0.3 * dt)
		g.position.z -= v * dt
		g.animate(v, dt)
		g.skeleton().force_update_all_bone_transforms()
		m.add(m.pose_sample(i * dt, g.skeleton(), g.global_position, true))
	var pop := 999.0
	for r in m.evaluate({"pop_deg": 135.0}):
		if r["check"] == "bone_pop":
			pop = float(r["value"])
	_check(g.clip == GSHumanoidClips.SPRINT and pop < 135.0, "a sprinter at %.0f m/s keeps bone pop under 135 degrees at 15 fps (clip %s, %.1f)" % [pace, g.clip, pop])
	g.queue_free()


## Through the walk-to-sprint hand-over (60 fps ramp) the foot on the ground stays within 8 cm of where it was: the incoming clip enters at the outgoing pose.
func _check_handover_slide(pace: float) -> void:
	var g := GSHumanoidFigure.new()
	add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	g.set_run_speeds(6.84, 6.04)
	g.sprint_speed = 6.0
	var sk := g.skeleton()
	var feet := [sk.find_bone("Foot.L"), sk.find_bone("Foot.R")]
	var dt := 1.0 / 60.0
	var v := 0.0
	var before: Array = []
	var worst := 0.0
	var switched := -99
	var last: StringName = &""
	for i in 60:
		v = minf(pace, v + pace / 0.3 * dt)
		g.position.z -= v * dt
		g.animate(v, dt)
		sk.force_update_all_bone_transforms()
		var at: Array = feet.map(func(b: int) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(b).origin)
		if g.clip != last:
			if last == GSHumanoidClips.WALK:
				switched = i
			last = g.clip
		if not before.is_empty() and i == switched:
			for k in 2:
				if before[k].y < 0.06:
					# Along the ground: a sprint's foot entered late in its short stance lifts off that frame, which is not a slide.
					var moved: Vector3 = at[k] - before[k]
					worst = maxf(worst, Vector2(moved.x, moved.z).length())
		before = at
	_check(g.clip == GSHumanoidClips.SPRINT and worst < 0.08, "a ramp to %.1f m/s: the foot on the ground moves under 8 cm over the hand-over frame (%.3f m)" % [pace, worst])
	g.queue_free()


## A walker slowed to a stop over [param ramp] seconds sets each planted foot down once: no planted foot (low, not lifting) skates over 0.2 s or more.
func _check_stop_slide(pace: float, ramp: float) -> void:
	var g := GSHumanoidFigure.new()
	add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	var sk := g.skeleton()
	var m := GSClipMetrics.new()
	var dt := 1.0 / 60.0
	for i in 60 + int(ramp / dt) + 90:
		var speed := pace if i < 60 else maxf(pace * (1.0 - (i - 60) * dt / ramp), 0.0)
		g.position.z -= speed * dt
		g.animate(speed, dt)
		sk.force_update_all_bone_transforms()
		m.add(m.pose_sample(i * dt, sk, g.global_position, true))
	var row := m.evaluate({})[0]
	_check(not row.get("skip", false) and row["pass"], "a walk slowed to a stop: the metric's planted foot skates %s m/s at most (limit %s)" % [row["value"], row["limit"]])
	g.queue_free()


## A jump landed on the spot (or at [param pace]) sets each foot down once: no planted foot skates over 0.2 s or more after the landing
## (the air clip's feet come down ahead of the stance the next clip draws, and blended onto it they slid back).
func _check_landing_slide(pace: float, plant: bool) -> void:
	var g := GSHumanoidFigure.new()
	add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	g.foot_land_plant = 0.3 if plant else 0.0
	if not plant:
		g.stand_step_distance = 0.0
		g.limb_turn_accel = 0.0  # followed legs land without the slide
	var sk := g.skeleton()
	var m := GSClipMetrics.new()
	var dt := 1.0 / 60.0
	for i in 60 + 24 + 18 + 90:
		var air := i >= 60 and i < 60 + 24 + 18
		var up := i < 60 + 24
		var speed := pace if i >= 60 and i < 60 + 24 + 18 + 30 else 0.0
		g.set_motion({"on_floor": not air, "vertical": (4.0 if up else -4.0) if air else 0.0, "velocity": Vector3(0, 0, -speed)})
		g.position.z -= speed * dt
		g.animate(speed, dt)
		sk.force_update_all_bone_transforms()
		m.add(m.pose_sample(i * dt, sk, g.global_position, not air))
	var slide := {}
	for r in m.evaluate({}):
		if r["check"] == "foot_slide":
			slide = r
	var held: bool = not slide.is_empty() and (slide.get("skip", false) or slide["pass"])
	_check(held == plant, "a jump landed at %.0f m/s with foot_land_plant %s: %s (%s m/s, limit %s)" % [pace, "on" if plant else "0",
		"no planted foot skates over 0.2 s" if plant else "the air clip's feet slide back (the check can fail)", slide.get("value", "?"), slide.get("limit", "?")])
	g.queue_free()


## The planted foot's worst world speed (the clip metric's foot_slide, airdrift's limits) for a figure run up to [param pace] at [param rate] degrees a second of
## [member GSHumanoidFigure.limb_turn_rate] and [param even] seconds of [member GSHumanoidFigure.leg_even_time]; -1 when no foot stayed down long enough to time.
func _run_slide(pace: float, rate: float) -> float:
	var g := GSHumanoidFigure.new()
	add_child(g)
	g.limb_turn_rate = rate
	g.leg_even_time = 0.0
	g.build(GSHumanoidLook.stock(9), 1.372)
	var sk := g.skeleton()
	var m := GSClipMetrics.new()
	var dt := 1.0 / 60.0
	var speed := 0.0
	for i in 180:
		speed = minf(pace, speed + pace / 0.3 * dt)
		g.set_motion({"on_floor": true, "vertical": 0.0, "crouched": false, "aim": 0.0})
		g.position.z -= speed * dt
		g.animate(speed, dt)
		sk.force_update_all_bone_transforms()
		m.add(m.pose_sample(i * dt, sk, g.global_position, true))
	var worst := -1.0
	for r in m.evaluate({"plant_height_m": 0.12, "slide_window_s": 0.05}):
		if r["check"] == "foot_slide" and not r.get("skip", false):
			worst = float(r["value"])
	g.queue_free()
	return worst


## The leg turn limit trades knee pops for planted-foot slide at a run: a game that runs fast (airdrift, 4.8 m/s) raises
## [member GSHumanoidFigure.limb_turn_rate] on its rig, and the slide must fall as it does (the default stays at the pop-safe 700).
func _check_run_slide_vs_limit(pace: float) -> void:
	var slow := _run_slide(pace, 700.0)
	var quick := _run_slide(pace, 1300.0)
	_check(slow >= 0.0 and quick >= 0.0 and quick < slow, "a run at %.1f m/s: a planted foot slides %.2f m/s at limb_turn_rate 700, %.2f at 1300 (a faster rate must not slide more)" % [pace, slow, quick])
	if Motion.evens():
		var capped := _low_ankle_speed(pace, 0.0)
		var even := _low_ankle_speed(pace, 0.05)
		_check(even >= 0.0 and even < capped, "a run at %.1f m/s: legs drawn as their mean pose slide a planted foot %.2f m/s, %.2f under the rate cap" % [pace, even, capped])


## A walker carried forward at a steady pace keeps the foot it stands on still in the world.
func _check_planted_foot(pace: float, expect: StringName, who: String) -> void:
	var g := GSHumanoidFigure.new()
	add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	var sk := g.skeleton()
	var feet := [sk.find_bone("Foot.L"), sk.find_bone("Foot.R")]
	var dt := 1.0 / 60.0
	var ground := INF
	var start: Array = []
	var worst := 0.0
	var stances := 0
	for i in 150:
		g.position.z -= pace * dt
		g.animate(pace, dt)
		sk.force_update_all_bone_transforms()
		var at: Array = feet.map(func(b: int) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(b).origin)
		var k := 0 if at[0].y < at[1].y else 1
		ground = minf(ground, at[k].y)
		if i < 30 or at[k].y > ground + 0.02 or (not start.is_empty() and start[0] != k):
			start.clear()
			continue
		if start.is_empty():
			start = [k, at[k], i]
		elif (i - int(start[2])) * dt >= 0.1:
			var moved: Vector3 = at[k] - start[1]
			worst = maxf(worst, Vector2(moved.x, moved.z).length() / ((i - int(start[2])) * dt))
			stances += 1
	_check(g.clip == expect and stances > 10 and worst < 0.25, "%s planted foot stays put (clip %s): %.2f m/s at most over %d windows of 0.1 s or more" % [who, g.clip, worst, stances])
	g.queue_free()


## Mounts, the frame step and a carried figure animating itself; frees [param f].
func _test_figure_mounts(f: GSHumanoidFigure) -> void:
	var hand := f.attachment(&"right_hand")
	_check(hand != null and hand.get_parent() is BoneAttachment3D and f.attachment(&"right_hand") == hand,
		"a weapon hangs from a bone attachment in the hand, made once")
	_check(f.attachment(&"left_foot") == null, "no other mount")
	_check(f.anim_step == 1, "with no camera, the clip advances every frame")
	_check(not GSHumanoidFrames.skips(1, 8, 8, false), "a figure never drawn is drawn at once, not left in the T pose for seven frames")
	_check(GSHumanoidFrames.skips(1, 8, 8, true) and not GSHumanoidFrames.skips(8, 8, 8, true), "a drawn far figure skips between its steps")
	_check(not GSHumanoidFrames.skips(1, 1, 8, true) and not GSHumanoidFrames.skips(3, 4, 8, true), "a figure coming nearer is redrawn at once")
	var walker := GSHumanoidFigure.new()
	add_child(walker)
	walker.build(GSHumanoidLook.stock(4), 1.8)
	walker.auto_animate = true
	# Long enough for the speed measure to fill its window (GSHumanoidFigureState.AUTO_WINDOW) and the smoothing to settle, however fast frames come.
	var carried := 0.0
	while carried < 0.5:
		var dt := get_process_delta_time()
		walker.position.x += 3.0 * dt
		carried += dt
		await get_tree().process_frame
	_check(walker.clip in [GSHumanoidClips.WALK, GSHumanoidClips.RUN, GSHumanoidClips.SPRINT],
		"a figure carried by something else animates from how far it moved (%s)" % walker.clip)
	# Carried in physics ticks (128 a second) at 3 m/s while frames come at 355: most frames it has not moved.
	walker.set_process(false)
	var t := 0.0
	var next_tick := 0.0
	var switches := 0
	var posed := walker._frame
	for frame in 710:
		t += 1.0 / 355.0
		while next_tick <= t:
			next_tick += 1.0 / 128.0
			walker.position.x += 3.0 / 128.0
		var was := walker.clip
		walker._process(1.0 / 355.0)
		switches += 1 if frame > 60 and walker.clip != was else 0
	_check(walker.clip == GSHumanoidClips.WALK and switches == 0,
		"a body moved in ticks between frames walks steadily, no clip flicker (%s, %d switches)" % [walker.clip, switches])
	posed = walker._frame - posed
	_check(posed >= 250 and posed <= 260, "it is posed when it steps, not on the frames between (%d poses for 256 steps)" % posed)
	# Standing still at frames a hair under 1/60 (a recorded or vsynced 60 Hz frame is never exact): posed on each, not skipped then double stepped.
	posed = walker._frame
	for frame in 120:
		walker._process(1.0 / 60.0 - 0.00001)
	posed = walker._frame - posed
	_check(posed >= 118, "a still body at 60 Hz frames a hair short of 1/60 is posed every frame, not every other (%d of 120)" % posed)
	walker.free()
	f.free()
	await get_tree().process_frame


## The right hand holds the gun (the kit's clips are mirrored), the upper body follows the view's
## pitch without the bend adding up, a rider sits, a climber climbs, and a crest rides the crown.
func _test_hand_and_aim() -> void:
	_section("the right hand, aiming, sitting, climbing, the crown")
	var raw := GSHumanoidClips.library_of(load(GSHumanoidFigure.body_path(GSHumanoidFigure.CLIP_BODY)) as PackedScene)
	var mirrored := _library_of(GSHumanoidFigure.CLIP_BODY)
	var gun_raw := raw.get_animation(GSHumanoidClips.IDLE_GUN)
	var gun := mirrored.get_animation(GSHumanoidClips.IDLE_GUN)
	var left := gun_raw.find_track(NodePath("CharacterArmature/Skeleton3D:UpperArm.L"), Animation.TYPE_ROTATION_3D)
	var right := gun.find_track(NodePath("CharacterArmature/Skeleton3D:UpperArm.R"), Animation.TYPE_ROTATION_3D)
	var a: Quaternion = gun_raw.rotation_track_interpolate(left, 0.0) if left >= 0 else Quaternion()
	var b: Quaternion = gun.rotation_track_interpolate(right, 0.0) if right >= 0 else Quaternion.IDENTITY
	_check(left >= 0 and right >= 0 and Quaternion(a.x, -a.y, -a.z, a.w).is_equal_approx(b),
		"the kit's left gun arm is the figure's right, reflected across the middle")

	var world := Node3D.new()
	add_child(world)
	var f := GSHumanoidFigure.new()
	world.add_child(f)
	f.build(GSHumanoidLook.stock(21), 1.8)
	f.set_hold(GSHumanoidFigure.Hold.GUN)
	f.secondary.amount = 0.0  # its breath moves the waist on purpose; this is the aim's bend alone
	var hand := f.attachment(&"right_hand")
	_check((hand.get_parent() as BoneAttachment3D).bone_name.ends_with(".R"), "the weapon hangs from the right hand's bone")
	var heights := {}
	var abdomen := f.skeleton().find_bone("Abdomen")
	var steady := true
	for pitch: float in [0.0, 0.6, -0.6]:
		f.aim(pitch)
		var last := Quaternion.IDENTITY
		for i in 3:
			f.animate(0.0, 0.1)
			await get_tree().process_frame
			var now := f.skeleton().get_bone_pose_rotation(abdomen)
			if i == 2 and not now.is_equal_approx(last):
				steady = false
			last = now
		heights[pitch] = f.to_local(hand.global_position)
	var level: Vector3 = heights[0.0]
	_check(level.x > 0.05, "standing with a gun, the hand is right of centre (x %.2f)" % level.x)
	_check(heights[0.6].y > level.y + 0.1 and heights[-0.6].y < level.y - 0.1,
		"aiming up raises the gun hand, aiming down lowers it (%.2f / %.2f / %.2f)" % [heights[-0.6].y, level.y, heights[0.6].y])
	_check(steady, "the bend is put on the clip's pose each frame, not added to last frame's")
	f.aim(INF)
	_check(f.aim_pitch == 0.0, "a pitch that is not a number is level")
	f.set_motion({"aim": 0.4})
	f.set_motion({"crouched": true})
	_check(is_equal_approx(f.aim_pitch, 0.4), "the motion's `aim` sets it, and a motion without one leaves it")

	world.scale = Vector3.ZERO
	f.aim(0.5)
	f.animate(0.0, 0.1)
	await get_tree().process_frame
	var after := f.skeleton().get_bone_pose_rotation(abdomen)
	world.scale = Vector3.ONE
	_check(after.is_finite() and absf(after.length() - 1.0) < 0.01, "a figure scaled to nothing aims without an error and keeps a unit pose")

	await _check_seat_climb_crown(world, f)


## Seated, climbing and the crown mount on the figure the aim checks used.
func _check_seat_climb_crown(world: Node3D, f: GSHumanoidFigure) -> void:
	f.aim(0.0)
	f.set_motion({"seated": true})
	f.animate(3.0, 0.1)
	_check(f.clip == GSHumanoidClips.SIT, "seated, even carried at speed: sitting")
	var seat := f.seat_height()
	_check(seat > 0.2 and seat < 0.5, "the hips sit at knee height (%.2f m of 1.8: short cartoon legs)" % seat)
	var real := load(GSHumanoidFigure.real_clips_path()) as AnimationLibrary
	var player := f.body_node().find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check(real != null and real.has_animation(GSHumanoidClips.SIT) and player.has_animation(GSHumanoidClips.SIT) \
		and is_equal_approx(player.get_animation(GSHumanoidClips.SIT).length, real.get_animation(GSHumanoidClips.SIT).length),
		"the sit is the library's seated idle, not the made pose")
	# Past the 0.15 s blend in from the last clip.
	f.animate(3.0, 0.5)
	var sk := f.skeleton()
	sk.force_update_all_bone_transforms()
	var hips := sk.get_bone_global_pose(sk.find_bone("UpperLeg.L")).origin.y
	var feet := minf(sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin.y, sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin.y)
	var stood := minf(sk.get_bone_global_rest(sk.find_bone("Foot.L")).origin.y, sk.get_bone_global_rest(sk.find_bone("Foot.R")).origin.y)
	_check(absf(feet - stood) < 0.01 and hips - feet < 0.6 * (sk.get_bone_global_rest(sk.find_bone("UpperLeg.L")).origin.y - stood),
		"and its feet are on the floor (%.3f from where they stand), the hips down at the knees" % (feet - stood))
	f.set_motion({"climbing": true, "vertical": 2.0})
	f.animate(0.0, 0.1)
	_check(f.clip == GSHumanoidClips.CLIMB, "on a ladder: climbing, not the crawl")

	var crest := f.attachment(&"crest")
	_check(crest != null and f.attachment(&"hat") == crest and crest.get_parent() is BoneAttachment3D,
		"a crest and a hat share one mount, on the head bone")
	f.set_motion({})
	f.animate(0.0, 0.1)
	await get_tree().process_frame
	var top := f.to_local(crest.global_position).y
	_check(top > 1.5 and top < 2.0, "on the crown (%.2f m of 1.8)" % top)
	world.queue_free()
	await get_tree().process_frame


func _test_materials() -> void:
	_section("one material per look")
	var before := GSHumanoidFigure.material_count()
	var look := GSHumanoidLook.stock(1234)
	var m1 := GSHumanoidFigure.material_for(look)
	var m2 := GSHumanoidFigure.material_for(look.copy())
	_check(m1 == m2, "two people dressed alike share a material")
	_check(GSHumanoidFigure.material_count() == before + 1, "and it was made once")
	var expected := 0
	for hexes: Array in GSHumanoidAssets.WEARS[look.body].values():
		expected += hexes.size()
	_check(int(m1.get_shader_parameter(&"swaps")) == mini(expected, GSHumanoidAssets.SWAPS), "every mapped swatch of the body is swapped (%d)" % int(m1.get_shader_parameter(&"swaps")))
	var paths := GSHumanoidFigure.content_paths()
	_check(paths.size() == 6 and Array(paths).all(func(p: String) -> bool: return ResourceLoader.exists(p)), "every file a figure loads is listed, and exists")
	GSHumanoidFigure.clear_cache()
	_check(GSHumanoidFigure.material_count() == 0, "clear_cache() empties the shared materials")
	GSHumanoidFigure.material_for(look)
	_check(GSHumanoidFigure.material_count() == 1, "and a material refills it")

## The clip sets built off the frame (prepare_libraries) are the ones library_for builds in one.
func _test_prepared_libraries() -> void:
	_section("clip sets prepared off the frame")
	var other := &"lis"
	var model := GSHumanoidAssets.scene(GSHumanoidAssets.body_path(other))
	var probe := model.instantiate()
	var skeleton := probe.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	GSHumanoidAssets.clear_cache()
	var sync_base := GSHumanoidAssets.library_for(GSHumanoidAssets.CLIP_BODY, null)
	var sync_other := GSHumanoidAssets.library_for(other, skeleton)
	var sync_sit := GSHumanoidAssets.sit_height()
	GSHumanoidAssets.clear_cache()
	_check(GSHumanoidAssets.poll_libraries(), "nothing prepared: nothing to wait for")
	GSHumanoidAssets.prepare_libraries([other])
	var frames := 0
	while not GSHumanoidAssets.poll_libraries() and frames < 1200:
		frames += 1
		await get_tree().process_frame
	_check(frames < 1200, "the prepared build finishes (%d frames)" % frames)
	var base := GSHumanoidAssets.library_for(GSHumanoidAssets.CLIP_BODY, null)
	_check(base != null and base.get_animation_list() == sync_base.get_animation_list(), "the prepared shared set has the same clips")
	_check(is_equal_approx(GSHumanoidAssets.sit_height(), sync_sit), "and the same sit height")
	var prepared_other := GSHumanoidAssets.library_for(other, skeleton)
	_check(_first_key(prepared_other, GSHumanoidClips.IDLE).is_equal_approx(_first_key(sync_other, GSHumanoidClips.IDLE)), "the prepared retarget is the one library_for makes")
	GSHumanoidAssets.clear_cache()
	GSHumanoidAssets.prepare_libraries([other])
	_check(GSHumanoidAssets.library_for(GSHumanoidAssets.CLIP_BODY, null).get_animation_list() == sync_base.get_animation_list(), "library_for during a prepared build answers at once, the same")
	GSHumanoidAssets.clear_cache()
	frames = 0
	while not GSHumanoidAssets.poll_libraries() and frames < 1200:
		frames += 1
		await get_tree().process_frame
	_check(frames < 1200 and GSHumanoidAssets.poll_libraries(), "a build cleared mid-way still ends (%d frames)" % frames)
	GSHumanoidAssets.prepare_libraries([other])
	while not GSHumanoidAssets.poll_libraries() and frames < 2400:
		frames += 1
		await get_tree().process_frame
	_check(GSHumanoidAssets.library_for(other, skeleton) == GSHumanoidAssets.library_for(other, skeleton) and frames < 2400, "and a fresh one after it builds")
	GSHumanoidAssets.clear_cache()
	probe.free()


static func _first_key(library: AnimationLibrary, clip: StringName) -> Quaternion:
	var animation := library.get_animation(clip)
	for t in animation.get_track_count():
		if animation.track_get_type(t) == Animation.TYPE_ROTATION_3D and animation.track_get_key_count(t) > 0:
			return animation.track_get_key_value(t, 0)
	return Quaternion()


## An arm or hand painted a colour no WEARS role covers keeps its painted colour whatever the
## person wears: brown forearms, white fingers. Dark neutrals (shadows, cuffs) may stay.
func _test_arm_swatches() -> void:
	_section("no unmapped arm or hand swatch")
	var image := (load("res://addons/gs_player_char/people/atlas_people.png") as Texture2D).get_image()
	var neutral := ["2a2927", "2a2929", "141414"]
	for id: StringName in [&"matt", &"lis", &"sam", &"shaun"]:
		var mapped := []
		for hexes: Array in GSHumanoidAssets.WEARS[id].values():
			mapped.append_array(hexes)
		var model := (load("res://addons/gs_player_char/people/people_%s.glb" % id) as PackedScene).instantiate()
		var mesh: MeshInstance3D = model.find_children("*", "MeshInstance3D", true, false).front()
		var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false).front()
		var arrays := mesh.mesh.surface_get_arrays(0)
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var per := bones.size() / uvs.size()
		var total := 0
		var loose := {}
		for i in uvs.size():
			var best := 0
			for k in per:
				if weights[i * per + k] > weights[i * per + best]:
					best = k
			var bind := bones[i * per + best]
			var bone_name := String(mesh.skin.get_bind_name(bind)) if mesh.skin != null and mesh.skin.get_bind_name(bind) != &"" else skeleton.get_bone_name(bind)
			if not ["Shoulder", "UpperArm", "LowerArm", "Pinky", "Middle", "Index", "Thumb", "Fist"].any(func(r: String) -> bool: return bone_name.contains(r)):
				continue
			total += 1
			var hex := image.get_pixel(clampi(int(uvs[i].x * image.get_width()), 0, image.get_width() - 1), clampi(int(uvs[i].y * image.get_height()), 0, image.get_height() - 1)).to_html(false)
			if not mapped.has(hex) and not neutral.has(hex):
				loose[hex] = int(loose.get(hex, 0)) + 1
		model.free()
		var worst := 0
		for hex: String in loose:
			worst = maxi(worst, int(loose[hex]))
		_check(total > 0 and worst * 100 <= total * 3, "%s: arm and hand swatches all mapped (%s)" % [id, loose])


class _SiteDoc:
	extends RefCounted
	var schema_id: StringName = &"builtin"
	var parts: Dictionary = {}

	func part_in(slot: StringName) -> StringName:
		return StringName(str(parts.get(slot, "")))


