extends RefCounted

## Level 131's side steps ([GSHumanoidSideStep]): a registered body's strides made again to each side, chosen past [constant GSHumanoidSideStep.ENTER] of
## travel, the hips giving back what the feet turn. Reports through the suite's `_section` and `_check`.

const ID := &"side_step_body"
const PATH := "user://people_side_step_body.glb"
const DT := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


## One ankle's track in skeleton space over [param clip], as [widest z span, the x it moves for one z].
func _swing(figure: GSHumanoidFigure, clip: StringName, leg: Array) -> Vector2:
	var sk := figure.skeleton()
	var animation: Animation = figure._anim.get_animation(clip)
	var lo := Vector3(0.0, 0.0, INF)
	var hi := Vector3(0.0, 0.0, -INF)
	for time: float in GSHumanoidStand.key_times(animation):
		var g := GSHumanoidStand._globals(GSHumanoidStand._locals(animation, time, sk), sk)
		var ankle: Vector3 = (g[leg[1]] as Transform3D) * (leg[2] as Vector3)
		lo = ankle if ankle.z < lo.z else lo
		hi = ankle if ankle.z > hi.z else hi
	return Vector2(hi.z - lo.z, (hi.x - lo.x) / maxf(hi.z - lo.z, 0.001))


func _travel(figure: GSHumanoidFigure, velocity: Vector3, seconds: float) -> void:
	for i in roundi(seconds / DT):
		figure.set_motion({"velocity": velocity, "on_floor": true, "grounded": true})
		figure.animate(velocity.length(), DT)


func run() -> void:
	suite._section("a registered body side steps")
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	file.store_buffer(FileAccess.get_file_as_bytes(GSHumanoidFigure.body_path(&"matt")))
	file.close()
	var _r := GSHumanoidAssets.register_body(ID, PATH)
	var look := GSHumanoidLook.stock(0)
	look.body = ID
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(look, 1.8)
	var stock := GSHumanoidFigure.new()
	suite.add_child(stock)
	stock.build(GSHumanoidLook.stock(0), 1.8)
	await suite.get_tree().process_frame
	var made := true
	for clip: StringName in GSHumanoidSideStep.BASE:
		if g._anim.has_animation(GSHumanoidSideStep.BASE[clip]):
			made = made and g._anim.has_animation(clip) and g._anim.get_animation(clip).loop_mode == Animation.LOOP_LINEAR
	suite._check(made, "every stride has both side steps, looping")
	suite._check(not stock._anim.has_animation(&"left_run"), "the kit's own people keep their clips")
	var leg: Array = GSHumanoidStand.leg_bones(g.skeleton())[0]
	var run := _swing(g, GSHumanoidClips.RUN, leg)
	var left := _swing(g, &"left_run", leg)
	var right := _swing(g, &"right_run", leg)
	suite._check(left.y - run.y > 0.6 and right.y - run.y < -0.6, "the feet swing across, to the left and to the right (%.2f, %.2f, %.2f)" % [left.y, run.y, right.y])

	_travel(g, Vector3(-4.5, 0.0, 0.0), 1.0)
	var hips := rad_to_deg(absf(g.legs.twist))
	suite._check(GSHumanoidSideStep.BASE.has(g.clip) and hips < 40.0, "a strafe side steps, hips %.0f degrees off the chest (%s)" % [hips, g.clip])
	suite._check(absf(g.legs.twist + g.legs.side_yaw - g.legs.travel) < 0.001, "hips and feet together make the travel")
	var first := g.clip
	_travel(g, Vector3(4.5, 0.0, 0.0), 1.0)
	suite._check(GSHumanoidSideStep.BASE.has(g.clip) and g.clip != first and GSHumanoidSideStep.base(g.clip) == GSHumanoidSideStep.base(first),
		"and the other way with the other side's clip (%s)" % g.clip)
	_travel(g, Vector3(0.0, 0.0, -4.5), 1.0)
	suite._check(GSHumanoidSideStep.base(g.clip) == g.clip and is_zero_approx(g.legs.side_yaw) and absf(g.legs.twist) < 0.01,
		"forward again is the plain stride, the hips square (%s)" % g.clip)
	g.queue_free()
	stock.queue_free()
	var _u := GSHumanoidAssets.register_body(ID, "")
	DirAccess.remove_absolute(PATH)
