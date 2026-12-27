extends RefCounted

## The ragdoll suite's yard section: the same deaths ticked by each body's script and by GameSpice Sim's
## [code]GSSimRagdollYard[/code], every part's place to the bit at every step until they lie still. With no library
## it says so and passes; [code]GS_SIM_REQUIRE_NATIVE=1[/code] (CI) fails instead. Always six checks.

const STEPS := 600
const AT := Vector3(0, 0, 130)

var suite: Node
var _most := Vector2i.ZERO
var _draws := Vector2i.ZERO


class Watcher extends Node:
	var checks: RefCounted
	var bodies: Array[GSPlayerRagdoll] = []

	func _process(_delta: float) -> void:
		checks.compare_draw(bodies)


class OwnTick extends GSPlayerRagdoll:
	func _fade_native(_left: float, _about: Transform3D) -> bool:
		return false


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("the native yard ticks and draws bodies as their script does, to the bit")
	var native := ClassDB.class_exists(GSPlayerRagdoll.YARD_CLASS) and GSPlayerRagdoll.native_pose_available()
	var allowed := not native and OS.get_environment("GS_SIM_REQUIRE_NATIVE") != "1"
	if not native:
		suite._line("  gs-sim's ragdoll yard is not loaded: the native half is skipped")
		for i in 6:
			suite._check(allowed, "skipped, no library")
		return
	var was := GSPlayerRagdoll.yarded
	GSPlayerRagdoll.yarded = false
	var script := await _fall()
	var again := await _fall()
	GSPlayerRagdoll.yarded = true
	_most = Vector2i.ZERO
	_draws = Vector2i.ZERO
	var yarded := await _fall()
	var noise := _first_difference(script, again)
	var differ := _first_difference(script, yarded)
	suite._line("  script against itself differs from step %d, against the yard from step %d (-1 never), of %d" % [noise, differ, script.size()])
	suite._check(differ == -1 or (noise != -1 and differ >= noise), "every part is in the same place at every step")
	suite._check(_most.x >= 3 and _most.y >= 3, "the yard held the falling and the lying bodies (%s)" % _most)
	suite._check(_draws.x > 0 and _draws.y == 0, "a body is drawn between steps the same (%d draws, %d differ)" % [_draws.x, _draws.y])
	await _hand_back()
	var own := OwnTick.new()
	suite._check(not own.can_yard(), "a body whose script overrides a hook stays with its script")
	own.free()
	GSPlayerRagdoll.yarded = was


## Every part's transform at each step, of four deaths falling in the same place each time.
func _fall() -> Array[PackedByteArray]:
	var yard := GSPlayerRagdolls.new()
	yard.rules.lifetime = 60.0
	yard.rules.max_count = 8
	yard.local_cap = 8
	suite._world.add_child(yard)
	var watcher := Watcher.new()
	watcher.checks = self
	watcher.process_priority = 100
	suite._world.add_child(watcher)
	await suite.get_tree().physics_frame
	var deaths: Array[GSPlayerDeath] = [
		suite._death(&"limp", Vector3(1, 0, 0)),
		suite._death(&"headshot_launch", Vector3(0, 0, -1), true, 150.0),
		suite._death(&"crumple", Vector3(-1, 0, 0.3)),
		suite._death(&"face_plant", Vector3(0, 0, 1)),
	]
	for i in deaths.size():
		var person: GSHumanoidFigure = suite._person(AT + Vector3(6.0 * i, 0, 0))
		watcher.bodies.append(yard.spawn(person, deaths[i]))
		person.queue_free()
	var steps: Array[PackedByteArray] = []
	for step in STEPS:
		await suite.get_tree().physics_frame
		var row: Array[Transform3D] = []
		var still := 0
		for body in watcher.bodies:
			for part in body.part_nodes():
				row.append(part.global_transform)
			still += int(body.settled)
		steps.append(var_to_bytes(row))
		if yard._yard != null:
			var held: Vector2i = yard._yard.call(&"held_count")
			_most = _most.max(held)
		if still == watcher.bodies.size() and step % 30 == 29:
			break
	watcher.free()
	yard.free()
	await suite.get_tree().physics_frame
	return steps


## After the yard drew a frame, the body's own [code]_process[/code] draws it again: the bones must not move.
func compare_draw(bodies: Array[GSPlayerRagdoll]) -> void:
	for body in bodies:
		if not GSPlayerRagdoll.yarded or body.is_processing() or body.settled:
			continue
		var by_yard := _bones(body.skeleton_copy())
		body._process(0.0)
		_draws += Vector2i(1, int(by_yard != _bones(body.skeleton_copy())))


static func _bones(skel: Skeleton3D) -> PackedByteArray:
	var row: Array[Transform3D] = []
	for bone in skel.get_bone_count():
		row.append(skel.get_bone_global_pose(bone))
	return var_to_bytes(row)


static func _first_difference(a: Array[PackedByteArray], b: Array[PackedByteArray]) -> int:
	for i in maxi(a.size(), b.size()):
		if i >= a.size() or i >= b.size() or a[i] != b[i]:
			return i
	return -1


## A held body goes back to its script when the yard is switched off, and one left in it fades and is freed.
func _hand_back() -> void:
	var yard := GSPlayerRagdolls.new()
	yard.rules.lifetime = 60.0
	suite._world.add_child(yard)
	var body := yard.spawn(suite._person(AT + Vector3(0, 0, 10)), suite._death(&"limp"))
	for i in 12:
		await suite.get_tree().physics_frame
	var held := not body.is_physics_processing() and not body.is_processing()
	GSPlayerRagdoll.yarded = false
	for i in 2:
		await suite.get_tree().physics_frame
	var back := body.is_physics_processing() and body.is_processing()
	GSPlayerRagdoll.yarded = true
	suite._check(held and back, "a held body goes back to its script when the yard is switched off")
	for i in 3:
		await suite.get_tree().physics_frame
	held = not body.is_physics_processing()
	body.expire(0.2)
	for i in 40:
		await suite.get_tree().physics_frame
	suite._check(held and not is_instance_valid(body), "a held body fades and is freed")
	yard.free()
