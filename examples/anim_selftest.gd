extends Node

## Exercises gs-player-char's animation half with no rig, no sheet and no renderer.
## godot --headless --path . res://examples/anim_selftest.tscn

const SECTIONS := 9
const CHECKS := 137

var _passed := 0
var _failed := 0
var _section_count := 0


func _ready() -> void:
	GSLog.set_level(GSLog.Level.ERROR)
	_run()


func _run() -> void:
	_line("gs-player-char animation self-test")
	_line("")

	_test_states()
	_test_hysteresis()
	_test_clips()
	_test_set()
	await _test_driver()
	await _test_sinks()
	_test_foot_plant()
	_test_clip_families()
	_test_assembled_model()

	_line("")
	_line("%d sections, %d passed, %d failed" % [_section_count, _passed, _failed])

	if _section_count != SECTIONS:
		_line("ERROR: %d of %d sections ran." % [_section_count, SECTIONS])
		get_tree().quit(1)
		return

	if _passed + _failed != CHECKS:
		_line(
			"ERROR: %d checks ran, %d expected. A section aborted part-way."
			% [_passed + _failed, CHECKS]
		)
		get_tree().quit(1)
		return

	get_tree().quit(1 if _failed > 0 else 0)


## Stands in for [GSPlayerSpriteVisual], which the driver must never name.
class StubSprite extends Node:
	var row := -1
	var frame := -1
	var angle := 0.0
	var row_calls := 0
	var frame_calls := 0

	func set_row(p_row: int) -> void:
		row = p_row
		row_calls += 1

	func set_frame(p_frame: int) -> void:
		frame = p_frame
		frame_calls += 1

	func set_facing_angle(p_angle: float) -> void:
		angle = p_angle


func _ground(speed: float, crouched: bool = false) -> Dictionary:
	return {"speed": speed, "on_floor": true, "crouched": crouched, "vertical": 0.0}


func _air(vertical: float) -> Dictionary:
	return {"speed": 0.0, "on_floor": false, "vertical": vertical}


func _test_states() -> void:
	_section("locomotion states")

	var s := GSPlayerAnimState.new()
	_check(s.validate().ok, "the defaults validate")
	_check(s.state() == GSPlayerAnimState.IDLE, "and it starts idle")

	_check(s.advance(_ground(0.0), 0.016) == GSPlayerAnimState.IDLE, "standing still is idle")
	_check(s.advance(_ground(1.0), 0.016) == GSPlayerAnimState.WALK, "a slow speed is a walk")
	_check(s.advance(_ground(8.0), 0.016) == GSPlayerAnimState.RUN, "a fast one is a run")
	_check(s.is_moving(), "and it says so")
	_check(s.advance(_ground(0.0), 0.016) == GSPlayerAnimState.IDLE, "and back to idle")

	_check(
		s.advance(_ground(0.0, true), 0.016) == GSPlayerAnimState.CROUCH_IDLE,
		"crouching still is its own state"
	)
	_check(
		s.advance(_ground(2.0, true), 0.016) == GSPlayerAnimState.CROUCH_WALK,
		"and so is crouching along"
	)

	_test_states_air(s)


