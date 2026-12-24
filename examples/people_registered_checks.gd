extends RefCounted

## The furthest forward a sprinting thigh may swing from hanging (degrees); the clip's own 76 drew a front-split lunge.
const MAX_SPRINT_FLEX := 62.0
## How far (over the leg's length) the planted foot of a sprint may sit ahead of or behind the pelvis; a floor foot sweeps 0.51 of a leg either side of the pelvis today (the brief wants 0.35: needs a shorter, quicker stride and the run-slide check reworked, Nightly).
const MAX_SPRINT_UNDER := 0.40
## The widest a sprint's feet may sit apart sideways, over the leg's length: a sprint runs on one line, never a straddle.
const MAX_SPRINT_SPLAY := 0.6
## How high (metres) a sprint's foot may be and still be on the floor.
const SPRINT_FLOOR := 0.04
## The most a sprinting foot may pitch from its rest pose (degrees); the clip's trailing foot folded flat behind the shin.
const MAX_SPRINT_ANKLE := 40.0

## The suite's registered-body section ([method GSHumanoidAssets.register_body]): a game's own body on the kit rig,
## read from outside the project, swapping LOD0..LOD2 by distance and tinted by the look's top. The body here is a
## stock one re-exported with three detail meshes, so no private art is needed. Reports through the suite's `_check`.

const ID := &"selftest_avatar"
const PATH := "user://people_selftest_registered.glb"

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a registered body")
	suite._check(not GSHumanoidAssets.register_body(ID, "user://nothing_here.glb") and not GSHumanoidAssets.register_body(&"matt", PATH),
		"a missing file or a stock id is refused")
	suite._check(_write_body(), "a stock body re-exported as LOD0..LOD2")
	suite._check(GSHumanoidAssets.register_body(ID, PATH) and GSHumanoidLook.is_body(ID), "registered from outside the project")
	var look := GSHumanoidLook.make(ID, Color("c58a62"), Color("3b2a20"), Color("2050c0"), Color("2f3a4f"))
	var kept := GSHumanoidLook.from_dict(look.to_dict())
	suite._check(look.body == ID and kept != null and kept.body == ID, "a look keeps it, through a dictionary too")

	var f := GSHumanoidFigure.new()
	suite.add_child(f)
	f.build(look, 1.8)
	var meshes := f.find_children("*", "MeshInstance3D", true, false)
	suite._check(f.from_art and f.skeleton() != null and meshes.size() == 1 and f.mesh().name == "LOD0",
		"one mesh instance, the LOD0 (%d instances)" % meshes.size())
	var material := f.mesh().material_override as ShaderMaterial
	suite._check(material != null and material.get_shader_parameter(&"albedo_tex") != null
		and material.get_shader_parameter(&"tint") == look.top and is_equal_approx(material.get_shader_parameter(&"amount"), GSHumanoidAssets.team_tint),
		"its own texture, tinted by the top")
	var cousin := GSHumanoidLook.make(ID, Color("f1d2b6"), Color("8c8c8c"), look.top, Color("2a2f38"))
	suite._check(GSHumanoidAssets.material_for(cousin) == material, "one material per top, whatever the other colours")
	GSHumanoidAssets.set_atlas_mip_bias(-1.5)
	var sharpened := is_equal_approx(float(material.get_shader_parameter(&"mip_bias")), -1.5)
	GSHumanoidAssets.set_atlas_mip_bias(0.0)
	suite._check(sharpened and is_equal_approx(float(material.get_shader_parameter(&"mip_bias")), 0.0),
		"set_atlas_mip_bias reaches a team material already made, and back (a blurred low tier's counter-bias)")
	var view := GSViewArmsMaterial.for_look(look)
	var view_code := view.shader.code if view != null and view.shader != null else ""
	suite._check(view != null and view != material and view.get_shader_parameter(&"albedo_tex") == material.get_shader_parameter(&"albedo_tex")
		and view.get_shader_parameter(&"tint") == look.top and GSViewArmsMaterial.for_look(look) == view,
		"the first-person arms wear the same texture and tint, one material per top")
	suite._check(view_code.contains("cull_disabled") and view_code.contains("instance uniform float draw_lens")
		and view_code.contains("instance uniform float draw_depth"), "both faces of the cut sleeve, and the hands' lens and depth")

	var cap := preload("res://addons/gs_player_char/nodes/gs_view_arms_cap.gd")
	var kit_cut: Vector2 = cap.cut_for(Vector3(-0.185, 0.883, 0.0), Vector3(-0.418, 0.893, 0.0))
	var short_cut: Vector2 = cap.cut_for(Vector3(-0.111, 0.841, 0.0), Vector3(-0.241, 0.847, 0.0))
	suite._check(kit_cut == Vector2(cap.CUT_X, cap.CUT_Y) and short_cut.x < 0.241 and short_cut.x > 0.111 and short_cut.y < 0.841,
		"a shorter arm's shoulder cut stops short of its elbow (%s, the kit's %s)" % [short_cut, kit_cut])

	var near := f.mesh().mesh
	f._pick_detail(GSHumanoidAssets.lod_distances[0] + 1.0)
	var mid := f.mesh().mesh
	f._pick_detail(GSHumanoidAssets.lod_distances[1] + 1.0)
	var far := f.mesh().mesh
	f._pick_detail(1.0)
	suite._check(near != mid and mid != far and f.mesh().mesh == near, "the mesh steps down by distance and back")

	var skeleton := f.skeleton()
	var hand := skeleton.find_bone("LowerArm.L")
	var before := skeleton.get_bone_pose_rotation(hand)
	f.pose(Vector3.ZERO, 0.0, 4.0)
	for i in 20:
		f.animate(4.0, 1.0 / 30.0)
		await suite.get_tree().process_frame
	suite._check(f.clip == GSHumanoidClips.RUN or f.clip == GSHumanoidClips.WALK, "it plays the family clips (%s)" % f.clip)
	suite._check(not skeleton.get_bone_pose_rotation(hand).is_equal_approx(before), "and its bones move")
	_check_stand(skeleton)
	f.queue_free()
	_check_sprint(look)

	suite._check(GSHumanoidAssets.register_body(ID, "") and not GSHumanoidLook.is_body(ID)
		and GSHumanoidLook.make(ID, Color.WHITE, Color.WHITE, Color.WHITE, Color.WHITE).body == GSHumanoidLook.BODIES[0],
		"forgotten again, a look of it draws the first body")
	DirAccess.remove_absolute(PATH)


