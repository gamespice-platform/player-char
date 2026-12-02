extends RefCounted

## The first-person arms' material for a registered body (a game's own, [method GSHumanoidAssets.register_body]), split out of
## [GSViewArmsMaterial]. By path: no global name for a helper.
##
## The arms are the worn body's own mesh and painted texture, so they match the body the player wears. The crowd's team shader alone
## would not do: it culls back faces (a cut sleeve is an open tube, seen from inside at the screen edge) and has no view uniforms, so the
## arms would not take [member GSPlayerViewArms.draw_depth] or [method GSPlayerViewArms.lens] while the hands do, and come apart from them.

## The view uniforms and vertex function, as [GSViewArmsMaterial]'s detail shader has them.
const VIEW := """
instance uniform float draw_depth = 1.0;
instance uniform vec3 draw_eye = vec3(0.0);
instance uniform float draw_lens = 1.0;

void vertex() {
	vec4 v = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	if (distance(INV_VIEW_MATRIX[3].xyz, draw_eye) < 0.01) {
		v.xy *= draw_lens;
		v.xyz *= draw_depth;
	}
	POSITION = PROJECTION_MATRIX * v;
}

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


## The crowd's team shader with both faces drawn and the view uniforms and vertex function before its fragment.
static func shader_code() -> String:
	var code := GSHumanoidAssets.TEAM_SHADER.replace("cull_back", "cull_disabled")
	var at := code.find("void fragment()")
	return code.substr(0, at) + VIEW + code.substr(at)