func _test_states_air(s: GSPlayerAnimState) -> void:
	# The air has a grace window.
	s.forget_state()
	_check(
		s.advance(_air(0.0), 0.016) == GSPlayerAnimState.IDLE,
		"one frame off the ground is not a jump — a stair step, a ramp seam and a "
		+ "physics jitter all leave the floor for a tick, and a character that started "
		+ "a jump animation each time would twitch its way upstairs"
	)

	var state := s.advance(_air(5.0), 0.2)
	_check(state == GSPlayerAnimState.JUMP, "but a real one, going up, is a jump")
	_check(s.is_airborne(), "and it says so")
	_check(s.advance(_air(-5.0), 0.016) == GSPlayerAnimState.FALL, "going down is a fall")

	var landing := s.advance(
		{"speed": 0.0, "on_floor": true, "vertical": -10.0}, 0.016
	)
	_check(landing == GSPlayerAnimState.LAND, "a hard landing plays a landing")
	_check(
		s.advance(_ground(0.0), 0.016) == GSPlayerAnimState.LAND,
		"which holds for its own time rather than being gone the next frame"
	)
	_check(
		s.advance(_ground(0.0), 1.0) == GSPlayerAnimState.IDLE,
		"and then lets locomotion resume"
	)

	s.forget_state()
	s.land_stride_speed = 1.0
	var _jumped := s.advance(_air(-5.0), 0.2)
	var running := s.advance({"speed": 3.0, "on_floor": true, "vertical": -10.0}, 0.016)
	var stopped := s.advance({"speed": 0.5, "on_floor": true, "vertical": -10.0}, 0.016)
	_check(
		running != GSPlayerAnimState.LAND and stopped != GSPlayerAnimState.LAND,
		"with land_stride_speed set, a landing still moving that fast goes straight back to its stride (the land clip "
		+ "stands still and its planted feet would skate), and nothing replays the landing once it has gone"
	)
	s.land_stride_speed = 0.0

	s.forget_state()
	var _fell := s.advance(_air(-1.0), 0.2)
	var soft := s.advance({"speed": 0.0, "on_floor": true, "vertical": -1.0}, 0.016)
	_check(
		soft != GSPlayerAnimState.LAND,
		"and a gentle landing plays nothing, so walking off a kerb is not an event"
	)

	_check(
		s.advance({"climbing": true}, 0.016) == GSPlayerAnimState.CLIMB,
		"climbing overrides everything"
	)
	_check(
		s.advance({"swimming": true}, 0.016) == GSPlayerAnimState.SWIM,
		"and so does swimming"
	)
	_check(
		s.advance({"alive": false, "speed": 9.0}, 0.016) == GSPlayerAnimState.DEAD,
		"and being dead overrides both"
	)

	s.forget_state()
	_check(s.state() == GSPlayerAnimState.IDLE, "it can be put back for a respawn")
	_check(
		s.advance({}, 0.016) == GSPlayerAnimState.IDLE,
		"and a caller that knows nothing still gets a state rather than a crash"
	)

	var bad := GSPlayerAnimState.new()
	bad.run_exit_speed = 9.0
	_check(not bad.validate().ok, "thresholds with no gap between them are refused")

	var bad2 := GSPlayerAnimState.new()
	bad2.move_exit_speed = 5.0
	_check(not bad2.validate().ok, "at either end")
	_check(s.describe().contains("idle"), "and it describes itself")


func _test_hysteresis() -> void:
	_section("hysteresis")

	var s := GSPlayerAnimState.new()
	s.run_speed = 4.0
	s.run_exit_speed = 3.4

	_check(s.advance(_ground(3.7), 0.016) == GSPlayerAnimState.WALK, "3.7 from a walk is a walk")
	_check(s.advance(_ground(4.2), 0.016) == GSPlayerAnimState.RUN, "4.2 becomes a run")
	_check(
		s.advance(_ground(3.7), 0.016) == GSPlayerAnimState.RUN,
		"and 3.7 from a RUN is still a run — which is the whole point: one threshold "
		+ "makes a player holding a stick at the boundary flicker every tick"
	)
	_check(s.advance(_ground(3.0), 0.016) == GSPlayerAnimState.WALK, "below the exit, it walks")

	# The flicker, measured. A single-threshold machine changes state on every tick of
	# this sequence; a hysteretic one changes twice.
	var noisy := GSPlayerAnimState.new()
	noisy.forget_state()
	var changes := 0
	var last := noisy.state()

	for i in range(40):
		var speed := 4.0 + (0.15 if i % 2 == 0 else -0.15)
		var now := noisy.advance(_ground(speed), 0.016)
		if now != last:
			changes += 1
			last = now

	_check(
		changes <= 2,
		"forty ticks of speed jittering either side of the threshold produce %d state "
		% changes + "changes, not forty"
	)

	var stop := GSPlayerAnimState.new()
	_check(stop.advance(_ground(0.15), 0.016) == GSPlayerAnimState.IDLE, "0.15 from idle is idle")
	_check(stop.advance(_ground(0.3), 0.016) == GSPlayerAnimState.WALK, "0.3 starts a walk")
	_check(
		stop.advance(_ground(0.15), 0.016) == GSPlayerAnimState.WALK,
		"and the same trick applies at the standing-still boundary, where it stops a "
		+ "character twitching while being pushed by a slope"
	)


