extends Node

## [code]people_selftest.gd[/code]'s counters, report lines, and its upload, break and action sections, split out to keep
## each file small.

const Motion := preload("people_native_motion.gd")

var _passed := 0
var _failed := 0
var _section_count := 0

## The move poses are drawn by gs-sim's GSSimMove: one more section and its checks only with a library that has it.
const MOVE_SECTIONS := 1
const MOVE_CHECKS := 9
## The gun goes on the back for an emote only with a library that has GSSimTraverse.sling.
const STOW_SECTIONS := 1
const STOW_CHECKS := 4
## The rolled wall run's lean and foot, posed by gs-sim's GSSimWallRun: these checks only with a library that has it.
const WALL_CHECKS := 2
## A run's legs drawn as their mean pose (GSSimTurnLimit.set_even): only with a library that has it.
const EVEN_CHECKS := 1
## The shoes held to their shins off the ground: only with a library that has GSSimLegs.ankle_deg.
const ANKLE_SECTIONS := 1
const ANKLE_CHECKS := 6


## Sections and checks the loaded gs-sim is too old or absent for.
func _missing_natives() -> Vector2i:
	var missing := Vector2i.ZERO
	if not ClassDB.class_exists(&"GSSimMove"):
		missing += Vector2i(MOVE_SECTIONS, MOVE_CHECKS)
	if not GSHumanoidFigure._can_sling:
		missing += Vector2i(STOW_SECTIONS, STOW_CHECKS)
	if not ClassDB.class_exists(&"GSSimWallRun"):
		missing.y += WALL_CHECKS
	if not GSHumanoidFigure._can_gait:
		missing.y += 1
	if not Motion.evens():
		missing.y += EVEN_CHECKS
	if not preload("people_ankle_checks.gd").available():
		missing += Vector2i(ANKLE_SECTIONS, ANKLE_CHECKS)
	return missing


## A critical on a skinned person: a limb is baked out of the skin as a piece of its own, and its
## bones shrink to the stump; a respawn mends it.
func _test_break() -> void:
	_section("a skinned body comes apart")
	var world := Node3D.new()
	add_child(world)
	var f := GSHumanoidFigure.new()
	world.add_child(f)
	f.build(GSHumanoidLook.stock(77), 1.8)
	f.animate(0.0, 0.1)
	var rules := GSPlayerBreakRules.new()
	rules.mode = GSPlayerBreakRules.Mode.LIMBS
	rules.limbs = 1
	var skel := f.skeleton()
	var whole := _small_bones(skel)
	var broke := GSPlayerBodyBreak.break_apart(f, world, rules, f.global_position, Vector3.FORWARD, 42, true, true)
	_check(broke != null and broke.piece_count() == 1, "a limb comes off as one piece (%d)" % (broke.piece_count() if broke != null else -1))
	var piece_mesh: Mesh = null
	if broke != null and broke.piece_count() > 0:
		for child in broke.get_child(0).get_children():
			if child is MeshInstance3D:
				piece_mesh = (child as MeshInstance3D).mesh
	_check(piece_mesh != null and piece_mesh.get_faces().size() > 30 and piece_mesh.get_aabb().size.length() < 1.5,
		"baked from the skin: a mesh of its own, limb-sized, not the whole body")
	_check(_small_bones(skel) > whole, "and the limb's bones shrank to the stump")
	var again := GSPlayerBodyBreak.break_apart(f, world, rules, f.global_position, Vector3.FORWARD, 42, true, true)
	_check(again != null, "the same seed takes a limb again")
	f.mend()
	_check(_small_bones(skel) == whole, "a respawn puts every bone back")
	_check_told_parts(f, world, rules)
	rules.mode = GSPlayerBreakRules.Mode.EXPLODE
	var all := GSPlayerBodyBreak.break_apart(f, world, rules, f.global_position, Vector3.FORWARD, 7, true, true)
	_check(all != null and all.piece_count() == 5, "explode: both arms, both legs and the head (%d)" % (all.piece_count() if all != null else -1))
	_check_bake_keeps_surfaces(world)
	world.queue_free()
	await get_tree().process_frame


