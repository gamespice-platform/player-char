extends RefCounted

## The ragdoll suite's native limb section: GameSpice Sim's [code]hold_reach[/code] and [code]brake_cones[/code]
## against the script's, every part's place and speed to the bit. With no library it says so and passes;
## [code]GS_SIM_REQUIRE_NATIVE=1[/code] (CI) fails instead. Always three checks, so the suite's count is fixed.

const TRIALS := 60
const STEP := 1.0 / 60.0
const FACE := 300.0

var suite: Node
var _rng := RandomNumberGenerator.new()


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("limbs are held and braked natively as in script, to the bit")
	_rng.seed = 11
	var native := GSPlayerRagdoll.native_pose_available() \
		and ClassDB.class_has_method(GSPlayerRagdoll.NATIVE_POSE_CLASS, &"hold_reach") \
		and ClassDB.class_has_method(GSPlayerRagdoll.NATIVE_POSE_CLASS, &"brake_cones")
	var allowed := not native and OS.get_environment("GS_SIM_REQUIRE_NATIVE") != "1"
	if not native:
		suite._line("  gs-sim's limb twins are not loaded: the native half is skipped")
	var yard := GSPlayerRagdolls.new()
	yard.rules.lifetime = 60.0
	yard.rules.max_count = 8
	yard.local_cap = 8
	suite._world.add_child(yard)
	var wall := _one_sided_wall()
	var bodies: Array[GSPlayerRagdoll] = []
	for reaction: StringName in [&"limp", &"headshot_launch", &"crumple"]:
		var person: GSHumanoidFigure = suite._person(Vector3(FACE - 6.0, 0, 4.0 * bodies.size()))
		bodies.append(yard.spawn(person, suite._death(reaction, Vector3.RIGHT)))
		person.queue_free()
	for i in 20:
		await suite.get_tree().physics_frame
	# Held still, so what the two answer is compared on the same parts. Off the yard first, which takes a step.
	var yarded := GSPlayerRagdoll.yarded
	GSPlayerRagdoll.yarded = false
	for i in 2:
		await suite.get_tree().physics_frame
	for body in bodies:
		body.set_physics_process(false)
	var reach := [0, 0]
	var cones := [0, 0]
	var turns := native and ClassDB.class_has_method(GSPlayerRagdoll.NATIVE_POSE_CLASS, &"hold_reach_turn")
	if native:
		for trial in TRIALS:
			for body in bodies:
				if turns:
					var turn := trial & 1
					_compare(body, reach, _throw_at_wall, body._hold_reach_script.bind(turn), func() -> void: body._poser.hold_reach_turn(turn))
				_compare(body, reach, _throw_at_wall, body._hold_reach_script, func() -> void: body._poser.hold_reach())
				_compare(body, cones, _bend_out, body._brake_cones_script.bind(STEP), func() -> void: body._poser.brake_cones(STEP))
	suite._check(allowed or (reach[0] >= TRIALS and reach[1] == 0),
		"a limb through a wall comes back the same (%d parts moved, %d differ)" % reach)
	suite._check(allowed or (cones[0] >= TRIALS and cones[1] == 0),
		"a limb about to pass its cone is slowed the same (%d parts slowed, %d differ)" % cones)
	var copies := [0, 0]
	var drawn := native and ClassDB.class_has_method(GSPlayerRagdoll.NATIVE_POSE_CLASS, &"copies_between")
	if drawn:
		for body in bodies:
			_compare_copies(body, copies)
	suite._check(allowed or not drawn or (copies[0] >= TRIALS and copies[1] == 0),
		"a rigid mesh is drawn between steps the same (%d moved, %d differ)" % copies)
	var fused := [0, 0]
	var faded := [0, 0]
	var whole := native and ClassDB.class_has_method(GSPlayerRagdoll.NATIVE_POSE_CLASS, &"after_step")
	if whole:
		for trial in TRIALS:
			for body in bodies:
				_compare_passes(body, fused)
		for body in bodies:
			_compare_fade(body, faded)
	suite._check(allowed or not whole or (fused[0] >= TRIALS and fused[1] == 0),
		"a tick's passes in one call leave the parts as one each does (%d moved, %d differ)" % fused)
	suite._check(allowed or not whole or (faded[0] > 0 and faded[1] == 0),
		"a body fades in one call as it does in script (%d meshes, %d differ)" % faded)
	GSPlayerRagdoll.yarded = yarded
	yard.queue_free()
	wall.queue_free()


## Puts [param body]'s parts somewhere by [param disturb], lets both act from there and adds to
## [param tally] the parts the script changed and the parts the two left differently.
func _compare(body: GSPlayerRagdoll, tally: Array, disturb: Callable, by_script: Callable, by_native: Callable) -> void:
	if body._poser == null:
		body._plan_native()
	body._offer_limbs()
	var start := _state(body)
	disturb.call(body)
	var given := _state(body)
	by_script.call()
	var script := _state(body)
	_restore(body, given)
	by_native.call()
	var native := _state(body)
	for i in given.size():
		tally[0] += int(var_to_bytes(script[i]) != var_to_bytes(given[i]))
		tally[1] += int(var_to_bytes(script[i]) != var_to_bytes(native[i]))
	_restore(body, start)