func _test_clips() -> void:
	_section("clips")

	var c := GSPlayerAnimClip.make(&"walk", true, 1, 8)
	c.fps = 10.0
	_check(c.name_for_player() == &"walk", "a clip names itself for an AnimationPlayer")

	c.clip_name = &"Walk_Forward"
	_check(c.name_for_player() == &"Walk_Forward", "or carries an explicit name")

	_check(is_equal_approx(c.sheet_duration(), 0.8), "eight frames at 10 fps is 0.8 s")
	_check(c.frame_at(0.0) == 0, "it starts on frame zero")
	_check(c.frame_at(0.25) == 2, "and advances")
	_check(c.frame_at(0.85) == 0, "and a looping clip wraps")

	var once := GSPlayerAnimClip.make(&"land", false, 7, 3)
	once.fps = 10.0
	_check(
		once.frame_at(9.0) == 2,
		"a one-shot holds its last frame instead of snapping back, which would read as "
		+ "the animation being cut off rather than as having finished"
	)
	_check(once.finished_at(0.35), "and says when it is done")
	_check(not once.finished_at(0.1), "and when it is not")
	_check(not c.finished_at(999.0), "while a looping clip is never finished")

	# Events, which are the part that is wrong in a way nobody can describe.
	var stepper := GSPlayerAnimClip.make(&"walk", true, 1, 8)
	stepper.fps = 10.0
	stepper.footsteps = PackedFloat32Array([0.25])
	stepper.events = {"swish": 0.75}

	_check(
		stepper.events_between(0.0, 0.1).is_empty(),
		"an event before its moment does not fire"
	)
	_check(
		stepper.events_between(0.15, 0.25).has("footstep"),
		"an event whose moment falls inside the window does"
	)
	_check(
		stepper.events_between(0.25, 0.35).is_empty(),
		"and does not fire again the next tick — a window rather than an instant is "
		+ "the only thing that fires an event exactly once"
	)
	_check(stepper.events_between(0.55, 0.65).has("swish"), "named events fire too")

	var fired := 0
	var t := 0.0
	while t < 1.6:
		fired += stepper.events_between(t, t + 0.05).size()
		t += 0.05
	_check(
		fired == 4,
		"and over two full loops, two events fire twice each (%d) — a looping clip's "
		% fired + "events fire once per pass"
	)

	_check(c.describe().contains("walk"), "and a clip describes itself")


func _test_set() -> void:
	_section("an animation set")

	var set := GSPlayerAnimSet.locomotion()
	_check(set.build().ok, "the locomotion preset builds")
	_check(set.ids().size() == 11, "with eleven clips")
	_check(
		set.missing_for(GSPlayerAnimSet.locomotion_states()).is_empty(),
		"covering every state the machine can produce — a state with no clip is "
		+ "invisible at runtime, because the character just keeps playing what it was"
	)

	_check(set.clip(GSPlayerAnimState.RUN).id == &"run", "a state resolves to its clip")
	_check(
		set.clip(&"nonsense").id == GSPlayerAnimState.IDLE,
		"and an unmapped one falls back, because the set declared a fallback"
	)

	var strict := GSPlayerAnimSet.locomotion()
	strict.fallback = &""
	_check(
		strict.clip(&"nonsense") == null,
		"a set with no fallback answers nothing, which is visible — the alternative, "
		+ "quietly using the first clip, plays an idle for every unmapped action"
	)

	var partial := GSPlayerAnimSet.new()
	partial.clips = [GSPlayerAnimClip.make(&"idle")]
	_check(partial.build().ok, "a smaller set builds")
	_check(
		partial.missing_for(GSPlayerAnimSet.locomotion_states()).size() == 10,
		"and reports every state it cannot cover, all at once rather than one bug "
		+ "report at a time"
	)

	var dup := GSPlayerAnimSet.new()
	dup.clips = [GSPlayerAnimClip.make(&"a"), GSPlayerAnimClip.make(&"a")]
	_check(not dup.build().ok, "two clips with one name are refused")

	var bad := GSPlayerAnimSet.new()
	bad.clips = [GSPlayerAnimClip.make(&"a")]
	bad.fallback = &"missing"
	_check(not bad.build().ok, "and a fallback that is not in the set")
	_check(not GSPlayerAnimSet.new().build().ok, "and an empty one")
	_check(set.describe_lines().size() == 12, "and a set describes itself")