## The server said which parts: those and no others, for every seed. The seed used to take an arm for a headshot.
func _check_told_parts(f: GSHumanoidFigure, world: Node3D, rules: GSPlayerBreakRules) -> void:
	var skel := f.skeleton()
	for role: int in GSPlayerBodyBreak.PART_OF_ROLE:
		var part: int = GSPlayerBodyBreak.PART_OF_ROLE[role]
		var right := 0
		for p_seed in 8:
			var made := GSPlayerBodyBreak.break_apart(f, world, rules, Vector3.ZERO, Vector3.FORWARD, p_seed, true, false, part)
			var off := 0
			for other: int in GSPlayerBodyBreak.PART_OF_ROLE:
				var bones := GSPlayerBodyBreak.bones_of_role(skel, other)
				for bone in bones:
					if skel.get_bone_pose_scale(bone).x < 0.01:
						off |= int(GSPlayerBodyBreak.PART_OF_ROLE[other])
			right += int(made != null and made.piece_count() == 1 and off == part)
			f.mend()
		_check(right == 8, "told part %d, that part alone comes off, whatever the seed (%d of 8)" % [part, right])
	_check(GSPlayerBodyBreak.break_apart(f, world, rules, Vector3.ZERO, Vector3.FORWARD, 1, true, true, 0) == null,
		"told none, a critical takes nothing")


## A baked limb keeps every source surface's vertex colours and material. A team body's shader dyes by vertex colour;
## the piece had none and took surface 0's material, so a limb lay on the floor dyed the side's navy (FC judge, fc_swat D1).
func _check_bake_keeps_surfaces(world: Node3D) -> void:
	var skel := Skeleton3D.new()
	var _root := skel.add_bone("Root")
	var arm := skel.add_bone("Arm")
	skel.set_bone_parent(arm, 0)
	world.add_child(skel)
	var mesh := ArrayMesh.new()
	var mats: Array[StandardMaterial3D] = [StandardMaterial3D.new(), StandardMaterial3D.new()]
	var tints: Array[Color] = [Color(0.0, 1.0, 0.0), Color(0.25, 0.0, 0.0)]
	for s in 2:
		var arrays := []
		var _r := arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(0, s, 0), Vector3(1, s, 0), Vector3(0, s, 1)])
		arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP])
		arrays[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0.1, 0.2), Vector2(0.3, 0.2), Vector2(0.1, 0.4)])
		arrays[Mesh.ARRAY_COLOR] = PackedColorArray([tints[s], tints[s], tints[s]])
		arrays[Mesh.ARRAY_BONES] = PackedInt32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
		arrays[Mesh.ARRAY_WEIGHTS] = PackedFloat32Array([1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0])
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(s, mats[s])
	var skin := Skin.new()
	skin.add_named_bind("Root", Transform3D.IDENTITY)
	skin.add_named_bind("Arm", Transform3D.IDENTITY)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.skin = skin
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	var piece := GSPlayerBodyBreak.bake_bones(mi, skel, PackedInt32Array([arm]))
	var baked := piece.mesh as ArrayMesh if piece != null else null
	var ok := baked != null and baked.get_surface_count() == 2
	for s in (2 if ok else 0):
		var colors: Variant = baked.surface_get_arrays(s)[Mesh.ARRAY_COLOR]
		ok = ok and colors is PackedColorArray and (colors as PackedColorArray).size() == 3 and (colors as PackedColorArray)[0] == (mesh.surface_get_arrays(s)[Mesh.ARRAY_COLOR] as PackedColorArray)[0]
		ok = ok and baked.surface_get_material(s) == mats[s]
	_check(ok, "a baked limb keeps each surface's vertex colours and material (%s surfaces)" % (str(baked.get_surface_count()) if baked != null else "null"))
	if piece != null:
		piece.free()
	GSSkinSurfaces.forget(mesh)


static func _small_bones(skel: Skeleton3D) -> int:
	var n := 0
	for i in skel.get_bone_count():
		if skel.get_bone_pose_scale(i).x < 0.01:
			n += 1
	return n


