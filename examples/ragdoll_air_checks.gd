extends RefCounted

## The ragdoll suite's bodies off the ground: one killed in the air goes over as one, loose, with nothing holding it in
## its last pose; and a body that lost a limb has no part, box or joint left where the limb was.

const SEEDS := 24
## Of [constant SEEDS] killed 3 m up, how many may meet the floor with a shin first.
const FEET_FIRST := 12
## And of those killed 0.6 m up, as in a hop, with a third of a second to turn in.
const FEET_FIRST_LOW := 10
## How upright a body killed 3 m up may still be when it meets the floor: 1 stands, 0 lies.
const UPRIGHT := 0.5
## How far a joint must bend on average in the first half second in the air, radians a second.
const LOOSE := 1.5
## Of [constant SEEDS] shot against their run from a low jump, how many may end with the head this high, metres: sat up.
const SAT := 2
const SAT_UP := 0.6

var suite: Node
var yard: GSPlayerRagdolls


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	yard = GSPlayerRagdolls.new()
	yard.rules = GSPlayerRagdollRules.new()
	yard.rules.lifetime = 60.0
	yard.rules.max_count = 0
	yard.local_cap = 0
	suite._world.add_child(yard)
	await _flight()
	await _lost_limb()
	yard.queue_free()


func _flight() -> void:
	suite._section("a body killed in the air goes over loose, and does not land on its feet")
	var limp := _batch(&"limp", 3.0, 220.0)
	var launched := _batch(&"headshot_launch", 3.0, 225.0)
	# The old fall had a stiff trunk: with a waist it lands about 8 of 24 shin first, inside the limits.
	GSPlayerRagdoll.air_loose = false
	GSPlayerRagdoll.waist = false
	var before := _batch(&"limp", 3.0, 230.0)
	GSPlayerRagdoll.waist = true
	GSPlayerRagdoll.air_loose = true
	var folded := _batch(&"crumple", 1.5, 235.0)
	var standing := _batch(&"crumple", 0.0, 240.0)
	var low := _batch(&"limp", 0.6, 245.0)
	suite._check(folded.all(func(b: GSPlayerRagdoll) -> bool: return b.reaction.id == &"limp"), "knees do not fold like a seat in the air")
	suite._check(standing.all(func(b: GSPlayerRagdoll) -> bool: return b.reaction.id == &"crumple"), "and still fold on the ground")
	var said: Array[String] = []
	var good: Array[bool] = []
	var low_first := 0
	for seen in await _landings([limp, launched, before, low]):
		said.append("(%d of %d shin first, %.2f upright, joints %.1f rad/s)" % [seen.x, SEEDS, seen.y, seen.z])
		low_first = int(seen.x)
		good.append(seen.x <= FEET_FIRST and seen.y < UPRIGHT and seen.z > LOOSE)
	suite._check(good[0], "a limp body goes over loose %s" % said[0])
	suite._check(good[1], "and one shot in the head %s" % said[1])
	suite._check(low_first <= FEET_FIRST_LOW, "a short drop does not land shin first either %s" % said[3])
	suite._check(not good[2], "turning the trunk alone did not %s" % said[2])
	yard.clear()
	await _over_its_way()


## Runners killed in a low jump by a shot from ahead: they go over the way they run, and stay down.
func _over_its_way() -> void:
	var bodies: Array[GSPlayerRagdoll] = []
	for s in SEEDS:
		var person: GSHumanoidFigure = suite._person(Vector3(4.0 * s - 46.0, 0.6 + 0.05 * s, 250.0))
		person.animate(5.0, 0.11 * (1 + s % 9))
		var death: GSPlayerDeath = suite._death(&"limp", Vector3.FORWARD, false, 60.0)
		death.roll_seed = 700 + s
		bodies.append(yard.spawn(person, death, Vector3.BACK * 5.0))
		person.queue_free()
	for step in 24:
		await suite.get_tree().physics_frame
	var over := bodies.filter(func(b: GSPlayerRagdoll) -> bool: return b._part_centre(b._part(GSPlayerRagdoll.Role.TORSO)).z > _feet(b).z)
	suite._check(over.size() == SEEDS, "a runner shot from ahead goes over the way it ran (%d of %d)" % [over.size(), SEEDS])
	for step in 160:
		await suite.get_tree().physics_frame
	var sat := bodies.filter(func(b: GSPlayerRagdoll) -> bool: return b._part_centre(b._part(GSPlayerRagdoll.Role.HEAD)).y > SAT_UP)
	suite._check(sat.size() <= SAT, "and does not sit up again (%d of %d do)" % [sat.size(), SEEDS])
	yard.clear()


static func _feet(body: GSPlayerRagdoll) -> Vector3:
	return (body._part_centre(body._part(GSPlayerRagdoll.Role.SHIN_L)) + body._part_centre(body._part(GSPlayerRagdoll.Role.SHIN_R))) * 0.5


