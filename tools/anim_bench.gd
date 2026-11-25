extends Node3D

## 32 armed people moving like a match's remote players (gun, aim pitch, support grip, mixed distances), fixed delta. Prints `ANIM_BENCH us_per_call=` (median of rounds), phases with `--parts 1`, and `ANIM_DIGEST` (hash of every pose_record every frame) to prove a change leaves the pose bit-identical.
## Args after `--`: --frames N --rounds N --parts 0|1 --native 0|1 --fused 0|1 --grouped 0|1 / --threads N (clips stepped in one native call on N threads) --batch 0|1 (`--native 0` poses with scripts alone, `--fused 0` one native call per step,
## `--batch 1` steps all 32 through [GSHumanoidFigureBatch]; each digest must match the native run's). `--dup N` (with `--batch 1`) lists each figure N times a call, as a game carrying steps over frames does.

const COUNT := 32
const DT := 1.0 / 60.0

var _people: Array[GSHumanoidFigure] = []
var _camera: Camera3D
var _batch := false
var _queue: Array[GSHumanoidFigure] = []
var _speeds := PackedFloat64Array()
var _deltas := PackedFloat64Array()


func _ready() -> void:
	GSLog.set_level(GSLog.Level.ERROR)
	GSHumanoidNativeLegs.native = _arg("native", 1) == 1
	GSHumanoidNativeLegs.fused = _arg("fused", 1) == 1
	_batch = _arg("batch", 0) == 1
	GSHumanoidNativeClips.grouped = _arg("grouped", 1) == 1
	GSHumanoidNativeClips.threads = _arg("threads", 0)
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.position = Vector3(0, 1.7, 0)
	_camera.current = true
	for i in COUNT:
		var f := GSHumanoidFigure.new()
		add_child(f)
		f.build(GSHumanoidLook.stock(i * 31 + 7), 1.8)
		var ring := (4.0 + float(i % 8) * 2.5) if _arg("front", 0) == 1 else 4.0 + float(i % 8) * 6.5
		var angle := float(i) * 0.7
		if _arg("front", 0) == 1:
			angle = (float(i) / float(COUNT) - 0.5) * 1.0
		f.position = Vector3(sin(angle) * ring, 0, -cos(angle) * ring)
		f.set_hold(GSHumanoidFigure.Hold.GUN)
		_people.append(f)
	for n in maxi(_arg("dup", 1), 1):
		_queue.append_array(_people)
	_speeds.resize(_queue.size())
	_deltas.resize(_queue.size())
	_deltas.fill(DT)
	_run.call_deferred()


func _arg(name: String, fallback: int) -> int:
	var args := OS.get_cmdline_user_args()
	var at := args.find("--" + name)
	return int(args[at + 1]) if at >= 0 and at + 1 < args.size() else fallback


func _step(frame: int) -> void:
	var t := float(frame) * DT
	for i in COUNT:
		var f := _people[i]
		var phase := t * 0.37 + float(i) * 0.9
		var speed := 0.0 if (frame / 90 + i) % 5 == 0 else 2.0 + 4.5 * (0.5 + 0.5 * sin(phase))
		var heading := phase * 0.6 + float(i)
		var v := Vector3(sin(heading), 0.0, cos(heading)) * speed
		var air := (frame + i * 13) % 240 < 30
		v.y = 3.0 - float((frame + i * 13) % 240) * 0.2 if air else 0.0
		f.rotation = Vector3(0.0, float(i) * 0.4 + t * 0.2, 0.0)
		f.set_motion({"on_floor": not air, "vertical": v.y, "crouched": (frame / 120 + i) % 7 == 0,
			"sliding": false, "swimming": false, "climbing": false, "alive": true, "wall_running": false,
			"velocity": v, "wall": Plane(), "aim": 0.4 * sin(t + float(i))})
		f.set_hold(GSHumanoidFigure.Hold.GUN)
		f.set_support_grip(f.global_transform * Vector3(0.05, 1.25, -0.45))
		if _batch:
			for k in range(i, _queue.size(), COUNT):
				_speeds[k] = Vector2(v.x, v.z).length()
		else:
			f.animate(Vector2(v.x, v.z).length(), DT)
	if _batch:
		GSHumanoidFigureBatch.animate_all(_queue, _speeds, _deltas)


