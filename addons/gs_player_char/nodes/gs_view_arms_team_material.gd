extends RefCounted

## The first-person arms' material for a registered body (a game's own, [method GSHumanoidAssets.register_body]), split out of
## [GSViewArmsMaterial]. By path: no global name for a helper.
##
## The arms are the worn body's own mesh and painted texture, so they match the body the player wears. The crowd's team shader alone
## would not do: it culls back faces (a cut sleeve is an open tube, seen from inside at the screen edge) and has no view uniforms, so the
## arms would not take [member GSPlayerViewArms.draw_depth] or [method GSPlayerViewArms.lens] while the hands do, and come apart from them.
## Nor does the crowd's texture hold up a quarter of the screen away: one texel of skin across a forearm drew a flat orange tube (FC's
## real_match judge, 2026-12-02), so the arms add [GSViewArmsMaterial]'s close-up detail over it ([constant DETAIL]).

## The view uniforms and vertex function, as [GSViewArmsMaterial]'s detail shader has them.
const VIEW := """
instance uniform float draw_depth = 1.0;
instance uniform vec3 draw_eye = vec3(0.0);
instance uniform float draw_lens = 1.0;
// GSPlayerViewArms: how many times larger than the body's own the sleeve is drawn (the lens, the held scale and the forearm
// stretch); the atlas patch is tiled that much finer, so its print reads at the body's size and not three times it.
instance uniform float draw_print = 1.0;
// The rest position GSPlayerViewArms writes in CUSTOM0: the detail follows the arm, so it does not swim.
varying vec3 rest;
varying float rest_w;
// GSPlayerViewArms: as in GSViewArmsMaterial. While real hands draw, the kit's palm (|rest.x| past palm_from) is not drawn; the
// shoulder cut (|x| below .x, y above .y) is dropped per pixel as the mesh drops it. Hand vertices (w >= 1.5) are never cut.
instance uniform float palm_from = 0.0;
instance uniform vec2 cut_region = vec2(0.30, 0.78);
// GSPlayerViewArms.long_sleeves: the arm's painted skin (not the hands) drawn as a sleeve of this colour; alpha 0 keeps the skin.
// Colours, so the sleeve draws the colour named as the body's sRGB atlas draws its own: read raw, 5e5238 drew a pale
// desert tan beside a body whose cloth is that colour (FC judge 2026-12-17, the sleeve tan next to a green body in 16 of 16).
uniform vec4 sleeve_colour : source_color = vec4(0.0);
// The sleeve's camouflage tones (light patch, brown patch, near black), woodland unless set_sleeve_camo names others for the sleeve colour.
uniform vec3 camo_light : source_color = vec3(0.46, 0.40, 0.26);
uniform vec3 camo_brown : source_color = vec3(0.17, 0.12, 0.07);
uniform vec3 camo_dark : source_color = vec3(0.04, 0.05, 0.03);
// A patch of the body's own atlas (x, y, width, height in UV; width 0: none) the sleeve is cut from instead of the drawn camo, and
// the metres that patch covers on the body: the drawn blotches never matched a digital or multicam print (FC judge 2026-12-17,
// "sleeve camo does not match the body" in 16 of 16 configs), the body's own cloth does by construction.
uniform vec4 sleeve_patch = vec4(0.0);
uniform vec2 sleeve_patch_size = vec2(0.25, 0.25);

float gs_hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float gs_noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(gs_hash(i), gs_hash(i + vec3(1, 0, 0)), f.x), mix(gs_hash(i + vec3(0, 1, 0)), gs_hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(gs_hash(i + vec3(0, 0, 1)), gs_hash(i + vec3(1, 0, 1)), f.x), mix(gs_hash(i + vec3(0, 1, 1)), gs_hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	rest = CUSTOM0.xyz;
	rest_w = CUSTOM0.w;
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (distance(INV_VIEW_MATRIX[3].xyz, draw_eye) < 0.01) {
		v.xy *= draw_lens;
		v.xyz *= draw_depth;
	}
	POSITION = PROJECTION_MATRIX * v;
}

"""