func _lost_limb() -> void:
	suite._section("a body that lost a limb falls with no part where it was")
	var whole := _fallen(false)
	var broken := _fallen(true)
	var skeleton := broken.skeleton_copy()
	var lost := broken._lost.keys()
	suite._check(whole._lost.is_empty() and whole.part_count() == 11, "a whole body has every part (%d)" % whole.part_count())
	suite._check(not lost.is_empty() and broken.part_count() < whole.part_count(),
		"the limb's parts are not built (%d parts, %d bones gone)" % [broken.part_count(), lost.size()])
	var least := INF
	for part in broken._parts:
		least = minf(least, _bulk(part.body))
	suite._check(least > 0.0005, "nor any box too small to see (least %.5f cubic metres)" % least)
	var trunks := _bulk(broken._part(GSPlayerRagdoll.Role.TORSO).body) / _bulk(whole._part(GSPlayerRagdoll.Role.TORSO).body)
	suite._check(absf(trunks - 1.0) < 0.15, "the trunk's own box is as it was (%.2f of it)" % trunks)
	for i in 60:
		await suite.get_tree().physics_frame
	var widest := 0.0
	for bone: int in lost:
		widest = maxf(widest, skeleton.get_bone_global_pose(bone).basis.x.length() / skeleton.get_bone_global_rest(bone).basis.x.length())
	suite._check(widest < 0.01, "and the limb stays gone as it falls (%.3f of its size)" % widest)
	yard.clear()


func _fallen(broken: bool) -> GSPlayerRagdoll:
	var person: GSHumanoidFigure = suite._person(Vector3(20.0 * float(broken), 0, 260))
	person.animate(2.0, 0.11)
	var pieces: Node = null
	if broken:
		var how := GSPlayerBreakRules.new()
		how.mode = GSPlayerBreakRules.Mode.LIMBS
		how.limbs = 1
		how.collision_mask = 1
		pieces = GSPlayerBodyBreak.break_apart(person, suite._world, how, person.global_position, Vector3.RIGHT, 5, true, true)
	var body := yard.spawn(person, suite._death(&"limp", Vector3.RIGHT, false, 60.0), Vector3.ZERO)
	person.queue_free()
	if pieces != null:
		pieces.queue_free()
	return body


static func _bulk(body: Node3D) -> float:
	var bulk := 0.0
	for child in body.get_children():
		var holder := child as CollisionShape3D
		if holder == null:
			continue
		if holder.shape is BoxShape3D:
			var size := (holder.shape as BoxShape3D).size
			bulk += size.x * size.y * size.z
		else:
			var size := holder.shape.get_debug_mesh().get_aabb().size
			bulk += size.x * size.y * size.z
	return bulk


func _batch(reaction: StringName, height: float, z: float) -> Array[GSPlayerRagdoll]:
	var bodies: Array[GSPlayerRagdoll] = []
	for s in SEEDS:
		var person: GSHumanoidFigure = suite._person(Vector3(4.0 * s - 46.0, height, z))
		person.rotation.y = 0.8 * s
		for k in 1 + (s * 5) % 13:
			person.animate([0.0, 2.0, 3.5, 5.0][s % 4], 0.11)
		var death: GSPlayerDeath = suite._death(reaction, Vector3(sin(s), 0, cos(s)), s % 3 == 0, 60.0 + 20.0 * (s % 5))
		death.roll_seed = 500 + s
		bodies.append(yard.spawn(person, death, Vector3(cos(s * 1.7), 0, sin(s * 1.7)) * 6.0 * (0.25 + 0.25 * (s % 4))))
		person.queue_free()
	return bodies


## For each batch: x how many met the floor shin first, y how upright they were then, z how fast their joints bent in the
## first half second.
func _landings(batches: Array[Array]) -> Array[Vector3]:
	var seen: Array[Vector3] = []
	seen.resize(batches.size())
	var met: Dictionary[GSPlayerRagdoll, bool] = {}
	var was: Dictionary[GSPlayerRagdoll, Array] = {}
	for step in 180:
		await suite.get_tree().physics_frame
		for row in batches.size():
			for body: GSPlayerRagdoll in batches[row]:
				if met.has(body):
					continue
				if step < 30:
					var turns := _turns(body)
					if was.has(body):
						for i in turns.size():
							seen[row].z += (was[body][i] as Quaternion).angle_to(turns[i]) * 60.0 / (29.0 * turns.size() * SEEDS)
					was[body] = turns
				for part in body._parts:
					if body._part_centre(part).y > 0.25:
						continue
					met[body] = true
					seen[row].x += float(part.role in [GSPlayerRagdoll.Role.SHIN_L, GSPlayerRagdoll.Role.SHIN_R])
					seen[row].y += (body._part_centre(body._part(GSPlayerRagdoll.Role.TORSO)) - _feet(body)).normalized().y / SEEDS
					break
	return seen


## Each part's turn against the trunk.
static func _turns(body: GSPlayerRagdoll) -> Array[Quaternion]:
	var trunk := body._part(GSPlayerRagdoll.Role.TORSO).body.global_basis.get_rotation_quaternion().inverse()
	var turns: Array[Quaternion] = []
	for part in body._parts:
		turns.append(trunk * part.body.global_basis.get_rotation_quaternion())
	return turns
