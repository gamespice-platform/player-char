extends RefCounted

## The ragdoll suite's knees, elbows, handover and drawing between steps. Each check has the old
## behaviour beside it (GSPlayerRagdoll.bend, .smooth), and that must fail what the new one passes.
## Split out of ragdoll_selftest to keep it under the file-size gate.

const SEEDS := 8
const GIVE := 15.0

var suite: Node
var yard: GSPlayerRagdolls


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	yard = GSPlayerRagdolls.new()
	yard.rules.lifetime = 60.0
	suite._world.add_child(yard)
	await _hinges()
	await _between_steps()
	_handover()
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
		suite._check(with > 0.002 and without == 0.0 and body.is_processing(),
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
