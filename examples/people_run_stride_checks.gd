extends RefCounted

## Level 166's run ([GSHumanoidRunStride]): how a registered body's legs cover the ground at a game's paces, on a figure that really moves over it. FC's size and
## speeds. Reports through the suite's `_section` and `_check`.

const ID := &"run_stride_body"
const PATH := "user://people_run_stride_body.glb"
const DT := 1.0 / 60.0
const HEIGHT := 1.372
const RUN_SPEED := 5.74
const SPRINT_SPEED := 7.2
## Steps a second a run and a sprint may take: 5 and 6 read as a wind-up toy.
const MAX_CADENCE := 4.6
## How far a planted ankle may slide over the ground, as a share of the body's own speed, on average over its stance.
const MAX_SKATE := 0.25
## A foot this near its standing height is planted, metres.
const PLANTED := 0.012
## The least a planted leg's knee opens in a run, degrees.
const MIN_KNEE := 125.0
## The farthest an ankle swings sideways off its hip from a running take-off to well after the landing, metres.
const MAX_KICK := 0.1
## The widest the feet split across the view in a strafe, from its first step on, metres.
const MAX_SPLIT := 0.5

var suite: Node


func _init(host: Node) -> void:
	suite = host


func _figure() -> GSHumanoidFigure:
	var look := GSHumanoidLook.stock(0)
	look.body = ID
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(look, HEIGHT)
	g.set_hold(GSHumanoidFigure.Hold.GUN)
	g.carry.set_class(&"rifle")
	g.sprint_speed = 6.0
	g.run_clip_max_speed = 8.0
	return g


## Moves [param g] one step at [param velocity] over the ground and returns its left and right hip, knee and ankle in its own frame.
func _step(g: GSHumanoidFigure, velocity: Vector3, on_floor: bool, sprint: bool) -> Array[Vector3]:
	g.position += Vector3(velocity.x, 0.0, velocity.z) * DT
	g.set_motion({"on_floor": on_floor, "alive": true, "velocity": velocity, "aim": 0.0, "sprinting": sprint})
	g.animate(Vector2(velocity.x, velocity.z).length(), DT)
	var sk := g.skeleton()
	sk.force_update_all_bone_transforms()
	var to := g._to_figure()
	var out: Array[Vector3] = []
	for side: String in [".L", ".R"]:
		var knee := sk.find_bone("LowerLeg" + side)
		var end := sk.get_bone_global_rest(knee).affine_inverse() * sk.get_bone_global_rest(sk.find_bone("Foot" + side)).origin
		out.append(to * sk.get_bone_global_pose(sk.find_bone("UpperLeg" + side)).origin)
		out.append(to * sk.get_bone_global_pose(knee).origin)
		out.append(to * (sk.get_bone_global_pose(knee) * end))
	return out


## Eight seconds forward at [param speed]: steps a second, the planted ankle's slide, the stance knee.
func _gait(speed: float, sprint: bool) -> Dictionary:
	var g := _figure()
	var sk := g.skeleton()
	var ground: float = (g._to_figure() * sk.get_bone_global_rest(sk.find_bone("Foot.L")).origin).y + PLANTED
	var last: Array[Vector3] = []
	# Footfalls: the other foot planted. Timed first to last, so a gait's odd fraction of a step does not count.
	var steps := 0
	var fell := Vector2i.ZERO
	var foot := -1
	var slid := 0.0
	var planted := 0
	var knee := 180.0
	for i in 540:
		var p := _step(g, Vector3(0.0, 0.0, -speed), true, sprint)
		if i >= 60:
			var low := 0 if p[2].y < p[5].y else 1
			if low != foot and p[low * 3 + 2].y < ground:
				fell = Vector2i(i if foot < 0 else fell.x, i)
				steps += int(foot >= 0)
				foot = low
			var at := low * 3
			if p[at + 2].y < ground and last[at + 2].y < ground:
				planted += 1
				slid += absf((p[at + 2].z - last[at + 2].z) / DT - speed)
				knee = minf(knee, rad_to_deg((p[at] - p[at + 1]).angle_to(p[at + 2] - p[at + 1])))
		last = p
	g.queue_free()
	return {"cadence": steps / maxf((fell.y - fell.x) * DT, DT), "slide": slid / maxf(planted * speed, 0.001), "planted": planted, "knee": knee}


func run() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(GSHumanoidFigure.body_path(&"matt")))
	file.close()
	var _r := GSHumanoidAssets.register_body(ID, PATH)
	suite._section("a registered body runs over the ground")
	for row: Array in [["run", RUN_SPEED, false], ["sprint", SPRINT_SPEED, true]]:
		var name: String = row[0]
		var got := _gait(row[1], row[2])
		suite._check(got["cadence"] <= MAX_CADENCE, "%s: %.1f steps a second at %.1f m/s (limit %.1f)" % [name, got["cadence"], row[1], MAX_CADENCE])
		suite._check(got["planted"] > 20 and got["slide"] <= MAX_SKATE,
			"%s: a planted foot stays on its spot (%.2f of the body's speed over %d frames, limit %.2f)" % [name, got["slide"], got["planted"], MAX_SKATE])
		suite._check(got["knee"] >= MIN_KNEE, "%s: the planted knee holds the body up (%.0f degrees, least %.0f)" % [name, got["knee"], MIN_KNEE])
	_jump()
	_strafe()
	var _u := GSHumanoidAssets.register_body(ID, "")
	DirAccess.remove_absolute(PATH)


func _jump() -> void:
	suite._section("a running jump keeps its legs under it")
	var g := _figure()
	for i in 60:
		var _p := _step(g, Vector3(0.0, 0.0, -RUN_SPEED), true, false)
	var worst := 0.0
	var at := 0.0
	for i in 90:
		var time := i * DT
		var flying := time < 0.875
		var p := _step(g, Vector3(0.0, 7.0 - 16.0 * time if flying else 0.0, -RUN_SPEED), not flying, false)
		var off := maxf(absf(p[2].x - p[0].x), absf(p[5].x - p[3].x))
		if off > worst:
			worst = off
			at = time
	suite._check(worst <= MAX_KICK, "no leg kicks sideways (%.2f m off its hip at %.2f s, limit %.2f)" % [worst, at, MAX_KICK])
	g.queue_free()


func _strafe() -> void:
	suite._section("a strafe steps, not splits")
	for side: float in [-1.0, 1.0]:
		var g := _figure()
		for i in 60:
			var _p := _step(g, Vector3.ZERO, true, false)
		var early := 0.0
		var late := 0.0
		for i in 120:
			var p := _step(g, Vector3(RUN_SPEED * side, 0.0, 0.0), true, false)
			var split := absf(p[2].x - p[5].x)
			if i < 24:
				early = maxf(early, split)
			else:
				late = maxf(late, split)
		suite._check(maxf(early, late) <= MAX_SPLIT, "to the %s: feet %.2f m apart as it starts, %.2f after (limit %.2f)" \
			% ["left" if side < 0.0 else "right", early, late, MAX_SPLIT])
		g.queue_free()
