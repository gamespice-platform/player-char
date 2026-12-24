## The people's shared files and caches (scenes, clip libraries, materials); [GSHumanoidFigure] forwards its public statics here.
class_name GSHumanoidAssets
extends RefCounted

const CHANNEL := "player.humanoid"

## The atlas colours each body wears, by role (`tools/people_palette.gd`); the shader swaps them for
## the look's. A swatch shared by two parts is split by `tools/split_people_atlas.py`. Forearm and
## finger swatches are listed too, or they keep their painted brown beside a pale skin.
const WEARS := {
	&"matt": {"skin": ["7c4e26", "5f311e"], "hair": ["312515"], "top": ["af6c1c", "99a38b", "b5b999", "af8d68", "a0601c"], "bottom": ["4e694b", "466469", "bf7c2c"]},
	&"lis": {"skin": ["c09264", "4c3a21"], "hair": ["225385"], "top": ["bd8e30"], "bottom": ["466469", "b5b999"]},
	&"sam": {"skin": ["7c4e26"], "hair": ["4c3a21"], "top": ["504c43", "b2b2b2", "923c12"], "bottom": ["333333"]},
	&"shaun": {"skin": ["c09264", "4c3a21"], "hair": ["923c12"], "top": ["5f4009", "b5b999", "4e694b", "a58a3b", "c0c0c0", "5a4a30"], "bottom": ["466469", "5a8a5a", "b59a4b"]},
}

## The body whose file carries the clip set.
const CLIP_BODY := &"matt"
const BASE := &"base"

const SWAPS := 12
const SHADER := """
shader_type spatial;
// Two sided: the kit's meshes have pinholes along their seams that showed the background.
render_mode cull_disabled, specular_disabled;
uniform sampler2D atlas : source_color, filter_nearest, repeat_disable;
uniform vec4 from_colour[12];
uniform vec4 to_colour[12];
uniform vec4 from_linear[12];
uniform vec4 to_linear[12];
uniform int swaps = 0;
uniform float tolerance = 0.002;
uniform float flash = 0.0;

void fragment() {
	// Sampled as a StandardMaterial3D samples its albedo (source_color), so a person is lit like
	// the walls beside them. What comes back differs by renderer (the compatibility one hands back
	// the stored sRGB values), so a swap is matched in both spaces and answered in the space it
	// matched; game-zombie-zone's first version converted by hand and drew everybody near black.
	vec3 c = texture(atlas, UV).rgb;
	for (int i = 0; i < swaps; i++) {
		vec3 d = c - from_colour[i].rgb;
		if (dot(d, d) < tolerance) {
			c = to_colour[i].rgb;
			break;
		}
		vec3 e = c - from_linear[i].rgb;
		if (dot(e, e) < tolerance * 0.25) {
			c = to_linear[i].rgb;
			break;
		}
	}
	ALBEDO = c;
	ROUGHNESS = 0.85;
	EMISSION = vec3(flash * 0.35, flash * 0.05, flash * 0.03);
}
"""

