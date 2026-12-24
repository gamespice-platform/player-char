extends RefCounted

## The ragdoll suite's first steps of a fall: a leg caught mid-stride, and a face plant's stiff start. Each check has
## the old behaviour beside it (GSPlayerRagdoll.start_inside with .cone_bias, .plank_let_go_up), and that must fail what the new passes.

const DEATHS := 12
## The first steps after the build: half a second.
const STEPS := 30
## A neck is pulled when the head is this much further from the trunk than it started, metres.
const NECK_PULL := 0.12
## The fastest the trunk turns in the first step, radians a second: the shot's own tip is under 4.
const KICK := 12.0
## The engine's own cone bias, which the joints had when a leg could start outside.
const OLD_BIAS := 0.3
## The upright a face plant was held to before.
const OLD_LET_GO := 0.64

var suite: Node
var yard: GSPlayerRagdolls


class Seen:
	extends RefCounted
	var kick := 0.0
	var pulled := 0
	var neck := 0.0
	var outside := 0


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	yard = GSPlayerRagdolls.new()
	yard.rules = GSPlayerRagdollRules.new()
	yard.rules.lifetime = 60.0
	yard.rules.max_count = 0
	yard.local_cap = 0
	suite._world.add_child(yard)
	await _strides()
	await _plants()
	yard.clear()
	yard.queue_free()


func _strides() -> void:
	suite._section("a leg caught mid-stride does not throw the body")
	GSPlayerRagdoll.start_inside = false
	GSPlayerRagdoll.cone_bias = OLD_BIAS
	var old := await _fall()
	GSPlayerRagdoll.start_inside = true
	GSPlayerRagdoll.cone_bias = GSPlayerRagdoll.CONE_BIAS
	var now := await _fall()
	print("  legs born outside their cone %d of %d (%d before); trunk's first step %.1f rad/s (%.1f); neck pulled at most %.2f m (%.2f), %d of %d deaths (%d)" % [
		now.outside, DEATHS * 2, old.outside, now.kick, old.kick, now.neck, old.neck, now.pulled, DEATHS, old.pulled])
	suite._check(old.outside > 0 and now.outside == 0, "every leg starts inside its cone (%d outside, %d before)" % [now.outside, old.outside])
	suite._check(old.kick > KICK and now.kick < KICK, "the joints do not spin the trunk (%.1f rad/s, %.1f before)" % [now.kick, old.kick])
	suite._check(old.pulled > 0 and now.pulled == 0, "and the head stays on its neck (%.2f m, %.2f before)" % [now.neck, old.neck])


## Runners shot with one thigh up in front and the other trailing.
func _fall() -> Seen:
	var seen := Seen.new()
	var bodies: Array[GSPlayerRagdoll] = []
	var necks: Array[float] = []
	for s in DEATHS:
		var person: GSHumanoidFigure = suite._person(Vector3(4.0 * s - 30.0, 0, 200))
		var skin: MeshInstance3D = GSPlayerRagdoll.skinned_meshes(person)[0]
		var skeleton := skin.get_node(skin.skeleton) as Skeleton3D
		_raise(skeleton, "UpperLeg.L", person.global_basis.x, 40.0 + 6.0 * s)
		_raise(skeleton, "UpperLeg.R", person.global_basis.x, -20.0 - 4.0 * s)
		var death: GSPlayerDeath = suite._death(&"limp", Vector3(sin(s), 0, cos(s)), false, 60.0 + 20.0 * (s % 5))
		death.roll_seed = 900 + s
		var body := yard.spawn(person, death, Vector3(cos(s), 0, sin(s)) * 5.0)
		person.queue_free()
		bodies.append(body)
		necks.append(_neck(body))
		for part in body._parts:
			if part.cone != null and part.swing_centre != Vector3.ZERO and part.cone.swing_angle() > part.cone.swing:
				seen.outside += 1
	var worst: Array[float] = []
	worst.resize(DEATHS)
	worst.fill(0.0)
	for step in STEPS:
		await suite.get_tree().physics_frame
		for b in DEATHS:
			if step <= 1:
				seen.kick = maxf(seen.kick, (bodies[b]._parts[0].body as RigidBody3D).angular_velocity.length())
			worst[b] = maxf(worst[b], _neck(bodies[b]) - necks[b])
	for pull in worst:
		seen.neck = maxf(seen.neck, pull)
		seen.pulled += 1 if pull > NECK_PULL else 0
	yard.clear()
	return seen


## Turns [param bone] about a world axis, forward for a positive angle.
static func _raise(skeleton: Skeleton3D, bone: String, axis: Vector3, degrees: float) -> void:
	var at := skeleton.find_bone(bone)
	var turn := Basis((skeleton.global_basis.inverse() * axis).normalized(), deg_to_rad(degrees))
	var pose := skeleton.get_bone_global_pose(at)
	skeleton.set_bone_global_pose(at, Transform3D(turn * pose.basis, pose.origin))


## How far the head is from the trunk; the head's own origin is its joint.
static func _neck(body: GSPlayerRagdoll) -> float:
	return body._part(GSPlayerRagdoll.Role.HEAD).body.global_position.distance_to(body._part(GSPlayerRagdoll.Role.TORSO).body.global_position)


func _plants() -> void:
	suite._section("a face plant is not a statue on its toes")
	GSPlayerRagdoll.plank_let_go_up = OLD_LET_GO
	var old := await _stiff()
	GSPlayerRagdoll.plank_let_go_up = GSPlayerRagdoll.PLANK_LET_GO_UP
	var now := await _stiff()
	print("  stiff for at most %.2f s, %.2f before" % [now, old])
	suite._check(now <= 0.35 and old > 0.35, "it goes limp within a third of a second (%.2f s, %.2f before)" % [now, old])


## The longest any of a few face plants stays one piece, seconds.
func _stiff() -> float:
	var longest := 0.0
	var bodies: Array[GSPlayerRagdoll] = []
	for s in DEATHS:
		var person: GSHumanoidFigure = suite._person(Vector3(4.0 * s - 30.0, 0, 200))
		person.set_hold(s % 3)
		for k in 1 + (s * 5) % 13:
			person.animate([0.0, 2.0, 3.5, 5.0][s % 4], 0.11)
		bodies.append(yard.spawn(person, suite._death(&"face_plant")))
		person.queue_free()
	for step in 240:
		await suite.get_tree().physics_frame
		for body in bodies:
			if body.part_count() == 1:
				longest = maxf(longest, body.age)
	yard.clear()
	return longest
