extends SceneTree

## The dash, launch and wall jump poses from the side, for `--write-movie`: the left figure without
## [method GSHumanoidFigure.play_move], the right one with it. Run through tools/move_strip_shot.sh. `MOVE_VIEW=front` looks
## along the travel axis (sideways dash and wall jump).

const PHASES := [
	[&"dash", 1.0, Vector3(0, 0, -9.0), 0.4],
	[&"dash_right", 1.0, Vector3(9.0, 0, 0), 0.4],
	[&"launch", 1.2, Vector3(0, 8.0, -6.0), 0.8],
	[&"wall_jump", 1.2, Vector3(5.0, 4.0, -3.0), 0.8],
]
const LEAD := 0.3

var _figs: Array[GSHumanoidFigure] = []
var _t := 0.0
var _phase := 0
var _played := false


func _initialize() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.62, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	root.add_child(sun)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(20, 20)
	floor_mesh.mesh = plane
	root.add_child(floor_mesh)
	var front := OS.get_environment("MOVE_VIEW") == "front"
	for i in 2:
		var fig := GSHumanoidFigure.new()
		root.add_child(fig)
		fig.build(GSHumanoidLook.stock(3), 1.8)
		fig.set_hold(GSHumanoidFigure.Hold.GUN)
		fig.carry.set_class(&"rifle")
		var off := 1.3 * (1.0 if i == 0 else -1.0)
		fig.position = Vector3(-off, 0, 0) if front else Vector3(0, 0, off)
		_figs.append(fig)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	cam.fov = 40.0
	cam.look_at_from_position(Vector3(0, 1.2, 6.0) if front else Vector3(6.0, 1.2, 0.0), Vector3(0, 1.05, 0))


func _process(delta: float) -> bool:
	_t += delta
	var p: Array = PHASES[_phase]
	if _t >= float(p[1]):
		_t -= float(p[1])
		_phase += 1
		_played = false
		if _phase == PHASES.size():
			quit(0)
			return false
		p = PHASES[_phase]
	var moving := _t >= LEAD and _t < LEAD + float(p[3])
	var v: Vector3 = p[2]
	if not moving:
		v = Vector3.ZERO
	var rise := 0.0
	if v.y > 0.0:
		rise = sin((_t - LEAD) / float(p[3]) * PI) * 0.6
		v.y *= 1.0 - (_t - LEAD) / float(p[3]) * 2.0
	for i in 2:
		var fig := _figs[i]
		fig.position.y = rise
		fig.set_motion({"on_floor": rise <= 0.0, "alive": true, "velocity": v, "vertical": v.y, "aim": 0.0})
		if i == 1 and moving and not _played:
			_played = fig.play_move(&"dash" if p[0] == &"dash_right" else p[0])
		fig.animate(Vector2(v.x, v.z).length(), delta)
	return false
