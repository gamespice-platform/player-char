extends RefCounted
## The suite's air states: a body off the floor hangs, tucks or runs a wall, and never sits on nothing or strides on nothing

const DT := 1.0 / 60.0
## A seat: thighs this near level with shins this near upright (degrees).
const SEAT_THIGH := 50.0
const SEAT_SHIN := 35.0
## One leg of a chair: a thigh past this with the shin not folded back under it.
const CHAIR_THIGH := 60.0
const CHAIR_SHIN := -20.0
## Metres a foot may drift in 20 frames while the body hangs in the air; a run's foot covers several times this.
const STRIDE_TRAVEL := 0.35
const STATES := {
	"jump": {"on_floor": false, "vertical": 4.0},
	"fall": {"on_floor": false, "vertical": -4.0},
	"tuck": {"on_floor": false, "vertical": -4.0, "crouched": true, "crouch": 1.0},
	"crouch": {"on_floor": true, "crouched": true, "crouch": 1.0},
	"slide": {"on_floor": true, "sliding": true, "crouched": true, "crouch": 1.0},
	"run": {"on_floor": true},
}

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("air states: jump, fall, tuck, land, wall run, slide and crouch each drawn as themselves")
	await _check_air("jump", {"vertical": 4.0})
	await _check_air("fall", {"vertical": -4.0})
	await _check_air("crouched jump", {"vertical": 4.0, "crouched": true, "crouch": 1.0})
	await _check_air("crouched fall", {"vertical": -4.0, "crouched": true, "crouch": 1.0})
	# A game that found no wall beside the runner sends an empty plane: there is nothing to run on.
	await _check_air("wall run with no wall", {"vertical": -1.0, "wall_running": true, "wall": Plane()})
	await _check_wall_run()
	await _check_landing()
	await _check_all_differ()
	_check_pose_twin()


## The made legs of an air clip are the script's bit for bit when GameSpice Sim makes them (both sides are the script without it).
func _check_pose_twin() -> void:
	var g := _figure()
	var sk := g.skeleton()
	var rests := []
	for i in sk.get_bone_count():
		rests.append(sk.get_bone_rest(i))
	var rest_g := GSHumanoidPoseMath._globals(rests, sk)
	var same := true
	for legs: Vector4 in [GSHumanoidPoseMath.HANG_LEGS, GSHumanoidPoseMath.TUCK_LEGS]:
		GSHumanoidPoseMath.native_air = false
		var script := GSHumanoidPoseMath._air_pose(rests, rest_g, sk, legs)
		GSHumanoidPoseMath.native_air = true
		same = same and script != rests and GSHumanoidPoseMath._air_pose(rests, rest_g, sk, legs) == script
	suite._check(same, "air legs: GameSpice Sim's are the script's, bit for bit (%s)" % ("native" if ClassDB.class_exists(GSHumanoidPoseMath.AIR_POSE_CLASS) else "no library"))
	g.queue_free()


## Off the floor in [param motion]: never the seat, and the feet hold still rather than stride.
func _check_air(named: String, motion: Dictionary) -> void:
	var g := _figure()
	await _hold(g, {"on_floor": true}, 5.0, 12)
	motion["on_floor"] = false
	var seen: Dictionary = await _hold(g, motion, 5.0, 40)
	suite._check(int(seen["seated"]) == 0, "%s: never sits on nothing (%d seated frames, %s)" % [named, seen["seated"], g.clip])
	suite._check(int(seen["chair"]) == 0, "%s: no leg is held out as on a chair (%d frames, %s)" % [named, seen["chair"], g.clip])
	suite._check(float(seen["travel"]) < STRIDE_TRAVEL, "%s: feet do not stride on nothing (%.2f m in 20 frames, %s)" % [named, seen["travel"], g.clip])
	g.queue_free()


## Beside a real wall the legs do run.
func _check_wall_run() -> void:
	var g := _figure()
	await _hold(g, {"on_floor": true}, 5.0, 12)
	var seen: Dictionary = await _hold(g, {"on_floor": false, "wall_running": true, "vertical": 0.0, "wall": Plane(Vector3.LEFT, -0.4)}, 5.0, 40)
	suite._check(float(seen["travel"]) > STRIDE_TRAVEL, "wall run: beside a wall the legs run (%.2f m, %s)" % [seen["travel"], g.clip])
	g.queue_free()


## Out of a fall the first frames on the floor are the landing.
func _check_landing() -> void:
	var g := _figure()
	await _hold(g, {"on_floor": false, "vertical": -6.0}, 3.0, 30)
	await _hold(g, {"on_floor": true}, 0.0, 4)
	suite._check(g.clip == GSHumanoidClips.LAND, "land: a fall ends in the landing (%s)" % [g.clip])
	g.queue_free()


## Every movement state is a clip of its own.
func _check_all_differ() -> void:
	var played := {}
	for named: String in STATES:
		var g := _figure()
		await _hold(g, {"on_floor": true}, 5.0, 12)
		await _hold(g, STATES[named], 5.0, 20)
		played[named] = g.clip
		g.queue_free()
	var clips := {}
	for named: String in played:
		clips[played[named]] = named
	suite._check(clips.size() == STATES.size(), "jump, fall, tuck, crouch, slide and run each play a clip of their own %s" % played)


func _figure() -> GSHumanoidFigure:
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	g.set_hold(GSHumanoidFigure.Hold.GUN)
	return g


func _point(g: GSHumanoidFigure, bone: String) -> Vector3:
	var sk := g.skeleton()
	return g.global_transform.affine_inverse() * (sk.global_transform * GSHumanoidIk.global_pose(sk, sk.find_bone(bone)).origin)


## The angle of [param from] to [param to] off straight down, positive ahead (the figure faces -Z), in degrees.
func _swing(g: GSHumanoidFigure, from: String, to: String) -> float:
	var along := _point(g, to) - _point(g, from)
	return rad_to_deg(atan2(-along.z, -along.y))


## [param g] animated [param frames] frames in [param motion]: the last frame's legs and head, and the feet's travel over the second half.
func _hold(g: GSHumanoidFigure, motion: Dictionary, speed: float, frames: int) -> Dictionary:
	var out := {"travel": 0.0, "seated": 0, "chair": 0}
	var last := Vector3.ZERO
	for i in frames:
		var fed := {"alive": true, "velocity": Vector3(0, float(motion.get("vertical", 0.0)), -speed)}
		fed.merge(motion)
		g.set_motion(fed)
		g.animate(speed, DT)
		await suite.get_tree().process_frame
		var foot := _point(g, "Foot.L")
		if i > frames / 2:
			out["travel"] = float(out["travel"]) + foot.distance_to(last)
		last = foot
		var seat := true
		var chair := false
		for side: String in [".L", ".R"]:
			var thigh := _swing(g, "UpperLeg" + side, "LowerLeg" + side)
			var shin := _swing(g, "LowerLeg" + side, "Foot" + side)
			seat = seat and thigh > SEAT_THIGH and absf(shin) < SEAT_SHIN
			chair = chair or (thigh > CHAIR_THIGH and shin > CHAIR_SHIN)
		if seat:
			out["seated"] = int(out["seated"]) + 1
		if chair and i > frames / 2:
			out["chair"] = int(out["chair"]) + 1
	return out