# A registered body's clips stand up (GSHumanoidAssets.registered_stand): the idle's knee straighter
# and the hips higher, with both ankles where the kit's clip put them; an amount of 0 changes nothing.
func _check_stand(skeleton: Skeleton3D) -> void:
	var base := GSHumanoidAssets.library_for(&"matt", null)
	var rests := GSHumanoidClips.rests_of(skeleton)
	var plain := _leg(GSHumanoidClips.retarget(base, rests, skeleton, 0.0), skeleton)
	var stood := _leg(GSHumanoidClips.retarget(base, rests, skeleton, 1.0), skeleton)
	var ankles_kept: bool = (plain[2] as Vector3).distance_to(stood[2]) < 0.01 and (plain[3] as Vector3).distance_to(stood[3]) < 0.01
	suite._check(stood[0] > plain[0] + 15.0 and stood[1] > plain[1] + 0.02 and ankles_kept,
		"a registered body's idle stands up: knee %.0f to %.0f deg, hips +%.2f m, ankles kept" % [plain[0], stood[0], stood[1] - plain[1]])
	var same := _leg(GSHumanoidClips.retarget(base, rests, skeleton, 0.0), skeleton)
	suite._check(same == plain and GSHumanoidAssets._stand_of(&"matt") == 0.0, "a stand of 0, and every stock body, keeps the kit's stance")


