extends RefCounted

## The ragdoll suite's waist and cone joints. Each check has the old behaviour beside it
## (GSPlayerRagdoll.waist, .cone_brake), and that must fail what the new one passes.

const DEATHS := 16
## Past its cone by this many degrees, a part counts as out of its joint.
const PAST := 2.0
## A trunk bent this far, in degrees, is seen to bend.
const SEEN_BEND := 10.0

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
	suite._section("the trunk bends at the waist, and cone joints hold")
	var whole := await _fall(false, true)
	var loose := await _fall(true, false)
	var held := await _fall(true, true)
	print("  trunk bent past %d degrees: %d of %d (whole trunk %d); most %.0f" % [
		int(SEEN_BEND), held.bent, DEATHS, whole.bent, held.most_bend])
	print("  part-steps past their cone: %d without the brake, %d with; worst %.0f and %.0f degrees" % [
		loose.out, held.out, loose.worst, held.worst])
	suite._check(held.parts == 11 and whole.parts == 10, "chest and hips are a part each (%d parts, %d without)" % [held.parts, whole.parts])
	suite._check(held.bent * 2 >= DEATHS and whole.bent == 0, "the trunk is seen to bend (%d of %d)" % [held.bent, DEATHS])
	suite._check(loose.out >= 20 and held.out * 3 <= loose.out, "the brake keeps parts in their cones (%d part-steps out, %d without)" % [held.out, loose.out])
	suite._check(held.fastest < 24.0, "and nothing twitches (%.1f rad/s)" % held.fastest)
	yard.clear()
	yard.queue_free()


class Fall:
	extends RefCounted
	var parts := 0
	var bent := 0
	var most_bend := 0.0
	var out := 0
	var worst := 0.0
	var fastest := 0.0


func _fall(waist: bool, brake: bool) -> Fall:
	var waist_was := GSPlayerRagdoll.waist
	var brake_was := GSPlayerRagdoll.cone_brake
	GSPlayerRagdoll.waist = waist
	GSPlayerRagdoll.cone_brake = brake
	var seen := Fall.new()
	var bodies: Array[GSPlayerRagdoll] = []
	var names: Array[StringName] = [&"limp", &"crumple", &"face_plant", &"launch"]
	for s in DEATHS:
		var death: GSPlayerDeath = suite._death(names[s % names.size()], Vector3(sin(s), 0, cos(s)), s % 3 == 0, 60.0 + 20.0 * (s % 5))
		death.roll_seed = 500 + s
		var figure: Node3D = suite._person(Vector3(4.0 * s - 30.0, 0, 120))
		bodies.append(yard.spawn(figure, death, Vector3(cos(s), 0, sin(s)) * 8.0))
		figure.queue_free()
	var bends: Array[float] = []
	bends.resize(DEATHS)
	bends.fill(0.0)
	for frame in 300:
		await suite.get_tree().physics_frame
		for b in DEATHS:
			var body := bodies[b]
			if body.settled:
				continue
			seen.parts = maxi(seen.parts, body.part_count())
			for part in body._parts:
				var cone := part.cone
				if cone == null:
					continue
				var past := rad_to_deg(maxf(cone.swing_angle() - cone.swing, absf(cone.twist_angle()) - cone.twist))
				seen.out += 1 if past > PAST else 0
				seen.worst = maxf(seen.worst, past)
				seen.fastest = maxf(seen.fastest, cone.child.angular_velocity.length())
				if part.role == GSPlayerRagdoll.Role.HIPS:
					var turned := (cone.parent.global_basis.orthonormalized().inverse() * cone.child.global_basis.orthonormalized() * cone.rest)
					bends[b] = maxf(bends[b], rad_to_deg(turned.get_rotation_quaternion().get_angle()))
	for bend in bends:
		seen.bent += 1 if bend >= SEEN_BEND else 0
		seen.most_bend = maxf(seen.most_bend, bend)
	yard.clear()
	GSPlayerRagdoll.waist = waist_was
	GSPlayerRagdoll.cone_brake = brake_was
	return seen
