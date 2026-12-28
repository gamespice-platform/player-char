extends RefCounted

## The suite's wall run pose: on and off a wall on either side, the figure is eased on (no bone pops past anim_smoothness's 12 degrees off its neighbours' midpoint, or past the same run's on the floor alone, whose foot hold already pops a shin past 12),
## the chest bends toward the wall and the wall-side hand reaches it, mirrored; legs are never freed from the turn limit (API 80's free_legs) while any wall run is drawn; the secondary layer (API 82, on by default here)
## is drawn under the wall lean only off the wall. Reports through the suite's `_section` and `_check`.

const DT := 1.0 / 60.0
const POP_DEG := 12.0
const SPEED := 5.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("wall run pose: eased on and off, leaning in, hand to the wall, mirrored")
	var ground: Dictionary = await _run_along(Plane(), 0.0)
	var limit := maxf(POP_DEG, float(ground["pop"]))
	var left: Dictionary = await _run_along(Plane(Vector3.RIGHT, -0.45), -1.0, limit)
	var right: Dictionary = await _run_along(Plane(Vector3.LEFT, -0.45), 1.0, limit)
	var a: float = left["lean"]
	var b: float = right["lean"]
	suite._check(absf(absf(a) - absf(b)) < 3.0,
		"wall run: the lean is mirrored, %.1f deg to the left wall and %.1f to the right" % [a, b])
	await _legs_under(1.0)
	await _legs_under(-1.0)


## The body rolled 25 degrees about its feet as a game rolls it, 0.4 m off the wall: over a second of full wall run the legs
## stride under the hips and toward the wall, not straight out at a wall out of their reach.
func _legs_under(side: float) -> void:
	var body := Node3D.new()
	suite.add_child(body)
	var g := GSHumanoidFigure.new()
	body.add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	g.set_hold(GSHumanoidFigure.Hold.GUN)
	var sk := g.skeleton()
	var drop := 0.0
	var out := 0.0
	var ahead := Vector2(INF, -INF)
	var lean := 0.0
	var near := INF
	var split := 0.0
	var chest := sk.find_bone("Torso")
	for i in 120:
		var on := i >= 20
		body.position += Vector3(0, 0, -SPEED) * DT
		body.basis = Basis(Vector3.BACK, deg_to_rad(clampf((i - 20) * 2.0, 0.0, 25.0) * side))
		var motion := {"on_floor": not on, "velocity": Vector3(0, 0, -SPEED), "sprinting": true}
		if on:
			motion.merge({"vertical": 0.0, "wall_running": true, "wall": Plane(Vector3(-side, 0.0, 0.0), -0.4)})
		g.set_motion(motion)
		g.animate(SPEED, DT)
		await suite.get_tree().process_frame
		if i < 60:
			continue
		var up := (sk.global_transform.basis * GSHumanoidIk.global_pose(sk, chest).basis.y).normalized()
		lean += rad_to_deg(atan2(up.x, up.y)) * side / 60.0
		var thighs := (GSHumanoidIk.global_pose(sk, sk.find_bone("UpperLeg.L")).origin + GSHumanoidIk.global_pose(sk, sk.find_bone("UpperLeg.R")).origin) * 0.5
		split = maxf(split, thighs.distance_to(GSHumanoidIk.global_pose(sk, sk.find_bone("Hips")).origin))
		for s: String in ["L", "R"]:
			var hip := sk.global_transform * GSHumanoidIk.global_pose(sk, sk.find_bone("UpperLeg." + s)).origin
			var foot := sk.global_transform * GSHumanoidIk.global_pose(sk, sk.find_bone("Foot." + s)).origin
			near = minf(near, 0.4 - foot.x * side)
			drop += (hip.y - foot.y) / 120.0
			out += (foot.x - hip.x) * side / 120.0
			ahead = Vector2(minf(ahead.x, foot.z - hip.z), maxf(ahead.y, foot.z - hip.z))
	body.queue_free()
	# Within a centimeter: the drawn shoe is on its leg, which the turn limit leaves a little short of the wall.
	suite._check(drop > out - 0.01 and out > 0.1 and ahead.y - ahead.x > 0.4,
		"wall run (%s wall, body rolled): the feet hang %.3f m under the hips and %.3f m out to the wall, a stride of %.2f m" % [
			"right" if side > 0.0 else "left", drop, out, ahead.y - ahead.x])
	if ClassDB.class_exists(&"GSSimWallRun"):
		suite._check(lean > 5.0 and near > 0.0 and near < 0.12 and split < 0.08,
			"wall run (%s wall, body rolled): the chest still leans %.1f deg to the wall, a foot plants on it (ankle %.2f m off) and the thighs stay on the pelvis (%.2f m)" % [
				"right" if side > 0.0 else "left", lean, near, split])


