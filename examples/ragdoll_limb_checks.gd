extends RefCounted

## The ragdoll suite's knees, elbows, handover and drawing between steps. Each check has the old
## behaviour beside it (GSPlayerRagdoll.bend, .smooth), and that must fail what the new one passes.
## Split out of ragdoll_selftest to keep it under the file-size gate.

const SEEDS := 8
const GIVE := 15.0
## A limb over this, radians a second, reads as a twitch. The ceiling is set before the step, so one
## tick of a joint's push can end above it.
const TWITCH := 24.0

var suite: Node
var yard: GSPlayerRagdolls
var _folded := 0


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	yard = GSPlayerRagdolls.new()
	yard.rules.lifetime = 60.0
	suite._world.add_child(yard)
	await _hinges()
	await _between_steps()
	_handover()
	await _lies_down()
	await _reaches_less()
	await _falls_loose()
	yard.clear()
	yard.queue_free()


static func _joints(body: GSPlayerRagdoll) -> Array[HingeJoint3D]:
	var out: Array[HingeJoint3D] = []
	for child in body.get_children():
		if child is HingeJoint3D and not child.is_queued_for_deletion():
			out.append(child)
	return out


func _hinges() -> void:
	suite._section("knees and elbows bend, one way")
	var most := 0.0
	var least := 180.0
	var backward := true
	var count := 0
	for s in SEEDS:
		var death: GSPlayerDeath = suite._death([&"crumple", &"limp"][s % 2], Vector3(sin(s), 0, cos(s)))
		death.roll_seed = 100 + s
		var body := yard.spawn(suite._person(Vector3(3.0 * s, 0, 60)), death)
		var hinges := _joints(body)
		count += hinges.size()
		var axes: Array[Vector3] = []
		var rests: Array[Basis] = []
		var bents: Array[float] = []
		for hinge in hinges:
			var upper: Node3D = hinge.get_node(hinge.node_a)
			var lower: Node3D = hinge.get_node(hinge.node_b)
			var knee := String(lower.name).to_lower().contains("shin")
			if knee:
				backward = backward and hinge.global_basis.z.dot(Vector3.DOWN.cross(Vector3.BACK)) > 0.5
			axes.append((upper.global_basis.inverse() * hinge.global_basis.z).normalized())
			rests.append(upper.global_basis.inverse() * lower.global_basis)
			bents.append(rad_to_deg(hinge.get_param(HingeJoint3D.PARAM_LIMIT_UPPER)) - 4.0)
		var waited := 0
		while waited < 400 and not body.settled:
			await suite.get_tree().physics_frame
			waited += 1
			for i in hinges.size():
				var upper: Node3D = hinges[i].get_node(hinges[i].node_a)
				var lower: Node3D = hinges[i].get_node(hinges[i].node_b)
				var turned := (upper.global_basis.inverse() * lower.global_basis * rests[i].inverse()).get_rotation_quaternion()
				var angle := bents[i] + rad_to_deg(wrapf(2.0 * atan2(Vector3(turned.x, turned.y, turned.z).dot(axes[i]), turned.w), -PI, PI))
				most = maxf(most, angle)
				least = minf(least, angle)
	suite._check(count == SEEDS * 4, "every skinned body has two knees and two elbows (%d hinges)" % count)
	suite._check(backward, "a knee's hinge folds the shin behind the thigh")
	suite._check(most > 30.0, "a limb folds as the body falls (most %.0f degrees)" % most)
	suite._check(least > -GIVE and most < 145.0 + GIVE, "and never the wrong way or through itself (%.0f to %.0f degrees)" % [least, most])
	GSPlayerRagdoll.bend = false
	var whole := yard.spawn(suite._person(Vector3(30, 0, 60)), suite._death(&"crumple"))
	suite._check(whole.part_count() == 6 and _joints(whole).is_empty(), "with bend off the limbs are whole, as they were")
	GSPlayerRagdoll.bend = true


## How far the head bone moves between a quarter and three quarters of the way through a step.
static func _moved(body: GSPlayerRagdoll) -> float:
	var skel := body.skeleton_copy()
	var head := skel.find_bone("Head")
	body.draw_between(0.25)
	var from := skel.get_bone_global_pose(head).origin
	body.draw_between(0.75)
	return from.distance_to(skel.get_bone_global_pose(head).origin)


func _between_steps() -> void:
	suite._section("a falling body is drawn between physics steps")
	var was := GSPlayerRagdoll.native_pose
	for native: bool in [true, false]:
		GSPlayerRagdoll.native_pose = native
		var body := yard.spawn(suite._person(Vector3(6.0 if native else 9.0, 0, 70)), suite._death(&"limp"))
		for i in 20:
			await suite.get_tree().physics_frame
		var with := _moved(body)
		GSPlayerRagdoll.smooth = false
		var without := _moved(body)
		GSPlayerRagdoll.smooth = true
		suite._check(with > 0.002 and without == 0.0 and (body.is_processing() or GSPlayerRagdoll.yarded),
			"the head moves within one step, %s pose (%.4f m, %.4f m with it off)" % ["native" if native else "script", with, without])
		await suite._settle(body, 8.0)
		for i in 3:
			await suite.get_tree().physics_frame
		suite._check(body.settled and not body.is_processing(), "and costs nothing once it lies still")
	GSPlayerRagdoll.native_pose = was