func _test_driver() -> void:
	_section("the driver")

	var player := GSPlayer.new()
	add_child(player)

	var driver := GSPlayerAnimDriver.new()
	driver.anim_set = GSPlayerAnimSet.locomotion()
	driver.auto_drive = false
	player.add_child(driver)

	await get_tree().process_frame

	var changes: Array = []
	driver.state_changed.connect(func(from: StringName, to: StringName) -> void:
		changes.append([String(from), String(to)])
	)
	var events: Array = []
	driver.clip_event.connect(func(event: StringName, _at: float) -> void:
		events.append(String(event))
	)

	_check(driver.state() == GSPlayerAnimState.IDLE, "the driver starts idle")

	var clip := driver.drive(_ground(8.0), 0.016)
	_check(clip != null and clip.id == GSPlayerAnimState.RUN, "driving picks a clip")
	_check(changes.size() == 1, "with a signal when the state changed")
	_check(driver.elapsed() == 0.0, "and a fresh clip starts at zero")

	driver.drive(_ground(8.0), 0.1)
	_check(driver.elapsed() > 0.0, "and then advances")
	_check(
		events.size() > 0,
		"firing the clip's own events — a footstep on a wall clock drifts out of step "
		+ "with the animation the moment the frame rate changes"
	)

	# One-shot actions over the base.
	var actions: Array = []
	driver.action_started.connect(func(a: StringName) -> void: actions.append(String(a)))
	var finished: Array = []
	driver.action_finished.connect(func(a: StringName, interrupted: bool) -> void:
		finished.append([String(a), interrupted])
	)

	_check(not driver.play_action(&"nonexistent").ok, "an unmapped action is refused")
	_check(
		driver.play_action(&"nonexistent").error.message.contains("nonexistent"),
		"by name, because an animation that never plays is invisible and gets reported "
		+ "as 'the reload does not work'"
	)

	_check(driver.play_action(GSPlayerAnimState.LAND).ok, "a mapped one starts")
	_check(actions.size() == 1, "with a signal")
	_check(driver.action() == GSPlayerAnimState.LAND, "and is current")

	driver.drive(_ground(8.0), 0.016)
	_check(
		driver.state() == GSPlayerAnimState.RUN,
		"and the locomotion state carries on underneath — a character reloading while "
		+ "running is doing both, and a driver that replaced the state stops their legs"
	)

	driver.drive(_ground(8.0), 2.0)
	_check(driver.action() == &"", "a one-shot finishes on its own")
	_check(finished.size() == 1 and not bool(finished[0][1]), "reporting it was not interrupted")

	var _a := driver.play_action(GSPlayerAnimState.LAND)
	var _b := driver.play_action(GSPlayerAnimState.JUMP)
	_check(
		finished.size() == 2 and bool(finished[1][1]),
		"and one started over another reports the first as interrupted"
	)

	driver.cancel_action()
	_check(driver.action() == &"", "an action can be cancelled")
	driver.cancel_action()
	_check(finished.size() == 3, "and cancelling nothing fires nothing")

	driver.forget_state()
	_check(driver.state() == GSPlayerAnimState.IDLE, "everything can be put back")
	_check(driver.clip() == null, "with no clip playing")

	var setless := GSPlayerAnimDriver.new()
	setless.auto_drive = false
	player.add_child(setless)
	await get_tree().process_frame
	_check(
		setless.drive(_ground(1.0), 0.016) == null,
		"a driver with no set drives nothing rather than erroring"
	)

	_check(driver.describe_lines().size() >= 1, "and it describes itself")

	player.queue_free()


