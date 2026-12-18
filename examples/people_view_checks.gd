class_name GSPeopleViewChecks
extends RefCounted

## The suite's view-arms section, split out to keep people_selftest under the file-size gate.
## Reports through the suite's own `_section` and `_check`, so the totals stay one set.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("your own arms while downed")
	var arms := GSPlayerViewArms.new()
	suite.add_child(arms)
	arms.build(GSHumanoidLook.stock(3), 1.8)
	suite._check(arms.arms() is GSHumanoidFigure and not arms.arms().visible, "built hidden, as a figure")
	suite._check(arms.describe()["hidden_bones"] == 4, "head, neck and both legs are shrunk away")
	_staged()
	arms.set_downed(true)
	for i in 4:
		arms.tick(1.0, 1.0 / 30.0)
		await suite.get_tree().process_frame
	suite._check(arms.arms().visible, "shown while downed")
	var sk: Skeleton3D = (arms.arms() as GSHumanoidFigure).skeleton()
	suite._check(sk.get_bone_pose_scale(sk.find_bone("Head")).x < 0.01 and sk.get_bone_pose_scale(sk.find_bone("LowerArm.L")).x > 0.5, "the head is gone and the arms are not")
	var head := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin
	var hand := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Middle1.L"))).origin
	suite._check(hand.z < head.z - 0.2 and hand.y < head.y, "the hand reaches ahead of the eye (-Z) and below it")
	var pack := _gear_triangles(arms.arms() as GSHumanoidFigure)
	suite._check(pack == 0, "the view figure has no backpack surface (%d triangles)" % pack)
	var bare := GSPlayerViewArms.new()
	suite.add_child(bare)
	bare.hide_vertex_fn = func(_b, _p): return false
	bare.build(GSHumanoidLook.stock(7), 1.8)
	suite._check(_gear_triangles(bare.arms() as GSHumanoidFigure) > 0, "without the hide the stock figure does carry a pack (the check can fail)")
	bare.queue_free()
	var wrapped := GSHumanoidLook.stock(7)
	wrapped.body = &"shaun"
	var sides := []
	for mirror in [true, false]:
		var held := GSPlayerViewArms.new()
		suite.add_child(held)
		held.mirror_support_forearm = mirror
		# Counted unsplit: the split's edge points along the elbow seam take the unmirrored upper arm's weights too.
		held.sleeve_smooth_levels = 0
		held.build(wrapped, 1.8)
		sides.append(_forearm_triangles(held.arms() as GSHumanoidFigure))
		held.queue_free()
	suite._check(sides[0][0] == sides[0][1] and sides[1][0] != sides[1][1], "the support forearm is the firing one mirrored, so a one-sided bandage is not drawn (%s, unmirrored %s)" % [sides[0], sides[1]])
	var split := GSPlayerViewArms.new()
	suite.add_child(split)
	split.build(wrapped, 1.8)
	var rounded := _forearm_triangles(split.arms() as GSHumanoidFigure)
	split.queue_free()
	suite._check(rounded[0] + rounded[1] >= 3 * (sides[0][0] + sides[0][1]), "the sleeves are split and rounded, not drawn as the kit's octagons (%s triangles, unsplit %s)" % [rounded, sides[0]])
	var girth := []
	for taper in [1.0, 0.6]:
		var thin := GSPlayerViewArms.new()
		suite.add_child(thin)
		thin.sleeve_smooth_levels = 0
		thin.forearm_taper = taper
		thin.build(wrapped, 1.8)
		girth.append(_forearm_girth(thin.arms() as GSHumanoidFigure))
		thin.queue_free()
	suite._check(girth[0].x > 0.0 and girth[1].y < 0.85 * girth[0].y and girth[1].x > 0.88 * girth[0].x, "forearm_taper narrows the forearm toward the wrist and leaves the elbow (elbow, wrist %s, untapered %s)" % [girth[1], girth[0]])
	var thick := GSPlayerViewArms.new()
	suite.add_child(thick)
	thick.sleeve_smooth_levels = 0
	thick.arm_girth = 1.5
	thick.build(wrapped, 1.8)
	var wide := _forearm_girth(thick.arms() as GSHumanoidFigure)
	thick.queue_free()
	suite._check(wide.x > 1.4 * girth[0].x and wide.y > 1.4 * girth[0].y, "arm_girth widens the forearm along its length (elbow, wrist %s, as built %s)" % [wide, girth[0]])
	arms.set_downed(false)
	suite._check(not arms.arms().visible, "hidden once up")
	var custom := GSPlayerViewArms.new()
	suite.add_child(custom)
	custom.arms_factory = func(_l, _h): return Node3D.new()
	custom.build()
	suite._check(custom.describe()["custom"] and custom.arms().get_class() == "Node3D", "a game supplies its own arms")
	_sleeves()
	await _lens(arms)
	arms.queue_free()
	custom.queue_free()


