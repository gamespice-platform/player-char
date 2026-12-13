extends SceneTree

## Whether the first-person gloves read as gloves at the size they are drawn: a sidearm held in the player's view at 1280x720,
## the hands measured on the frame, exit 1 when they fail. Needs a renderer (a GPU box, or xvfb):
##   xvfb-run -a godot --path . --script tools/view_hand_glove_check.gd -- [--out=res://screenshots] [--glove=7a6449]
## Two numbers, both on the glove pixels only (the frame with the hands minus the frame without them):
##   detail: the RMS of luminance minus its 7 px box blur, over the mean luminance. Below MIN_DETAIL the glove is a flat
##     paddle: its knit and dots are finer than a pixel and the shader fades them to the flat colour (weapon-polish-loop r10).
##   thumb: the pixels that change when the firing hand's thumb is folded away, as a share of that hand, and how far they change.
##     Below MIN_THUMB_SHARE or MIN_THUMB_STEP the thumb is lost against the grip or the palm behind it.
## Writes glove_check.png (the frame, and the glove crop four times larger) for a person to look at.

const SIZE := Vector2i(1280, 720)
## The share of mean luminance the glove's local detail must reach.
const MIN_DETAIL := 0.07
## The thumb's share of the firing hand's pixels, and the mean luminance step (0..1) where it is. The level-90 glove measured
## detail 0.045 and thumb step 0.087 (a flat paddle, the thumb one tone with the grip); level 91 measures 0.082 and 0.113.
const MIN_THUMB_SHARE := 0.06
const MIN_THUMB_STEP := 0.1
## A pixel counts as changed past this luminance step.
const CHANGED := 0.02
const BLUR := 3

var _out := "res://screenshots"
var _glove := Color("7a6449")


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--glove="):
			_glove = Color(arg.trim_prefix("--glove="))
	_run.call_deferred()


func _run() -> void:
	var sub := SubViewport.new()
	var arms := await _stage(sub)
	var hands := arms.hands()
	if hands.size() != 2 or not hands[0].visible:
		print("GLOVE FAIL no real firing hand drawn ", arms.describe())
		quit(1)
		return
	var full := await _frame(sub)
	for hand in hands:
		hand.mesh_instance().visible = false
	var bare := await _frame(sub)
	hands[1].mesh_instance().visible = true
	var support := await _frame(sub)
	hands[0].mesh_instance().visible = true
	var skeleton := hands[0].mesh_instance().get_parent() as Skeleton3D
	for j in 3:
		skeleton.set_bone_pose_scale(skeleton.find_bone("thumb%d" % (j + 1)), Vector3.ONE * 0.001)
	var thumbless := await _frame(sub)
	_verdict(full, bare, support, thumbless)


## A lit world in [param sub], the arms holding a pistol stand-in one-handed, settled for 20 frames.
func _stage(sub: SubViewport) -> GSPlayerViewArms:
	sub.size = SIZE
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.own_world_3d = true
	sub.msaa_3d = Viewport.MSAA_4X
	root.add_child(sub)
	var world := Node3D.new()
	sub.add_child(world)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("5a6068")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	world.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 35, 0)
	world.add_child(sun)
	var pivot := Node3D.new()
	world.add_child(pivot)
	var cam := Camera3D.new()
	cam.fov = 70
	cam.current = true
	cam.rotation_degrees.x = -5.0
	pivot.add_child(cam)
	var arms := GSPlayerViewArms.new()
	arms.real_hands = true
	arms.long_sleeves = true
	arms.glove_colour = _glove
	pivot.add_child(arms)
	arms.build(GSHumanoidLook.stock(7), 1.8)
	var weapon := Node3D.new()
	cam.add_child(weapon)
	var held_at := Vector3(0.0, -0.17, -0.42)
	weapon.position = held_at
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("2a2a2a")
	for part: Array in [[Vector3(0.035, 0.035, 0.2), Vector3(0, 0, -0.04)], [Vector3(0.03, 0.11, 0.045), Vector3(0, -0.06, 0.04)]]:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		m.mesh = box
		m.position = part[1]
		m.material_override = wm
		weapon.add_child(m)
	var grip := GSViewGrip.one_hand(weapon, Vector3(0.0, -0.07, 0.045))
	grip.kind = &"pistol"
	arms.set_held(grip)
	for _i in 20:
		arms.tick(0.0, 1.0 / 30.0)
		weapon.position = held_at + arms.sway()
		await process_frame
	return arms


