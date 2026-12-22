extends RefCounted

## An uploaded model worn over a figure: rigs unlike the kit's follow its pose, and the body underneath is hidden, comes
## back, and still falls.

const UploadChecks := preload("people_upload_checks.gd")

var suite: Node
var _rigs: UploadChecks


func _init(p_suite: Node) -> void:
	suite = p_suite
	_rigs = UploadChecks.new(p_suite)


func run() -> void:
	suite._section("an uploaded model worn")
	var f := GSHumanoidFigure.new()
	suite.add_child(f)
	f.build(GSHumanoidLook.stock(21), 1.8)
	f.set_motion({"on_floor": true})
	f.animate(0.0, 0.1)

	var empty := Node3D.new()
	suite._check(not f.wear_model(empty).ok and f._mesh.visible, "a model without bones is refused and the body stays")

	for case: Array in [["a T-pose in centimetres", UploadChecks.T_POSE, true, false], ["the same facing away", UploadChecks.T_POSE, true, true], ["plain nodes", UploadChecks.BLOCKY, false, false]]:
		var scene := _dressed(case[1], case[2], case[3])
		var worn := f.wear_model(scene)
		suite._check(worn.ok and f.wears_model() and not f._mesh.visible, "%s is worn and hides the body (%s)" % [case[0], worn.error.message if not worn.ok else "ok"])
		if not worn.ok:
			continue
		f.set_motion({"on_floor": true, "velocity": Vector3(0.0, 0.0, 4.0)})
		for i in 7:
			f.animate(4.0, 0.05)
		var pairs := [["arm-left", "", "UpperArm.L", "LowerArm.L"], ["thigh_R", "", "UpperLeg.R", "LowerLeg.R"]]
		if case[2]:
			pairs = [["mixamorig_LeftArm", "mixamorig_LeftForeArm", "UpperArm.L", "LowerArm.L"], ["mixamorig_RightUpLeg", "mixamorig_RightLeg", "UpperLeg.R", "LowerLeg.R"], ["mixamorig_LeftLeg", "mixamorig_LeftFoot", "LowerLeg.L", "Foot.L"]]
		var off := 0.0
		for pair: Array in pairs:
			off = maxf(off, _worn_dir(f, pair[0], pair[1]).angle_to(_kit_dir(f, pair[2], pair[3])))
		suite._check(off < 0.12, "%s: its limbs point where the body's do, running (%.2f rad off)" % [case[0], off])
		var box := _box(f)
		suite._check(absf(box.size.y - f.height) < 0.35 and absf(box.position.y) < 0.25, "%s: it stands on the floor, as tall as the body (%.2f m from %.2f)" % [case[0], box.size.y, box.position.y])

	f.first_person = GSHumanoidOwnView.BODY
	f.animate(0.0, 0.05)
	suite._check(f._mesh.visible and not f._worn.visible, "its own player looks down at the kit's body")
	f.first_person = GSHumanoidOwnView.THIRD
	f.animate(0.0, 0.05)
	suite._check(not f._mesh.visible and f._worn.visible, "and others see the model")

	suite._check(GSRagdollScan.skinned_meshes(f).has(f._mesh), "a death still finds the covered body")
	var skeleton := Skeleton3D.new()
	suite.add_child(skeleton)
	for i in f.skeleton().get_bone_count():
		var _b := skeleton.add_bone(f.skeleton().get_bone_name(i))
		skeleton.set_bone_rest(i, f.skeleton().get_bone_rest(i))
	for i in f.skeleton().get_bone_count():
		skeleton.set_bone_parent(i, f.skeleton().get_bone_parent(i))
		skeleton.set_bone_pose(i, f.skeleton().get_bone_pose(i))
	suite._check(GSHumanoidWorn.pass_on(f.skeleton(), skeleton) and GSHumanoidWorn.on(skeleton).live, "and the corpse wears the model")
	skeleton.queue_free()

	f.build(GSHumanoidLook.stock(4), 1.6)
	f.animate(0.0, 0.05)
	suite._check(f.wears_model() and not f._mesh.visible and absf(_box(f).size.y - 1.6) < 0.35, "a rebuilt body still wears it, at the new height")
	f.clear_model()
	suite._check(not f.wears_model() and f._mesh.visible and not f._mesh.has_meta(GSHumanoidWorn.COVERED), "taken off, the body is drawn")
	f.queue_free()
	await suite.get_tree().process_frame


## A rig with a box from each joint to where it stands on the floor or the crown, so it has a height.
func _dressed(rig: Dictionary, skinned: bool, away: bool) -> Node3D:
	var scene := _rigs._scene(rig, {}, skinned, skinned, away)
	var tall := 180.0 if skinned else 1.8
	var mesh := MeshInstance3D.new()
	mesh.name = "Box"
	var box := BoxMesh.new()
	box.size = Vector3(0.2, 1.0, 0.1) * tall
	mesh.mesh = box
	mesh.position.y = tall * 0.5
	scene.add_child(mesh)
	for side: String in ["arm-left", "arm-right"]:
		var arm := scene.find_child(side, true, false)
		if arm != null:  # hangs straight down, one piece
			var limb := MeshInstance3D.new()
			limb.mesh = BoxMesh.new()
			(limb.mesh as BoxMesh).size = Vector3(0.1, 0.5, 0.1)
			limb.position.y = -0.25
			arm.add_child(limb)
	return scene


func _place(f: GSHumanoidFigure, bone: String) -> Transform3D:
	var skel := f._worn.scene.get_node_or_null("Skel") as Skeleton3D
	if skel == null:
		return (f._worn.scene.find_child(bone, true, false) as Node3D).global_transform
	return skel.global_transform * skel.get_bone_global_pose(skel.find_bone(bone))


func _worn_dir(f: GSHumanoidFigure, from: String, to: String) -> Vector3:
	var at := _place(f, from)
	return (at.basis * Vector3.DOWN if to == "" else _place(f, to).origin - at.origin).normalized()


func _kit_dir(f: GSHumanoidFigure, from: String, to: String) -> Vector3:
	var sk := f.skeleton()
	return (sk.global_transform.basis * (sk.get_bone_global_pose(sk.find_bone(to)).origin - sk.get_bone_global_pose(sk.find_bone(from)).origin)).normalized()


func _box(f: GSHumanoidFigure) -> AABB:
	var mesh := f._worn.scene.get_node("Box") as MeshInstance3D
	return f.global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