func _library_of(id: StringName) -> AnimationLibrary:
	var f := GSHumanoidFigure.new()
	add_child(f)
	f.build(GSHumanoidLook.make(id, Color.WHITE, Color.BLACK, Color.RED, Color.BLUE), 1.8)
	var out := (f.body_node().find_child("AnimationPlayer", true, false) as AnimationPlayer).get_animation_library(&"")
	f.free()
	return out


static func _body_y(animation: Animation, time: float) -> float:
	for t in animation.get_track_count():
		if animation.track_get_type(t) == Animation.TYPE_POSITION_3D \
				and String(animation.track_get_path(t).get_concatenated_subnames()) == "Body":
			return animation.position_track_interpolate(t, time).y
	return INF


## The kit's unarmed idle holds the arms far out: an arm a gesture does not use hangs, and a cancelled gesture fades.
func _test_action_arms() -> void:
	var f := GSHumanoidFigure.new()
	add_child(f)
	f.build(GSHumanoidLook.stock(3), 1.8)
	var sk := f.skeleton()
	for pair: Array in [[&"nod", ".L"], [&"nod", ".R"], [&"wave", ".R"], [&"point", ".L"]]:
		f.play_action(pair[0])
		for i in 6:
			f.animate(0.0, 0.1)
		var upper := sk.get_bone_global_pose(sk.find_bone("UpperArm" + String(pair[1]))).origin
		var lower := sk.get_bone_global_pose(sk.find_bone("LowerArm" + String(pair[1]))).origin
		_check((lower - upper).normalized().y < -0.9, "%s leaves arm %s hanging (y %.2f)" % [pair[0], pair[1], (lower - upper).normalized().y])
	f.play_action(&"cheer")
	f.animate(0.0, 0.1)
	f.animate(0.0, 0.3)
	f.stop_action()
	for i in 6:
		f.animate(0.0, 0.1)
	_check(f.overlay == &"", "a cancelled one-shot gesture fades out rather than playing on")
	f.free()


func _test_actions() -> void:
	_section("avatar actions")
	var ids := ["wave", "point", "thumbs_up", "nod", "shrug", "cheer", "dance", "clap", "bow", "sit", "salute", "arms_crossed", "hands_on_hips"]
	for body in [&"matt", &"lis"]:
		var f := GSHumanoidFigure.new()
		add_child(f)
		f.build(GSHumanoidLook.make(body, Color.WHITE, Color.BLACK, Color.RED, Color.BLUE), 1.8)
		var all := true
		for id in ids:
			all = all and f.play_action(StringName(id), true)
			f.animate(0.0, 0.1)
		_check(all, "%s plays all %d starter actions" % [body, ids.size()])
		f.free()
	var f := GSHumanoidFigure.new()
	add_child(f)
	f.build(GSHumanoidLook.stock(3), 1.8)
	_check(not f.play_action(&"no_such_thing"), "an id with no clip plays nothing")
	var rest := f.skeleton().get_bone_pose_rotation(f.skeleton().find_bone("UpperArm.R"))
	f.play_action(&"cheer", true)
	for i in 8:
		f.animate(0.0, 0.1)
	var raised := f.skeleton().get_bone_pose_rotation(f.skeleton().find_bone("UpperArm.R"))
	_check(f.action == &"cheer" and rest.angle_to(raised) > 0.5, "a looping gesture holds and moves the arm (%.2f rad)" % rest.angle_to(raised))
	f.animate(2.0, 0.1)
	f.animate(2.0, 0.1)
	_check(f.action == &"cheer", "walking does not end a gesture")
	f.set_motion({"swimming": true})
	f.animate(2.0, 0.1)
	_check(f.action == &"", "swimming ends it")
	f.set_motion({})
	f.play_action(&"dance", true)
	f.animate(0.0, 0.1)
	_check(f.clip == GSHumanoidActions.clip_name(&"dance"), "dance takes the legs while standing")
	f.animate(4.0, 0.1)
	_check(f.action == &"" and f.clip != GSHumanoidActions.clip_name(&"dance"), "and gives them back on the move")
	f.play_action(&"bow", false, 99.0)
	_check(f.action == &"", "a one-shot that began long ago is already over")
	f.swing()
	f.play_action(&"wave", false)
	_check(f.overlay == GSHumanoidClips.WAVE, "a later action replaces a swing")
	f.free()
	_test_action_arms()
	_test_action_hands()
	var anim := Animation.new()
	var t := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t, NodePath("Rig/Skeleton3D:mixamorig_Spine"))
	var _k := anim.rotation_track_insert_key(t, 0.0, Quaternion.IDENTITY)
	var t2 := anim.add_track(Animation.TYPE_ROTATION_3D)
	anim.track_set_path(t2, NodePath("Rig/Skeleton3D:Unmapped"))
	var _k2 := anim.rotation_track_insert_key(t2, 0.0, Quaternion.IDENTITY)
	var map := BoneMap.new()
	map.profile = SkeletonProfileHumanoid.new()
	map.set_skeleton_bone_name(&"Spine", &"mixamorig_Spine")
	var renamed := GSHumanoidActions.rename_humanoid(anim, map, {"mixamorig_Spine": Transform3D.IDENTITY})
	var out: Animation = renamed["animation"]
	_check(out.get_track_count() == 1 and String(out.track_get_path(0)).ends_with(":Abdomen") and renamed["rests"].has("Abdomen"),
		"an uploaded humanoid clip is renamed onto the kit's bones, unmapped bones dropped")
	_test_upload()