func _test_sinks() -> void:
	_section("sinks")

	var player := GSPlayer.new()
	add_child(player)

	var driver := GSPlayerAnimDriver.new()
	driver.anim_set = GSPlayerAnimSet.locomotion()
	driver.auto_drive = false
	player.add_child(driver)

	# The sprite sink, duck-typed.
	var sprite_sink := GSPlayerAnimSpriteSink.new()
	driver.add_child(sprite_sink)

	var stub := StubSprite.new()
	driver.add_child(stub)

	await get_tree().process_frame

	_check(
		sprite_sink.target() == stub,
		"a sprite sink finds anything with set_row and set_frame — which is how this "
		+ "driver reaches a sprite visual without naming its class"
	)
	_check(sprite_sink.is_ready_to_play(), "and is ready")

	driver.drive(_ground(8.0), 0.016)
	_check(stub.row == 2, "driving sets the clip's row on the target")
	_check(stub.frame >= 0, "and a frame")

	var row_calls := stub.row_calls
	driver.drive(_ground(8.0), 0.001)
	_check(
		stub.row_calls == row_calls,
		"and the row is only set on a change — this runs once a frame for every "
		+ "visible character, and a setter called sixty times a second for the same "
		+ "value is sixty wasted calls per character"
	)

	driver.set_facing(1.25)
	_check(
		is_equal_approx(stub.angle, 1.25),
		"and a facing angle reaches a target that understands one"
	)

	sprite_sink.stop()
	driver.drive(_ground(0.0), 0.016)
	_check(stub.row == 0, "stopping resets the sink, so the next frame sets everything")

	await _test_sinks_player(player, driver, sprite_sink)


func _test_sinks_player(
	player: GSPlayer, driver: GSPlayerAnimDriver, sprite_sink: GSPlayerAnimSpriteSink
) -> void:
	# The AnimationPlayer sink, against a real one.
	var anim_player := AnimationPlayer.new()
	var library := AnimationLibrary.new()
	var animation := Animation.new()
	animation.length = 1.0
	var _added := library.add_animation(&"run", animation)
	var _lib := anim_player.add_animation_library(&"", library)

	var player_sink := GSPlayerAnimPlayerSink.new()
	driver.add_child(player_sink)
	player_sink.add_child(anim_player)

	await get_tree().process_frame

	_check(player_sink.player() == anim_player, "an AnimationPlayer sink finds its player")
	_check(player_sink.is_ready_to_play(), "and is ready")

	player_sink.play(driver.anim_set.clip(GSPlayerAnimState.RUN), 0.0)
	_check(player_sink.playing() == &"run", "and plays a clip it has")

	player_sink.play(driver.anim_set.clip(GSPlayerAnimState.SWIM), 0.0)
	_check(
		player_sink.playing() == &"run",
		"while a clip it does not have leaves the previous one alone and warns once — "
		+ "a missing clip otherwise looks like the animation system not working at all"
	)

	player_sink.stop()
	_check(player_sink.playing() == &"", "and it can be stopped")

	var orphan := GSPlayerAnimPlayerSink.new()
	add_child(orphan)
	await get_tree().process_frame
	_check(
		not orphan.is_ready_to_play(),
		"a sink with nothing to drive says so, and a driver skips it"
	)
	orphan.play(driver.anim_set.clip(GSPlayerAnimState.RUN), 0.0)
	_check(orphan.playing() == &"", "and driving it does nothing rather than crashing")

	_check(player_sink.describe_lines().size() == 1, "sinks describe themselves")
	_check(sprite_sink.describe_lines().size() == 1, "both of them")

	orphan.queue_free()
	player.queue_free()