## A registered body's material ([method GSHumanoidAssets.register_body]): its own texture, with cloth and
## gear (not skin) moved toward the look's top colour by [member team_tint] at the same brightness.
const TEAM_SHADER := """
shader_type spatial;
// Two sided as [constant SHADER] is: a kit body's seam pinholes show no background.
render_mode cull_disabled, specular_disabled;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float amount = 0.0;
uniform float flash = 0.0;
// Added to the mip the hardware picks (GSHumanoidAssets.atlas_mip_bias); negative is sharper.
uniform float mip_bias = 0.0;

void fragment() {
	vec3 c = texture(albedo_tex, UV, mip_bias).rgb;
	vec3 w = vec3(0.299, 0.587, 0.114);
	// Skin is warm (red over green over blue) and keeps its colour, so a face never turns team blue.
	float warm = smoothstep(0.02, 0.08, c.r - c.g) * smoothstep(0.0, 0.03, c.g - c.b);
	// A baked vertex colour overrides that guess (tan cloth reads as skin): red = how far to dye, green = keep the test.
	// Part of the texture's own chroma stays, so a dyed helmet or boot keeps its material instead of a flat repaint.
	vec3 dyed = tint.rgb * dot(c, w) / max(dot(tint.rgb, w), 0.05);
	dyed = mix(dyed, dyed * 0.55 + c * 0.45, 0.6);
	float mask = COLOR.r * (1.0 - warm * COLOR.g);
	ALBEDO = mix(c, dyed, amount * mask);
	// Near-black gear (MOLLE gaps, slots) stays black in a luminance dye, so a vest read as black and white stripes with
	// no side in it: the darkest pixels get a little of the side's colour added, and keep their fabric. The add follows the
	// pixel's own brightness (a third of it in the blackest gaps), or every gap took the same red and a vest read as a flat red
	// sheet with no folds (SWAT judge, fc-swat-gait-arms-1).
	float luma = dot(c, w);
	float dark = 1.0 - smoothstep(0.02, 0.10, luma);
	ALBEDO += tint.rgb * (0.14 * dark * mask * clamp(amount * 4.0, 0.0, 1.0) * (0.3 + 7.0 * luma));
	// A side marker (armband, helmet band, back patch) bakes vertex colour pure green (avatar_prep's dye bakes green 0, no colour
	// reads white): it takes the side's full colour, shaded by its own fabric, because a quarter-strength dye never read at distance
	// (fc-avatar-footage-parts-1). No side (amount 0) keeps the fabric, lifted to a drab cloth: the marker's own fabric is dark
	// (luma 0 to 0.14, the range the dye reads) and undyed it drew a flat black oval on the back (FC judge 2026-12-17). The drab
	// is a fixed cloth shaded by the fabric's luma, not the fabric scaled up: at the low tier's texture quality the patch samples
	// a blacker mip and a scaled-up black stayed black (FC judge, low tier, same day). It is a dark olive with the fabric's
	// weave kept (0.65 to 1.2): a 0.30 drab with a flat shade read as a white disc on the back and a cream lump on the elbow
	// in full sun (FC judge, dm_box, same day).
	float marked = smoothstep(0.3, 0.7, COLOR.g) * (1.0 - smoothstep(0.3, 0.7, COLOR.b));
	float side = clamp(amount * 4.0, 0.0, 1.0);
	ALBEDO = mix(ALBEDO, vec3(0.16, 0.155, 0.115) * clamp(0.65 + 4.0 * luma, 0.65, 1.2), marked * (1.0 - side));
	ALBEDO = mix(ALBEDO, tint.rgb * clamp(0.75 + 2.5 * luma, 0.75, 1.1), marked * side);
	ROUGHNESS = 0.8;
	// A little self-fill so full sun and shadow do not crush a helmet, face or boot to black. Skin gets more: a face sits in its
	// helmet's shadow, and at 0.12 it drew near black under the rim in 9 of 16 FC configs (FC judge 2026-12-17). Skin is a
	// redder test than `warm` (red over green by 0.06 to 0.12; FC's faces 0.10 to 0.17) on a texel not near black: tan
	// multicam passes `warm` (red over green by 0.02 to 0.075) and the baked green cannot tell them, since a body may clear it
	// on its skin as well as its cloth (FC's military).
	float skin_fill = smoothstep(0.06, 0.12, c.r - c.g) * smoothstep(0.0, 0.03, c.g - c.b) * smoothstep(0.12, 0.25, luma) * (1.0 - marked);
	EMISSION = ALBEDO * (0.12 + 0.22 * skin_fill) + vec3(flash * 0.35, flash * 0.05, flash * 0.03);
}
"""

## How far a registered body's cloth moves to its look's top colour (0 keeps its own colours, 1 dyes it).
static var team_tint := 0.35
## Camera distances (metres) past which a registered body draws its `LOD1` and then its `LOD2` mesh.
static var lod_distances := PackedFloat32Array([22.0, 45.0])
## How far a registered body's standing clips are stood up from the kit's bent knees ([method GSHumanoidClips.stand]): 0 keeps the kit's stance, 1 lifts the hips
## back to the rest height as far as the legs reach. Read when a body's clips are built.
static var registered_stand := 1.0
## Mip levels added to a registered body's atlas lookups (negative is sharper), on every team material at once through [method set_atlas_mip_bias].
## A game whose low texture quality blurs the whole viewport (positive `Viewport.texture_mipmap_bias`) cancels it here: a body atlas packs parts in small tiles,
## and two mips coarser the face, eyes and collar sample their neighbours (pale face, white eye band, pink collar V).
static var atlas_mip_bias := 0.0

static var _scenes: Dictionary = {}
static var _team_shader: Shader = null
static var _albedos: Dictionary = {}
static var _means: Dictionary = {}
static var _libraries: Dictionary = {}
static var _materials: Dictionary = {}
static var _shader: Shader = null
static var _atlas: Texture2D = null
# Running prepare_libraries builds: [task id, what it writes, the _generation it was started in].
static var _tasks: Array = []
static var _generation := 0
static var _later: Array[StringName] = []
static var _queued: Dictionary = {}