## long_sleeves and glove_colour reach the arms' material; the plain look keeps its own cached material; not_arm keeps arms only.
func _sleeves() -> void:
	var dressed := GSPlayerViewArms.new()
	dressed.long_sleeves = true
	dressed.glove_colour = Color(0.62, 0.52, 0.36)
	suite.add_child(dressed)
	var look := GSHumanoidLook.stock(3)
	dressed.build(look, 1.8)
	var mat := (dressed.arms() as GSHumanoidFigure).mesh().material_override as ShaderMaterial
	var plain := GSViewArmsMaterial.for_look(look)
	var glove: Variant = mat.get_shader_parameter(&"glove_colour") if mat != null else null
	suite._check(mat != null and float(mat.get_shader_parameter(&"long_sleeves")) == 1.0 and glove is Color and (glove as Color).is_equal_approx(dressed.glove_colour) and mat != plain and float(plain.get_shader_parameter(&"long_sleeves")) == 0.0, "long sleeves and a glove colour reach the arms' material, the plain look keeps its own (%s)" % glove)
	suite._check(GSViewArmsMaterial.shader_code().contains("long_sleeves > 0.5"), "the shader draws the skin swatches as the sleeve when asked")
	suite._check(not GSPlayerViewArms.not_arm(&"LowerArm.L", Vector3.ZERO) and not GSPlayerViewArms.not_arm(&"Index2.R", Vector3.ZERO) and GSPlayerViewArms.not_arm(&"Spine", Vector3.ZERO), "not_arm keeps the arms and fingers and hides the rest")
	dressed.queue_free()
	_sleeve_defaults()
	_sleeve_camo()
	_sleeve_value()


## API 57: a rig left at its defaults draws dark sleeves and tan gloves, and the player's own look is not changed by it.
func _sleeve_defaults() -> void:
	var rig := GSPlayerViewArms.new()
	rig.long_sleeves = true
	suite.add_child(rig)
	var look := GSHumanoidLook.stock(5)
	var top := look.top
	rig.build(look, 1.8)
	var mat := (rig.arms() as GSHumanoidFigure).mesh().material_override as ShaderMaterial
	var cuff: Variant = mat.get_shader_parameter(&"cuff_colour") if mat != null else null
	var glove: Variant = mat.get_shader_parameter(&"glove_colour") if mat != null else null
	suite._check(cuff is Color and (cuff as Color).is_equal_approx(rig.sleeve_colour) and glove is Color and (glove as Color).is_equal_approx(Color(0.62, 0.52, 0.36)), "a default rig's long sleeves are the dark sleeve colour and its gloves tan (%s, %s)" % [cuff, glove])
	suite._check(look.top == top and rig.look == look and rig.drawn_look.top == rig.sleeve_colour, "the sleeve colour dresses a copy: the player's own look keeps its top")
	rig.queue_free()


## The least camouflage patches along one forearm (26 cm of rest along the arm), on average over the lines measured.
const CAMO_PATCHES_MIN := 6.0
## The most of a forearm one patch may cover: a patch over half of it is the crude blob back.
const CAMO_RUN_MAX := 0.13


## The sleeve's camouflage is fine-scale (FC judge rm14: crude, large, hard-edged blobs on a flat near-black sleeve): several
## patches along every forearm, all four tones drawn, none over half a forearm; both sleeve materials draw it from the one
## gs_camo with soft edges; the team sleeve takes a weave and fold bump (its normal) and a roughness that varies.
func _sleeve_camo() -> void:
	var team := preload("res://addons/gs_player_char/nodes/gs_view_arms_team_material.gd")
	var patches := 0
	var lines := 0
	var longest := 0.0
	var tones := {}
	for side: float in [-1.0, 1.0]:
		for y: float in [1.35, 1.4, 1.45]:
			for z: float in [-0.03, 0.0, 0.03]:
				lines += 1
				var last := -1
				var run := 0.0
				for i in 131:
					var tone: int = team.camo_at(Vector3(side * (0.3 + i * 0.002), y, z))
					tones[tone] = true
					if tone != last:
						patches += 1
						last = tone
						run = 0.0
					run += 0.002
					longest = maxf(longest, run)
	var mean := float(patches) / float(lines)
	suite._check(mean >= CAMO_PATCHES_MIN and longest <= CAMO_RUN_MAX and tones.size() == 4,
		"the sleeve camo is fine-scale: %.1f patches along a forearm (at least %.0f), the longest %.2f m (at most %.2f), %d of 4 tones" % [mean, CAMO_PATCHES_MIN, longest, CAMO_RUN_MAX, tones.size()])
	var code: String = team.shader_code()
	var kit := GSViewArmsMaterial.shader_code()
	suite._check(code.contains("vec3 gs_camo(") and code.contains("gs_camo(rest, fw)") and kit.contains("gs_camo(rest, fw)") and not kit.contains("smoothstep(0.60, 0.64, camo_c)")
		and code.contains("fw * %.3f" % team.CAMO_SCALE), "both sleeve materials draw the one soft-edged gs_camo, at its scale")
	suite._check(code.contains("NORMAL = normalize(abs(det) * NORMAL") and code.contains("crease") and code.contains("ROUGHNESS = mix(cloth_rough"),
		"the team sleeve takes a weave, fold and crease bump for its normal and a roughness that varies")