## The hands of the clap and the thumbs up as drawn: the overlay once left the fingers to the clip under it.
func _test_action_hands() -> void:
	for body in [&"matt", &"lis"]:
		var f := GSHumanoidFigure.new()
		add_child(f)
		f.build(GSHumanoidLook.make(body, Color.WHITE, Color.BLACK, Color.RED, Color.BLUE), 1.8)
		var sk := f.skeleton()
		var at := func(bone: String) -> Vector3: return sk.get_bone_global_pose(sk.find_bone(bone)).origin
		f.play_action(&"thumbs_up", false)
		for i in 8:
			f.animate(0.0, 0.1)
		var thumb := sk.get_bone_global_pose(sk.find_bone("Thumb2.R")).basis.y.normalized()
		_check(thumb.y > 0.8, "%s: the thumb stands up (%.2f)" % [body, thumb.y])
		var ahead: Vector3 = (at.call("Middle2.R") - at.call("LowerArm.R")).normalized()
		var tip := sk.get_bone_global_pose(sk.find_bone("Middle3.R")).basis.y.normalized()
		_check(tip.dot(ahead) < -0.3, "%s: over closed fingers (%.2f)" % [body, tip.dot(ahead)])
		f.play_action(&"clap", true)
		var apart := INF
		for i in 60:
			f.animate(0.0, 1.0 / 30.0)
			if i > 15:
				for bone: String in ["Middle1", "Middle2", "Middle3"]:
					apart = minf(apart, at.call(bone + ".L").x - at.call(bone + ".R").x)
		_check(apart > 0.0 and apart < 0.3, "%s: the clapping hands meet and never cross (%.3f m)" % [body, apart])
		f.free()


