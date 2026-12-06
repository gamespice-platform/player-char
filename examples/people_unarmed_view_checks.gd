extends RefCounted

## The suite's section for empty hands in your own view ([member GSPlayerViewArms.unarmed_guard]): a FISTS grip shows
## both fists, mirrored, breathing; a sprint pumps them in turn; a punch moves the right alone; and nothing pops.
## Reports through the suite's `_section` and `_check`.

const DT := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("empty hands in your own view: both fists, pumping in a sprint")
	var arms := GSPlayerViewArms.new()
	suite.add_child(arms)
	var weapon := Node3D.new()
	suite.add_child(weapon)
	weapon.position = Vector3(0.08, -0.2, -0.4)
	arms.build(GSHumanoidLook.stock(3), 1.8)
	var fists := GSViewGrip.one_hand(weapon, Vector3(0.0, -0.08, 0.1))
	fists.kind = GSViewHandPoses.FISTS
	arms.set_held(fists)
	await _ticks(arms, 30)
	var sk: Skeleton3D = (arms.arms() as GSHumanoidFigure).skeleton()
	var right := arms.to_local(_bone_world(sk, "Middle1.R"))
	var left := arms.to_local(_bone_world(sk, "Middle1.L"))
	var hands := arms.hands()
	suite._check(arms.describe()["left_arm"] and right.is_finite() and left.is_finite() and (hands.size() < 2 or hands[1].visible),
		"standing with empty hands both arms are shown, the left fist drawn (%s)" % arms.describe())
	var mirror := Vector3(-left.x, left.y, left.z)
	suite._check(left.x < -0.05 and right.x > 0.05 and mirror.distance_to(right) < 0.06,
		"the fists stand mirrored either side of the view (%s against %s)" % [left, right])

	await _sprint(arms, sk)

	# A punch: the view model throws its grip forward; the right fist follows it and the left keeps its guard.
	arms.run = 0.0
	await _ticks(arms, 60)
	var left_before := arms.to_local(_bone_world(sk, "Middle1.L"))
	var right_before := arms.to_local(_bone_world(sk, "Middle1.R"))
	weapon.position += Vector3(0.0, 0.0, -0.18)
	await _ticks(arms, 6)
	var left_out := arms.to_local(_bone_world(sk, "Middle1.L"))
	var right_out := arms.to_local(_bone_world(sk, "Middle1.R"))
	suite._check(right_out.distance_to(right_before) > 0.1 and left_out.distance_to(left_before) < 0.035,
		"a punch moves the right fist (%.3f m) and leaves the left on guard (%.3f m)" % [right_out.distance_to(right_before), left_out.distance_to(left_before)])
	weapon.position -= Vector3(0.0, 0.0, -0.18)

	arms.unarmed_guard = false
	await _ticks(arms, 30)
	suite._check(not arms.describe()["left_arm"], "unarmed_guard off holds fists as one hand again: the free arm hidden")
	var knife := GSViewGrip.one_hand(weapon, Vector3(0.0, -0.08, 0.1))
	knife.kind = GSViewHandPoses.KNIFE
	arms.unarmed_guard = true
	arms.set_held(knife)
	await _ticks(arms, 30)
	suite._check(not arms.describe()["left_arm"], "a knife is still one hand: the free arm hidden while not sprinting")
	arms.queue_free()
	weapon.queue_free()
	await suite.get_tree().process_frame


## A sprint: the stride's phase runs at 1.4 cycles a second, the arms tick at 60 a second.
func _sprint(arms: GSPlayerViewArms, sk: Skeleton3D) -> void:
	arms.run = 1.0
	var l_lo := INF
	var l_hi := -INF
	var r_lo := INF
	var r_hi := -INF
	var worst_step := 0.0
	var opposite := 0
	var samples := 0
	var last_l := Vector3.INF
	var last_r := Vector3.INF
	for i in 90:
		arms.run_phase = fmod(i * DT * 1.4, 1.0)
		await _ticks(arms, 1)
		var l := arms.to_local(_bone_world(sk, "Middle1.L"))
		var r := arms.to_local(_bone_world(sk, "Middle1.R"))
		if i >= 30:  # past the ease into the sprint
			l_lo = minf(l_lo, l.z)
			l_hi = maxf(l_hi, l.z)
			r_lo = minf(r_lo, r.z)
			r_hi = maxf(r_hi, r.z)
			if last_l.is_finite():
				worst_step = maxf(worst_step, maxf(l.distance_to(last_l), r.distance_to(last_r)))
				var dl := l.z - last_l.z
				var dr := r.z - last_r.z
				if absf(dl) > 0.001 and absf(dr) > 0.001:
					samples += 1
					opposite += 1 if signf(dl) != signf(dr) else 0
		last_l = l
		last_r = r
	suite._check(l_hi - l_lo > 0.12 and r_hi - r_lo > 0.12,
		"sprinting, both fists pump with the stride (left %.3f m, right %.3f m)" % [l_hi - l_lo, r_hi - r_lo])
	suite._check(samples > 10 and opposite >= samples * 0.8, "and in turn, one forward as the other comes back (%d of %d frames)" % [opposite, samples])
	suite._check(worst_step < 0.03, "without a pop: at most %.3f m a frame at 60 fps" % worst_step)


func _ticks(arms: GSPlayerViewArms, n: int) -> void:
	for _i in n:
		arms.tick(0.0, DT)
		await suite.get_tree().process_frame


func _bone_world(sk: Skeleton3D, bone: String) -> Vector3:
	return (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone))).origin
