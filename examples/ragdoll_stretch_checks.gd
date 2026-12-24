extends RefCounted

## The ragdoll suite's joints: a body never comes apart at one, and no arm or leg twitches, on the ground, off it, or
## where a wall holds one part back.

const Joints := preload("res://addons/gs_player_char/nodes/gs_player_ragdoll_joints.gd")
## The furthest two joined parts are drawn apart, metres.
const APART := 0.1
const SEEDS := 24
## A limb over this, radians a second, reads as a twitch: the limit of ragdoll_limb_checks.gd.
const TWITCH := 24.0
var suite: Node
var yard: GSPlayerRagdolls
var after: After


## What a batch of falls showed.
class Seen:
	extends RefCounted
	var apart := 0.0
	var where := ""
	var neck := 0.0
	var lost := 0
	## The fastest a limb or head turned once its speed is held, and in the free start before (LIMB_SPIN_FREE_SECONDS).
	var spin := 0.0
	var spun := ""
	var early := 0.0
	var early_at := ""


## Speaks after the bodies' own step, when they are as they will be drawn.
class After:
	extends Node
	signal stepped

	func _init() -> void:
		process_physics_priority = 1000

	func _physics_process(_delta: float) -> void:
		stepped.emit()


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	yard = GSPlayerRagdolls.new()
	yard.rules = GSPlayerRagdollRules.new()
	yard.rules.lifetime = 60.0
	yard.rules.max_count = 0
	yard.local_cap = 0
	suite._world.add_child(yard)
	after = After.new()
	suite._world.add_child(after)
	var ground := _floor()
	await suite.get_tree().physics_frame
	await _open()
	await _air()
	await _walls()
	yard.queue_free()
	after.queue_free()
	ground.queue_free()


func _open() -> void:
	suite._section("a body on open ground stays in one piece")
	var reactions: Array[StringName] = [&"limp", &"crumple", &"face_plant", &"headshot_launch"]
	var bodies: Array[GSPlayerRagdoll] = []
	for s in SEEDS * reactions.size():
		@warning_ignore("integer_division")
		var row := s / SEEDS
		bodies.append(_die(reactions[row], Vector3(4.0 * (s % SEEDS) - 46.0, 0.0, 220.0 + 5.0 * row), s % SEEDS, 5.0))
	var seen := await _watch(bodies)
	_judge("on open ground", seen)
	suite._check(seen.lost == 0, "and all of them end on the ground (%d of %d do not)" % [seen.lost, bodies.size()])


## Killed in the air, from a hop's height and from a fall's.
func _air() -> void:
	suite._section("a body killed off the ground stays in one piece and does not twitch")
	var seen: Seen
	for height: float in [0.6, 3.0]:
		seen = await _watch(_drop(height))
		_judge("from %.1f m" % height, seen)
		# A low fall lands inside the free start, so there it counts.
		suite._check(seen.early < TWITCH, "nor in the first %.1f s" % GSPlayerRagdoll.LIMB_SPIN_FREE_SECONDS)
	var weight := GSPlayerRagdoll.air_weight
	GSPlayerRagdoll.air_weight = 1.0
	var light := _drop(3.0)
	GSPlayerRagdoll.air_weight = weight
	var before := await _watch(light)
	suite._check(before.spin > TWITCH and before.spin > seen.spin, "limbs as light as a standing body's did (%.1f rad/s)" % before.spin)


func _drop(height: float) -> Array[GSPlayerRagdoll]:
	var bodies: Array[GSPlayerRagdoll] = []
	for s in SEEDS * 2:
		bodies.append(_die(&"limp" if s < SEEDS else &"headshot_launch",
			Vector3(4.0 * (s % SEEDS) - 46.0, height, 220.0 if s < SEEDS else 226.0), s % SEEDS, 6.0))
	return bodies


## Runners shot at a thin wall that faces away from them, and under a lintel their heads meet.
func _walls() -> void:
	suite._section("a wall that holds one part back does not pull the body apart")
	_judge("against a wall", await _at_wall(0.0))
	_judge("under a lintel", await _at_wall(1.3))
	Joints.keep_joined = false
	var loose := await _at_wall(1.3)
	Joints.keep_joined = true
	suite._check(loose.apart > APART and loose.neck > APART,
		"with the joints left to the engine it does (%.2f m at the %s, neck %.2f m)" % [loose.apart, loose.where, loose.neck])


func _judge(named: String, seen: Seen) -> void:
	suite._check(seen.apart < APART, "%s no joint opens (%.2f m at the %s)" % [named, seen.apart, seen.where])
	suite._check(seen.neck < APART, "%s the drawn neck keeps its length (%.2f m longer)" % [named, seen.neck])
	suite._check(seen.spin < TWITCH, "%s no limb twitches (%.1f rad/s at the %s; %.1f at the %s in the first %.1f s)" % [
		named, seen.spin, seen.spun, seen.early, seen.early_at, GSPlayerRagdoll.LIMB_SPIN_FREE_SECONDS])