## An uploaded clip's scene, as the content cache builds it: Mixamo bone names, its own skeleton path.
func _test_upload() -> void:
	_check(GSHumanoidActions.profile_bone_of("mixamorig_LeftForeArm") == "LeftLowerArm"
		and GSHumanoidActions.profile_bone_of("thigh_R") == "RightUpperLeg"
		and GSHumanoidActions.profile_bone_of("upper_arm.L") == "LeftUpperArm"
		and GSHumanoidActions.profile_bone_of("mixamorig:Hips") == "Hips"
		and GSHumanoidActions.profile_bone_of("LeftHandIndex1") == "",
		"source bone names are guessed onto the humanoid profile, unknown ones left out")
	var scene := Node3D.new()
	var skel := Skeleton3D.new()
	skel.name = "Skel"
	var arm := Node3D.new()
	arm.name = "Armature"
	scene.add_child(arm)
	arm.add_child(skel)
	var bones := ["mixamorig_Hips", "mixamorig_Spine", "mixamorig_Neck", "mixamorig_Head", "mixamorig_RightArm", "mixamorig_RightForeArm"]
	for b in bones:
		var _i := skel.add_bone(b)
	var player := AnimationPlayer.new()
	scene.add_child(player)
	var anim := Animation.new()
	anim.length = 1.0
	var raise := Quaternion(Vector3.FORWARD, 2.0)
	for b in bones:
		var t := anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, NodePath("Armature/Skel:%s" % b))
		var _a := anim.rotation_track_insert_key(t, 0.0, raise if b == "mixamorig_RightArm" else Quaternion.IDENTITY)
		var _b := anim.rotation_track_insert_key(t, 1.0, raise if b == "mixamorig_RightArm" else Quaternion.IDENTITY)
	var lib := AnimationLibrary.new()
	var _l := lib.add_animation(&"Take", anim)
	var _p := player.add_animation_library(&"", lib)
	var f := GSHumanoidFigure.new()
	add_child(f)
	f.build(GSHumanoidLook.stock(2), 1.8)
	var id := &"action/12/3"
	_check(not GSHumanoidActions.clip_name(id).contains("/"), "a content id makes a clip name without a slash")
	_check(not f.add_action_scene(id, scene, "Missing").ok, "an upload without the named clip is refused")
	var added := f.add_action_scene(id, scene, "Take", true)
	_check(added.ok and added.value == true, "an uploaded clip is added to the body (%s)" % (added.error.message if not added.ok else "ok"))
	var rest := f.skeleton().get_bone_pose_rotation(f.skeleton().find_bone("UpperArm.R"))
	var plays := f.play_action(id, true)
	for i in 6:
		f.animate(0.0, 0.1)
	var moved := f.skeleton().get_bone_pose_rotation(f.skeleton().find_bone("UpperArm.R"))
	_check(plays and rest.angle_to(moved) > 0.3, "and plays on the kit's arm (%.2f rad)" % rest.angle_to(moved))
	f.free()
	scene.free()


func _section(title: String) -> void:
	_section_count += 1
	_line("")
	_line("-- %s" % title)


func _check(condition: bool, what: String) -> void:
	if condition:
		_passed += 1
		_line("   ok   %s" % what)
	else:
		_failed += 1
		_line("  FAIL  %s" % what)


func _line(text: String) -> void:
	print(text)


## The mean speed along the ground of an ankle within 25 mm of its rest height for three frames or more, on a figure carried at
## [param pace]; -1 when none is. GSClipMetrics looks for a foot that is already still, and finds no window in a short stance.
func _low_ankle_speed(pace: float, even: float) -> float:
	var g := GSHumanoidFigure.new()
	add_child(g)
	g.leg_even_time = even
	g.build(GSHumanoidLook.stock(9), 1.372)
	var sk := g.skeleton()
	var dt := 1.0 / 60.0
	var speed := 0.0
	var tracks: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	var feet: Array[int] = [sk.find_bone("Foot.L"), sk.find_bone("Foot.R")]
	var ground := minf((sk.global_transform * sk.get_bone_global_rest(feet[0])).origin.y, (sk.global_transform * sk.get_bone_global_rest(feet[1])).origin.y)
	for i in 180:
		speed = minf(pace, speed + pace / 0.3 * dt)
		g.set_motion({"on_floor": true, "vertical": 0.0, "crouched": false, "aim": 0.0, "velocity": Vector3(0.0, 0.0, -speed)})
		g.position.z -= speed * dt
		g.animate(speed, dt)
		sk.force_update_all_bone_transforms()
		for k in 2:
			var at: Vector3 = sk.global_transform * sk.get_bone_global_pose(feet[k]).origin
			if i >= 30:
				tracks[k].append(at)
	g.queue_free()
	var gone := 0.0
	var steps := 0
	for track in tracks:
		var from := 0
		for i in track.size() + 1:
			if i < track.size() and track[i].y <= ground + 0.025:
				continue
			if i - from >= 3:
				for n in range(from + 1, i):
					gone += Vector2(track[n].x - track[n - 1].x, track[n].z - track[n - 1].z).length()
					steps += 1
			from = i + 1
	return gone / (steps * dt) if steps > 0 else -1.0