# A registered body sprinting with a rifle holds its head up: the head over the lowest foot stays within
# MIN_SPRINT_HEAD of a walk's (the footage's bots sat at 0.5 to 0.7 of it, a stooped squat).
const MIN_SPRINT_HEAD := 0.9
## The furthest the support hand's grip bone may sit from the fore-end (metres), as the carry-motion check's 0.05 m on a 1.8 m figure, with the hand's own size.
const MAX_SUPPORT_OFF := 0.08
## The feet's spread along the stride at 5.7 m/s, over a leg's length: Fatal Contact's fc_military ran a front split at 2 legs.
const MAX_RUN_STRIDE := 1.1
## And the least, at FC's settings: held to the sprint's 0.32 the gun run stepped more than five times a second (GSHumanoidStand.RUN_REACH).
const MIN_RUN_STRIDE := 0.82
## The knees' sideways distance over the hips' width at 5.7 m/s: a squat with splayed knees was 1.2 and up (1.9 the military) in the real match; the bend now squares them (1.00).
const MAX_RUN_KNEES := 1.15
## FC's gun run (5.7 m/s, not sprinting) leans into the rifle: its head over the lowest foot may sit lower than the sprint's, never a squat's 0.5 to 0.7.
const MIN_RUN_HEAD := 0.85
## The knee of the leg on the floor (degrees, 180 straight) in that gun run: the real match's swat drew 137 to 154, a squat is under 100.
## Measured at the drawn ankle (the shin's end), never the Foot bone: the floor IK bends the leg and leaves the foot control where the clip put it.
const MIN_RUN_STANCE_KNEE := 125.0
## A drawn ankle within this of its rest height (metres, on the 1.372 m test body) is on the floor, as in the stride checks; higher, it is a swing foot. At 0.03 the frame
## after toe-off counted: the ankle 0.014 to 0.029 up and rising 0.9 to 1.6 m/s, its knee already folding for the swing (118 to 124 deg; 128 and up on the floor).
const STANCE_ANKLE := preload("people_run_stride_checks.gd").PLANTED
## The least a registered body's gun run may carry its hips (pelvis over the lowest foot, of the body's drawn height) against a walk's: the kit's run dipped
## them onto every stride (FC real match, swat: 0.40 against the idle's 0.57, a lunge).
const MIN_RUN_HIPS := 0.85


## The most degrees either boot is turned off its rest pose.
func _ankle_off(sk: Skeleton3D) -> float:
	var worst := 0.0
	for side in ["Foot.L", "Foot.R"]:
		var b := sk.find_bone(side)
		worst = maxf(worst, rad_to_deg(sk.get_bone_rest(b).basis.get_rotation_quaternion().angle_to(sk.get_bone_pose_rotation(b))))
	return worst


## How far the support hand sits off the gun's fore-end.
func _support_off(g: GSHumanoidFigure, sk: Skeleton3D, to: Transform3D) -> float:
	var gun: Transform3D = to * sk.get_bone_global_pose(sk.find_bone(GSHumanoidFigure.HAND_BONE)) * g.carry._hand_frame
	var fore: Vector3 = gun * (g.carry.style.support * (g.height / 1.8))
	return (to * sk.get_bone_global_pose(sk.find_bone("Middle1.L")).origin).distance_to(fore)