func _run() -> void:
	var frames := _arg("frames", 600)
	var rounds := _arg("rounds", 5)
	var parts := _arg("parts", 0) == 1
	# Digest: one fixed run from frame 0, every pose hashed every frame.
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for frame in frames:
		_step(frame)
		for f in _people:
			ctx.update(f.pose_record().to_byte_array())
	print("ANIM_DIGEST frames=%d native=%s fused=%s batch=%s sha256=%s" % [frames, GSHumanoidNativeLegs.native, GSHumanoidNativeLegs.fused,
		_batch and GSHumanoidNativeLegs.batches(), ctx.finish().hex_encode()])
	var per_round: Array[float] = []
	for r in rounds:
		var total := 0
		for frame in frames:
			var t0 := Time.get_ticks_usec()
			_step(frames + r * frames + frame)
			total += Time.get_ticks_usec() - t0
		per_round.append(float(total) / float(frames * COUNT))
	per_round.sort()
	print("ANIM_BENCH us_per_call=%.2f rounds=%s" % [per_round[per_round.size() / 2], str(per_round)])
	if parts:
		_parts(frames)
	get_tree().quit()


## Each phase called on its own after a normal step, timed per call. Mutates the pose (a second
## bend), so run after the digest; times only.
func _parts(frames: int) -> void:
	var names := ["motion+machine", "legs.restore", "legs.update", "clip_for", "play", "step_for_distance",
		"anim.advance", "overlays", "aim", "ease", "legs.apply", "support", "swim", "crawl", "on_wall", "own.apply", "skeleton_up", "carry", "floor", "matched_rate"]
	var sums := {}
	for n in names:
		sums[n] = 0
	var start := frames * 10
	for frame in frames:
		_step(start + frame)
		for f in _people:
			var t := Time.get_ticks_usec()
			var m: Dictionary = f._motion.duplicate()
			m["speed"] = 3.0
			f._machine.advance(m, DT)
			t = _lap(sums, "motion+machine", t)
			f.legs.restore(f._skeleton)
			t = _lap(sums, "legs.restore", t)
			f.legs.update(f.global_basis, f._motion.get("velocity", Vector3.ZERO), DT)
			t = _lap(sums, "legs.update", t)
			var w: Array = f._clip_for(f.state, 3.0)
			t = _lap(sums, "clip_for", t)
			f._play(w[0], w[1])
			t = _lap(sums, "play", t)
			GSHumanoidFrames.step_for_distance(f, f._mesh)
			t = _lap(sums, "step_for_distance", t)
			f._anim.advance(DT)
			t = _lap(sums, "anim.advance", t)
			f._apply_overlays()
			t = _lap(sums, "overlays", t)
			f._apply_aim()
			t = _lap(sums, "aim", t)
			f._ease.step(f._skeleton, DT)
			t = _lap(sums, "ease", t)
			f.legs.apply(f._skeleton, f._skeleton_up())
			t = _lap(sums, "legs.apply", t)
			f._apply_support()
			t = _lap(sums, "support", t)
			f._apply_swim(DT)
			t = _lap(sums, "swim", t)
			f._apply_crawl_feet(3.0, DT)
			t = _lap(sums, "crawl", t)
			f.legs.on_wall(f._skeleton, Plane(), Vector3.UP, 0.0)
			t = _lap(sums, "on_wall", t)
			f._own.apply(f._skeleton, f._mesh)
			t = _lap(sums, "own.apply", t)
			f._skeleton_up()
			t = _lap(sums, "skeleton_up", t)
			f._apply_carry()
			t = _lap(sums, "carry", t)
			f._apply_floor()
			t = _lap(sums, "floor", t)
			f._matched_rate(3.0, DT)
			t = _lap(sums, "matched_rate", t)
	for n in names:
		print("ANIM_PART %-18s %.2f us/call" % [n, float(sums[n]) / float(frames * COUNT)])


func _lap(sums: Dictionary, key: String, since: int) -> int:
	var now := Time.get_ticks_usec()
	sums[key] += now - since
	return now
