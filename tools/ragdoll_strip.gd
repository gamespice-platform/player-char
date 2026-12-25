extends SceneTree

## A death filmed from the side, the top lines as it falls now and the rest as it fell before API level 169 (a stiff trunk,
## joints past their cones, held still for the first step). A sheet per reaction in out/ragdoll_<reaction>.png, a cell every EVERY rendered frames. Rendered, so not headless: tools/ragdoll_strip_shot.sh

const REACTIONS: Array[StringName] = [&"limp", &"crumple", &"headshot_launch", &"face_plant"]
const CELL := Vector2i(300, 240)
const CELLS := 24
const EVERY := 6
const ACROSS := 8
## Lines of cells each version takes.
const LINES := 3
const RUN_SPEED := 5.0

var _world: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = CELL * 2
	_world = Node3D.new()
	root.add_child(_world)
	_stage()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://out"))
	for reaction in REACTIONS:
		var sheet := Image.create(CELL.x * ACROSS, CELL.y * 2 * LINES, false, Image.FORMAT_RGB8)
		for row in 2:
			await _film(reaction, row == 0, sheet, row)
		sheet.save_png(ProjectSettings.globalize_path("res://out/ragdoll_%s.png" % reaction))
		print("RAGDOLL ", reaction)
	quit(0)


func _film(reaction: StringName, now: bool, sheet: Image, row: int) -> void:
	GSPlayerRagdoll.waist = now
	GSPlayerRagdoll.cone_brake = now
	GSPlayerRagdoll.seeded = now
	var yard := GSPlayerRagdolls.new()
	_world.add_child(yard)
	var person := GSHumanoidFigure.new()
	var holder := Node3D.new()
	_world.add_child(holder)
	holder.add_child(person)
	person.build(GSHumanoidLook.stock(5), 1.8)
	for i in 24:
		person.animate(RUN_SPEED, 1.0 / 60.0)
	var death := GSPlayerDeath.new()
	death.reaction = reaction
	death.roll_seed = 99
	death.direction = Vector3(0, 0, 1)
	death.damage = 60.0
	var body := yard.spawn(person, death, person.global_basis.z * -RUN_SPEED * 0.6)
	person.visible = false
	for i in CELLS:
		await RenderingServer.frame_post_draw
		var shot := root.get_texture().get_image()
		shot.convert(Image.FORMAT_RGB8)
		shot.resize(CELL.x, CELL.y, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(shot, Rect2i(Vector2i.ZERO, CELL), Vector2i(CELL.x * (i % ACROSS), CELL.y * (row * LINES + i / ACROSS)))
		for f in EVERY:
			await process_frame
	print("RAGDOLL ", reaction, " now=", now, " ", body.describe() if body != null else "no body")
	yard.queue_free()
	holder.queue_free()
	person.queue_free()
	await process_frame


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
	var mesh := MeshInstance3D.new()
	mesh.mesh = PlaneMesh.new()
	(mesh.mesh as PlaneMesh).size = Vector2(20, 20)
	floor_body.add_child(mesh)
	_world.add_child(floor_body)
	var camera := Camera3D.new()
	_world.add_child(camera)
	camera.fov = 36
	camera.look_at_from_position(Vector3(5.2, 1.6, -0.7), Vector3(0, 0.6, -0.7))
