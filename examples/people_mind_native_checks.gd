extends RefCounted

## The people suite's native-mind section: the figure whose state, stance and clip are chosen in GameSpice Sim is drawn as the
## one the script decides for, bone for bone, one at a time and batched. It fails without the native class: a missing library
## fails outside CI, and CI, which has no gs-sim, compares script with script, as a library too old to be used does.

const Motion := preload("people_native_motion.gd")
const DELTA := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("native figure mind decides what the script decides")
	var there := GSHumanoidNativeMind.available()
	var loaded := ClassDB.class_exists(GSHumanoidNativeMind.MIND_CLASS)
	suite._check(loaded or OS.has_environment("CI"), "GSSimFigureMind is loaded (library %s, used %s)" % [loaded, there])
	if not loaded and not OS.has_environment("CI"):
		return
	await _pair(false, there)
	await _pair(true, there)
	await _hops(there)
	if GSHumanoidFigure._can_gait:
		await _gait()


## Running hops with one tick on the floor between jumps: neither mind may leave the air state there (the run clip showed
## once a hop), and both land once the floor is stayed on.
func _hops(there: bool) -> void:
	var was := GSHumanoidNativeMind.native
	var world := Node3D.new()
	suite.add_child(world)
	var pair: Array[GSHumanoidFigure] = []
	for native: bool in [false, true]:
		GSHumanoidNativeMind.native = native
		pair.append(Motion.figure(world))
	GSHumanoidNativeMind.native = was
	var grounded := 0
	var differ := 0
	for i in 90:
		await suite.get_tree().process_frame
		var on_floor := i < 5 or i % 20 == 5 or i >= 60
		var vertical := 0.0 if on_floor else (3.0 if i % 20 < 14 else -3.0)
		for f in pair:
			f.set_motion({"on_floor": on_floor, "vertical": vertical, "speed": 5.0, "velocity": Vector3(0.0, vertical, -5.0)})
			f.animate(5.0, DELTA)
		differ += int(pair[0].state != pair[1].state or pair[0].clip != pair[1].clip)
		if i >= 15 and i < 60:
			grounded += int(not pair[0].state in [GSPlayerAnimState.JUMP, GSPlayerAnimState.FALL])
	var landed := pair[0].state == GSPlayerAnimState.RUN and pair[1].state == GSPlayerAnimState.RUN
	suite._check((pair[1]._mind != null) == there and grounded == 0 and differ == 0 and landed,
		"hops: %d ticks out of the air state, %d differ between the minds, landed %s" % [grounded, differ, landed])
	world.queue_free()
	await suite.get_tree().process_frame


## The gait settings reach the native mind: a hard sprint and its stop show no walk on the way up and no run on the way down.
func _gait() -> void:
	var world := Node3D.new()
	suite.add_child(world)
	var seen: Array[PackedStringArray] = []
	for on: bool in [false, true]:
		var f := Motion.figure(world)
		f.set_run_speeds(3.04, 2.74)
		if on:
			f.start_run_accel = 20.0
			f.brake_accel = 6.0
			f.sprint_min_speed = 3.2
		var states := PackedStringArray()
		var speed := 0.0
		for i in 120:
			await suite.get_tree().process_frame
			var sprinting := i >= 10 and i < 60
			speed = move_toward(speed, 5.7 if sprinting else 0.0, (50.0 if sprinting else 17.0) * DELTA)
			f.set_motion({"on_floor": true, "vertical": 0.0, "speed": speed, "velocity": Vector3(0.0, 0.0, -speed), "sprinting": sprinting})
			f.animate(speed, DELTA)
			var now := "sprint" if f._sprint_clip and f.state == GSPlayerAnimState.RUN else str(f.state)
			if states.is_empty() or states[-1] != now:
				states.append(now)
		seen.append(states)
	var idle := str(GSPlayerAnimState.IDLE)
	var walk := str(GSPlayerAnimState.WALK)
	suite._check(seen[1] == PackedStringArray([idle, "sprint", walk, idle]) and seen[0].size() > seen[1].size(),
		"gait settings: %s by speed alone, %s with them" % ["-".join(seen[0]), "-".join(seen[1])])
	world.queue_free()
	await suite.get_tree().process_frame


