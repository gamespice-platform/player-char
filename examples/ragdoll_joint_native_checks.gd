extends RefCounted

## The ragdoll suite's native joint section: GameSpice Sim's [code]keep_joined[/code], [code]drive[/code],
## [code]cap_spins[/code] and [code]tip_plank[/code] against the script's, every part's place and speed to
## the bit. Always four checks; with no library they pass, unless [code]GS_SIM_REQUIRE_NATIVE=1[/code] (CI).

const Limbs := preload("ragdoll_limb_native_checks.gd")
const TRIALS := 60
const FACE := 300.0

var suite: Node
var _limbs: Limbs


func _init(host: Node) -> void:
	suite = host
	_limbs = Limbs.new(host)


func run() -> void:
	suite._section("joints are tied, driven, capped and tipped natively as in script, to the bit")
	_limbs._rng.seed = 23
	var native := GSPlayerRagdoll.native_pose_available()
	for method: StringName in [&"keep_joined", &"drive", &"cap_spins", &"tip_plank"]:
		native = native and ClassDB.class_has_method(GSPlayerRagdoll.NATIVE_POSE_CLASS, method)
	var allowed := not native and OS.get_environment("GS_SIM_REQUIRE_NATIVE") != "1"
	if not native:
		suite._line("  gs-sim's joint twins are not loaded: the native half is skipped")
	var yard := GSPlayerRagdolls.new()
	yard.rules.lifetime = 60.0
	yard.rules.max_count = 8
	yard.local_cap = 8
	suite._world.add_child(yard)
	var wall := _limbs._one_sided_wall()
	# A floor under them: killed over nothing they are in flight, and no clip drives a body in flight.
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(20, 1, 20)
	shape.shape = box
	shape.position = Vector3(FACE - 6.0, -0.5, 4.0)
	ground.add_child(shape)
	suite._world.add_child(ground)
	await suite.get_tree().physics_frame
	var bodies: Array[GSPlayerRagdoll] = []
	for reaction: StringName in [&"limp", &"headshot_launch", &"crumple"]:
		var person: GSHumanoidFigure = suite._person(Vector3(FACE - 6.0, 0, 4.0 * bodies.size()))
		bodies.append(yard.spawn(person, suite._death(reaction, Vector3.RIGHT)))
		person.queue_free()
	for i in 4:
		await suite.get_tree().physics_frame
	# Held still, so what the two answer is compared on the same parts. Off the yard first, which takes a step.
	var yarded := GSPlayerRagdoll.yarded
	GSPlayerRagdoll.yarded = false
	for i in 2:
		await suite.get_tree().physics_frame
	for body in bodies:
		body.set_physics_process(false)
	var tied := [0, 0]
	var driven := [0, 0]
	var capped := [0, 0]
	var tipped := [0, 0]
	if native:
		for trial in TRIALS:
			for body in bodies:
				_compare_all(body, tied, driven, capped, tipped)
	suite._check(allowed or (tied[0] >= TRIALS and tied[1] == 0),
		"a parted joint is closed the same (%d parts moved, %d differ)" % tied)
	suite._check(allowed or (driven[0] >= TRIALS and driven[1] == 0),
		"the clip drives a joint the same (%d parts turned, %d differ)" % driven)
	suite._check(allowed or (capped[0] >= TRIALS and capped[1] == 0),
		"a spinning limb is capped the same (%d parts slowed, %d differ)" % capped)
	suite._check(allowed or (tipped[0] >= TRIALS / 2 and tipped[1] == 0),
		"a tipping plank is pushed the same (%d parts pushed, %d differ)" % tipped)
	GSPlayerRagdoll.yarded = yarded
	yard.queue_free()
	wall.queue_free()
	ground.queue_free()


func _compare_all(body: GSPlayerRagdoll, tied: Array, driven: Array, capped: Array, tipped: Array) -> void:
	if body._poser == null:
		body._plan_native()
	if body._tied_to != body._poser:
		body._tie_native()
	if body._driven_to != body._poser:
		body._hand_driven()
	var walls := body.rules.hold_walls and body.is_inside_tree()
	_limbs._compare(body, tied, _pull_apart, body._keep_joined_script,
		func() -> void: body._poser.keep_joined(walls, body.rules.collision_mask))
	_limbs._compare(body, driven, _limbs._bend_out, body._drive_joints_script.bind(0.4),
		func() -> void: body._poser.drive(body.age, 0.4))
	# Old enough that the cap is on.
	var was := body.age
	body.age = maxf(was, GSPlayerRagdoll.LIMB_SPIN_FREE_SECONDS)
	_limbs._compare(body, capped, _limbs._bend_out, body._cap_limb_spin_script.bind(GSPlayerRagdoll.LIMB_SPIN_CEILING),
		func() -> void: body._poser.cap_spins(GSPlayerRagdoll.LIMB_SPIN_CEILING))
	body.age = was
	var first := body._parts[0]
	var axis := _limbs._any(1.0).normalized()
	var pivot := first.body.global_position + _limbs._any(1.0)
	body._plank_axis = axis
	body._plank_pivot = pivot
	_limbs._compare(body, tipped, _nod, body._push_plank.bind(first),
		func() -> void: body._poser.tip_plank(first.size, first.local_centre, axis, pivot))
	body._plank_axis = Vector3.ZERO


## Draws the parts a little apart, somewhere across the wall.
func _pull_apart(body: GSPlayerRagdoll) -> void:
	_limbs._throw_at_wall(body)
	for part in body._parts:
		part.body.global_position += _limbs._any(0.12)


## Leans the first part a little, short of falling by itself, with next to no spin.
func _nod(body: GSPlayerRagdoll) -> void:
	var rigid := body._parts[0].body as RigidBody3D
	rigid.global_basis = Basis(Vector3.RIGHT, _limbs._rng.randf_range(-0.15, 0.15))
	rigid.angular_velocity = _limbs._any(0.3)