## [method _compare] for the whole of a tick's passes, one call against one each, from the same turn and drive.
func _compare_passes(body: GSPlayerRagdoll, tally: Array) -> void:
	var was := [0, 0.0]
	var by_script := func() -> void:
		was[0] = body._reach_turn
		was[1] = body._drive_left
		body._hold_together()
		body._drive_to_clip(STEP)
		body._brake_bends(STEP)
		body._brake_cones(STEP)
		body._cap_limb_spin()
	var by_native := func() -> void:
		body._reach_turn = was[0]
		body._drive_left = was[1]
		# Not run counts as a difference.
		tally[1] += int(body._after_step_native(STEP) == 0)
	_compare(body, tally, _throw_at_wall, by_script, by_native)


## Fades [param body] half away both ways and counts the meshes, and those the two left differently.
func _compare_fade(body: GSPlayerRagdoll, tally: Array) -> void:
	var about := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.4), _any(1.0))
	body._fade = null
	if not body._fade_native(0.4, about):
		tally[1] += 1
		return
	var native := _faded(body)
	for part in body._parts:
		for i in part.copy_rest.size():
			part.copies[i].transform = part.copy_rest[i]
			part.copies[i].transparency = 0.0
	body._fade_script(0.4, about)
	var script := _faded(body)
	for i in script.size():
		tally[0] += 1
		tally[1] += int(var_to_bytes(script[i]) != var_to_bytes(native[i]))


static func _faded(body: GSPlayerRagdoll) -> Array:
	var out := []
	for part in body._parts:
		for copy in part.copies:
			out.append([copy.transform, copy.transparency])
	if body._skel != null:
		out.append(body._skel.global_transform)
		for copy in body._skinned:
			out.append(copy.transparency)
	return out


## Hangs meshes on two of [param body]'s parts, moves the parts one noted step and draws them by both at several
## fractions; [param tally] counts the meshes that moved and those the two placed differently.
func _compare_copies(body: GSPlayerRagdoll, tally: Array) -> void:
	for p: int in [0, 0, 2]:
		var mesh := MeshInstance3D.new()
		mesh.mesh = BoxMesh.new()
		mesh.transform = Transform3D(Basis(_any(1.0).normalized(), _rng.randf()).scaled(Vector3(0.5, 1.2, 0.8)), _any(0.4))
		body._parts[p].body.add_child(mesh)
		body._parts[p].copies.append(mesh)
		body._parts[p].copy_rest.append(mesh.transform)
	if body._poser == null:
		body._plan_native()
	body._forget_steps()
	body._note_step()
	for trial in TRIALS / 4:
		_bend_out(body)
		for part in body._parts:
			part.body.global_position += _any(0.1)
		body._note_step()
		var fraction := _rng.randf()
		body.draw_between(fraction)
		var native := _copy_places(body)
		body._copies_between(fraction)
		var script := _copy_places(body)
		var i := 0
		for part in body._parts:
			for rest in part.copy_rest:
				tally[0] += int(script[i] != rest)
				tally[1] += int(var_to_bytes(script[i]) != var_to_bytes(native[i]))
				i += 1


static func _copy_places(body: GSPlayerRagdoll) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for part in body._parts:
		for copy in part.copies:
			out.append(copy.transform)
	return out


## Moves the body so a part of it is somewhere across the wall, and gives every part a speed.
func _throw_at_wall(body: GSPlayerRagdoll) -> void:
	var picked: RigidBody3D = body._parts[_rng.randi_range(0, body._parts.size() - 1)].body
	var by := Vector3(FACE + _rng.randf_range(-0.3, 0.1) - picked.global_position.x, _rng.randf(), 0)
	for part in body._parts:
		var rigid := part.body as RigidBody3D
		rigid.global_position += by
		rigid.linear_velocity = _any(4.0)


## Turns every part a little and spins it hard.
func _bend_out(body: GSPlayerRagdoll) -> void:
	for part in body._parts:
		var rigid := part.body as RigidBody3D
		rigid.global_basis = Basis(_any(1.0).normalized(), _rng.randf_range(0.0, 1.2)) * rigid.global_basis
		rigid.angular_velocity = _any(20.0)


func _any(most: float) -> Vector3:
	return Vector3(_rng.randf_range(-most, most), _rng.randf_range(-most, most), _rng.randf_range(-most, most))


static func _state(body: GSPlayerRagdoll) -> Array[Array]:
	var out: Array[Array] = []
	for part in body._parts:
		var rigid := part.body as RigidBody3D
		out.append([rigid.global_transform, rigid.linear_velocity, rigid.angular_velocity])
	return out


static func _restore(body: GSPlayerRagdoll, state: Array[Array]) -> void:
	for i in state.size():
		var rigid := body._parts[i].body as RigidBody3D
		rigid.global_transform = state[i][0]
		rigid.linear_velocity = state[i][1]
		rigid.angular_velocity = state[i][2]


## A wall at [constant FACE] whose faces look away from the bodies.
func _one_sided_wall() -> StaticBody3D:
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var mesh := ConcavePolygonShape3D.new()
	var a := Vector3(FACE, -5, -100)
	var b := Vector3(FACE, -5, 100)
	var c := Vector3(FACE, 6, 100)
	var d := Vector3(FACE, 6, -100)
	mesh.set_faces(PackedVector3Array([a, b, c, a, c, d]))
	shape.shape = mesh
	wall.add_child(shape)
	suite._world.add_child(wall)
	return wall