func _test_foot_plant() -> void:
	_section("foot plant")

	var drifted := Quaternion(Vector3.UP, 1.0)
	drifted = Quaternion(drifted.x * 1.05, drifted.y * 1.05, drifted.z * 1.05, drifted.w * 1.05)
	var gained := GSHumanoidBlend.toward(Quaternion.IDENTITY, drifted, 1.0, 1.5)
	_check(absf(gained.length() - 1.0) < 0.001, "toward returns a unit rotation from a drifted target")
	_check(absf(gained.get_angle() - 1.5) < 0.01, "toward still applies the gain from a drifted target")

	var plant := GSFootPlant.new()
	var velocity := Vector3(1.2, 0.0, 0.0)
	var dt := 1.0 / 60.0
	var still := 0.0
	var apex := 0.0
	var hop := 0.0
	var touchdown_gap := 0.0
	var last: Array[Vector3] = []
	var was_planted := [true, true]
	for frame in 180:
		var t := frame * dt
		var body := velocity * t
		var feet := plant.step(t / 1.0, [body + Vector3(0, 0, -0.1), body + Vector3(0, 0, 0.1)] as Array[Vector3], velocity, 1.0)
		for i in 2:
			apex = maxf(apex, feet[i].y)
			if not last.is_empty():
				hop = maxf(hop, feet[i].distance_to(last[i]))
				if plant.is_planted(i) and was_planted[i]:
					still = maxf(still, feet[i].distance_to(last[i]))
				elif plant.is_planted(i):
					touchdown_gap = maxf(touchdown_gap, Vector2(feet[i].x - last[i].x, feet[i].z - last[i].z).length())
			was_planted[i] = plant.is_planted(i)
		last = feet
	_check(still < 0.0001, "a planted foot stays where it landed while the body walks on (%.5f m)" % still)
	_check(absf(apex - plant.lift) < 0.01, "a swing rises to the lift (%.3f m)" % apex)
	_check(hop < 0.12, "no foot jumps between frames (%.3f m)" % hop)
	_check(touchdown_gap < 0.02, "a foot lands where its swing was going (%.3f m)" % touchdown_gap)

	var turned := plant.step(0.1, [Vector3(5, 0, 0), Vector3(5, 0, 0)] as Array[Vector3], velocity, 1.0)
	_check(turned[0].distance_to(Vector3(5, 0, 0)) < plant.reach, "a body moved far away plants again under itself")
	plant.reset()
	_check(not plant.is_planted(0) and not plant.is_planted(1), "reset forgets every plant")

	var skeleton := Skeleton3D.new()
	skeleton.add_bone("Upper")
	skeleton.add_bone("Lower")
	skeleton.set_bone_parent(1, 0)
	skeleton.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)))
	skeleton.reset_bone_poses()
	var reached := GSHumanoidIk.two_bone_to(skeleton, 0, 1, Vector3(0, -0.5, 0), Vector3(0.3, -0.6, 0.2), Vector3(0, 0, 1), 1.0)
	_check(reached.distance_to(Vector3(0.3, -0.6, 0.2)) < 0.002, "two_bone_to reaches a target in reach (%.4f m off)" % reached.distance_to(Vector3(0.3, -0.6, 0.2)))
	reached = GSHumanoidIk.two_bone_to(skeleton, 0, 1, Vector3(0, -0.5, 0), Vector3(0, -3, 0), Vector3(0, 0, 1), 1.0)
	_check(absf(reached.length() - 1.0) < 0.01 and reached.y < -0.99, "and straightens toward one out of reach")
	skeleton.free()


