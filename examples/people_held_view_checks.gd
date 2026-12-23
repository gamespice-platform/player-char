extends RefCounted

## The suite's section for [GSHeldViewArms] (the worn body's arms on a view model's hands) and the two look fixes that
## came with it: a skin-coloured bottom is dressed ([method GSHumanoidLook.clothed]) and the kit's palm is left undrawn under
## real hands. Reports through the suite's `_section` and `_check`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


## A stand-in for a weapon pack's view model: it reports its hands and has its own arms switch.
class FakeViewModel:
	extends Node3D
	signal hands_reached(anchor: Node3D, grip: Vector3, fore: Vector3, pose: StringName)
	var show_arms := true


## The placement switches of a pack's view model, as [method GSHeldViewArms.size_model] finds them.
class FakePlacedModel:
	extends Node
	var hands_scale := 1.0
	var hands_min_distance := 0.0
	var hands_depth_comp := 1.0


func run() -> void:
	suite._section("the worn body's arms holding a view model's weapon")
	var c := GSHumanoidLook.from_letter("c")
	suite._check(c.bottom != Color(GSHumanoidLook.SITE_SKINS["c"][3]) and c.bottom in GSHumanoidLook.BOTTOMS.map(func(b: Variant) -> Color: return Color(b)),
		"a bare-legged site skin is dressed, not shorts the skin's colour (%s on %s)" % [c.bottom.to_html(false), c.skin.to_html(false)])
	var k := GSHumanoidLook.from_letter("k")
	suite._check(k.bottom == Color(GSHumanoidLook.SITE_SKINS["k"][3]), "a clothed one keeps its own bottom")
	_grip_checks()
	_depth_checks()
	_lean_checks()
	_family_checks()
	await _worn_arms_checks()


func _grip_checks() -> void:
	var anchor := Node3D.new()
	var one := GSHeldViewArms.grip_for(null, anchor, Vector3(0, -0.1, 0), Vector3.ZERO, &"melee")
	var two := GSHeldViewArms.grip_for(one, anchor, Vector3(0, -0.1, 0), Vector3(0, -0.1, -0.3), &"rifle")
	var again := GSHeldViewArms.grip_for(two, anchor, Vector3(0, -0.12, 0), Vector3(0, -0.1, -0.32), &"rifle")
	suite._check(not one.is_two_hand() and two.is_two_hand() and again == two and is_equal_approx(again.support.z, -0.32),
		"a melee pose is one hand, a rifle two, and a moved grip reuses the grip")
	var rifle_kind := again.kind
	var pistol := GSHeldViewArms.grip_for(again, anchor, Vector3.ZERO, Vector3.ZERO, &"pistol").kind
	var knife := GSHeldViewArms.grip_for(one, anchor, Vector3.ZERO, Vector3.ZERO, &"melee").kind
	suite._check(rifle_kind == GSViewHandPoses.RIFLE and pistol == GSViewHandPoses.PISTOL and knife == GSViewHandPoses.KNIFE,
		"the pose names the hands' kind, a reused grip's too (%s, %s, %s)" % [rifle_kind, pistol, knife])
	var hip := Vector3(0, -0.1, 0.05)
	var cup := GSHeldViewArms.grip_for(null, anchor, hip, Vector3(0.01, -0.06, -0.2), &"pistol").support
	var mag := GSHeldViewArms.grip_for(null, anchor, hip, Vector3(0, -0.3, 0.1), &"pistol").support
	suite._check(cup.is_equal_approx(Vector3(0.01, -0.205, 0.05)) and mag.is_equal_approx(Vector3(0, -0.3, 0.1)),
		"a pistol's support hand stays at the firing grip and still follows the magazine (%s, %s)" % [cup, mag])
	var low := GSHeldViewArms.grip_for(null, anchor, hip, Vector3.ZERO, &"pistol").grip
	suite._check(low.is_equal_approx(hip + Vector3(0, -0.055, 0)), "a pistol's hands sit under the slide (%s)" % low)
	anchor.free()


func _depth_checks() -> void:
	var view := Node3D.new()
	var animated := Node3D.new()
	animated.name = "Animated"
	var frame := Node3D.new()
	frame.name = "HandsFrame"
	frame.scale = Vector3.ONE / 4.0
	view.add_child(animated)
	view.add_child(frame)
	suite.add_child(view)
	var shrunk := GSHeldViewArms.drawn_depth(frame)
	var plain := GSHeldViewArms.drawn_depth(animated)
	suite._check(is_equal_approx(shrunk, 4.0) and is_equal_approx(plain, 1.0),
		"the arms on a shrunken hands frame are depth tested at the drawn gun (%s, %s)" % [shrunk, plain])
	view.free()