## Masks from the four frames, the measures, the shots, and the exit code.
func _verdict(full: Image, bare: Image, support: Image, thumbless: Image) -> void:
	var lum := _lum(full)
	var glove := _changed(lum, _lum(bare))
	# The firing hand is what the full frame has over the support-only one.
	var firing := _changed(lum, _lum(support))
	var thumb := _changed(lum, _lum(thumbless))
	var detail := _detail(lum, glove)
	var firing_px := _count(firing)
	var thumb_px := _count(thumb)
	var thumb_share := float(thumb_px) / maxf(1.0, float(firing_px))
	var thumb_step := _mean_step(lum, _lum(thumbless), thumb)
	var bounds := _bounds(glove)
	print("GLOVE px=", _count(glove), " firing_px=", firing_px, " box=", bounds.size, " detail=", snappedf(detail, 0.001),
			" thumb_share=", snappedf(thumb_share, 0.001), " thumb_step=", snappedf(thumb_step, 0.001))
	_save(full, bounds)
	var fails: PackedStringArray = []
	if firing_px < 400:
		fails.append("firing hand %d px (under 400: not drawn at a judged size)" % firing_px)
	if detail < MIN_DETAIL:
		fails.append("glove detail %.3f < %.3f (a flat paddle)" % [detail, MIN_DETAIL])
	if thumb_share < MIN_THUMB_SHARE:
		fails.append("thumb share %.3f < %.3f (no thumb on the frame)" % [thumb_share, MIN_THUMB_SHARE])
	if thumb_step < MIN_THUMB_STEP:
		fails.append("thumb step %.3f < %.3f (the thumb melts into what is behind it)" % [thumb_step, MIN_THUMB_STEP])
	if fails.is_empty():
		print("GLOVE PASS")
		quit(0)
	else:
		print("GLOVE FAIL ", "; ".join(fails))
		quit(1)


func _frame(sub: SubViewport) -> Image:
	for _i in 2:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := sub.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	return img


func _lum(img: Image) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(SIZE.x * SIZE.y)
	for y in SIZE.y:
		for x in SIZE.x:
			var c := img.get_pixel(x, y)
			out[y * SIZE.x + x] = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	return out


func _changed(a: PackedFloat32Array, b: PackedFloat32Array) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(a.size())
	for i in a.size():
		out[i] = 1 if absf(a[i] - b[i]) > CHANGED else 0
	return out


func _count(mask: PackedByteArray) -> int:
	var n := 0
	for v in mask:
		n += v
	return n


func _mean_step(a: PackedFloat32Array, b: PackedFloat32Array, mask: PackedByteArray) -> float:
	var sum := 0.0
	var n := 0
	for i in mask.size():
		if mask[i] == 1:
			sum += absf(a[i] - b[i])
			n += 1
	return sum / maxf(1.0, float(n))


## RMS of luminance minus its box blur over the glove pixels whose whole window is glove (no silhouette edge), over the mean.
func _detail(lum: PackedFloat32Array, mask: PackedByteArray) -> float:
	var sq := 0.0
	var total := 0.0
	var n := 0
	for y in range(BLUR, SIZE.y - BLUR):
		for x in range(BLUR, SIZE.x - BLUR):
			if mask[y * SIZE.x + x] == 0:
				continue
			var s := 0.0
			var inside := true
			for dy in range(-BLUR, BLUR + 1):
				for dx in range(-BLUR, BLUR + 1):
					var i := (y + dy) * SIZE.x + x + dx
					if mask[i] == 0:
						inside = false
						break
					s += lum[i]
				if not inside:
					break
			if not inside:
				continue
			var here := lum[y * SIZE.x + x]
			var d := here - s / float((2 * BLUR + 1) * (2 * BLUR + 1))
			sq += d * d
			total += here
			n += 1
	if n == 0:
		return 0.0
	return sqrt(sq / n) / maxf(0.001, total / n)


func _bounds(mask: PackedByteArray) -> Rect2i:
	var lo := SIZE
	var hi := Vector2i(-1, -1)
	for y in SIZE.y:
		for x in SIZE.x:
			if mask[y * SIZE.x + x] == 1:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	if hi.x < 0:
		return Rect2i()
	return Rect2i(lo, hi - lo + Vector2i.ONE)


func _save(full: Image, box: Rect2i) -> void:
	var path := ProjectSettings.globalize_path("%s/glove_check.png" % _out)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	print("SHOT ", path, " ", full.save_png(path))
	if box.size.x <= 0:
		return
	var crop := full.get_region(box.grow(8).intersection(Rect2i(Vector2i.ZERO, SIZE)))
	crop.resize(crop.get_width() * 4, crop.get_height() * 4, Image.INTERPOLATE_NEAREST)
	var crop_path := path.get_basename() + "_crop.png"
	print("SHOT ", crop_path, " ", crop.save_png(crop_path))