## Runs on the floor, onto [param wall] and off it again (only on the floor for [param side] 0) and checks it against
## [param limit]; returns the chest's lean toward the wall in the world (degrees, positive toward it) over the hold and the worst pop.
func _run_along(wall: Plane, side: float, limit := 0.0) -> Dictionary:
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	var sk := g.skeleton()
	var chest := sk.find_bone("Torso")
	var hand := sk.find_bone("Middle1.L" if side <= 0.0 else "Middle1.R")
	var name := "left" if side < 0.0 else "right"
	var frames: Array = []
	var wall_tilt := 0.0
	var hand_gap := 0.0
	var holds := 0
	var sides := true
	var freed := 0
	var fought := 0.0
	for i in 150:
		var on := i >= 40 and i < 110 and side != 0.0
		g.position += Vector3(0, 0, -SPEED) * DT
		var motion := {"on_floor": not on, "velocity": Vector3(0, 0, -SPEED), "sprinting": true}
		if on:
			motion.merge({"vertical": 0.0, "wall_running": true, "wall": wall})
		g.set_motion(motion)
		g.animate(SPEED, DT)
		await suite.get_tree().process_frame
		# Either path's floor plan stepping a foot off its hold (script: _floor_did, native: _st_plan) frees the legs.
		if g.wall_run.weight > 0.0 and (g._floor_did == 2 or g._st_plan & 3 == 2):
			freed += 1
		# The secondary layer's share drawn over the wall run's chest lean (API 82): none while fully on the wall.
		if i >= 70 and i < 110:
			fought = maxf(fought, g.secondary.amount * g.secondary.weight * (1.0 - g.wall_run.weight))
		if i >= 20:
			frames.append(_rotations(sk))
		var up := (sk.global_transform.basis * GSHumanoidIk.global_pose(sk, chest).basis.y).normalized()
		var tilt := rad_to_deg(atan2(up.x, up.y)) * side
		if i >= 70 and i < 110:
			wall_tilt += tilt / 40.0
			hand_gap = maxf(hand_gap, absf(wall.distance_to(sk.global_transform * GSHumanoidIk.global_pose(sk, hand).origin)))
			holds += 1
			sides = sides and is_equal_approx(g.wall_run.side, side)
	var worst := _worst_pop(frames, sk)
	g.queue_free()
	if side == 0.0:
		return {"pop": worst[0]}
	suite._check(worst[0] <= limit and sides,
		"wall run (%s wall): on and off, no bone pops past %.1f deg (worst %.1f, %s at frame %d); the side reads %s" % [name, limit, worst[0], worst[1], worst[2], side])
	suite._check(holds == 40 and wall_tilt > 5.0 and hand_gap < 0.12,
		"wall run (%s wall): the chest leans %.1f deg toward the wall and the wall-side hand is %.3f m off it at most" % [name, wall_tilt, hand_gap])
	suite._check(freed == 0,
		"wall run (%s wall): the legs stay under the turn limit while on the wall (%d frames freed)" % [name, freed])
	suite._check(fought < 0.01,
		"wall run (%s wall): the secondary layer gives the chest to the wall lean (%.3f of it drawn on the wall)" % [name, fought])
	return {"lean": wall_tilt}


func _rotations(sk: Skeleton3D) -> Array:
	var out: Array = []
	for b in sk.get_bone_count():
		out.append(sk.get_bone_pose_rotation(b))
	return out


## The worst bone off the midpoint of its neighbours' frames, as gs_game_anim_smoothness measures a pop: [degrees, bone, frame].
func _worst_pop(frames: Array, sk: Skeleton3D) -> Array:
	var worst: Array = [0.0, "", -1]
	for k in range(1, frames.size() - 1):
		var before: Array = frames[k - 1]
		var now: Array = frames[k]
		var after: Array = frames[k + 1]
		for b in now.size():
			var mid := (before[b] as Quaternion).slerp(after[b] as Quaternion, 0.5)
			var off := rad_to_deg(mid.angle_to(now[b] as Quaternion))
			if off > float(worst[0]):
				worst = [off, sk.get_bone_name(b), k]
	return worst