func _handover() -> void:
	suite._section("a body falls out of its stride")
	var runner: GSHumanoidFigure = suite._person(Vector3(12, 0, 70))
	for i in 20:
		runner.animate(5.0, 0.03)
	var skel := runner.skeleton()
	var before: Array[Transform3D] = []
	for bone in skel.get_bone_count():
		before.append(skel.get_bone_pose(bone))
	var speeds := runner.bone_speeds()
	var same := true
	for bone in skel.get_bone_count():
		same = same and skel.get_bone_pose(bone).is_equal_approx(before[bone])
	var fastest := 0.0
	for speed in speeds:
		fastest = maxf(fastest, speed.length())
	suite._check(same, "reading the clip's speed leaves the pose alone")
	suite._check(speeds.size() == before.size() and fastest > 1.0 and fastest < 20.0, "a running figure's limbs move (%.1f m/s at most)" % fastest)
	# As a game holds it: the figure inside a plain body node, which is what the yard is handed.
	var holder := Node3D.new()
	runner.get_parent().add_child(holder)
	holder.global_transform = runner.global_transform
	runner.reparent(holder)
	var body := yard.spawn(holder, suite._death(&"limp"))
	var speeds_of: Array[float] = []
	for part in body.part_nodes():
		if String(part.name).to_lower().contains("shin"):
			speeds_of.append((part as RigidBody3D).linear_velocity.z)
	suite._check(speeds_of.size() == 2 and absf(speeds_of[0] - speeds_of[1]) > 0.5,
		"and its two shins start the fall at different speeds (%s)" % str(speeds_of))


## [param people] runners shot dead: how many are still held up off the floor three seconds later (x),
## and how many knees and elbows went more than [constant GIVE] degrees past straight on the way (y).
func _held_up(people: int, at: float) -> Vector2i:
	var crowd := GSPlayerRagdolls.new()
	crowd.rules.max_count = 0
	crowd.local_cap = 0
	suite._world.add_child(crowd)
	var bodies: Array[GSPlayerRagdoll] = []
	for i in people:
		var runner := GSHumanoidFigure.new()
		suite._world.add_child(runner)
		runner.position = Vector3(i % 20 * 8.0 - 76.0, 0, at + floorf(i / 20.0) * 8.0)
		runner.build(GSHumanoidLook.stock(i % 7), 1.8)
		runner.secondary.variation_seed = i + 1
		runner.rotation.y = i * 0.7
		runner.set_hold(GSHumanoidFigure.Hold.GUN)
		runner.aim([0.0, 0.3, -0.4][i % 3])
		for step in 2 + i % 9:
			runner.animate([2.0, 4.5, 6.0][i % 3], 0.11)
		var death: GSPlayerDeath = suite._death(&"crumple" if i % 4 == 0 else &"limp", Vector3.FORWARD.rotated(Vector3.UP, i * 1.9))
		death.roll_seed = i * 31
		death.damage = 60.0 + i % 4 * 25.0
		bodies.append(crowd.spawn(runner, death))
		runner.queue_free()
	var least := {}
	for i in 180:
		await suite.get_tree().physics_frame
		for body in bodies:
			for bend in body._bends:
				least[bend] = minf(least.get(bend, 0.0), bend.angle())
	var past := least.values().filter(func(angle: float) -> bool: return angle < -deg_to_rad(GIVE)).size()
	var held := 0
	for body in bodies:
		if body.centre().y > 0.42:
			held += 1
	_folded = 0
	for body in bodies:
		_folded += int(_doubled_up(body))
	crowd.clear()
	crowd.queue_free()
	return Vector2i(held, past)


## True when a thigh lies more than 100 degrees off the line the spine carries on along: the body settled doubled up.
static func _doubled_up(body: GSPlayerRagdoll) -> bool:
	var at := {}
	for part in body._parts:
		at[part.role] = (part.body as Node3D).global_position
	var roles := GSPlayerRagdoll.Role
	var spine: Vector3 = at[roles.HEAD] - (at[roles.LEG_L] + at[roles.LEG_R]) * 0.5
	for side: Array in [[roles.LEG_L, roles.SHIN_L], [roles.LEG_R, roles.SHIN_R]]:
		if (-spine).angle_to(at[side[1]] - at[side[0]]) > deg_to_rad(100.0):
			return true
	return false


