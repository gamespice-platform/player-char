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
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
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


## The view material for [param look] (a registered body's): the crowd's colours and texture, both faces, with the view uniforms.
static func for_look(look: GSHumanoidLook) -> ShaderMaterial:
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


static func clear_cache() -> void:
	_materials.clear()
	_crowds.clear()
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