## The least linear mean a woodland sleeve of a mid olive drab is drawn at (its tones by the patches' share, times `sleeve_value`).
const SLEEVE_VALUE_MIN := 0.09


## The team sleeve's camouflage is drawn bright enough to read: its own colour and the shader's default tones, each weighted by
## the share of a forearm [method camo_at] gives it and lifted by the default `sleeve_value`, average at least
## [constant SLEEVE_VALUE_MIN] in linear light. Drawn as named the woodland sleeve averaged 0.05, six tenths of it brown and
## near-black patches, and read as near-black smears with the camo barely there (FC judge vb5b 2026-12-18, launcher and revolver).
func _sleeve_value() -> void:
	var team := preload("res://addons/gs_player_char/nodes/gs_view_arms_team_material.gd")
	# The headless renderer reports no shader defaults, so they are read off the code.
	var code: String = team.shader_code()
	var tones: Array[Color] = [Color("5c6445")]
	var re := RegEx.new()
	for uniform: String in ["camo_light", "camo_brown", "camo_dark"]:
		re.compile("uniform vec3 " + uniform + "[^=]*= vec3\\(([0-9.]+), ([0-9.]+), ([0-9.]+)\\)")
		var m := re.search(code)
		if m:
			tones.append(Color(float(m.get_string(1)), float(m.get_string(2)), float(m.get_string(3))))
	re.compile("uniform float sleeve_value = ([0-9.]+);")
	var found := re.search(code)
	var lift: Variant = float(found.get_string(1)) if found else null
	var share: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var samples := 0
	for side: float in [-1.0, 1.0]:
		for y: float in [1.35, 1.4, 1.45]:
			for z: float in [-0.03, 0.0, 0.03]:
				for i in 131:
					share[team.camo_at(Vector3(side * (0.3 + i * 0.002), y, z))] += 1.0
					samples += 1
	var mean := 0.0
	if tones.size() == 4 and (lift is float or lift is int):
		for k in 4:
			var c := tones[k].srgb_to_linear()
			mean += share[k] / float(samples) * (0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)
		mean *= float(lift)
	suite._check(mean >= SLEEVE_VALUE_MIN and team.shader_code().contains("cloth *= sleeve_value"),
		"the team sleeve's woodland camo draws at a linear mean of %.3f (at least %.2f; lift %s, %d tones)" % [mean, SLEEVE_VALUE_MIN, lift, tones.size()])


## viewmodel_fov on the arms: the lens maths, what is worn follows it, and the material always writes its position.
func _lens(arms: GSPlayerViewArms) -> void:
	var camera := Camera3D.new()
	suite.add_child(camera)
	camera.fov = 100.0
	camera.current = true
	camera.global_transform = Transform3D(Basis.from_euler(Vector3(0.2, 0.7, 0.0)), Vector3(1.0, 1.6, -2.0))
	suite._check(arms.lens() == 1.0, "no hands_fov: the arms draw at the camera's own lens")
	arms.set_hands_fov_at_4_3(54.0)
	var k := GSViewLens.lens_scale(100.0, GSViewLens.vertical_from_horizontal_4_3(54.0))
	suite._check(is_equal_approx(arms.lens(), k) and k > 1.5, "viewmodel_fov 54 under a 100 degree lens scales them %.2f" % arms.lens())
	arms.lens_neutral = k
	suite._check(is_equal_approx(arms.lens(), 1.0), "and the game's default pair, as lens_neutral, draws them as before")
	arms.lens_neutral = 1.0
	var at := camera.global_transform * Vector3(0.1, -0.05, -0.5)
	var drawn := camera.global_transform.affine_inverse() * (arms.lensed(Transform3D(Basis(), at)).origin)
	suite._check(drawn.is_equal_approx(Vector3(0.1 * k, -0.05 * k, -0.5)), "a worn thing is moved where the lens draws its wrist (%s)" % drawn)
	arms.set_downed(true)
	arms.tick(0.0, 1.0 / 30.0)
	var mesh := (arms.arms() as GSHumanoidFigure).mesh()
	var sent: Variant = mesh.get_instance_shader_parameter(&"draw_lens")
	var code := GSViewArmsMaterial.shader_code()
	var unconditional := code.contains("\n\tPOSITION = PROJECTION_MATRIX * v;\n")
	suite._check(sent is float and is_equal_approx(sent, k) and unconditional, "the material gets the lens and writes POSITION on every path (%s)" % sent)
	arms.set_downed(false)
	arms.hands_fov = 0.0
	camera.queue_free()
	await suite.get_tree().process_frame