func _lean_checks() -> void:
	var eye := GSPlayerViewArms.new()
	suite.add_child(eye)
	var at_eye := eye._lean_kept_behind(Vector3(0.05, 0.1, -0.3), Vector3(0.2, -0.2, -0.05), Vector3(-0.2, -0.2, 0.0))
	var behind := eye._lean_kept_behind(Vector3(0.0, -0.05, -0.3), Vector3(0.2, -0.2, 0.2), Vector3(-0.2, -0.2, 0.25))
	suite._check(at_eye.is_equal_approx(Vector3(0.05, 0.0, 0.0)) and behind.is_equal_approx(Vector3(0.0, -0.05, -0.2)),
		"a lean never lifts the shoulders nor carries them in front of the eye (%s, %s)" % [at_eye, behind])
	eye.free()


func _family_checks() -> void:
	var rig := GSPlayerViewArms.new()
	GSHeldViewArms.tune(rig)
	var unset := GSHeldViewArms.TUNING.keys().filter(func(key: StringName) -> bool: return not key in rig or rig.get(key) != GSHeldViewArms.TUNING[key])
	suite._check(unset.is_empty(), "every family tuning value is a property of the arms and is written (%s)" % [unset])
	var model := FakePlacedModel.new()
	GSHeldViewArms.size_model(rig, model, 0.0, &"rifle")
	var hip := model.hands_min_distance
	GSHeldViewArms.size_model(rig, model, 1.0, &"pistol")
	var setback: float = GSHeldViewArms.REAL_HAND_SETBACK if rig.real_hands else 0.0
	suite._check(is_equal_approx(model.hands_scale, rig.held_scale) and model.hands_depth_comp == 0.0 and is_equal_approx(hip, 0.36 + setback)
		and is_equal_approx(model.hands_min_distance, 0.28 + setback),
		"a view model is sized to the arms and keeps its authored depth (%s, %s hip, %s aimed pistol)" % [model.hands_scale, hip, model.hands_min_distance])
	model.free()
	rig.free()


func _worn_arms_checks() -> void:
	var camera := Camera3D.new()
	suite.add_child(camera)
	var vm := FakeViewModel.new()
	camera.add_child(vm)
	var weapon := Node3D.new()
	vm.add_child(weapon)
	weapon.position = Vector3(0.08, -0.2, -0.4)
	var held := GSHeldViewArms.new()
	suite.add_child(held)
	held.attach(camera, vm, GSHumanoidLook.stock(3), 1.8)
	suite._check(not vm.show_arms, "the view model's own arms are turned off")
	held.present(true, 0.0, 1.0 / 30.0)
	suite._check(not held.visible, "no arms before the view model reports its hands")
	for i in 10:
		vm.hands_reached.emit(weapon, Vector3(0, -0.08, 0.1), Vector3(-0.03, -0.07, -0.1), &"rifle")
		held.present(true, 0.0, 1.0 / 30.0)
		await suite.get_tree().process_frame
	suite._check(held.visible and held.arms.describe()["held"], "shown on the reported grip")
	var body := (held.arms.arms() as GSHumanoidFigure).mesh()
	var sent: Variant = body.get_instance_shader_parameter(&"palm_from")
	var palm_from: float = sent if sent is float else 0.0
	suite._check(held.arms.real_hands and palm_from > 0.5 and palm_from < 0.8,
		"under real hands the kit's own palm, past the wrist, is not drawn (palm_from %.3f)" % palm_from)
	var cut: Variant = body.get_instance_shader_parameter(&"cut_region")
	var meant: Vector2 = held.arms._cut_region((held.arms.arms() as GSHumanoidFigure).skeleton(), body.skin)
	suite._check(cut is Vector2 and (cut as Vector2).is_equal_approx(meant),
		"the material discards the shoulder cut the mesh was cut by, not the kit's numbers (%s, %s)" % [cut, meant])
	held.present(false, 0.0, 1.0 / 30.0)
	suite._check(not held.visible and not held.arms.describe()["held"], "hidden when the game says so")
	vm.visible = false
	held.present(true, 0.0, 1.0 / 30.0)
	suite._check(not held.visible, "and while the view model is not drawn")
	held.queue_free()
	camera.queue_free()