## The suite's own floor ends at z 100: without this one every body here falls for ever and proves nothing.
func _floor() -> StaticBody3D:
	var box := BoxShape3D.new()
	box.size = Vector3(300, 1, 200)
	return _solid(box, Vector3(0, -0.5, 300))


func _solid(shape: Shape3D, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position = at
	body.add_child(holder)
	suite._world.add_child(body)
	return body


## A batch shot into a one-sided wall whose lower edge is [param from] metres up.
func _at_wall(from: float) -> Seen:
	var x: float = suite.FACE
	var a := Vector3(x, from, 240)
	var c := Vector3(x, 6, 360)
	var mesh := ConcavePolygonShape3D.new()
	mesh.set_faces(PackedVector3Array([a, Vector3(x, from, 360), c, a, c, Vector3(x, 6, 240)]))
	var wall := _solid(mesh, Vector3.ZERO)
	var bodies: Array[GSPlayerRagdoll] = []
	for s in SEEDS:
		bodies.append(_die(&"limp", Vector3(-0.1 - 0.05 * (s % 8), 0.0, 252.0 + 4.0 * s), s, 7.0, Vector3.RIGHT))
	var seen := await _watch(bodies)
	wall.queue_free()
	return seen


func _die(reaction: StringName, at: Vector3, s: int, speed: float, way := Vector3.ZERO) -> GSPlayerRagdoll:
	var person: GSHumanoidFigure = suite._person(at)
	person.rotation.y = 0.8 * s
	for k in 1 + (s * 5) % 13:
		person.animate([0.0, 2.0, 3.5, 5.0][s % 4], 0.11)
	var shot := way if way != Vector3.ZERO else Vector3(sin(s), 0, cos(s))
	var death: GSPlayerDeath = suite._death(reaction, shot, s % 3 == 0, 60.0 + 20.0 * (s % 5))
	death.roll_seed = 500 + s
	var running := way if way != Vector3.ZERO else Vector3(cos(s * 1.7), 0, sin(s * 1.7))
	var body := yard.spawn(person, death, running * speed * (0.25 + 0.25 * (s % 4)))
	person.queue_free()
	return body


## The widest any joint opened over the falls, simulated and drawn. Clears the yard.
func _watch(bodies: Array[GSPlayerRagdoll]) -> Seen:
	var seen := Seen.new()
	var necks: Array[float] = []
	var joints: Array[Array] = []
	for body in bodies:
		joints.append(_joints(body))
		necks.append(_drawn_neck(body))
	for step in 300:
		# Before the bodies' own step, which slows a fast limb: this is what the solver left and what was drawn.
		await suite.get_tree().physics_frame
		for body in bodies:
			_spin(body, seen)
		await after.stepped
		for b in bodies.size():
			var body := bodies[b]
			if joints[b].size() != body.part_count() - 1:
				joints[b] = _joints(body)
			for joint: Array in joints[b]:
				var gap := ((joint[0] as Node3D).global_transform * (joint[1] as Vector3)).distance_to(
					(joint[2] as Node3D).global_transform * (joint[3] as Vector3))
				if gap > seen.apart:
					seen.apart = gap
					seen.where = joint[4]
			body.draw_between(0.5)
			seen.neck = maxf(seen.neck, absf(_drawn_neck(body) - necks[b]))
	for body in bodies:
		seen.lost += int(absf(body.centre().y) > 0.6)
	yard.clear()
	return seen


static func _spin(body: GSPlayerRagdoll, seen: Seen) -> void:
	for i in range(1, body._parts.size()):
		var part := body._parts[i]
		var speed := (part.body as RigidBody3D).angular_velocity.length()
		if body.age <= GSPlayerRagdoll.LIMB_SPIN_FREE_SECONDS:
			if speed > seen.early:
				seen.early = speed
				seen.early_at = GSPlayerRagdoll.Role.keys()[part.role]
		elif speed > seen.spin:
			seen.spin = speed
			seen.spun = GSPlayerRagdoll.Role.keys()[part.role]


## Every joint: the parent, the joint in the parent, the child, the joint in the child, the child's role.
static func _joints(body: GSPlayerRagdoll) -> Array[Array]:
	var found: Array[Array] = []
	for part in body._parts:
		if part.joint == null:
			continue
		var parent := part.joint.get_node_or_null(part.joint.node_a) as Node3D
		if parent == null:
			continue
		var at := part.body.global_transform * part.joint_local.origin if part.pivot == Vector3.INF else part.joint.global_position
		found.append([parent, parent.global_transform.affine_inverse() * at, part.body,
			part.body.global_transform.affine_inverse() * at, GSPlayerRagdoll.Role.keys()[part.role]])
	return found


static func _drawn_neck(body: GSPlayerRagdoll) -> float:
	var skeleton := body.skeleton_copy()
	var head := skeleton.get_bone_global_pose(skeleton.find_bone("Head")).origin
	return head.distance_to(skeleton.get_bone_global_pose(skeleton.find_bone("Torso")).origin)