func _check_sprint(look: GSHumanoidLook) -> void:
	var low := {}
	var hips := {}
	var off := 0.0
	var flex := 0.0
	var stride := 0.0
	var run_stride := 0.0
	var under := 0.0
	var splay := 0.0
	var ankle := 0.0
	var knees := 0.0
	var stance := INF
	var clips := {}
	# The third pass is FC's plain run: 5.7 m/s without sprinting, so the gun run plays, not the sprint (its bots ran that squatting).
	for run_pass: int in 3:
		var speed: float = 2.58 if run_pass == 0 else 5.74
		var g := GSHumanoidFigure.new()
		suite.add_child(g)
		g.build(look, 1.372)
		g.set_hold(GSHumanoidFigure.Hold.GUN)
		g.carry.set_class(&"rifle")
		if run_pass == 2:
			# FC's settings: its full run is the sprint, and the gun run plays up to 8 m/s on a 1.8 m body.
			g.sprint_speed = 6.0
			g.run_clip_max_speed = 8.0
		var motion := {"on_floor": true, "alive": true, "velocity": Vector3(0.0, 0.0, -speed), "aim": 0.0}
		if run_pass == 2:
			motion["sprinting"] = false
		var least := INF
		var pelvis := INF
		for i in 120:
			g.set_motion(motion.duplicate())
			g.animate(speed, 1.0 / 60.0)
			if i < 40:
				continue
			var sk := g.skeleton()
			sk.force_update_all_bone_transforms()
			var to := g._to_figure()
			var head_y: float = (to * sk.get_bone_global_pose(sk.find_bone("Head")).origin).y
			var foot_y := minf((to * sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin).y,
				(to * sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin).y)
			least = minf(least, head_y - foot_y)
			var thighs: float = ((to * sk.get_bone_global_pose(sk.find_bone("UpperLeg.L")).origin).y
				+ (to * sk.get_bone_global_pose(sk.find_bone("UpperLeg.R")).origin).y) * 0.5
			pelvis = minf(pelvis, (thighs - foot_y) / maxf(head_y - foot_y, 0.001))
			if run_pass == 2:
				stance = minf(stance, _stance_knee(sk, to))
			off = maxf(off, _support_off(g, sk, to))
			if speed > 4.0:
				var gait := _gait(sk, to)
				stride = maxf(stride, gait[1])
				splay = maxf(splay, gait[3])
				knees = maxf(knees, gait[4])
				clips[str(g.clip)] = true
				if run_pass == 2:
					run_stride = maxf(run_stride, gait[1])
					continue
				# The thigh swing, the planted foot and the boot are the sprint's limits; the gun run has its own stance knee check.
				flex = maxf(flex, gait[0])
				under = maxf(under, gait[2])
				ankle = maxf(ankle, _ankle_off(sk))
		low[run_pass] = least
		hips[run_pass] = pelvis
		g.queue_free()
	var ratio: float = float(low[1]) / maxf(float(low[0]), 0.001)
	suite._check(ratio >= MIN_SPRINT_HEAD, "a sprint with a rifle keeps the head up, not a squat (%.2f of a walk's head height, least %.2f)" % [ratio, MIN_SPRINT_HEAD])
	var run: float = float(low[2]) / maxf(float(low[0]), 0.001)
	suite._check(run >= MIN_RUN_HEAD and stance >= MIN_RUN_STANCE_KNEE and stance < INF,
		"a registered body's gun run at 5.7 m/s keeps the head up and the stance leg long, not a squat (%.2f of a walk's head height, least %.2f; stance knee %.0f deg, least %.0f; clips %s)" \
		% [run, MIN_RUN_HEAD, stance, MIN_RUN_STANCE_KNEE, clips.keys()])
	var dip: float = float(hips[2]) / maxf(float(hips[0]), 0.001)
	suite._check(dip >= MIN_RUN_HIPS, "a registered body's gun run at 5.7 m/s carries its hips, not a lunge onto each stride (least %.2f of a walk's hip height, least %.2f)" % [dip, MIN_RUN_HIPS])
	suite._check(flex <= MAX_SPRINT_FLEX, "a registered body's sprint thigh swings no further forward than a run's (%.1f degrees, cap %.0f; feet spread %.2f, planted foot %.2f of a leg off the pelvis)" % [flex, MAX_SPRINT_FLEX, stride, under])
	suite._check(under <= MAX_SPRINT_UNDER, "a registered body's sprint plants its stance foot under the pelvis (%.2f of a leg off, cap %.2f)" % [under, MAX_SPRINT_UNDER])
	suite._check(splay <= MAX_SPRINT_SPLAY, "a registered body's sprinting legs never splay sideways (feet %.2f of a leg apart, cap %.2f)" % [splay, MAX_SPRINT_SPLAY])
	suite._check(stride <= MAX_RUN_STRIDE, "a registered body's run at 5.7 m/s never splits its legs (feet %.2f of a leg apart along the stride, cap %.2f; clips %s)" % [stride, MAX_RUN_STRIDE, clips.keys()])
	suite._check(run_stride >= MIN_RUN_STRIDE, "a registered body's gun run takes a stride, not quick short steps (feet %.2f of a leg apart along it, least %.2f)" % [run_stride, MIN_RUN_STRIDE])
	suite._check(knees <= MAX_RUN_KNEES, "a registered body's run keeps its knees over its feet, not splayed out (knees %.2f of the hips' width apart, cap %.2f)" % [knees, MAX_RUN_KNEES])
	suite._check(ankle <= MAX_SPRINT_ANKLE, "a registered body's sprinting boot never folds flat behind the shin (%.1f degrees off its rest pose, cap %.0f)" % [ankle, MAX_SPRINT_ANKLE])
	suite._check(off < MAX_SUPPORT_OFF, "a registered body's support hand stays on the rifle's fore-end walking and sprinting (worst %.3f m off, cap %.2f)" % [off, MAX_SUPPORT_OFF])