## Appended to the crowd's fragment (its `warm` skin test, ALBEDO and EMISSION are set): skin gets blotches, pores, a soft
## sheen and light through it, as [GSViewArmsMaterial]'s kit skin does; cloth and gear get soft folds; both darken where the arm
## turns away from the eye, so it reads as a round limb instead of a flat cut-out.
const DETAIL := """
	float blotch = gs_noise(rest * 28.0);
	float pores = gs_noise(rest * 160.0) * (1.0 - smoothstep(0.25, 0.5, length(fwidth(rest)) * 160.0 / 6.2832));
	vec3 skin = ALBEDO * mix(vec3(1.0), vec3(1.07, 0.92, 0.88), blotch * 0.55) * (1.0 - 0.09 * pores);
	float fold = gs_noise(vec3(rest.x * 14.0, rest.y * 5.0, rest.z * 14.0));
	vec3 cloth = ALBEDO * (0.82 + 0.3 * fold);
	// Long sleeves over a bare-armed body: its skin to the wrist is cloth in the sleeve colour, a seam and weave on it, so
	// the view is not a flat wide orange forearm (FC FFA judge 2026-12-02). Hand vertices (w >= 1.5) keep their skin.
	// All of it, not only the skin: a body whose arm is painted cloth (dyed in the side's colour) kept a flat orange support
	// forearm beside a sleeved firing one (FC shotgun judge). The fold is soft and the weave faint: stronger, the streaks
	// along the arm read as wood grain.
	if (sleeve_colour.a > 0.0 && rest_w < 1.5) {
		float weave = 0.5 + 0.5 * sin(rest.x * 900.0 + rest.z * 900.0) * sin(rest.y * 1200.0 - rest.z * 900.0);
		float seam = smoothstep(0.42, 0.5, abs(fract(rest.x * 38.0) - 0.5));
		cloth = sleeve_colour.rgb * (0.92 + 0.12 * fold) * (0.97 + 0.05 * weave) * (1.0 - 0.15 * seam);
		// Camouflage fatigue: blotches of a darker and a lighter tone, a few centimetres across, so the sleeve reads as patterned
		// cloth and not one flat tone (FC judge, marksman/sniper first person).
		// High-contrast patches a few centimetres across, several on every forearm: a hand or more across, one patch covered
		// a whole drawn forearm and it read as a flat olive tube again (FC judge 2026-12-07, marksman/sniper support arm).
		// Fixed tones (woodland's khaki, brown and near black, or a body's own from set_sleeve_camo), drawn as named: tones
		// multiplied off the sleeve's own colour washed out to one olive under a warm sun (FC 2026-12-07, the support forearm
		// still flat), and scaled by the sleeve's brightness they no longer matched the body's patches.
		// About 1.6 times finer than the first cut (44/34/68): at the eye a forearm patch read as one large blob (FC judge
		// 2026-12-17, first-person sleeve camo too large); still a few patches per forearm, never a fine noise.
		float camo_a = gs_noise(rest * 70.0 + 3.0);
		float camo_b = gs_noise(rest * 54.0 + 11.0);
		float camo_c = gs_noise(rest * 108.0 + 23.0);
		cloth = mix(cloth, camo_light, smoothstep(0.48, 0.52, camo_b));
		cloth = mix(cloth, camo_brown, smoothstep(0.50, 0.54, camo_a));
		cloth = mix(cloth, camo_dark, smoothstep(0.60, 0.64, camo_c));
		if (sleeve_patch.z > 0.0) {
			// Mirrored tiles along the arm (x) and round it, projected twice (round = z on the top and bottom faces, y on the
			// sides) and blended by the face's rest-space normal: one round coordinate of y + z stood still where the sleeve's
			// surface runs along (1, -1), and the print smeared into long streaks there (FC judge 2026-12-18, "stretched camo
			// UVs" on the military sleeve). Dyed as the crowd dyes the body's cloth by the body's own mask, so the sleeve takes the
			// same share of the side's colour as the body's arm.
			vec3 face = abs(normalize(cross(dFdx(rest), dFdy(rest)) + vec3(0.0, 1e-6, 0.0)));
			float top = face.y * face.y / max(face.y * face.y + face.z * face.z, 1e-4);
			// Tiled finer by draw_print: drawn at the view's magnification, a tile cut to the body's own size read three
			// times as large as the body's print (FC judge 2026-12-18, all 16 configs).
			vec2 tile = sleeve_patch_size / max(draw_print, 0.05);
			vec2 at_top = abs(fract(vec2(rest.x, rest.z) / tile * 0.5) * 2.0 - 1.0);
			vec2 at_side = abs(fract(vec2(rest.x, rest.y) / tile * 0.5 + 0.37) * 2.0 - 1.0);
			vec3 cloth_print = mix(texture(albedo_tex, sleeve_patch.xy + at_side * sleeve_patch.zw, mip_bias).rgb,
					texture(albedo_tex, sleeve_patch.xy + at_top * sleeve_patch.zw, mip_bias).rgb, smoothstep(0.3, 0.7, top));
			vec3 lw = vec3(0.299, 0.587, 0.114);
			vec3 print_dyed = tint.rgb * dot(cloth_print, lw) / max(dot(tint.rgb, lw), 0.05);
			print_dyed = mix(print_dyed, print_dyed * 0.55 + cloth_print * 0.45, 0.6);
			// Dyed by the body's own cloth mask (COLOR.r, kept by GSPlayerViewArmsMesh): at the full amount the military
			// sleeve took the whole side colour, maroon over a green body in team modes (FC judge 2026-12-18).
			cloth = mix(cloth_print, print_dyed, amount * clamp(COLOR.r, 0.0, 1.0)) * (0.94 + 0.1 * fold) * (1.0 - 0.12 * seam);
		}
		// The cuff: a fitted forearm's vertex colour (g = 0, a = the way from elbow to wrist, GSPlayerViewArmsMesh): a hem
		// line, then a darker ribbed band, so the sleeve ends in a cuff at the glove (the white of a bare mesh means none).
		if (COLOR.g < 0.5) {
			float cuff = smoothstep(0.505, 0.515, COLOR.a);
			float ribs = 0.5 + 0.5 * sin(COLOR.a * 420.0);
			float hem = 1.0 - smoothstep(0.0, 0.004, abs(COLOR.a - 0.508));
			cloth = mix(cloth, cloth * (0.45 + 0.35 * ribs) * vec3(0.9, 0.92, 0.95), cuff);
			cloth *= 1.0 - 0.6 * hem;
		}
		warm = 0.0;
	}
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	// The inside of a cut sleeve (the near plane, the shoulder cut) is lit flat toward the eye and unrimmed: a solid
	// cross-section, not a hollow lit tube (FC sniper judge: hollow cut end looking down).
	if (!FRONT_FACING) {
		NORMAL = vec3(0.0, 0.0, 1.0);
		rim = 0.0;
	}
	ALBEDO = mix(cloth, skin, warm) * (1.0 - 0.4 * rim);
	EMISSION = ALBEDO * 0.08 + vec3(flash * 0.35, flash * 0.05, flash * 0.03);
	ROUGHNESS = mix(0.9, 0.5, warm);
	SPECULAR = mix(0.15, 0.35, warm);
	BACKLIGHT = ALBEDO * 0.3 * warm;
"""