## A body missing clips plays the nearest of each family; a cosmetic set plays over the rest only when the base and the
## game allow it, and never over the gameplay clips.
func _test_clip_families() -> void:
	_section("clip families and the animation override")
	var only := func(names: Array) -> Callable: return func(c: StringName) -> bool: return names.has(c)
	var lean: Callable = only.call([GSHumanoidClips.IDLE, GSHumanoidClips.WALK])
	_check(GSHumanoidClipFamilies.resolve(GSHumanoidClips.RUN_GUN, lean) == GSHumanoidClips.WALK, "a missing gun run plays the walk")
	_check(GSHumanoidClipFamilies.resolve(GSHumanoidClips.SPRINT, lean) == GSHumanoidClips.WALK, "a missing sprint falls through run to walk")
	_check(GSHumanoidClipFamilies.resolve(GSHumanoidClips.SWIM, lean) == GSHumanoidClips.IDLE, "a family with nothing there stands idle")
	_check(GSHumanoidClipFamilies.resolve(GSHumanoidClips.WAVE, lean) == GSHumanoidClips.IDLE, "a clip with no family stands idle")
	_check(GSHumanoidClipFamilies.resolve(GSHumanoidClips.WALK, lean) == GSHumanoidClips.WALK, "a clip that is there plays itself")
	_check(GSHumanoidClipFamilies.resolve(GSHumanoidClips.RUN, only.call([])) == &"", "a body with no clips plays nothing")
	var missing := GSHumanoidClipFamilies.missing_required(lean)
	_check(missing.size() == 5 and missing.has("death") and not missing.has("walk"), "the required families a base lacks are listed")
	_check(GSHumanoidAnimOverride.allowed(true, true) and not GSHumanoidAnimOverride.allowed(true, false) and not GSHumanoidAnimOverride.allowed(false, true), "the base and the game must both allow an override")
	var base := AnimationLibrary.new()
	var cosmetic := AnimationLibrary.new()
	for c: StringName in [GSHumanoidClips.IDLE, GSHumanoidClips.WALK, GSHumanoidClips.DEATH]:
		base.add_animation(c, Animation.new())
	var swagger := Animation.new()
	for c: StringName in [GSHumanoidClips.WALK, GSHumanoidClips.DEATH, GSHumanoidClips.RUN]:
		cosmetic.add_animation(c, swagger)
	GSHumanoidAnimOverride.clear()
	var made := GSHumanoidAnimOverride.library_for(base, cosmetic, "swagger")
	_check(made.get_animation(GSHumanoidClips.WALK) == swagger and made.get_animation(GSHumanoidClips.RUN) == swagger, "the cosmetic walk replaces the base's and fills its missing run")
	_check(made.get_animation(GSHumanoidClips.DEATH) == base.get_animation(GSHumanoidClips.DEATH), "a death clip stays the game's")
	_check(base.get_animation(GSHumanoidClips.WALK) != swagger, "the base library is untouched")
	_check(GSHumanoidAnimOverride.library_for(base, cosmetic, "swagger") == made, "one merged library per set, shared")
	_check(GSHumanoidAnimOverride.replaced(base, cosmetic) == PackedStringArray(["walk"]), "what it replaces is listed")
	var fig := GSHumanoidFigure.new()
	add_child(fig)
	fig.build(GSHumanoidLook.stock(0), 1.8)
	var player := fig.body_node().find_child("AnimationPlayer", true, false) as AnimationPlayer
	var own := player.get_animation_library(&"")
	var bounce := AnimationLibrary.new()
	bounce.add_animation(GSHumanoidClips.IDLE, swagger)
	_check(not fig.set_anim_override(bounce, "bounce", true, false) and player.get_animation_library(&"") == own, "a game that forbids it keeps the body's clips")
	_check(fig.set_anim_override(bounce, "bounce", true, true) and player.get_animation(GSHumanoidClips.IDLE) == swagger and fig.anim_override_key == "bounce", "allowed, the figure plays the cosmetic idle")
	fig.set_anim_override(null, "", true, true)
	_check(player.get_animation_library(&"") == own and fig.anim_override_key == "", "and puts its own back")
	fig.free()
	GSHumanoidAnimOverride.clear()

## A model shaped like gs-user-avatar's assembler output (a root, one skeleton, one merged mesh), made from the stock body.
func _assembled_model() -> Node3D:
	var src := GSHumanoidAssets.scene(GSHumanoidAssets.body_path(GSHumanoidAssets.CLIP_BODY)).instantiate() as Node3D
	var skeleton := src.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	var meshes := skeleton.find_children("*", "MeshInstance3D", true, false)
	var root := Node3D.new()
	root.name = "Avatar"
	skeleton.get_parent().remove_child(skeleton)
	skeleton.name = "Skeleton3D"
	root.add_child(skeleton)
	for i in range(1, meshes.size()):
		meshes[i].get_parent().remove_child(meshes[i])
		meshes[i].free()
	meshes[0].name = "Mesh"
	src.free()
	return root