## The knee angle (degrees) of the leg whose drawn ankle (the shin's end) is lower, or INF when that ankle is a swing foot off the floor.
func _stance_knee(sk: Skeleton3D, to: Transform3D) -> float:
	var best := INF
	var low := INF
	for side in [".L", ".R"]:
		var lower := sk.find_bone("LowerLeg" + side)
		var end := sk.get_bone_global_rest(lower).affine_inverse() * sk.get_bone_global_rest(sk.find_bone("Foot" + side)).origin
		var hip: Vector3 = to * sk.get_bone_global_pose(sk.find_bone("UpperLeg" + side)).origin
		var knee: Vector3 = to * sk.get_bone_global_pose(lower).origin
		var ankle: Vector3 = to * sk.get_bone_global_pose(lower) * end
		if ankle.y < low:
			low = ankle.y
			best = rad_to_deg((hip - knee).angle_to(ankle - knee))
	var rest_ankle := (to * sk.get_bone_global_rest(sk.find_bone("Foot.L")).origin).y
	return best if low < rest_ankle + STANCE_ANKLE else INF


## One sprint frame's legs: the largest forward thigh swing from hanging (degrees, either leg), the feet's spread along the stride over the leg's length, and
## how far the planted (lower) foot sits ahead of or behind the pelvis over the leg's length, and the feet's spread sideways over the leg's length.
func _gait(sk: Skeleton3D, to: Transform3D) -> Array:
	var pos := func(n: String) -> Vector3: return to * sk.get_bone_global_pose(sk.find_bone(n)).origin
	var flex := 0.0
	var leg := 0.0
	var feet: Array[Vector3] = []
	for side in ["L", "R"]:
		var hip: Vector3 = pos.call("UpperLeg." + side)
		var knee: Vector3 = pos.call("LowerLeg." + side)
		var foot: Vector3 = pos.call("Foot." + side)
		var thigh := knee - hip
		# Forward is -z; the swing is the thigh's angle from straight down in the sagittal plane.
		flex = maxf(flex, rad_to_deg(atan2(-thigh.z, -thigh.y)))
		leg = (knee - hip).length() + (foot - knee).length()
		feet.append(foot)
	var hips: Vector3 = (pos.call("UpperLeg.L") as Vector3).lerp(pos.call("UpperLeg.R"), 0.5)
	var width := absf((pos.call("UpperLeg.L") as Vector3).x - (pos.call("UpperLeg.R") as Vector3).x)
	var knees := absf((pos.call("LowerLeg.L") as Vector3).x - (pos.call("LowerLeg.R") as Vector3).x) / maxf(width, 0.001)
	var planted: Vector3 = feet[0] if feet[0].y < feet[1].y else feet[1]
	# Only a foot on the floor counts as planted: a foot a hand's breadth up is a swing foot at touchdown or lift-off.
	var on_floor: bool = planted.y < SPRINT_FLOOR
	# The splay is over the rest leg: the posed sum shrinks as the swing knee folds and its IK control sits behind the shin's end (a raised gun run read
	# its feet, at the hips' own width, as 0.62 of a 0.39 m "leg" on a 0.50 m one).
	var rest := 0.0
	for pair in [["UpperLeg.R", "LowerLeg.R"], ["LowerLeg.R", "Foot.R"]]:
		rest += sk.get_bone_global_rest(sk.find_bone(pair[0])).origin.distance_to(sk.get_bone_global_rest(sk.find_bone(pair[1])).origin)
	return [flex, absf(feet[0].z - feet[1].z) / leg, absf(planted.z - hips.z) / leg if on_floor else 0.0, absf(feet[0].x - feet[1].x) / maxf(rest, leg), knees]