const _COPIED: Array[StringName] = [&"albedo_tex", &"tint", &"amount"]

static var _shader: Shader
## Per crowd material id: the crowd's is one per body and team colour already. The crowd material is held, so its id is not reused.
static var _materials: Dictionary[int, ShaderMaterial] = {}
static var _crowds: Dictionary[int, ShaderMaterial] = {}
## Sleeved materials per crowd material id and sleeve colour (the crowd material is held in [member _crowds] too).
static var _sleeved: Dictionary[String, ShaderMaterial] = {}
static var _camo: Dictionary[String, PackedColorArray] = {}
static var _patch: Dictionary[String, Array] = {}


## The view material for [param look] (a registered body's): the crowd's colours and texture, both faces, with the view uniforms.
## [param sleeve] (alpha 0: none) draws the arms' painted skin as a sleeve of that colour.
static func for_look(look: GSHumanoidLook, sleeve: Color = Color(0, 0, 0, 0)) -> ShaderMaterial:
	var plain := _plain(look)
	if sleeve.a <= 0.0:
		return plain
	var key := "%d|%s" % [GSHumanoidAssets.material_for(look).get_instance_id(), sleeve.to_html(false)]  # perf-lint: allow string_build once per build
	if not _sleeved.has(key):
		var material := plain.duplicate() as ShaderMaterial  # perf-lint: allow alloc once per look and sleeve, cached
		material.set_shader_parameter(&"sleeve_colour", sleeve)
		if _camo.has(sleeve.to_html(false)):
			var tones: PackedColorArray = _camo[sleeve.to_html(false)]
			# As Colors: a source_color uniform converts a Color from sRGB, a Vector3 is taken as linear and drew a 605c41
			# patch a pale a5a088 (FC judge 2026-12-17, "pale tan/white blob camo" sleeves).
			material.set_shader_parameter(&"camo_light", Color(tones[0], 1.0))
			material.set_shader_parameter(&"camo_brown", Color(tones[1], 1.0))
			material.set_shader_parameter(&"camo_dark", Color(tones[2], 1.0))
		if _patch.has(sleeve.to_html(false)):
			var patch: Array = _patch[sleeve.to_html(false)]
			var rect: Rect2 = patch[0]
			material.set_shader_parameter(&"sleeve_patch", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y))
			material.set_shader_parameter(&"sleeve_patch_size", patch[1])
		_sleeved[key] = material
	return _sleeved[key]


