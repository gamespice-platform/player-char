extends RefCounted

## The people suite's native first-person arms section: arms GameSpice Sim aims, reaches, stretches and seats through cuts
## between grips, a native hand's fingers and the magazine change. Needs the library outside CI.

const FRAMES := 120

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("first-person arms posed natively")
	var there := ClassDB.class_has_method(&"GSSimViewArms", &"reach_pass") and ClassDB.class_has_method(&"GSSimViewHand", &"pose")
	suite._check(there or OS.has_environment("CI"), "GSSimViewArms.reach_pass and GSSimViewHand.pose are loaded (library %s)" % there)
	if not there:
		return
	await _reach()
	_fingers()
	_reload()


## Near, far and one-hand grips, swapped every 20 frames (longer than some eases, shorter than others): near grips are held.
func _reach() -> void:
	var arms := GSPlayerViewArms.new()
	suite.add_child(arms)
	arms.build(GSHumanoidLook.stock(3), 1.8)
	var weapon := Node3D.new()
	suite.add_child(weapon)
	var grip := Vector3(0.0, -0.08, 0.1)
	var grips: Array[GSViewGrip] = [GSViewGrip.two_hand(weapon, grip, Vector3(-0.03, -0.07, -0.1)), GSViewGrip.one_hand(weapon, grip),
		GSViewGrip.two_hand(weapon, grip, Vector3(0.0, -0.05, -0.6)), null]
	var stretched := 0
	var broken := 0
	for i in FRAMES:
		if i % 20 == 0:
			arms.set_held(grips[(i / 20) % grips.size()])
		weapon.position = Vector3(0.08 + 0.02 * sin(i * 0.05), -0.2 + 0.05 * cos(i * 0.07), -0.4 - 0.2 * sin(i * 0.11))
		arms.tick(3.0 if i % 40 < 20 else 0.0, 1.0 / 60.0)
		stretched += int(not arms._stretched_binds.is_empty())
		for hand in arms.hands():
			broken += int(not hand.global_transform.is_finite())
		await suite.get_tree().process_frame
	suite._check(arms._pass != null and arms._poser != null, "the whole reach runs in one call")
	suite._check(stretched > 0 and broken == 0, "%d frames stretched, %d hands seated nowhere" % [stretched, broken])
	arms.queue_free()
	weapon.queue_free()


func _fingers() -> void:
	var hand := GSViewHand.new()
	suite.add_child(hand)
	hand.pose({&"index": Vector3(40.0, 50.0, 30.0), &"spread": 8.0}, 0.5)
	var half: Vector3 = hand.curls().get(&"index", Vector3.ZERO)
	hand.pose({&"index": Vector3(40.0, 50.0, 30.0), &"spread": 8.0}, 1.0)
	var whole: Vector3 = hand.curls().get(&"index", Vector3.ZERO)
	suite._check(half.is_equal_approx(Vector3(20.0, 25.0, 15.0)) and whole.is_equal_approx(Vector3(40.0, 50.0, 30.0)),
		"a finger eases half way, then closes (%s, %s)" % [half, whole])
	hand.queue_free()


## The magazine change's marks: seated, out of the well, a fresh one, seated again.
func _reload() -> void:
	var reload := GSViewReload.for_magazine(Vector3(0.01, -0.1, -0.06), 0.12)
	var home := Vector3(-0.03, -0.07, -0.25)
	reload.sample(0.0, home)
	var starts := reload.offset == Vector3.ZERO and reload.hand.is_equal_approx(home) and not reload.fresh
	reload.sample(reload.marks[1], home)
	var out := reload.offset.length() > 0.12 and reload.holding and not reload.fresh
	reload.sample(1.0, home)
	suite._check(starts and out and reload.fresh and reload.offset == Vector3.ZERO and reload.hand.is_equal_approx(home),
		"a reload pulls the magazine out and seats a fresh one (%s, %s)" % [starts, out])