## The directory the people's files are in, found from this script so a pack mounted under
## another root still finds them.
static func directory() -> String:
	var here: String = (GSHumanoidAssets as Script).resource_path
	return here.get_base_dir().get_base_dir().path_join("people")


## Every file a figure may load, for a preloader or a pack manifest.
static func content_paths() -> PackedStringArray:
	var out := PackedStringArray()
	for id in GSHumanoidLook.BODIES:
		out.append(body_path(id))
	out.append(directory().path_join("atlas_people.png"))
	out.append(real_clips_path())
	return out


## The clips baked from the Universal Animation Library ([method GSHumanoidClips.adopt]); a
## figure without the file plays the made ones.
static func real_clips_path() -> String:
	return directory().path_join("people_ual.res")


static func body_path(id: StringName) -> String:
	if GSHumanoidLook.registered.has(id):
		return GSHumanoidLook.registered[id]
	return directory().path_join("people_%s.glb" % id)


## Adds a body beside the stock four: a glb on the kit's rig (bone names and rest directions, as `tools/avatar_prep/kit_rig.py` writes), meshes named `LOD0`..`LOD2`, its own texture on one material.
## The path is the game's (often outside the project, never in this addon); an empty one forgets the body. False and an error for a missing file or a stock id; nothing is registered then.
static func register_body(id: StringName, path: String) -> bool:
	if path == "":
		var _gone := GSHumanoidLook.registered.erase(id)
		return true
	if GSHumanoidLook.BODIES.has(id) or not (ResourceLoader.exists(path) or FileAccess.file_exists(path)):
		GSLog.error(CHANNEL, "body not registered: stock id or no file", {"id": String(id), "path": path})
		return false
	GSHumanoidLook.registered[id] = path
	return true


## A registered body's meshes by detail, nearest first ([member lod_distances]); empty for a stock body.
static func detail_meshes(model: Node) -> Array[Mesh]:
	var out: Array[Mesh] = []
	for i in 3:
		var found := model.find_child("LOD%d" % i, true, false) as MeshInstance3D
		if found == null or found.mesh == null:
			break
		out.append(found.mesh)
	return out


static func scene(path: String) -> PackedScene:
	if not _scenes.has(path):
		_scenes[path] = load_model(path)
	return _scenes[path]


## The first body that can be drawn: [param id] when its model loads, else the stock [constant GSHumanoidLook.BODIES] in order, then any registered one. [code]&""[/code] when none loads (the figure then draws a capsule).
## A model counts only with a skeleton and a mesh, so a file that loads but holds no person is skipped too.
static func available_body(id: StringName) -> StringName:
	var order: Array[StringName] = [id]
	order.append_array(GSHumanoidLook.BODIES)
	for registered_id: StringName in GSHumanoidLook.registered:
		order.append(registered_id)
	for candidate in order:
		if not GSHumanoidLook.is_body(candidate):
			continue
		var packed := scene(body_path(candidate))
		if packed == null:
			continue
		var probe := packed.instantiate()
		var usable := probe != null and probe.find_children("*", "Skeleton3D", true, false).size() > 0 \
			and probe.find_children("*", "MeshInstance3D", true, false).size() > 0
		if probe != null:
			probe.free()
		if usable:
			return candidate
	return &""


## A model by path, imported or not: [code]load()[/code] when the project has imported it, and
## otherwise the source file read at run time through [GLTFDocument], packed as a scene.
## The fallback matters: a stale import cache has the [code].glb[/code] but no imported scene.
static func load_model(path: String) -> PackedScene:
	if ResourceLoader.exists(path):
		var imported := load(path) as PackedScene
		if imported != null:
			return imported
	if not FileAccess.file_exists(path):
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_file(path, state)
	var root := doc.generate_scene(state, 30.0, false, true) if err == OK else null
	if root == null:
		GSLog.error(CHANNEL, "model is neither imported nor readable", {"path": path, "error": error_string(err)})
		return null
	var packed := PackedScene.new()
	var packed_err := packed.pack(root)
	root.free()
	if packed_err != OK:
		return null
	# A registered body outside the project is never imported, and that is expected.
	if path.begins_with("res://"):
		GSLog.warn(CHANNEL, "model was never imported; read from the source file instead (run the project's import once)", {"path": path})
	return packed