## Triangles with a vertex on the hips more than 0.3 behind the body: the stock kit's backpack.
func _gear_triangles(figure: GSHumanoidFigure) -> int:
	var sk := figure.skeleton()
	var arrays := figure.mesh().mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var per := bones.size() / verts.size()
	var n := 0
	for t in range(0, index.size() - 2, 3):
		for c in 3:
			var v := index[t + c]
			var best := 0
			for k in per:
				if weights[v * per + k] > weights[v * per + best]:
					best = k
			if sk.get_bone_name(bones[v * per + best]) == "Hips" and verts[v].z < -0.3:
				n += 1
				break
	return n


## Triangles wholly on each forearm and hand (support, firing), bones read through the skin's binds.
func _forearm_triangles(figure: GSHumanoidFigure) -> Array:
	var sk := figure.skeleton()
	var skin := figure.mesh().skin
	var arrays := figure.mesh().mesh.surface_get_arrays(0)
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var per := bones.size() / (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var counts := [0, 0]
	for t in range(0, index.size() - 2, 3):
		var sides := {}
		for c in 3:
			var v := index[t + c]
			var best := 0
			for k in per:
				if weights[v * per + k] > weights[v * per + best]:
					best = k
			var bone := sk.find_bone(skin.get_bind_name(bones[v * per + best]))
			var side := ""
			while bone >= 0 and side == "":
				side = sk.get_bone_name(bone).trim_prefix("LowerArm") if sk.get_bone_name(bone).begins_with("LowerArm") else ""
				bone = sk.get_bone_parent(bone)
			sides[side] = true
		if sides.size() == 1 and sides.has(".L"):
			counts[0] += 1
		elif sides.size() == 1 and sides.has(".R"):
			counts[1] += 1
	return counts


## The firing forearm's mean distance from its elbow-to-finger axis, in bind space: x over the elbow's two fifths (the skin gives the forearm few vertices nearer), y over the wrist's fifth.
func _forearm_girth(figure: GSHumanoidFigure) -> Vector2:
	var sk := figure.skeleton()
	var skin := figure.mesh().skin
	var arrays := figure.mesh().mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / verts.size()
	var at := {}
	var forearm := -1
	for b in skin.get_bind_count():
		var bone_name := String(skin.get_bind_name(b)) if skin.get_bind_name(b) != &"" else String(sk.get_bone_name(skin.get_bind_bone(b)))
		at[bone_name] = skin.get_bind_pose(b).affine_inverse().origin
		if bone_name == "LowerArm.R":
			forearm = b
	var a: Vector3 = at.get("LowerArm.R", Vector3.ZERO)
	var axis: Vector3 = at.get("Middle1.R", a) - a
	var sums := [0.0, 0.0]
	var counts := [0, 0]
	for v in verts.size():
		var best := 0
		for k in per:
			if weights[v * per + k] > weights[v * per + best]:
				best = k
		if forearm < 0 or bones[v * per + best] != forearm or axis.length() < 0.001:
			continue
		var t := (verts[v] - a).dot(axis) / axis.length_squared()
		var r := (verts[v] - a - axis * t).length()
		var end := 0 if t < 0.4 else (1 if t > 0.8 else -1)
		if end >= 0:
			sums[end] += r
			counts[end] += 1
	return Vector2(sums[0] / maxi(counts[0], 1), sums[1] / maxi(counts[1], 1))


## build_begin plus build_step to the end makes what build() makes, over several calls.
func _staged() -> void:
	var staged := GSPlayerViewArms.new()
	suite.add_child(staged)
	staged.build_begin(GSHumanoidLook.stock(3), 1.8)
	var steps := 1
	while not staged.build_step():
		steps += 1
	suite._check(steps >= 3 and not staged.building(), "a staged build runs in several steps and finishes")
	var whole := GSPlayerViewArms.new()
	suite.add_child(whole)
	whole.build(GSHumanoidLook.stock(3), 1.8)
	var staged_mesh := (staged.arms() as GSHumanoidFigure).mesh().mesh
	var whole_mesh := (whole.arms() as GSHumanoidFigure).mesh().mesh
	suite._check(staged_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() == whole_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() \
		and staged_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() == whole_mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size(), "a staged build strips the same mesh as build()")
	whole.queue_free()
	suite._check(staged.arms() is GSHumanoidFigure and staged.describe()["hidden_bones"] == 4, "a staged build ends like build()")
	staged.queue_free()
