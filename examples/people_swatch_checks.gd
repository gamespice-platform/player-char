extends RefCounted

## What each swatch of the stock people is painted on, read from the meshes and the atlas: a face mark or a piece of
## clothing left in the wrong role is drawn as a brown slash or a bare patch once a look recolours the body.

## Head colours that are meant to stay as painted: eyes, brows and sam's hat (a game tints that one itself).
const FEATURES: Array[String] = ["141414", "2a2927", "2a2929", "ac741d"]
## The bones skin must never be painted on. lis wears a crop top with bare arms, so she is not held to it.
const CLOTHED: Array[String] = ["UpperArm", "Shoulder", "Hips"]
## The nearest to the middle (bind-pose metres) a forearm's skin may start: nearer is the elbow, under a rolled sleeve.
const ELBOW := 0.55
## The boot leather, which reaches up the leg and stays as painted.
const BOOTS: Array[String] = ["2a2927", "2a2929"]

var suite: Node


func _init(p_suite: Node) -> void:
	suite = p_suite


func run() -> void:
	suite._section("skin, hair and clothes on the right swatches")
	var atlas := Image.new()
	atlas.load_png_from_buffer(FileAccess.get_file_as_bytes(GSHumanoidAssets.directory().path_join("atlas_people.png")))
	for id: StringName in GSHumanoidAssets.WEARS:
		var wears: Dictionary = GSHumanoidAssets.WEARS[id]
		var listed: Array = []
		for role: String in wears:
			listed.append_array(wears[role])
		var unlisted := {}
		var clothed := {}
		var elbow := {}
		var trousers := {}
		var root := GSHumanoidAssets.load_model(GSHumanoidAssets.body_path(id)).instantiate()
		for found: Node in root.find_children("*", "MeshInstance3D", true, false):
			var instance := found as MeshInstance3D
			var skeleton := instance.get_node(instance.skeleton) as Skeleton3D
			for s in instance.mesh.get_surface_count():
				var arrays := instance.mesh.surface_get_arrays(s)
				var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
				var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
				var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
				var per := bones.size() / points.size()
				for i in points.size():
					var heaviest := i * per
					for k in range(i * per + 1, (i + 1) * per):
						if weights[k] > weights[heaviest]:
							heaviest = k
					var bind := bones[heaviest]
					var bone := String(instance.skin.get_bind_name(bind))
					if bone.is_empty():
						bone = skeleton.get_bone_name(instance.skin.get_bind_bone(bind))
					var colour := atlas.get_pixel(mini(int(uvs[i].x * atlas.get_width()), atlas.get_width() - 1),
						mini(int(uvs[i].y * atlas.get_height()), atlas.get_height() - 1)).to_html(false)
					if bone.begins_with("Head") and not listed.has(colour) and not FEATURES.has(colour):
						unlisted[colour] = true
					if id == &"matt" and (bone.begins_with("UpperLeg") or bone.begins_with("Hips")) and not listed.has(colour) and not BOOTS.has(colour):
						trousers[colour] = true
					if not (wears["skin"] as Array).has(colour):
						continue
					for part: String in CLOTHED:
						if bone.begins_with(part) and id != &"lis":
							clothed[part] = true
					if bone.begins_with("LowerArm") and absf(points[i].x) < ELBOW:
						elbow[colour] = true
		root.free()
		suite._check(unlisted.is_empty(), "%s: every mark on the head follows a role (%s left as painted)" % [id, unlisted.keys()])
		var look := GSHumanoidLook.new()
		look.body = id
		suite._check(GSHumanoidAssets.material_for(look).shader.code.contains("cull_disabled"),
			"%s: drawn two sided, so the kit's pinholes show no background" % id)
		suite._check(clothed.is_empty(), "%s: no skin on the shoulders or the hips (%s)" % [id, clothed.keys()])
		suite._check(elbow.is_empty(), "%s: no skin at the elbow (%s)" % [id, elbow.keys()])
		if id == &"matt":
			suite._check(trousers.is_empty(), "matt: no paint of its own on the hips and thighs (%s)" % [trousers.keys()])
	suite._check(GSHumanoidAssets.TEAM_SHADER.contains("cull_disabled"), "a registered body is drawn two sided")
