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
uniform vec3 camo_brown : source_color = vec3(0.20, 0.15, 0.09);
uniform vec3 camo_dark : source_color = vec3(0.06, 0.07, 0.045);
// The sleeve cloth's value in the view, times its named tones (linear light): drawn as named, a woodland sleeve (six tenths of it
// brown and near-black patches) averaged 0.05 and read as near-black smears under a real map's light (FC judge vb5b 2026-12-18).
uniform float sleeve_value = SLEEVE_VALUE_DEFAULT;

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

// GS_CAMO_CODE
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
	// The cloth's height for the bump below: 0 off the sleeve.
	float h = 0.0;
	float cloth_rough = 0.9;
	// Long sleeves over a bare-armed body: its skin to the wrist is cloth in the sleeve colour, a seam and weave on it, so
	// the view is not a flat wide orange forearm (FC FFA judge 2026-12-02). Hand vertices (w >= 1.5) keep their skin.
	// All of it, not only the skin: a body whose arm is painted cloth (dyed in the side's colour) kept a flat orange support
	// forearm beside a sleeved firing one (FC shotgun judge).
	if (sleeve_colour.a > 0.0 && rest_w < 1.5) {
		float fw = length(fwidth(rest));
		// A twill weave about 7 mm across and a finer fibre noise, faded before they alias: the sleeve's detail at the gloves'
		// density (FC judge rm14: a flat sleeve drawn coarser than the gloves beside it).
		float weave = mix(0.5, 0.5 + 0.5 * sin(rest.x * 900.0 + rest.z * 900.0) * sin(rest.y * 1200.0 - rest.z * 900.0),
			1.0 - smoothstep(0.25, 0.5, fw * 1200.0 / 6.2832));
		float fibre = mix(0.5, gs_noise(rest * 700.0), 1.0 - smoothstep(0.25, 0.5, fw * 700.0));
		float seam = smoothstep(0.42, 0.5, abs(fract(rest.x * 38.0) - 0.5));
		// Folds: soft swells a few centimetres across and crease lines across the arm, their valleys shaded and their ridges
		// caught by the light (the bump), so the sleeve is cloth on a bent arm, not a painted tube (rm14: no fold detail).
		float crease = pow(1.0 - abs(gs_noise(vec3(rest.x * 26.0, rest.y * 7.0 + 5.0, rest.z * 7.0)) * 2.0 - 1.0), 4.0);
		// Woodland camouflage, several patches across every forearm with soft but defined edges (gs_camo): hard 3-blob
		// patches read as crude blobs on a near-black tube (FC judge rm14).
		vec3 camo = gs_camo(rest, fw);
		cloth = mix(sleeve_colour.rgb, camo_light, camo.x);
		cloth = mix(cloth, camo_brown, camo.y);
		cloth = mix(cloth, camo_dark, camo.z);
		cloth *= (0.8 + 0.3 * fold) * (1.0 - 0.3 * crease) * (0.93 + 0.12 * weave) * (0.96 + 0.08 * fibre) * (1.0 - 0.15 * seam);
		h = fold * 0.0025 - crease * 0.0012 + weave * 0.00018 + fibre * 0.00006 - seam * 0.0003;
		cloth_rough = 0.8 + 0.12 * weave + 0.06 * crease;
		// The cuff: a fitted forearm's vertex colour (g = 0, a = the way from elbow to wrist, GSPlayerViewArmsMesh): a hem
		// line, then a darker ribbed band, so the sleeve ends in a cuff at the glove (the white of a bare mesh means none).
		if (COLOR.g < 0.5) {
			float cuff = smoothstep(0.505, 0.515, COLOR.a);
			float ribs = mix(0.5, 0.5 + 0.5 * sin(COLOR.a * 420.0), 1.0 - smoothstep(0.7, 2.0, fwidth(COLOR.a * 420.0)));
			float hem = 1.0 - smoothstep(0.0, 0.004, abs(COLOR.a - 0.508));
			cloth = mix(cloth, cloth * (0.45 + 0.35 * ribs) * vec3(0.9, 0.92, 0.95), cuff);
			cloth *= 1.0 - 0.6 * hem;
			h += cuff * ribs * 0.0012;
		}
		cloth *= sleeve_value;
		warm = 0.0;
	}
	// Bump from the screen-space slope of h, as GSViewArmsMaterial's kit sleeve has it (no tangents needed): the weave, folds
	// and creases shade with the light.
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	vec3 r1 = cross(dpdy, NORMAL);
	vec3 r2 = cross(NORMAL, dpdx);
	float det = dot(dpdx, r1);
	NORMAL = normalize(abs(det) * NORMAL - sign(det) * (dFdx(h) * r1 + dFdy(h) * r2));
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	// The inside of a cut sleeve (the near plane, the shoulder cut) is lit flat toward the eye and unrimmed: a solid
	// cross-section, not a hollow lit tube (FC sniper judge: hollow cut end looking down).
	if (!FRONT_FACING) {
		NORMAL = vec3(0.0, 0.0, 1.0);
		rim = 0.0;
	}
	ALBEDO = mix(cloth, skin, warm) * (1.0 - 0.4 * rim);
	EMISSION = ALBEDO * 0.08 + vec3(flash * 0.35, flash * 0.05, flash * 0.03);
	ROUGHNESS = mix(cloth_rough, 0.5, warm);
	SPECULAR = mix(0.15, 0.35, warm);
	BACKLIGHT = ALBEDO * 0.3 * warm;
