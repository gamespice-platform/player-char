extends RefCounted

## The ragdoll suite's first drawn frames: a body moves on from the pose it was killed in, and through a face
## plant's letting go, with no frame standing still ([member GSPlayerRagdoll.seeded]). The old way must stand still.

const DEATHS := 12
const RUN := 3.0
## Physics steps watched after a death and after a face plant lets go.
const WATCHED := 3
## A drawn frame that moves the head less than this share of the frame before stands still.
const STILL := 0.25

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
	suite._section("a body is drawn moving from its first frame")
	var was := GSPlayerRagdoll.seeded
	var held := await _watch(false)
	var moving := await _watch(true)
	print("  still frames of %d bodies: at death %d held, %d seeded; as %d and %d face plants let go %d held, %d seeded" % [
		DEATHS, held.at_death, moving.at_death, held.let_go, moving.let_go, held.at_let_go, moving.at_let_go])
	suite._check(held.at_death >= DEATHS and moving.at_death == 0,
		"no frame stands still at a death (%d, %d held)" % [moving.at_death, held.at_death])
	suite._check(moving.let_go >= DEATHS / 4 and held.at_let_go >= held.let_go and moving.at_let_go == 0,
		"nor as a face plant lets go (%d, %d held)" % [moving.at_let_go, held.at_let_go])
	GSPlayerRagdoll.seeded = true
	_same_in_the_library()
	GSPlayerRagdoll.seeded = was
	yard.clear()
	yard.queue_free()


class Seen:
	extends RefCounted
	var at_death := 0
	var at_let_go := 0
	var let_go := 0


func _spawn(s: int, reaction: StringName) -> GSPlayerRagdoll:
	var death: GSPlayerDeath = suite._death(reaction, Vector3(0, 0, -1), false, 60.0)
	death.roll_seed = 300 + s
	var figure: GSHumanoidFigure = suite._person(Vector3(4.0 * s - 24.0, 0, 240))
	for i in 12 + s:
		figure.animate(RUN, 1.0 / 60.0)
	var body := yard.spawn(figure, death, figure.global_basis.z * -RUN)
	figure.queue_free()
	return body


## Two frames a physics step, as on a screen twice as fast as the physics.
func _watch(seeded: bool) -> Seen:
	GSPlayerRagdoll.seeded = seeded
	var seen := Seen.new()
	var bodies: Array[GSPlayerRagdoll] = []
	var at: Array[Vector3] = []
	var moved: Array[float] = []
	var let_go_at: Array[int] = []
	for s in DEATHS:
		var body := _spawn(s, &"face_plant" if s % 2 == 0 else &"limp")
		bodies.append(body)
		at.append(_head(body))
		moved.append(RUN / Engine.physics_ticks_per_second * 0.5)
		let_go_at.append(-100 if body.part_count() == 1 else -1000)
	for step in 90:
		await suite.get_tree().physics_frame
		for b in DEATHS:
			var body := bodies[b]
			if body.settled:
				continue
			if let_go_at[b] == -100 and body.part_count() > 1:
				let_go_at[b] = step
				seen.let_go += 1
			if body._steps_noted == 0:
				continue
			for half in 2:
				var fraction := 0.25 + 0.5 * half
				body.draw_between(body._led(fraction))
				var head := _head(body)
				var way := head.distance_to(at[b])
				if way < moved[b] * STILL:
					if step <= WATCHED:
						seen.at_death += 1
					elif step - let_go_at[b] < WATCHED:
						seen.at_let_go += 1
				else:
					moved[b] = way
				at[b] = head
	yard.clear()
	return seen


static func _head(body: GSPlayerRagdoll) -> Vector3:
	var skel := body.skeleton_copy()
	return (skel.global_transform * skel.get_bone_global_pose(skel.find_bone("Head"))).origin


## GSSimRagdollPose.seed_between draws the script's first steps, on the same body at the same moment.
func _same_in_the_library() -> void:
	var worst := 0.0
	var compared := 0
	var known := GSPlayerRagdoll._native_seed_known
	if GSPlayerRagdoll.native_between_available() and ClassDB.class_has_method(GSPlayerRagdoll.NATIVE_POSE_CLASS, &"seed_between"):
		var body := _spawn(0, &"limp")
		GSPlayerRagdoll._native_seed_known = 1
		body._start_steps()
		var fractions: Array[float] = [0.0, 0.3, 1.0, 1.7]
		var library: Array[Transform3D] = []
		for p in body.part_count():
			for fraction in fractions:
				library.append(body._part_between(p, fraction))
		var by_library := body._keeper != null
		GSPlayerRagdoll._native_seed_known = 0
		body._start_steps()
		if by_library and body._keeper == null:
			for p in body.part_count():
				for f in fractions.size():
					var one := library[p * fractions.size() + f]
					var other := body._part_between(p, fractions[f])
					worst = maxf(worst, one.origin.distance_to(other.origin))
					for axis in 3:
						worst = maxf(worst, one.basis[axis].distance_to(other.basis[axis]))
					compared += 1
	else:
		compared = -1
	GSPlayerRagdoll._native_seed_known = known
	suite._check(compared != 0 and worst < 0.0005,
		"the library starts a body where the script does (%s)" % ("%d places, worst %.5f" % [compared, worst] if compared > 0 else "no library with it, script only"))
