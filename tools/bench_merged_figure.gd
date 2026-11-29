extends SceneTree

## Per-part against merged: 32 figures built from an assembled-shaped model, once with six part meshes and once with the one merged mesh.
## godot --headless --path . --script tools/bench_merged_figure.gd

const FIGURES := 32
const FRAMES := 120
const PARTS := 6


func _initialize() -> void:
	await process_frame
	GSLog.set_level(GSLog.Level.ERROR)
	for parts: int in [PARTS, 1, PARTS, 1]:
		_run(parts)
	quit(0)


func _model(parts: int) -> Node3D:
	var src := GSHumanoidAssets.scene(GSHumanoidAssets.body_path(GSHumanoidAssets.CLIP_BODY)).instantiate() as Node3D
	var skeleton := src.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	var meshes := skeleton.find_children("*", "MeshInstance3D", true, false)
	var root := Node3D.new()
	root.name = "Avatar"
	skeleton.get_parent().remove_child(skeleton)
	skeleton.name = "Skeleton3D"
	root.add_child(skeleton)
	for i in range(1, meshes.size()):
		meshes[i].get_parent().remove_child(meshes[i])
		meshes[i].free()
	meshes[0].name = "Mesh"
	for i in range(1, parts):
		var extra := meshes[0].duplicate() as MeshInstance3D
		extra.name = "Part%d" % i
		skeleton.add_child(extra)
	src.free()
	return root


func _run(parts: int) -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	var start := Time.get_ticks_usec()
	var figures: Array[GSHumanoidFigure] = []
	for i in FIGURES:
		var fig := GSHumanoidFigure.new()
		root.add_child(fig)
		fig.build_from_model(_model(parts), 1.8, &"bench_rig")
		figures.append(fig)
	var built := (Time.get_ticks_usec() - start) / 1000.0
	var instances := root.find_children("*", "MeshInstance3D", true, false).size()
	start = Time.get_ticks_usec()
	for f in FRAMES:
		for fig in figures:
			fig.animate(4.0, 1.0 / 60.0)
	var posed := (Time.get_ticks_usec() - start) / 1000.0
	print("%d part(s): %d mesh instances, build %.1f ms, %d figure-frames %.1f ms (%.3f ms each)" % [
		parts, instances, built, FIGURES * FRAMES, posed, posed / (FIGURES * FRAMES)])
	root.free()