## A texture by path, imported or not; the image fallback is [method load_model]'s reasoning.
static func load_texture(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		var imported := load(path) as Texture2D
		if imported != null:
			return imported
	if not FileAccess.file_exists(path):
		return null
	# From the bytes rather than Image.load_from_file, which prints an export warning for any
	# res:// path even where, as here, there is nothing to export.
	var image := Image.new()
	if image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) != OK:
		return null
	return ImageTexture.create_from_image(image)


## The clip set for [param id]'s body, retargeted by [method GSHumanoidClips.retarget] once per body and shared. Mirrored first (the kit is left-handed; [constant HAND_BONE]), then the made
## clips, then the real ones from [method real_clips_path] over the ones they replace. Takes what a [method prepare_libraries] build finished; one still running is not waited for (the
## set is built here as well), since a worker can need a main-thread step that a wait would block.
static func library_for(id: StringName, skeleton: Skeleton3D) -> AnimationLibrary:
	var _done := _settle()
	if not _libraries.has(BASE):
		_build(_inputs({CLIP_BODY: scene(body_path(CLIP_BODY))}), _libraries, _libraries)
	if id == CLIP_BODY or skeleton == null:
		return _libraries[BASE]
	if not _libraries.has(id):
		_libraries[id] = GSHumanoidClips.retarget(_libraries[BASE], _libraries[&"rests"], skeleton, _stand_of(id))
	return _libraries[id]


## Starts building the shared clip set and [param bodies]' retargets of it (each on its own model's
## skeleton) off the frame: on a worker thread where there are threads, else one per
## [method poll_libraries] call. The shared set alone is well over 100 ms in one frame.
static func prepare_libraries(bodies: Array[StringName] = []) -> void:
	var _done := _settle()
	if _tasks.any(func(t: Array) -> bool: return t[2] == _generation):
		_later.append_array(bodies)
		return
	var scenes := {}
	if not _libraries.has(BASE):
		scenes[CLIP_BODY] = scene(body_path(CLIP_BODY))
	for id in bodies:
		if id != CLIP_BODY and not _libraries.has(id):
			scenes[id] = scene(body_path(id))
	if scenes.is_empty():
		return
	if not GSPlatform.has_threads():
		_queued.merge(scenes)
		return
	# The worker reads only what is passed and writes only its own dictionary, read here once it is done.
	# Models are instanced here, not there: a mesh instance made off the main thread waits for the main thread.
	var out := {}
	var task := WorkerThreadPool.add_task(_build.bind(_inputs(scenes), out, _libraries.duplicate()), false, "GSHumanoidAssets clips")
	_tasks.append([task, out, _generation])


## Moves a [method prepare_libraries] build on. True when there is nothing left to wait for; false while
## the worker runs, and false after building the next clip set where there are no threads.
static func poll_libraries() -> bool:
	if not _settle():
		return false
	if not _later.is_empty():
		var bodies: Array[StringName] = _later.duplicate()
		_later.clear()
		prepare_libraries(bodies)
		return _tasks.is_empty() and _queued.is_empty()
	while not _queued.is_empty():
		var id: StringName = _queued.keys().front()
		var one := {id: _queued[id]}
		var _e := _queued.erase(id)
		if not _libraries.has(BASE if id == CLIP_BODY else id):
			_build(_inputs(one), _libraries, _libraries)
			return false
	return true


## Takes in every finished build (of this cache generation; an older one's is dropped). True when none is left running.
static func _settle() -> bool:
	var running: Array = []
	for t: Array in _tasks:
		if not WorkerThreadPool.is_task_completed(t[0]):
			running.append(t)
			continue
		var _w := WorkerThreadPool.wait_for_task_completion(t[0])
		if t[2] != _generation:
			continue
		var out: Dictionary = t[1]
		for key: StringName in out:
			if not _libraries.has(key):
				_libraries[key] = out[key]
	_tasks = running
	return running.is_empty()


## How far [param id]'s clips are stood up: [member registered_stand] for a registered body, none for the kit's own people, who are drawn to its stance.
static func _stand_of(id: StringName) -> float:
	return registered_stand if GSHumanoidLook.registered.has(id) else 0.0


