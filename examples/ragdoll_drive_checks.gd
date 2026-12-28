extends RefCounted

## The ragdoll suite's death clip drive. The limp body (GSPlayerRagdoll.clip_drive off) is measured beside it.

const DEATHS := 16
const TWITCH := 24.0
## Physics steps into the fall the pose is compared at: a quarter of a second.
const LOOK_AT := 15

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
	suite._section("a fall starts in its death clip and goes limp")
	var limp := await _fall(false)
	var driven := await _fall(true)
	print("  joints from the clip's pose at %d steps: %.0f degrees driven, %.0f limp; fastest limb %.1f and %.1f rad/s" % [
		LOOK_AT, driven.off, limp.off, driven.fastest, limp.fastest])
	suite._check(driven.joints == DEATHS * 10, "every joint of a skinned body is driven (%d of %d)" % [driven.joints, DEATHS * 10])
	suite._check(driven.off < limp.off * 0.7, "the body takes the clip's pose (%.0f degrees off, limp %.0f)" % [driven.off, limp.off])
	suite._check(driven.fastest < TWITCH, "and nothing twitches (%.1f rad/s)" % driven.fastest)
	suite._check(driven.held == 0, "the hold is gone once its time is up (%d still held)" % driven.held)
	var body := _spawn(0, &"limp")
	var before := _momentum(body)
	if body._poser != null and body._drives_native:
		body._poser.drive(body.age, 1.0 - exp(-body.rules.drive_strength / (60.0 * 0.05)))
	var moved := _momentum(body).distance_to(before)
	suite._check(moved < 0.01, "the drive adds no momentum of its own (%.4f kg m/s)" % moved)
	yard.rules.drive_strength = 0.0
	suite._check(_spawn(1, &"limp")._driven.is_empty(), "sv_ragdoll_drive 0 is limp from the first step")
	yard.clear()
	yard.queue_free()


class Fall:
	extends RefCounted
	var joints := 0
	var off := 0.0
	var fastest := 0.0
	var held := 0


func _spawn(s: int, reaction: StringName) -> GSPlayerRagdoll:
	var death: GSPlayerDeath = suite._death(reaction, Vector3(sin(s), 0, cos(s)), s % 3 == 0, 60.0 + 20.0 * (s % 5))
	death.roll_seed = 700 + s
	var figure: Node3D = suite._person(Vector3(4.0 * s - 30.0, 0, 160))
	var body := yard.spawn(figure, death, Vector3(cos(s), 0, sin(s)) * 5.0)
	figure.queue_free()
	return body


static func _momentum(body: GSPlayerRagdoll) -> Vector3:
	var sum := Vector3.ZERO
	for part in body._parts:
		var solid := part.body as RigidBody3D
		sum += solid.linear_velocity * solid.mass
	return sum


## The mean angle between a body's joints and the clip's pose now, in degrees. A knee or elbow counts its bend only:
## it is not driven about any other axis.
static func _off(joints: Array[GSPlayerRagdoll.Driven], age: float) -> float:
	var sum := 0.0
	for joint in joints:
		var aim := joint.poses[mini(roundi(age / GSPlayerRagdoll.DRIVE_STEP), joint.poses.size() - 1)]
		var now := (joint.parent.global_basis.inverse() * joint.child.global_basis).get_rotation_quaternion()
		var angle := now.angle_to(aim)
		if joint.hinge != Vector3.ZERO:
			var off := aim * now.inverse()
			angle = absf(wrapf(2.0 * atan2(Vector3(off.x, off.y, off.z).dot(joint.hinge), off.w), -PI, PI))
		sum += rad_to_deg(angle) / joints.size()
	return sum


func _fall(drive: bool) -> Fall:
	var seen := Fall.new()
	var bodies: Array[GSPlayerRagdoll] = []
	var joints: Array[Array] = []
	var names: Array[StringName] = [&"limp", &"crumple", &"headshot_launch", &"power_launch"]
	for s in DEATHS:
		var body := _spawn(s, names[s % names.size()])
		bodies.append(body)
		seen.joints += body._driven.size()
		joints.append(body._driven.duplicate())
		if not drive:
			body._driven.clear()
	for frame in 300:
		await suite.get_tree().physics_frame
		for b in DEATHS:
			if frame == LOOK_AT:
				seen.off += _off(joints[b], bodies[b].age) / DEATHS
			if bodies[b].settled:
				continue
			for part in bodies[b]._parts:
				seen.fastest = maxf(seen.fastest, (part.body as RigidBody3D).angular_velocity.length())
	for body in bodies:
		seen.held += body._driven.size()
	yard.clear()
	return seen