func _lies_down() -> void:
	suite._section("a dead runner's arms are slippery, and its knees and elbows bend the right way")
	var body := yard.spawn(suite._person(Vector3(0, 0, 72)), suite._death(&"limp", Vector3.FORWARD))
	var arms := 0
	var gripping := 0
	for part in body._parts:
		var friction: float = (part.body as RigidBody3D).physics_material_override.friction
		if GSPlayerRagdoll.is_arm(part.role):
			arms += int(is_equal_approx(friction, GSPlayerRagdoll.arm_friction))
		else:
			gripping += int(is_equal_approx(friction, GSPlayerRagdoll.FRICTION))
	suite._check(arms == 4 and gripping == 7 and GSPlayerRagdoll.arm_friction < GSPlayerRagdoll.FRICTION * 0.5,
		"four arm parts slide and the other seven grip (%d, %d)" % [arms, gripping])
	var people := 240
	var now := await _held_up(people, -48.0)
	var folded := _folded
	# The brake is measured on limp bodies: the death clip's drive alone keeps most limbs from going the wrong way.
	GSPlayerRagdoll.clip_drive = false
	var limp := await _held_up(people, -48.0)
	var was := GSPlayerRagdoll.arm_friction
	GSPlayerRagdoll.arm_friction = GSPlayerRagdoll.FRICTION
	GSPlayerRagdoll.brake = false
	var before := await _held_up(people, -48.0)
	GSPlayerRagdoll.arm_friction = was
	GSPlayerRagdoll.brake = true
	GSPlayerRagdoll.clip_drive = true
	# Printed, not checked: falls are chaotic, and this count moves by several between two places at one setting.
	print("  of %d, held up off the floor: %d (%d with arms that grip)" % [people, now.x, before.x])
	suite._check(folded * 20 <= people, "of %d, %d settle with a thigh folded up past 100 degrees" % [people, folded])
	suite._check(limp.y * 3 <= before.y,
		"of %d knees and elbows, %d go the wrong way (%d without the brake)" % [people * 4, limp.y, before.y])
	suite._check(now.y <= limp.y, "and no more do when the death clip drives them (%d)" % now.y)


## Bodies dying at a one-sided wall that faces away from them, without and with `_hold_reach`.
func _reaches_less() -> void:
	suite._section("a wall that faces away holds limbs too")
	yard.clear()
	yard.local_cap = 0
	yard.rules.max_count = 0
	var face: float = suite.FACE
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var mesh := ConcavePolygonShape3D.new()
	var a := Vector3(face, 0, -100)
	var b := Vector3(face, 0, 100)
	var c := Vector3(face, 6, 100)
	var d := Vector3(face, 6, -100)
	mesh.set_faces(PackedVector3Array([a, b, c, a, c, d]))
	shape.shape = mesh
	wall.add_child(shape)
	suite._world.add_child(wall)
	var deep: Array[int] = []
	for on in [false, true]:
		GSPlayerRagdoll.reach = on
		var bodies: Array[GSPlayerRagdoll] = []
		for reaction: StringName in [&"limp", &"faceplant", &"stiff"]:
			for x in [0.0, -0.1, -0.2, -0.3, -0.5]:
				for turn in [0.0, 0.8, 1.6, 3.1]:
					var fig: Node3D = suite._person(Vector3(x, 0, -90.0 + bodies.size() * 3.0))
					fig.rotation.y = turn
					bodies.append(yard.spawn(fig, suite._death(reaction, Vector3.RIGHT)))
					fig.queue_free()
		for i in 480:
			await suite.get_tree().physics_frame
		deep.append(bodies.filter(func(body: GSPlayerRagdoll) -> bool:
			return suite._past_plane(body, Vector3.RIGHT, face) >= 0.15).size())
		yard.clear()
	wall.queue_free()
	suite._check(deep[1] * 4 <= deep[0] * 3,
		"of 60, those more than 15 cm past it: %d with the reach, %d without" % [deep[1], deep[0]])


## Held to the floor a face plant tipped over as a statue mid-stride, and a floor or a joint spun a limb
## at thirty and more radians a second.
func _falls_loose() -> void:
	suite._section("a face plant goes limp on the way down, and no limb twitches")
	var early := 0
	var fastest := 0.0
	for s in SEEDS:
		var death: GSPlayerDeath = suite._death([&"face_plant", &"limp", &"crumple"][s % 3], Vector3(sin(s), 0, cos(s)))
		death.roll_seed = 300 + s
		var body := yard.spawn(suite._person(Vector3(3.0 * s, 0, 90)), death)
		var waited := 0
		var jointed := body.part_count() > 1
		while waited < 400 and not body.settled:
			await suite.get_tree().physics_frame
			waited += 1
			if not jointed and body.part_count() > 1:
				jointed = true
				early += 0 if body.landed else 1
			for i in range(1, body._parts.size()):
				fastest = maxf(fastest, (body._parts[i].body as RigidBody3D).angular_velocity.length())
	var plants := ceili(SEEDS / 3.0)
	suite._check(early == plants, "a face plant is jointed before its face lands (%d of %d)" % [early, plants])
	suite._check(fastest < TWITCH, "no limb or head twitches (fastest %.1f rad/s)" % fastest)
