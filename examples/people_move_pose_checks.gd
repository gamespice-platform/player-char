extends RefCounted
## The suite's move poses ([method GSHumanoidFigure.play_move], API 135): a dash, a launch and a wall jump each pose the legs
## and chest toward the travel, against the same figure without the call, ease out to nothing, and are dropped when downed.

const DT := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	await _stow()
	if not ClassDB.class_exists(&"GSSimMove"):
		return
	suite._section("move poses: dash, launch and wall jump drawn, eased out, dropped when downed")
	var dash: Dictionary = await _run(&"dash", Vector3(0, 0, -9.0), true)
	suite._check(float(dash["stride"]) > 0.5 and float(dash["lean"]) > 8.0,
		"dash: the feet are %.2f m apart along the travel and the chest tips %.1f deg into it" % [dash["stride"], dash["lean"]])
	var side: Dictionary = await _run(&"dash", Vector3(9.0, 0, 0), true)
	suite._check(float(side["stride"]) > 0.5 and float(side["lean"]) > 8.0,
		"dash to the right: feet %.2f m apart sideways, chest tipped %.1f deg right" % [side["stride"], side["lean"]])
	var launch: Dictionary = await _run(&"launch", Vector3(0, 8.0, -6.0), false)
	suite._check(float(launch["back"]) > 0.1 and float(launch["lean"]) < -4.0,
		"launch: the ankles trail %.2f m behind the plain jump's, chest %.1f deg back" % [launch["back"], launch["lean"]])
	var jump: Dictionary = await _run(&"wall_jump", Vector3(6.0, 4.0, -2.0), false)
	suite._check(float(jump["stride"]) > 0.4 and float(jump["lean"]) > 7.0,
		"wall jump: the pushing foot is %.2f m behind the other, chest tipped %.1f deg away from the wall" % [jump["stride"], jump["lean"]])
	for got: Dictionary in [dash, side, launch, jump]:
		suite._check(float(got["left"]) == 0.0 and float(got["after"]) < 0.03 and float(got["step"]) < 0.3,
			"%s: eased out (weight %.2f, feet %.3f m off the plain figure's), largest foot step %.2f m a frame" % [got["kind"], got["left"], got["after"], got["step"]])
	var g := _figure()
	g.set_motion({"downed": true, "velocity": Vector3.ZERO})
	var _started := g.play_move(&"dash")
	g.animate(0.0, DT)
	suite._check(g.move_pose.weight == 0.0 and not g.play_move(&"moonwalk"), "a downed body takes no move pose, and an unknown name is refused")
	g.queue_free()
	await suite.get_tree().process_frame


## An emote puts a held gun on the back (GSSimTraverse.sling, API 215) and gives it back after; `emote_stows_gun` off keeps it.
func _stow() -> void:
	if not GSHumanoidFigure._can_sling:
		return
	suite._section("emotes: the held gun goes on the back, and back to the hands")
	var g := _figure()
	await _frames(g, 40)
	var held := _mount_back(g)
	var _played := g.play_action(&"wave", true)
	await _frames(g, 40)
	var stowed := _mount_back(g)
	suite._check(g.carry.weight < 0.05 and stowed - held > 0.3,
		"an emote: carry %.2f, the gun %.2f m further back" % [g.carry.weight, stowed - held])
	var arm := g._skeleton.find_bone("UpperArm.R")
	var level := await _upper_arm(g, arm, 0.0)
	var up := await _upper_arm(g, arm, 0.9)
	suite._check(level.angle_to(up) < 0.1, "looking up through an emote leaves the arm to it (%.2f rad)" % level.angle_to(up))
	g.aim(0.0)
	g.stop_action()
	await _frames(g, 40)
	suite._check(g.carry.weight > 0.95 and absf(_mount_back(g) - held) < 0.1,
		"after it: carry %.2f, the gun %.2f m from where it was held" % [g.carry.weight, absf(_mount_back(g) - held)])
	g.emote_stows_gun = false
	_played = g.play_action(&"wave", true)
	await _frames(g, 40)
	suite._check(g.carry.weight > 0.95, "emote_stows_gun off: the gun stays in the hands (carry %.2f)" % g.carry.weight)
	g.queue_free()
	await suite.get_tree().process_frame


## The upper arm in the chest one second into the wave, looking [param pitch] up.
func _upper_arm(g: GSHumanoidFigure, arm: int, pitch: float) -> Quaternion:
	g.aim(pitch)
	g._overlay_time = 1.0
	g.set_motion({"on_floor": true, "velocity": Vector3.ZERO})
	g.animate(0.0, DT)
	await suite.get_tree().process_frame
	return g._skeleton.get_bone_pose_rotation(arm)


func _frames(g: GSHumanoidFigure, count: int) -> void:
	for i in count:
		g.set_motion({"on_floor": true, "velocity": Vector3.ZERO})
		g.animate(0.0, DT)
		await suite.get_tree().process_frame


## How far behind the figure (it faces -Z) the hand mount is.
func _mount_back(g: GSHumanoidFigure) -> float:
	return (g.global_transform.affine_inverse() * g.attachment(&"hand").global_position).z


func _figure() -> GSHumanoidFigure:
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	g.set_hold(GSHumanoidFigure.Hold.GUN)
	return g


func _point(g: GSHumanoidFigure, bone: String) -> Vector3:
	var sk := g.skeleton()
	return sk.global_transform * GSHumanoidIk.global_pose(sk, sk.find_bone(bone)).origin


## Plays [param kind] on one figure beside a second without it, over a second of [param velocity].
func _run(kind: StringName, velocity: Vector3, floored: bool) -> Dictionary:
	var g := _figure()
	var plain := _figure()
	var along := Vector3(velocity.x, 0, velocity.z).normalized()
	var out := {"kind": kind, "stride": 0.0, "lean": 0.0, "back": 0.0, "after": 0.0, "step": 0.0, "left": 0.0}
	var last := Vector3.ZERO
	for i in 90:
		var motion := {"on_floor": floored or i < 20, "velocity": velocity if i >= 20 else Vector3.ZERO,
			"vertical": velocity.y if i >= 20 else 0.0}
		for f: GSHumanoidFigure in [g, plain]:
			f.set_motion(motion.duplicate())
		if i == 20:
			var _started := g.play_move(kind)
		for f: GSHumanoidFigure in [g, plain]:
			f.animate(Vector2(velocity.x, velocity.z).length() if i >= 20 else 0.0, DT)
		await suite.get_tree().process_frame
		var foot := _point(g, "Foot.L")
		if i > 20:
			out["step"] = maxf(float(out["step"]), foot.distance_to(last))
		last = foot
		if i == 32:  # 0.2 s in: fully drawn.
			var right := _point(g, "Foot.R")
			out["stride"] = absf((foot - right).dot(along))
			var chest := _point(g, "Head") - _point(g, "Torso")
			var was := _point(plain, "Head") - _point(plain, "Torso")
			out["lean"] = rad_to_deg(atan2(chest.dot(along), chest.y) - atan2(was.dot(along), was.y))
			out["back"] = (_point(plain, "Foot.L") + _point(plain, "Foot.R") - foot - right).dot(along) * 0.5
	out["left"] = g.move_pose.weight
	out["after"] = _point(g, "Foot.L").distance_to(_point(plain, "Foot.L"))
	g.queue_free()
	plain.queue_free()
	await suite.get_tree().process_frame
	return out