## A script-decided and a native-decided figure through the shared motion and [method _events], [param batched] or not.
func _pair(batched: bool, there: bool) -> void:
	var was := GSHumanoidNativeMind.native
	var world := Node3D.new()
	suite.add_child(world)
	# A wall ahead of the straight run at the end, so the high port's rays have something to hit.
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(4.0, 4.0, 0.2)
	shape.shape = box
	wall.add_child(shape)
	wall.position = Vector3(0.0, 1.0, -0.8)
	world.add_child(wall)
	var pair: Array[GSHumanoidFigure] = []
	for native: bool in [false, true]:
		GSHumanoidNativeMind.native = native
		pair.append(Motion.figure(world))
	GSHumanoidNativeMind.native = was
	var sides := pair[0]._mind == null and (pair[1]._mind != null) == there
	var gaps := 0
	var fields := 0
	var states := {}
	var clips := {}
	for i in Motion.FRAMES * 2:
		await suite.get_tree().process_frame
		var frame := i % Motion.FRAMES
		wall.position.y = 1.0 if i % 160 < 80 else 50.0
		for f in pair:
			var motion := Motion.motion(frame)
			Motion.on_wall(motion, frame, f.global_position)
			_events(f, motion, i)
			f.set_motion(motion)
			if not batched:
				f.animate(Motion.speed(frame), DELTA)
		if batched:
			GSHumanoidFigureBatch.animate_all(pair, PackedFloat64Array([Motion.speed(frame), Motion.speed(frame)]), PackedFloat64Array([DELTA, DELTA]))
		gaps += int(Motion.gap(pair[0].skeleton(), pair[1].skeleton()) != 0.0)
		fields += int(_fields(pair[0]) != _fields(pair[1]))
		states[pair[0].state] = true
		clips[pair[0].clip] = true
	suite._check(sides and gaps == 0 and fields == 0 and states.size() >= 9 and clips.size() >= 12,
		"%s: %d frames, %d states, %d clips: %d poses and %d decisions differ"
		% ["batched" if batched else "one at a time", Motion.FRAMES * 2, states.size(), clips.size(), gaps, fields])
	world.queue_free()
	await suite.get_tree().process_frame


## Everything the step decides, compared exactly.
static func _fields(f: GSHumanoidFigure) -> Array:
	return [f.state, f.clip, f.crouch_amount, f._fold, f._sprint, f._climb, f._support_weight, f._sprint_clip, f.legs.twist,
		f.legs.along_speed, f.legs.backward, f.action, f.overlay, f._st_wanted[0], f._st_wanted[1], f.arms.charge]


## The settings and actions a game changes, at their frames of the second pass.
static func _events(f: GSHumanoidFigure, motion: Dictionary, i: int) -> void:
	match i:
		60:
			f.play_action(&"wave", true)
		250:
			f.set_hold(GSHumanoidFigure.Hold.MELEE)
		290:
			f.set_hold(GSHumanoidFigure.Hold.NONE)
			f.play_action(&"wave", true)
		335:
			f.zombie_gait = true
		345:
			f.set_run_speeds(3.0, 2.0)
			f.sprint_speed = 5.0
			f.run_clip_max_speed = 0.0
		425:
			f.resume()
		430:
			f.zombie_gait = false
			f.set_hold(GSHumanoidFigure.Hold.GUN)
	if i >= 240 and i < 250:
		motion["swimming"] = true
	elif i >= 252 and i < 262:
		motion["climbing"] = true
		motion["vertical"] = 1.5
	elif i >= 315 and i < 330:
		motion["sliding"] = true
	elif i >= 432 and i < 440:
		motion["downed"] = true
		motion["propped"] = i >= 436
	elif i >= 440 and i < 450:
		motion["seated"] = true
		motion["driving"] = i >= 445
	elif i >= 474:
		motion["alive"] = false
