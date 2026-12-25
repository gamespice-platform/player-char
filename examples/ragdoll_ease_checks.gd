extends RefCounted

## The ragdoll suite's start of a fall: boxes that begin a little under the floor are eased out of it, not shoved, so no
## knee or arm jerks in the first tenth of a second, and an eased body still rests on the floor.

const SEEDS := 16
const REACTIONS: Array[StringName] = [&"limp", &"crumple", &"headshot_launch"]
## Physics steps read: the third to the sixth, before any part that starts clear of the floor has fallen onto it.
const FROM := 2
const TO := 6
## How much a joint's drawn turn may change from one step to the next, rms over every joint read, radians a second.
const JERK := 4.2
## The furthest a resting body's lowest box corner may be under the floor, metres.
const SUNK := 0.04

var suite: Node
var falls: Object


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a body that starts a little under the floor is eased out of it")
	falls = preload("ragdoll_stretch_checks.gd").new(suite)
	var yard := GSPlayerRagdolls.new()
	yard.rules = GSPlayerRagdollRules.new()
	yard.rules.lifetime = 60.0
	yard.rules.max_count = 0
	yard.local_cap = 0
	suite._world.add_child(yard)
	falls.yard = yard
	var ground: StaticBody3D = falls._floor()
	await suite.get_tree().physics_frame
	var ease := GSPlayerRagdoll.contact_ease
	GSPlayerRagdoll.contact_ease = 0.0
	var shoved := await _jerk(yard, 0)
	GSPlayerRagdoll.contact_ease = ease
	var eased := await _jerk(yard, 240)
	suite._check(eased.x < JERK, "its joints start smoothly (%.1f rad/s of change a step)" % eased.x)
	suite._check(shoved.x > JERK, "shoved out by the engine's own contacts they jerk (%.1f)" % shoved.x)
	suite._check(eased.y > -SUNK, "and it still rests on the floor (lowest corner %.3f m)" % eased.y)
	yard.queue_free()
	ground.queue_free()


## x: the rms change of every joint's drawn turn between steps. y: the lowest box corner after [param rest] more steps.
func _jerk(yard: GSPlayerRagdolls, rest: int) -> Vector2:
	var bodies: Array[GSPlayerRagdoll] = []
	for s in SEEDS * REACTIONS.size():
		@warning_ignore("integer_division")
		var row := s / SEEDS
		bodies.append(falls._die(REACTIONS[row], Vector3(4.0 * (s % SEEDS) - 30.0, 0.0, 220.0 + 6.0 * row), s % SEEDS, 5.0))
	var was: Array[Quaternion] = []
	var turned: Array[Vector3] = []
	var total := 0.0
	var count := 0
	for step in TO:
		await suite.get_tree().physics_frame
		var now: Array[Quaternion] = []
		var turns: Array[Vector3] = []
		for body in bodies:
			for link: Array in falls._joints(body):
				now.append(((link[0] as Node3D).global_basis.inverse() * (link[2] as Node3D).global_basis).get_rotation_quaternion())
		for i in now.size() if now.size() == was.size() else 0:
			var turn := now[i] * was[i].inverse()
			turn = -turn if turn.w < 0.0 else turn
			turns.append(Vector3(turn.x, turn.y, turn.z) * 2.0 * Engine.physics_ticks_per_second)
			if step >= FROM and turned.size() == now.size():
				total += (turns[i] - turned[i]).length_squared()
				count += 1
		was = now
		turned = turns
	for step in rest:
		await suite.get_tree().physics_frame
	var low := INF
	for body in bodies:
		low = minf(low, body.lowest_point())
	yard.clear()
	return Vector2(sqrt(total / maxi(count, 1)), low)