## What [method _build] needs of each of [param scenes] (body id to model), read on the main thread:
## a bare copy of its skeleton (names, parents, rests; no mesh, so nothing on a server) and, for the clip
## body, its clips.
static func _inputs(scenes: Dictionary) -> Dictionary:
	var out := {}
	for id: StringName in scenes:
		var model: PackedScene = scenes[id]
		var probe := model.instantiate() if model != null else null
		var found: Array = probe.find_children("*", "Skeleton3D", true, false) if probe != null else []
		var bones: Skeleton3D = null
		if not found.is_empty():
			var from := found.front() as Skeleton3D
			bones = Skeleton3D.new()
			for i in from.get_bone_count():
				var _i := bones.add_bone(from.get_bone_name(i))
			for i in from.get_bone_count():
				bones.set_bone_parent(i, from.get_bone_parent(i))
				bones.set_bone_rest(i, from.get_bone_rest(i))
		out[id] = [bones, GSHumanoidClips.clips_of(probe) if id == CLIP_BODY else null, _stand_of(id)]
		if probe != null:
			probe.free()
	return out


## Builds each of [param inputs] (from [method _inputs]) into [param out]: the clip body's as the shared
## set, its rests and sit height; any other's as its retarget of the shared set in [param out] or [param from].
## Thread-safe for a worker: it touches no node in a tree and no server, and writes nothing shared.
static func _build(inputs: Dictionary, out: Dictionary, from: Dictionary) -> void:
	for id: StringName in inputs:
		var skeleton: Skeleton3D = inputs[id][0]
		if id == CLIP_BODY:
			var library := GSHumanoidClips.mirror(GSHumanoidClips.library_from(inputs[id][1]))
			out[BASE] = GSHumanoidClips.synthesise(library, skeleton)
			var real_path := real_clips_path()
			var real: AnimationLibrary = load(real_path) as AnimationLibrary if ResourceLoader.exists(real_path) else null
			var _adopted := GSHumanoidClips.adopt(library, real, skeleton)
			out[&"rests"] = GSHumanoidClips.rests_of(skeleton)
			out[&"sit_height"] = GSHumanoidClips.sit_height(library, skeleton)
		elif skeleton != null:
			var base: AnimationLibrary = out.get(BASE, from.get(BASE))
			out[id] = GSHumanoidClips.retarget(base, out.get(&"rests", from.get(&"rests", {})), skeleton, inputs[id][2])
		if skeleton != null:
			skeleton.free()


## One material per look: people with the same colours share it.
static func material_for(p_look: GSHumanoidLook) -> ShaderMaterial:
	if GSHumanoidLook.registered.has(p_look.body):
		return _team_material(p_look)
	var key := p_look.key()
	if _materials.has(key):
		return _materials[key]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	if _atlas == null:
		var path := directory().path_join("atlas_people.png")
		_atlas = load_texture(path)

	var wears: Dictionary = WEARS.get(p_look.body, {})
	var colours := {"skin": p_look.skin, "hair": p_look.hair, "top": p_look.top, "bottom": p_look.bottom}
	# vec4, not vec3: a vec3 array is padded on the GPU and a PackedVector3Array set into one is
	# read skewed.
	var from := PackedVector4Array()
	var to := PackedVector4Array()
	var from_lin := PackedVector4Array()
	var to_lin := PackedVector4Array()
	for role: String in ["skin", "hair", "top", "bottom"]:
		for hex: String in wears.get(role, []):
			if from.size() >= SWAPS:
				break
			var a := Color(hex)
			var b: Color = colours[role]
			from.append(Vector4(a.r, a.g, a.b, 1.0))
			to.append(Vector4(b.r, b.g, b.b, 1.0))
			var al := a.srgb_to_linear()
			var bl := b.srgb_to_linear()
			from_lin.append(Vector4(al.r, al.g, al.b, 1.0))
			to_lin.append(Vector4(bl.r, bl.g, bl.b, 1.0))
	var used := from.size()
	while from.size() < SWAPS:
		from.append(Vector4(-9.0, -9.0, -9.0, 0.0))
		to.append(Vector4.ZERO)
		from_lin.append(Vector4(-9.0, -9.0, -9.0, 0.0))
		to_lin.append(Vector4.ZERO)

	var material := ShaderMaterial.new()
	material.shader = _shader
	material.set_shader_parameter(&"atlas", _atlas)
	material.set_shader_parameter(&"from_colour", from)
	material.set_shader_parameter(&"to_colour", to)
	material.set_shader_parameter(&"from_linear", from_lin)
	material.set_shader_parameter(&"to_linear", to_lin)
	material.set_shader_parameter(&"swaps", used)
	_materials[key] = material
	return material


