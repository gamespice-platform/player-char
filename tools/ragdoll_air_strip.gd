extends SceneTree

## Bodies killed off the ground or thrown by a launch, filmed as they fall now (top lines) and as they fell before (bottom), a sheet per
## case in out/air_<case>.png; and a body with an arm broken off. The camera follows the trunk. Prints each fall's joint and trunk turn,
## the figures behind "stiff": rendered, so not headless: tools/ragdoll_air_strip_shot.sh

const CELL := Vector2i(300, 260)
const CELLS := 20
const EVERY := 4
const ACROSS := 10
const LINES := 2
## Name, reaction, exaggerated, metres up, velocity, limb broken off.
const CASES: Array[Array] = [
	["running", &"limp", false, 0.0, Vector3(0, 0, -5), false],
	["jump", &"limp", false, 1.1, Vector3(0, 1.5, -6), false],
	["drop", &"limp", false, 0.6, Vector3.ZERO, false],
	["headshot_launch", &"headshot_launch", true, 0.0, Vector3(0, 0, -2), false],
	["power_launch", &"power_launch", true, 0.0, Vector3(0, 0, -2), false],
	["air_plant", &"face_plant", false, 1.1, Vector3(0, 1, -5), false],
	["lost_limb", &"limp", false, 0.0, Vector3.ZERO, true],
]

var _world: Node3D
var _camera: Camera3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = CELL * 2
	# One physics step a drawn frame at most: a slow readback slows the fall instead of skipping some of it.
	Engine.max_physics_steps_per_frame = 1
	_world = Node3D.new()
	root.add_child(_world)
	_stage()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	for case in CASES:
		var sheet := Image.create(CELL.x * ACROSS, CELL.y * 2 * LINES, false, Image.FORMAT_RGB8)
		for row in 2:
			await _film(case, row == 0, sheet, row)
		sheet.save_png(ProjectSettings.globalize_path("res://out/air_%s.png" % case[0]))
	quit(0)


func _film(case: Array, now: bool, sheet: Image, row: int) -> void:
	GSPlayerRagdoll.air_loose = now
	var person := GSHumanoidFigure.new()
	_world.add_child(person)
	person.build(GSHumanoidLook.stock(5), 1.8)
	person.global_position = Vector3(0, case[3], 0)
	for i in 24:
		person.animate((case[4] as Vector3).length(), 1.0 / 60.0)
	var broke: Node = null
	if case[5]:
		var how := GSPlayerBreakRules.new()
		how.mode = GSPlayerBreakRules.Mode.LIMBS
		how.limbs = 1
		how.collision_mask = 1
		broke = GSPlayerBodyBreak.break_apart(person, _world, how, person.global_position, Vector3(0, 0, 1), 5, true, true)
	var death := GSPlayerDeath.new()
	death.reaction = case[1]
	death.roll_seed = 99
	death.direction = Vector3(0, 0, 1)
	death.damage = 60.0
	death.headshot = case[1] == &"headshot_launch"
	var rules := GSPlayerRagdollRules.new()
	rules.collision_mask = 1
	rules.exaggerate = case[2]
	var body := GSPlayerRagdoll.build(person, _world, rules, GSPlayerDeathReactions.stock().find(case[1]), death, case[4])
	var before: Array[Basis] = []
	var bent := 0.0
	var turned := 0.0
	var steps := 0
	var gap := 0.0
	for i in CELLS:
		_follow(body)
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * (i % ACROSS), CELL.y * (row * LINES + i / ACROSS)))
		for f in EVERY:
			await physics_frame
			await process_frame
			_follow(body)
			var parts := body.part_nodes()
			var now_at: Array[Basis] = []
			for part in parts:
				now_at.append(part.global_basis.orthonormalized())
			if before.size() == now_at.size() and not body.landed:
				steps += 1
				turned += before[0].get_rotation_quaternion().angle_to(now_at[0].get_rotation_quaternion())
				for p in range(1, parts.size()):
					var was := (before[0].inverse() * before[p]).get_rotation_quaternion()
					bent += was.angle_to((now_at[0].inverse() * now_at[p]).get_rotation_quaternion()) / (parts.size() - 1)
			before = now_at
			gap = maxf(gap, _widest(body))
	var air := maxf(steps / 60.0, 0.01)
	print("RAGDOLL %s now=%s parts=%d until_landing=%.2fs trunk=%.2f rad/s joints=%.2f rad/s widest_joint=%.3fm %s" % [
		case[0], now, body.part_count(), air, turned / air, bent / air, gap, body.describe()])
	body.queue_free()
	if broke != null:
		broke.queue_free()
	person.queue_free()
	await process_frame


## The widest any joint stands open, metres.
func _widest(body: GSPlayerRagdoll) -> float:
	var widest := 0.0
	for part in body._parts:
		if part.joint == null or part.pivot == Vector3.INF:
			continue
		var a := part.joint.get_node(part.joint.node_a) as Node3D
		if not part.joint.has_meta(&"ends"):
			part.joint.set_meta(&"ends", [a.global_transform.affine_inverse() * part.joint.global_position, part.body.global_transform.affine_inverse() * part.joint.global_position])
		var ends: Array = part.joint.get_meta(&"ends")
		widest = maxf(widest, (a.global_transform * (ends[0] as Vector3)).distance_to(part.body.global_transform * (ends[1] as Vector3)))
	return widest


func _follow(body: GSPlayerRagdoll) -> void:
	var at := body.centre()
	_camera.look_at_from_position(Vector3(5.2, maxf(at.y, 0.4) + 0.8, at.z), Vector3(at.x, maxf(at.y, 0.6), at.z))


func _stage() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.35, 0.4, 0.45)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	_world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.shadow_enabled = true
	_world.add_child(sun)
	var floor_body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(shape)
	_world.add_child(floor_body)
	# Stripes a metre apart, so a slide or a flight shows under a camera that follows.
	for i in 40:
		var mesh := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(20, 1)
		mesh.mesh = plane
		mesh.position.z = i - 20
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color(0.5, 0.5, 0.48) if i % 2 == 0 else Color(0.62, 0.62, 0.6)
		mesh.material_override = paint
		_world.add_child(mesh)
	_camera = Camera3D.new()
	_world.add_child(_camera)
	_camera.fov = 34
