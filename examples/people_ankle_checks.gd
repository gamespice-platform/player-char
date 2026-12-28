extends RefCounted
## The suite's ankles: off the ground a shoe stays within what an ankle bends off its shin, and on the shin's end
## (GSSimLegs.ankle_deg, API 237). Past that the skin between them shears into a spike.

const DT := 1.0 / 60.0
## A little over the default ankle_deg (42), for the passes that shape the pose after it.
const LIMIT_DEG := 45.0
## Metres a foot may stand off its shin's end.
const MAX_GAP := 0.06
## Degrees a frame a climber's shoe may turn against its shin.
const MAX_CLIMB_STEP := 12.0

var suite: Node


static func available() -> bool:
	return ClassDB.class_exists(&"GSSimLegs") and &"ankle_deg" in ClassDB.instantiate(&"GSSimLegs")


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	if not available():
		return
	suite._section("off the ground a shoe goes with its shin")
	_judge("swimming", await _worst(&"", {"on_floor": false, "swimming": true, "velocity": Vector3(0, 0, -3)}))
	var climb: Vector3 = await _worst(&"", {"on_floor": false, "climbing": true, "vertical": 2.0})
	_judge("climbing", climb)
	suite._check(climb.z < MAX_CLIMB_STEP, "climbing: the shoe turns at most %.1f degrees a frame" % climb.z)
	_judge("wall run", await _worst(&"", {"on_floor": false, "wall_running": true, "vertical": 0.0,
		"velocity": Vector3(0, 0, -6), "wall": Plane(Vector3.LEFT, -0.4)}))
	_judge("launch", await _worst(&"launch", {"on_floor": false, "vertical": 4.0, "velocity": Vector3(0, 4, -6)}))
	_judge("wall jump", await _worst(&"wall_jump", {"on_floor": false, "vertical": 4.0, "velocity": Vector3(6, 4, -2)}))


func _judge(what: String, worst: Vector3) -> void:
	suite._check(worst.x < LIMIT_DEG and worst.y < MAX_GAP,
		"%s: the shoe is at most %.0f degrees and %.3f m off its shin" % [what, worst.x, worst.y])


## The most a shoe was off its shin over a second in [param motion]: degrees, metres, and degrees changed in a frame.
func _worst(move: StringName, motion: Dictionary) -> Vector3:
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	g.set_hold(GSHumanoidFigure.Hold.GUN)
	var worst := Vector3.ZERO
	var before: Array[Quaternion] = [Quaternion.IDENTITY, Quaternion.IDENTITY]
	var speed := Vector3(motion.get("velocity", Vector3.ZERO)).length()
	for i in 90:
		g.set_motion(motion)
		if i == 30 and move != &"":
			var _started := g.play_move(move)
		g.animate(speed, DT)
		await suite.get_tree().process_frame
		if i < 30:
			continue
		var sk := g.skeleton()
		for side in 2:
			var lower := sk.find_bone("LowerLeg.L" if side == 0 else "LowerLeg.R")
			var foot := sk.find_bone("Foot.L" if side == 0 else "Foot.R")
			var rest := sk.get_bone_global_rest(lower).affine_inverse() * sk.get_bone_global_rest(foot)
			var now := sk.get_bone_global_pose(lower).affine_inverse() * sk.get_bone_global_pose(foot)
			var turn := now.basis.get_rotation_quaternion() * rest.basis.get_rotation_quaternion().inverse()
			var step := rad_to_deg(turn.angle_to(before[side])) if i > 30 else 0.0
			before[side] = turn
			worst = worst.max(Vector3(rad_to_deg(turn.angle_to(Quaternion.IDENTITY)), now.origin.distance_to(rest.origin), step))
	g.queue_free()
	await suite.get_tree().process_frame
	return worst
