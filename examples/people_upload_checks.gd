extends RefCounted

## Uploaded clips from rigs unlike the kit's: a T-pose with rolled bones, one facing away, one of plain nodes. What is
## compared is where the limbs point, as the clip's author saw it.

const LENGTH := 1.0
## Bone -> [parent, where it rests], a T-pose in centimetres, +X its left and +Z ahead.
const T_POSE := {
	"mixamorig_Hips": ["", Vector3(0, 100, 0)], "mixamorig_Spine": ["mixamorig_Hips", Vector3(0, 110, 0)],
	"mixamorig_Head": ["mixamorig_Spine", Vector3(0, 160, 0)],
	"mixamorig_LeftArm": ["mixamorig_Spine", Vector3(18, 145, 0)], "mixamorig_LeftForeArm": ["mixamorig_LeftArm", Vector3(46, 145, 0)],
	"mixamorig_LeftHand": ["mixamorig_LeftForeArm", Vector3(72, 145, 0)],
	"mixamorig_RightArm": ["mixamorig_Spine", Vector3(-18, 145, 0)], "mixamorig_RightForeArm": ["mixamorig_RightArm", Vector3(-46, 145, 0)],
	"mixamorig_RightHand": ["mixamorig_RightForeArm", Vector3(-72, 145, 0)],
	"mixamorig_LeftUpLeg": ["mixamorig_Hips", Vector3(9, 95, 0)], "mixamorig_LeftLeg": ["mixamorig_LeftUpLeg", Vector3(9, 52, 0)],
	"mixamorig_LeftFoot": ["mixamorig_LeftLeg", Vector3(9, 9, 0)],
	"mixamorig_RightUpLeg": ["mixamorig_Hips", Vector3(-9, 95, 0)], "mixamorig_RightLeg": ["mixamorig_RightUpLeg", Vector3(-9, 52, 0)],
	"mixamorig_RightFoot": ["mixamorig_RightLeg", Vector3(-9, 9, 0)],
}
const BLOCKY := {
	"root": ["", Vector3.ZERO], "Hips": ["root", Vector3(0, 0.7, 0)], "Spine": ["Hips", Vector3(0, 0.7, 0)],
	"Head": ["Spine", Vector3(0, 1.2, 0)], "arm-left": ["Spine", Vector3(0.4, 1.1, 0)], "arm-right": ["Spine", Vector3(-0.4, 1.1, 0)],
	"thigh_L": ["Hips", Vector3(0.2, 0.7, 0)], "thigh_R": ["Hips", Vector3(-0.2, 0.7, 0)],
}

var suite: Node


func _init(p_suite: Node) -> void:
	suite = p_suite


func run() -> void:
	suite._section("uploaded clips from other rigs")
	var named := {"Bip01 L Thigh": "LeftUpperLeg", "arm-left": "LeftUpperArm", "l_shin": "LeftLowerLeg", "ThighR": "RightUpperLeg",
		"Armature|Spine2": "UpperChest", "LeftUpperArm": "LeftUpperArm", "LeftToeBase": "", "Ball": "", "mixamorig1:RightLeg": "RightLowerLeg"}
	var wrong := named.keys().filter(func(n: String) -> bool: return GSHumanoidActions.profile_bone_of(n) != named[n])
	suite._check(wrong.is_empty(), "the names the site accepts are read (%s)" % str(wrong))
	var f := GSHumanoidFigure.new()
	suite.add_child(f)
	f.build(GSHumanoidLook.stock(21), 1.8)
	f.set_motion({"on_floor": true})
	f.animate(0.0, 0.1)

	# The right arm straight up, the left one out ahead: turns in the scene, whatever the bones' own axes are.
	var arms := {"mixamorig_RightArm": Quaternion(Vector3.LEFT, Vector3.UP), "mixamorig_LeftArm": Quaternion(Vector3.RIGHT, Vector3.BACK)}
	for away: bool in [false, true]:
		var scene := _scene(T_POSE, arms, true, true, away)
		var made := _made(f, scene)
		var what := "a rolled T-pose rig facing away" if away else "a rolled T-pose rig"
		suite._check(made.ok and _off(f, made, "UpperArm.R", "LowerArm.R", Vector3.UP) < 0.1 and _off(f, made, "LowerArm.R", "Middle1.R", Vector3.UP) < 0.1,
			"%s: a raised arm is raised (%.2f rad off)" % [what, _off(f, made, "UpperArm.R", "LowerArm.R", Vector3.UP)])
		suite._check(made.ok and _off(f, made, "UpperArm.L", "LowerArm.L", Vector3.BACK) < 0.1, "%s: an arm held ahead is ahead (%.2f rad off)" % [what, _off(f, made, "UpperArm.L", "LowerArm.L", Vector3.BACK)])
		suite._check(made.ok and not bool((made.value as Animation).get_meta(GSHumanoidActions.META_FULL_BODY, true)), "%s: arms alone are an upper-body clip" % what)
		scene.free()

	var nodes := _scene(BLOCKY, {"arm-right": Quaternion(Vector3.DOWN, Vector3.FORWARD) * Quaternion(Vector3.DOWN, Vector3.FORWARD)}, false, false, false)
	var plain := _made(f, nodes)
	var rest := _dir(f, GSHumanoidPoseMath._locals(f._anim.get_animation(GSHumanoidClips.IDLE), 0.0, f.skeleton()), "UpperArm.R", "LowerArm.R")
	var up := _off(f, plain, "UpperArm.R", "LowerArm.R", Vector3(rest.x, -rest.y, -rest.z)) if plain.ok else INF
	suite._check(plain.ok and up < 0.1, "a file of plain nodes, no skin, plays: a half turn lifts the arm (%.2f rad off)" % up)
	nodes.free()

	# The left thigh lifted level ahead: the whole body.
	var lift := _scene(T_POSE, {"mixamorig_LeftUpLeg": Quaternion(Vector3.DOWN, Vector3.BACK)}, true, true, false)
	var id := &"action/77/1"
	var added := f.add_action_scene(id, lift, "Take", false)
	suite._check(added.ok and f.play_action(id) and f._action_full != &"", "a clip that lifts a leg plays as the whole body")
	for i in 6:
		f.animate(0.0, 0.1)
	var sk := f.skeleton()
	var thigh := sk.get_bone_global_pose(sk.find_bone("LowerLeg.L")).origin - sk.get_bone_global_pose(sk.find_bone("UpperLeg.L")).origin
	suite._check(thigh.normalized().angle_to(Vector3.BACK) < 0.35, "and the drawn leg is lifted (%.2f rad off)" % thigh.normalized().angle_to(Vector3.BACK))
	for i in 6:
		f.animate(0.0, 0.1)
	suite._check(f.action == &"" and f.clip != GSHumanoidActions.clip_name(id), "it ends with its clip")
	var _late := f.play_action(id, false, 0.8)
	f.animate(0.0, 0.1)
	var on := f.action == id
	f.animate(0.0, 0.15)
	suite._check(on and f.action == &"", "joined late, it ends when the others' does")
	f.set_motion({"on_floor": true, "seated": true})
	f.animate(0.0, 0.1)
	var _sat := f.play_action(id)
	suite._check(f._action_full == &"" and f.overlay == GSHumanoidActions.clip_name(id), "seated, only the upper body plays it")
	lift.free()
	f.queue_free()
	await suite.get_tree().process_frame


