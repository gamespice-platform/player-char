extends SceneTree

## Writes the first-person hand's rest skeleton as JSON, the input of tools/build_view_glove.py (Blender), so the glove is modelled on the bones GSViewHand poses (numbers in gs_view_hand.gd only):
## godot --headless --path . --script tools/view_glove_rest.gd -- <out.json>. Per bone (right hand; wrist origin, +Y fingers, +Z palm, +X thumb): name, global rest origin and basis columns,
## for a finger joint its segment length and end radii; also the palm sections, the cuff line and the knuckle heads.


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://view_glove_rest.json"
	var hand := GSViewHand.new()
	hand.right = true
	root.add_child(hand)
	hand.build()
	var sk := hand.get_node("Skeleton") as Skeleton3D
	var bones := []
	for bone in sk.get_bone_count():
		var t := sk.get_bone_global_rest(bone)
		var entry := {"name": sk.get_bone_name(bone), "origin": _v(t.origin), "x": _v(t.basis.x), "y": _v(t.basis.y), "z": _v(t.basis.z)}
		if bone > 0:
			var f := (bone - 1) / 3
			var j := (bone - 1) % 3
			var lengths: Vector3 = GSViewHand.SEGMENTS[f]
			var radii: Vector2 = GSViewHand.RADII[f]
			var total := lengths.x + lengths.y + lengths.z
			var along := 0.0
			for k in j:
				along += lengths[k]
			entry["finger"] = f
			entry["joint"] = j
			entry["length"] = lengths[j]
			entry["r0"] = lerpf(radii.x, radii.y, along / total)
			entry["r1"] = lerpf(radii.x, radii.y, (along + lengths[j]) / total)
		bones.append(entry)
	var palm := []
	for s in GSViewHand.PALM:
		palm.append(_v(s))
	var knuckles := []
	for f in range(1, GSViewHand.FINGERS.size()):
		knuckles.append({"centre": _v(GSViewHand.KNUCKLES[f] + GSViewHand.KNUCKLE_OFFSET),
			"half": _v(GSViewHand.KNUCKLE_SIZE * ((GSViewHand.RADII[f] as Vector2).x / (GSViewHand.RADII[2] as Vector2).x))})
	var doc := {"bones": bones, "palm": palm, "cuff_y": GSViewHand.CUFF_Y, "knuckles": knuckles, "finger_gap": GSViewHand.FINGER_GAP}
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string(JSON.stringify(doc, "\t"))
	file.close()
	print("wrote ", out, " (", bones.size(), " bones)")
	quit(0)


func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.00001), snappedf(v.y, 0.00001), snappedf(v.z, 0.00001)]