"""

## Patches of the sleeve's camouflage per metre of rest position (the noise lattice's): about 3 cm patches, six or more along a
## forearm ([method camo_at]). Three plain noise fields cut hard drew crude, large blobs (FC judge rm14).
const CAMO_SCALE := 55.0
## The sleeve cloth's default `sleeve_value`: its tones drawn this many times brighter (linear) in the view.
const SLEEVE_VALUE := 1.8
## How far the patches' outline is pushed about (in lattice cells), so the edges are organic, not round noise blobs.
const CAMO_WARP := 0.9
## The edge's soft band in noise units, widened by a pixel's footprint: soft but defined, never a stair-stepped hard edge.
const CAMO_EDGE := 0.012
## The three tones' thresholds (light, brown, dark) on their noise fields: [method camo_at] and the shader use the same.
const CAMO_CUTS: Array[float] = [0.5, 0.53, 0.58]

## The camouflage weights (light, brown, dark) at a rest position: two-octave, domain-warped noise per tone.
const CAMO := """
vec3 gs_camo(vec3 p, float fw) {
	vec3 q = p * {scale};
	q += (vec3(gs_noise(q * 0.6 + 5.0), gs_noise(q * 0.6 + 17.0), gs_noise(q * 0.6 + 29.0)) - 0.5) * {warp};
	float light = 0.7 * gs_noise(q + 11.0) + 0.3 * gs_noise(q * 2.7 + 53.0);
	float brown = 0.7 * gs_noise(q * 1.2 + 3.0) + 0.3 * gs_noise(q * 3.1 + 41.0);
	float dark = 0.7 * gs_noise(q * 1.6 + 23.0) + 0.3 * gs_noise(q * 3.7 + 67.0);
	float soft = {edge} + fw * {scale} * 0.6;
	return vec3(smoothstep({light} - soft, {light} + soft, light), smoothstep({brown} - soft, {brown} + soft, brown),
		smoothstep({dark} - soft, {dark} + soft, dark));
}
"""


## [constant CAMO] with its numbers; needs gs_noise above it.
static func camo_code() -> String:
	return CAMO.format({scale = "%.3f" % CAMO_SCALE, warp = "%.3f" % CAMO_WARP, edge = "%.4f" % CAMO_EDGE,
		light = "%.3f" % CAMO_CUTS[0], brown = "%.3f" % CAMO_CUTS[1], dark = "%.3f" % CAMO_CUTS[2]})


## Which tone the sleeve draws at rest position [param p] (0 the sleeve's own, 1 light, 2 brown, 3 dark, the last laid wins),
## as gs_camo does at a sharp pixel: the shader's hash and noise in GDScript, for a check that counts the patches.
static func camo_at(p: Vector3) -> int:
	var q := p * CAMO_SCALE
	q += (Vector3(_noise(q * 0.6 + Vector3.ONE * 5.0), _noise(q * 0.6 + Vector3.ONE * 17.0), _noise(q * 0.6 + Vector3.ONE * 29.0)) - Vector3.ONE * 0.5) * CAMO_WARP
	var fields: Array[float] = [0.7 * _noise(q + Vector3.ONE * 11.0) + 0.3 * _noise(q * 2.7 + Vector3.ONE * 53.0),
		0.7 * _noise(q * 1.2 + Vector3.ONE * 3.0) + 0.3 * _noise(q * 3.1 + Vector3.ONE * 41.0),
		0.7 * _noise(q * 1.6 + Vector3.ONE * 23.0) + 0.3 * _noise(q * 3.7 + Vector3.ONE * 67.0)]
	var tone := 0
	for i in 3:
		if fields[i] > CAMO_CUTS[i]:
			tone = i + 1
	return tone


static func _hash(p: Vector3) -> float:
	var f := (p * 0.3183099 + Vector3.ONE * 0.1)
	f = Vector3(fposmod(f.x, 1.0), fposmod(f.y, 1.0), fposmod(f.z, 1.0)) * 17.0
	return fposmod(f.x * f.y * f.z * (f.x + f.y + f.z), 1.0)


static func _noise(x: Vector3) -> float:
	var i := x.floor()
	var f := x - i
	f = f * f * (Vector3.ONE * 3.0 - f * 2.0)
	var a := lerpf(lerpf(_hash(i), _hash(i + Vector3(1, 0, 0)), f.x), lerpf(_hash(i + Vector3(0, 1, 0)), _hash(i + Vector3(1, 1, 0)), f.x), f.y)
	var b := lerpf(lerpf(_hash(i + Vector3(0, 0, 1)), _hash(i + Vector3(1, 0, 1)), f.x), lerpf(_hash(i + Vector3(0, 1, 1)), _hash(i + Vector3(1, 1, 1)), f.x), f.y)
	return lerpf(a, b, f.z)


const _COPIED: Array[StringName] = [&"albedo_tex", &"tint", &"amount"]

static var _shader: Shader
## Per crowd material id: the crowd's is one per body and team colour already. The crowd material is held, so its id is not reused.
static var _materials: Dictionary[int, ShaderMaterial] = {}
static var _crowds: Dictionary[int, ShaderMaterial] = {}
## Sleeved materials per crowd material id and sleeve colour (the crowd material is held in [member _crowds] too).
static var _sleeved: Dictionary[String, ShaderMaterial] = {}
static var _camo: Dictionary[String, PackedColorArray] = {}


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
	return code.substr(0, at) + VIEW.replace("// GS_CAMO_CODE", camo_code()).replace("SLEEVE_VALUE_DEFAULT", "%.3f" % SLEEVE_VALUE) + code.substr(at, open - at) + CUTS + code.substr(open, end - open) + DETAIL + code.substr(end)