# The idle's first key: left knee angle in degrees, body height, and both drawn ankles.
func _leg(library: AnimationLibrary, skeleton: Skeleton3D) -> Array:
	var g := GSHumanoidPoseMath._globals(GSHumanoidPoseMath._locals(library.get_animation(GSHumanoidClips.IDLE), 0.0, skeleton), skeleton)
	var out: Array = []
	for side in [".L", ".R"]:
		var thigh := skeleton.find_bone("UpperLeg" + side)
		var knee := skeleton.find_bone("LowerLeg" + side)
		var anchor := skeleton.get_bone_global_rest(knee).affine_inverse() * skeleton.get_bone_global_rest(skeleton.find_bone("Foot" + side)).origin
		var k: Vector3 = (g[knee] as Transform3D).origin
		var ankle: Vector3 = (g[knee] as Transform3D) * anchor
		if out.is_empty():
			out.append(rad_to_deg(((g[thigh] as Transform3D).origin - k).angle_to(ankle - k)))
			out.append((g[skeleton.find_bone("Body")] as Transform3D).origin.y)
		out.append(ankle)
	return out


# Matt's body with its mesh renamed LOD0 and two copies beside it, as a game's prepared avatar is laid out.
func _write_body() -> bool:
	var root := (load(GSHumanoidAssets.body_path(&"matt")) as PackedScene).instantiate()
	var mesh := root.find_children("*", "MeshInstance3D", true, false).front() as MeshInstance3D
	mesh.name = "LOD0"
	# Named as another exporter would: the figure must find the clips' path anyway.
	var skeleton := root.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	skeleton.get_parent().name = "Armature"
	# A prepared avatar carries no clips (and the stock ones' paths no longer resolve after the rename).
	for player in root.find_children("*", "AnimationPlayer", true, false):
		player.free()
	for i in range(1, 3):
		var copy := mesh.duplicate() as MeshInstance3D
		copy.name = "LOD%d" % i
		copy.mesh = mesh.mesh.duplicate()
		mesh.get_parent().add_child(copy)
		copy.owner = root
	# A prepared avatar carries its painted texture on the mesh, where the stock bodies use the shared atlas.
	var image := GSHumanoidAssets.load_texture(GSHumanoidAssets.directory().path_join("atlas_people.png")).get_image()
	if image.is_compressed():
		var _plain := image.decompress()
	var painted := StandardMaterial3D.new()
	painted.albedo_texture = ImageTexture.create_from_image(image)
	mesh.mesh.surface_set_material(0, painted)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var ok := doc.append_from_scene(root, state) == OK and doc.write_to_filesystem(state, PATH) == OK
	root.free()
	return ok and _restore_bone_names()


# The exporter writes "LowerArm.L" as "LowerArm_L" (a node name may not hold a dot); a prepared avatar keeps the
# dot, so the JSON chunk gets it back. Same length, so the chunk sizes stand.
func _restore_bone_names() -> bool:
	var bytes := FileAccess.get_file_as_bytes(PATH)
	var size := bytes.decode_u32(12)
	var json := bytes.slice(20, 20 + size).get_string_from_utf8().replace("_L\"", ".L\"").replace("_R\"", ".R\"").to_utf8_buffer()
	if json.size() != size:
		return false
	for i in size:
		bytes[20 + i] = json[i]
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(bytes)
	return file.get_error() == OK