func _made(f: GSHumanoidFigure, scene: Node) -> GSResult:
	return GSHumanoidActions.from_upload(scene, "Take", f.skeleton(), "Rig", false, f._anim.get_animation(GSHumanoidClips.IDLE))


## How far from [param want] the kit's limb points at the end of the clip.
func _off(f: GSHumanoidFigure, made: GSResult, from: String, to: String, want: Vector3) -> float:
	if not made.ok:
		return INF
	return _dir(f, GSHumanoidPoseMath._locals(made.value, LENGTH, f.skeleton()), from, to).angle_to(want.normalized())


func _dir(f: GSHumanoidFigure, locals: Array, from: String, to: String) -> Vector3:
	var sk := f.skeleton()
	var g := GSHumanoidPoseMath._globals(locals, sk)
	return ((g[sk.find_bone(to)] as Transform3D).origin - (g[sk.find_bone(from)] as Transform3D).origin).normalized()


## A scene as the content cache builds one: [param rig]'s bones (or nodes), each held turned by [param turns] in the
## scene for the whole clip "Take". [param rolled] gives every bone axes of its own.
func _scene(rig: Dictionary, turns: Dictionary, skinned: bool, rolled: bool, away: bool) -> Node3D:
	var root := Node3D.new()
	var turned := Basis(Vector3.UP, PI) if away else Basis.IDENTITY
	var rest := {}
	var posed := {}
	var nodes := {}
	var sk := Skeleton3D.new() if skinned else null
	if skinned:
		sk.name = "Skel"
		root.add_child(sk)
	var anim := Animation.new()
	anim.length = LENGTH
	var n := 0
	for bone: String in rig:
		n += 1
		var parent: String = rig[bone][0]
		var roll := Basis(Vector3(1, n % 3, 2).normalized(), 0.7 * n) if rolled else Basis.IDENTITY
		rest[bone] = Transform3D(turned * roll, turned * (rig[bone][1] as Vector3))
		var up_rest: Transform3D = rest.get(parent, Transform3D.IDENTITY)
		var up_posed: Transform3D = posed.get(parent, Transform3D.IDENTITY)
		var local: Transform3D = up_rest.affine_inverse() * (rest[bone] as Transform3D)
		var at: Transform3D = up_posed * local
		if turns.has(bone):
			at.basis = turned * Basis(turns[bone] as Quaternion) * turned.inverse() * at.basis
		posed[bone] = at
		var path := "Skel:%s" % bone
		if skinned:
			var i := sk.add_bone(bone)
			sk.set_bone_parent(i, sk.find_bone(parent) if parent != "" else -1)
			sk.set_bone_rest(i, local)
		else:
			var node := Node3D.new()
			node.name = bone
			node.transform = local
			(nodes[parent] if parent != "" else root).add_child(node)
			nodes[bone] = node
			path = String(root.get_path_to(node))
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath(path))
		var turn := (up_posed.basis.inverse() * at.basis).get_rotation_quaternion()
		for time: float in [0.0, LENGTH]:
			var _k := anim.rotation_track_insert_key(t, time, turn)
	var player := AnimationPlayer.new()
	root.add_child(player)
	var lib := AnimationLibrary.new()
	var _a := lib.add_animation(&"Take", anim)
	var _l := player.add_animation_library(&"", lib)
	return root