# Keyed by body and top only: a registered body has no swatches for skin, hair or bottom.
static func _team_material(p_look: GSHumanoidLook) -> ShaderMaterial:
	var key := "%s|%s|%s" % [p_look.body, p_look.top.to_html(false), team_tint]
	if _materials.has(key):
		return _materials[key]
	if _team_shader == null:
		_team_shader = Shader.new()
		_team_shader.code = TEAM_SHADER
	var material := ShaderMaterial.new()
	material.shader = _team_shader
	material.set_shader_parameter(&"albedo_tex", _albedo_of(p_look.body))
	material.set_shader_parameter(&"tint", p_look.top)
	material.set_shader_parameter(&"amount", team_tint)
	material.set_shader_parameter(&"mip_bias", atlas_mip_bias)
	_materials[key] = material
	return material


## Sets [member atlas_mip_bias] and pushes it to every registered body's material already made (one per look, shared).
static func set_atlas_mip_bias(p_bias: float) -> void:
	atlas_mip_bias = p_bias
	for material in _materials.values():
		if material is ShaderMaterial and (material as ShaderMaterial).shader == _team_shader and _team_shader != null:
			(material as ShaderMaterial).set_shader_parameter(&"mip_bias", p_bias)


# The texture the body's glb painted its first mesh with.
static func _albedo_of(id: StringName) -> Texture2D:
	if _albedos.has(id):
		return _albedos[id]
	var model := scene(body_path(id))
	var probe := model.instantiate() if model != null else null
	var found: Array = probe.find_children("*", "MeshInstance3D", true, false) if probe != null else []
	var texture: Texture2D = null
	if not found.is_empty():
		var mesh := (found.front() as MeshInstance3D).mesh
		var base := mesh.surface_get_material(0) as BaseMaterial3D if mesh != null and mesh.get_surface_count() > 0 else null
		texture = base.albedo_texture if base != null else null
	if probe != null:
		probe.free()
	if texture == null:
		GSLog.error(CHANNEL, "registered body has no albedo texture", {"id": String(id)})
	_albedos[id] = texture
	return texture


## The flat colour that stands for [param p_look]'s body at the waist (the own-view hip cap): a registered body's texture
## averaged and dyed as [constant TEAM_SHADER] dyes it, else the look's top. The cap was the plain top while a textured body
## drew camo around it, so looking down showed a white disc ringed by belt pouches (fc-footage-fix-models).
static func waist_colour(p_look: GSHumanoidLook) -> Color:
	if p_look == null:
		return Color.WHITE
	if not GSHumanoidLook.registered.has(p_look.body):
		return p_look.top
	if not _means.has(p_look.body):
		_means[p_look.body] = _mean_of(_albedo_of(p_look.body))
	var mean: Variant = _means[p_look.body]
	return dyed(mean, p_look.top, team_tint) if mean is Color else p_look.top


## [param base] dyed toward [param tint] by [param amount], the team shader's cloth dye on one colour.
static func dyed(base: Color, tint: Color, amount: float) -> Color:
	var w := Vector3(0.299, 0.587, 0.114)
	var c := Vector3(base.r, base.g, base.b)
	var t := Vector3(tint.r, tint.g, tint.b)
	var d := t * c.dot(w) / maxf(t.dot(w), 0.05)
	d = d.lerp(d * 0.55 + c * 0.45, 0.6)
	var out := c.lerp(d, clampf(amount, 0.0, 1.0))
	return Color(out.x, out.y, out.z)


# The texture's average colour, or null where there is no image (a headless dummy renderer).
static func _mean_of(texture: Texture2D) -> Variant:
	var image := texture.get_image() if texture != null else null
	if image == null or image.is_empty():
		return null
	image = image.duplicate() as Image
	if image.is_compressed() and image.decompress() != OK:
		return null
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(1, 1, Image.INTERPOLATE_BILINEAR if image.get_width() <= 2 else Image.INTERPOLATE_LANCZOS)
	return image.get_pixel(0, 0)


## How many distinct materials the looks drawn so far made: a crowd's draw-state cost.
static func material_count() -> int:
	return _materials.size()


## Drops every shared scene, library, material, shader and atlas so a process can exit without leaking them.
## A build still running is not waited for; its result is dropped, and [method poll_libraries] says when it is gone.
static func clear_cache() -> void:
	var _done := _settle()
	_generation += 1
	_later.clear()
	_queued.clear()
	_scenes.clear()
	_libraries.clear()
	_materials.clear()
	_albedos.clear()
	_means.clear()
	_team_shader = null
	_shader = null
	_atlas = null


## The seated hip height of the shared clip set (0 until a library was built).
static func sit_height() -> float:
	return _libraries.get(&"sit_height", 0.0)