func _test_assembled_model() -> void:
	_section("a figure from an assembled model")
	GSHumanoidAnimOverride.clear()
	var model := _assembled_model()
	var mesh := model.find_child("Mesh", true, false) as MeshInstance3D
	var baked := StandardMaterial3D.new()
	mesh.set_surface_override_material(0, baked)
	var fig := GSHumanoidFigure.new()
	add_child(fig)
	fig.build_from_model(model, 1.8, &"selftest_rig")
	_check(fig.from_art and fig.body_node() == model and fig.mesh() == mesh, "the figure draws the assembled model, not a capsule")
	_check(mesh.material_override == null and mesh.get_surface_override_material(0) == baked, "the baked materials are left as assembled")
	var tall := (GSHumanoidFrames.to_model(mesh, model) * mesh.mesh.get_aabb()).size.y * model.transform.basis.get_scale().y
	_check(absf(tall - 1.8) < 0.02, "it is scaled to the height asked for")
	var player := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check(player != null and player.has_animation(GSHumanoidClips.WALK), "the clips are on the model")
	var skeleton := fig.skeleton()
	_check(model.get_node_or_null(NodePath("CharacterArmature/Skeleton3D")) == skeleton, "the clips' track paths reach its skeleton")
	var rest := skeleton.get_bone_pose(skeleton.find_bone("head") if skeleton.find_bone("head") >= 0 else 1)
	fig.animate(4.0, 0.2)
	fig.animate(4.0, 0.2)
	var moved := false
	for b in skeleton.get_bone_count():
		if skeleton.get_bone_pose(b) != skeleton.get_bone_rest(b):
			moved = true
			break
	_check(moved and rest is Transform3D, "a walk moves its bones")
	var swagger := Animation.new()
	var bounce := AnimationLibrary.new()
	bounce.add_animation(GSHumanoidClips.IDLE, swagger)
	_check(not fig.set_anim_override(bounce, "bounce", true, false), "a game that forbids the override keeps the base clips")
	_check(fig.set_anim_override(bounce, "bounce", true, true) and player.get_animation(GSHumanoidClips.IDLE) == swagger, "allowed, the cosmetic idle plays")
	fig.free()

	var first := GSHumanoidFigure.new()
	var second := GSHumanoidFigure.new()
	add_child(first)
	add_child(second)
	first.build_from_model(_assembled_model(), 1.8, &"selftest_rig", bounce, "bounce", true, true)
	second.build_from_model(_assembled_model(), 1.8, &"selftest_rig")
	_check(first.anim_override_key == "bounce" and second.anim_override_key == "", "the override can be asked for at build time")
	var a := first.body_node().find_child("AnimationPlayer", true, false) as AnimationPlayer
	var b := second.body_node().find_child("AnimationPlayer", true, false) as AnimationPlayer
	_check(a.get_animation(GSHumanoidClips.WALK) == b.get_animation(GSHumanoidClips.WALK), "two figures of one rig share one retargeted clip set")
	first.free()
	second.free()

	var bare := GSHumanoidFigure.new()
	add_child(bare)
	var empty := Node3D.new()
	bare.build_from_model(empty, 1.8)
	_check(not bare.from_art and bare.body_node() != null, "a model with no skinned mesh is drawn as a capsule")
	bare.free()
	var none := GSHumanoidFigure.new()
	add_child(none)
	none.build_from_model(null, 1.8)
	_check(not none.from_art and none.body_node() != null, "no model at all is a capsule too")
	none.free()
	GSHumanoidAnimOverride.clear()


func _section(title: String) -> void:
	_section_count += 1
	_line("")
	_line("-- %s" % title)


func _check(condition: bool, what: String) -> void:
	if condition:
		_passed += 1
		_line("   ok   %s" % what)
	else:
		_failed += 1
		_line("  FAIL  %s" % what)


func _line(text: String) -> void:
	print(text)