static func _plain(look: GSHumanoidLook) -> ShaderMaterial:
	var crowd := GSHumanoidAssets.material_for(look)
	var key := crowd.get_instance_id()
	if _crowds.get(key) == crowd:
		return _materials[key]
	if _shader == null:
		_shader = Shader.new()
		_shader.code = shader_code()
	var material := ShaderMaterial.new()
	material.shader = _shader
	for uniform in _COPIED:
		material.set_shader_parameter(uniform, crowd.get_shader_parameter(uniform))
	_materials[key] = material
	_crowds[key] = crowd
	return material


## Names the camouflage tones (light patch, brown patch, near black) a registered body's sleeve of [param sleeve] colour is drawn in, instead of woodland:
## a tan body's arms match its multicam. Call before the arms are built; the tones are the patches' own colours (the light and brown ones are scaled by the sleeve's brightness).
static func set_sleeve_camo(sleeve: Color, light: Color, brown: Color, dark: Color) -> void:
	_camo[sleeve.to_html(false)] = PackedColorArray([light, brown, dark])
	_sleeved.clear()


## Cuts a registered body's sleeve of [param sleeve] colour from its own atlas: [param rect] (UV) holds a plain run of the body's cloth print,
## covering [param metres] on the body (in its mesh's own units, the arms' rest space), tiled mirrored along and round the arm and dyed as the body is. Over [method set_sleeve_camo]'s drawn tones.
## A zero-width [param rect] drops it. Call before the arms are built.
static func set_sleeve_patch(sleeve: Color, rect: Rect2, metres: Vector2) -> void:
	if rect.size.x <= 0.0:
		_patch.erase(sleeve.to_html(false))
	else:
		_patch[sleeve.to_html(false)] = [rect, metres]
	_sleeved.clear()


static func clear_cache() -> void:
	_materials.clear()
	_crowds.clear()
	_sleeved.clear()
	_shader = null


## Dropped at the top of the fragment: the shoulder cut and, under real hands, the kit's palm.
const CUTS := """
	if (rest_w < 1.5 && ((abs(rest.x) < cut_region.x && rest.y > cut_region.y) || (palm_from > 0.0 && abs(rest.x) > palm_from))) {
		discard;
	}
"""


## The crowd's team shader with both faces drawn, specular light (skin's sheen), the view uniforms and vertex function before its
## fragment and [constant DETAIL] at its end.
static func shader_code() -> String:
	var code := GSHumanoidAssets.TEAM_SHADER.replace("cull_back", "cull_disabled").replace(", specular_disabled", "")
	var at := code.find("void fragment()")
	var open := code.find("{", at) + 1
	var end := code.rfind("}")
	return code.substr(0, at) + VIEW + code.substr(at, open - at) + CUTS + code.substr(open, end - open) + DETAIL + code.substr(end)
