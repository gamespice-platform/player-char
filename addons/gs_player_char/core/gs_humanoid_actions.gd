class_name GSHumanoidActions
extends RefCounted

## The starter emotes, poses and gestures of GameSpice User Avatar (the site's BUILTIN_AVATAR_ACTIONS ids)
## as clips on the people's rig, and the path an uploaded humanoid clip takes onto it.
## Poses are bone directions from the idle's first frame; `wave` is CC0 (README.md).

## Ids with a clip made here; `wave` is the kit's. `sit` is on the ground: the real sit ([constant GSHumanoidClips.SIT]) is a
## chair's, for a seated driver, and without the chair it reads as a squat.
const MADE: Array[StringName] = [&"point", &"thumbs_up", &"shrug", &"cheer", &"dance", &"clap", &"bow",
	&"salute", &"arms_crossed", &"hands_on_hips", &"nod", &"sit"]

## Ids played as the whole body (the legs too), only while standing still; the rest are the upper
## body over whatever the legs are doing.
const FULL_BODY: Array[StringName] = [&"sit", &"dance"]

## Seconds of each made clip. A looping one is a cycle, a held pose one second of the same pose.
const LENGTHS := {
	&"point": 1.4, &"thumbs_up": 2.0, &"shrug": 1.6, &"cheer": 2.0, &"dance": 1.6, &"clap": 1.0,
	&"bow": 2.0, &"salute": 1.0, &"arms_crossed": 1.0, &"hands_on_hips": 1.0, &"nod": 1.6, &"sit": 1.0,
}

## Set on an uploaded clip ([method from_upload]): whether it moves the legs or the hips, so it plays as the whole body.
const META_FULL_BODY := &"full_body"
## Set on the clip of an action in [constant HAND_ACTIONS].
const META_HANDS := &"hands"
## The dance's hip height over the ankle as a share of the leg, and how much of it a beat's dip takes.
const DANCE_STAND := 0.985
const DANCE_DIP := 0.045

const FPS := 20.0
## The actions whose hands are part of the pose: their clips also turn [constant HAND_BONES], which every other overlay leaves
## to the pose under it (a swing would open the hand that holds the gun).
const HAND_ACTIONS: Array[StringName] = [&"clap", &"thumbs_up", &"salute", &"shrug"]
const HAND_BONES: Array[String] = ["Index1", "Index2", "Index3", "Middle1", "Middle2", "Middle3", "Pinky1", "Pinky2", "Pinky3",
	"Thumb1", "Thumb2"]
## How far each hand stands off the middle line in the clap, as a fraction of the forearm: together and apart.
const CLAP_MET := 0.08
const CLAP_APART := 0.95
## Swings a second of the wave's forearm.
const WAVE_HZ := 1.8
## Seconds the cheer's arms wait before they rise: a held gun is on its way to the back until then.
const CHEER_WAIT := 0.2

## Which kit bone a humanoid profile bone is, for [method rename_humanoid]. The kit has no hand
## bone and hangs its feet off the root, so neither is mapped.
const KIT_BONES := {
	"Hips": "Hips", "Spine": "Abdomen", "Chest": "Torso", "Neck": "Neck", "Head": "Head",
	"LeftShoulder": "Shoulder.L", "LeftUpperArm": "UpperArm.L", "LeftLowerArm": "LowerArm.L",
	"LeftUpperLeg": "UpperLeg.L", "LeftLowerLeg": "LowerLeg.L",
	"RightShoulder": "Shoulder.R", "RightUpperArm": "UpperArm.R", "RightLowerArm": "LowerArm.R",
	"RightUpperLeg": "UpperLeg.R", "RightLowerLeg": "LowerLeg.R",
}


## The clip name an action id plays: the kit's `wave`, else `act_<id>`.
static func clip_name(id: StringName) -> StringName:
	match id:
		&"wave":
			return GSHumanoidClips.WAVE
	# An uploaded id is a content id (action/12/3); a slash would name an animation library.
	return StringName("act_" + String(id).replace("/", "_"))


## Whether [param id] replaces the legs' clip while it plays.
static func is_full_body(id: StringName) -> bool:
	return FULL_BODY.has(id)


## [param library] (in place) with a clip for each of [constant MADE], built from [param idle] on
## [param skeleton] (the clip body's). Returns it.
static func add_to(library: AnimationLibrary, idle: Animation, skeleton: Skeleton3D) -> AnimationLibrary:
	if library == null or idle == null or skeleton == null:
		return library
	for id in MADE:
		var name := clip_name(id)
		if library.has_animation(name):
			library.remove_animation(name)
		var _a := library.add_animation(name, _build(id, idle, skeleton))
	return _build_hung_wave(library, idle, skeleton)


## The kit's wave swings a straight left arm and leaves the right where its idle has it, far out from the body. Its left arm
## is posed again here, bent at the elbow with the forearm waving, and the right one hangs.
static func _build_hung_wave(library: AnimationLibrary, idle: Animation, skeleton: Skeleton3D) -> AnimationLibrary:
	if library.has_animation(GSHumanoidClips.WAVE):
		var wave := _build_hung_right(library.get_animation(GSHumanoidClips.WAVE), idle, skeleton)
		library.remove_animation(GSHumanoidClips.WAVE)
		var _w := library.add_animation(GSHumanoidClips.WAVE, wave)
	return library


## A copy of [param source] with the right arm hanging ([method _build_hung_arms]) through all of it.
static func _build_hung_right(source: Animation, idle: Animation, skeleton: Skeleton3D) -> Animation:
	var out := source.duplicate(true) as Animation  # perf-lint: allow alloc one copy per avatar library build
	var g := GSHumanoidClips._globals(GSHumanoidClips._locals(idle, 0.0, skeleton), skeleton)
	_build_hung_arms(g, skeleton)
	var hung := GSHumanoidClips._back_to_locals(g, skeleton)
	for t in out.get_track_count():
		if out.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(out.track_get_path(t).get_concatenated_subnames())
		if bone not in ["UpperArm.R", "LowerArm.R", "UpperArm.L", "LowerArm.L"]:
			continue
		var i := skeleton.find_bone(bone)
		if bone.ends_with(".L"):
			# The kit's keys are too few for the swing: the track is written again at the made clips' rate.
			while out.track_get_key_count(t) > 0:
				out.track_remove_key(t, 0)
			var frames := int(ceil(out.length * FPS))
			for frame in frames + 1:
				var time := out.length * float(frame) / float(frames)
				var posed: Transform3D = _build_wave_locals(g, skeleton, time, out.length)[i]
				var _k := out.rotation_track_insert_key(t, time, posed.basis.get_rotation_quaternion().normalized())
			continue
		var local: Transform3D = hung[i]
		for key in out.track_get_key_count(t):
			out.track_set_key_value(t, key, local.basis.get_rotation_quaternion().normalized())
	return out


## The bone locals of the wave at [param t] seconds, from the hung pose [param hung]: the elbow out beside the shoulder, the
## forearm up and swinging side to side, the palm ahead.
static func _build_wave_locals(hung: Array, skeleton: Skeleton3D, t: float, length: float) -> Array:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	var g := hung.duplicate()  # perf-lint: allow alloc one pose per key of the wave, once per avatar library build
	var k := minf(smoothstep(0.0, 0.3, t), smoothstep(0.0, 0.3, length - t))
	var swing := sin(TAU * WAVE_HZ * t)
	_arm(g, skeleton, ".L", Vector3(0.85, -0.2, 0.35), Vector3(0.12 + 0.36 * swing, 1.0, 0.2), k)
	_build_roll_hand(g, skeleton, ".L", Vector3.LEFT, k)
	return GSHumanoidClips._back_to_locals(g, skeleton)


## [param animation] renamed from [param bone_map]'s bones to the kit's, rotation only, ready for
## [method GSHumanoidClips.retarget]. Returns {"animation", "rests"}; the rigs must share a
## stance, or a T-pose upload bends the arms.
static func rename_humanoid(animation: Animation, bone_map: BoneMap, source_rests: Dictionary) -> Dictionary:
	var out := Animation.new()
	out.length = animation.length
	out.loop_mode = animation.loop_mode
	var rests := {}
	if bone_map == null:
		return {"animation": out, "rests": rests}
	var prefix := GSHumanoidClips._skeleton_prefix(animation)
	for t in animation.get_track_count():
		if animation.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var source := String(animation.track_get_path(t).get_concatenated_subnames())
		var profile := String(bone_map.find_profile_bone_name(StringName(source)))
		if not KIT_BONES.has(profile):
			continue
		var kit: String = KIT_BONES[profile]
		var nt := out.add_track(Animation.TYPE_ROTATION_3D)
		out.track_set_path(nt, NodePath("%s:%s" % [prefix, kit]))
		for k in animation.track_get_key_count(t):
			var _i := out.rotation_track_insert_key(nt, animation.track_get_key_time(t, k), animation.track_get_key_value(t, k))
		if source_rests.has(source):
			rests[kit] = source_rests[source]
	return {"animation": out, "rests": rests}


## The site's cap on an uploaded clip's length, in seconds.
const MAX_UPLOAD_LENGTH := 30.0
## Fewer named bones than this is not a humanoid clip, or a skeleton nobody could map.
const MIN_UPLOAD_BONES := 4
## Loaded by path when an upload arrives: it reads this script's own constants.
const UPLOAD_SCRIPT := "res://addons/gs_player_char/core/gs_humanoid_upload.gd"

const _CORE_BONES := {"hips": "Hips", "hip": "Hips", "pelvis": "Hips", "spine": "Spine", "spine1": "Chest", "chest": "Chest",
	"spine2": "UpperChest", "upperchest": "UpperChest", "neck": "Neck", "head": "Head"}
const _SIDE_BONES := {"shoulder": "Shoulder", "clavicle": "Shoulder", "arm": "UpperArm", "upperarm": "UpperArm",
	"forearm": "LowerArm", "lowerarm": "LowerArm", "hand": "Hand", "upleg": "UpperLeg", "upperleg": "UpperLeg",
	"thigh": "UpperLeg", "leg": "LowerLeg", "lowerleg": "LowerLeg", "shin": "LowerLeg", "calf": "LowerLeg", "foot": "Foot"}

static var _rig_prefix := RegEx.create_from_string("(?i)^(mixamorig[0-9]*|bip01|bip)[_. -]?")
## How a bone's name marks its side, tried in order.
static var _side_marks: Array[RegEx] = [
	RegEx.create_from_string("(?i)^(left|right)"), RegEx.create_from_string("(?i)(left|right)$"),
	RegEx.create_from_string("(?i)[_. -]([lr])$"), RegEx.create_from_string("(?<=[a-z0-9])([LR])$"),
	RegEx.create_from_string("(?i)^([lr])[_. -]")]


## The humanoid profile bone [param bone] names, or "": the profile's own names, Mixamo (`mixamorig:LeftForeArm`),
## 3ds Max (`Bip01 L Thigh`), and a side marked at either end (`upper_arm.L`, `thigh_R`, `l_shin`, `arm-left`, `ThighL`):
## the names the site accepts in an action file. A name outside these (fingers, toes, twists) is not trusted.
static func profile_bone_of(bone: String) -> String:
	var n: String = bone.replace("|", ":").replace("/", ":").split(":")[-1]
	n = _rig_prefix.sub(n, "")
	var side := ""
	for mark in _side_marks:
		var found := mark.search(n)
		if found == null:
			continue
		side = "Left" if found.get_string(1).to_lower().begins_with("l") else "Right"
		n = n.erase(found.get_start(), found.get_end() - found.get_start())
		break
	var plain := n.to_lower().replace("_", "").replace(".", "").replace(" ", "").replace("-", "")
	if side == "":
		return _CORE_BONES.get(plain, "")
	return side + String(_SIDE_BONES[plain]) if _SIDE_BONES.has(plain) else ""


## A [BoneMap] over [SkeletonProfileHumanoid] for [param skeleton]'s bones, by [method profile_bone_of].
static func humanoid_bone_map(skeleton: Skeleton3D) -> BoneMap:
	var map := BoneMap.new()
	map.profile = SkeletonProfileHumanoid.new()
	for i in skeleton.get_bone_count():
		var source := skeleton.get_bone_name(i)
		var profile := profile_bone_of(source)
		if profile != "" and map.get_skeleton_bone_name(StringName(profile)) == &"":
			map.set_skeleton_bone_name(StringName(profile), StringName(source))
	return map


## The clip [param clip] of an uploaded action's scene moved onto [param skeleton], tracks under
## [param prefix], posed from [param idle]'s first frame (`gs_humanoid_upload.gd`). Fails with no such clip, a clip over
## [constant MAX_UPLOAD_LENGTH], or a rig with fewer than [constant MIN_UPLOAD_BONES] of [constant KIT_BONES]' bones.
static func from_upload(scene: Node, clip: String, skeleton: Skeleton3D, prefix: String, loop: bool, idle: Animation = null) -> GSResult:
	if scene == null or skeleton == null:
		return GSResult.fail(GSError.CODE_STATE, "no scene or no skeleton")
	var players := scene.find_children("*", "AnimationPlayer", true, false)
	if players.is_empty():
		return GSResult.fail(GSError.CODE_INVALID, "the upload has no animation")
	var player := players.front() as AnimationPlayer
	if not player.has_animation(clip):
		return GSResult.fail(GSError.CODE_INVALID, "the upload has no clip of that name", clip)
	var source := player.get_animation(clip)
	if source.length <= 0.0 or source.length > MAX_UPLOAD_LENGTH:
		return GSResult.fail(GSError.CODE_INVALID, "the clip's length is out of range", str(source.length))
	var made: GSResult = (load(UPLOAD_SCRIPT) as GDScript).call(&"retarget", scene, player, source, skeleton, prefix, idle)
	if made.ok:
		(made.value as Animation).loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	return made


static func _build(id: StringName, idle: Animation, skeleton: Skeleton3D) -> Animation:
	var length: float = LENGTHS[id]
	var made := Animation.new()
	made.length = length
	made.loop_mode = Animation.LOOP_LINEAR if FULL_BODY.has(id) else Animation.LOOP_NONE
	if HAND_ACTIONS.has(id):
		made.set_meta(META_HANDS, true)
	var prefix := GSHumanoidClips._skeleton_prefix(idle)
	var tracks := {}
	for i in skeleton.get_bone_count():
		var path := NodePath("%s:%s" % [prefix, skeleton.get_bone_name(i)])
		var rt := made.add_track(Animation.TYPE_ROTATION_3D)
		made.track_set_path(rt, path)
		var pt := made.add_track(Animation.TYPE_POSITION_3D)
		made.track_set_path(pt, path)
		tracks[i] = [rt, pt]
	var frames := int(ceil(length * FPS))
	for frame in frames + 1:
		var time := length * float(frame) / float(frames)
		var g := GSHumanoidClips._globals(GSHumanoidClips._locals(idle, 0.0, skeleton), skeleton)
		_pose(id, g, skeleton, time, length)
		var locals := GSHumanoidClips._back_to_locals(g, skeleton)
		for i in locals.size():
			var local: Transform3D = locals[i]
			var _r := made.rotation_track_insert_key(tracks[i][0], time, local.basis.get_rotation_quaternion().normalized())
			var _p := made.position_track_insert_key(tracks[i][1], time, local.origin)
	return made


## Bones moved into [param id]'s pose at [param t] seconds. [param k] eases a one-shot in and out
## so its ends are the idle with its arms hanging ([method _build_hung_arms]); a held pose and a loop are at full strength throughout.
static func _pose(id: StringName, g: Array, sk: Skeleton3D, t: float, length: float) -> void:
	var held := id == &"salute" or id == &"arms_crossed" or id == &"hands_on_hips" or id == &"clap" or id == &"dance" or id == &"sit"
	var k := 1.0 if held else minf(smoothstep(0.0, 0.25, t), smoothstep(0.0, 0.25, length - t))
	var phase := TAU * t / length
	_build_hung_arms(g, sk)
	match id:
		&"point":
			_arm(g, sk, ".R", Vector3(0.12, 0.08, 1.0), Vector3(0.08, 0.1, 1.0), k)
		&"thumbs_up", &"shrug", &"nod", &"salute", &"sit":
			_build_gesture(id, g, sk, k, phase)
		&"cheer":
			# Fists thrown up from the shoulders to overhead and back, three times.
			var rise := minf(smoothstep(CHEER_WAIT, CHEER_WAIT + 0.25, t), smoothstep(0.0, 0.3, length - t))
			var pump := 0.5 - 0.5 * cos(TAU * 3.0 * clampf((t - CHEER_WAIT) / (length - CHEER_WAIT - 0.1), 0.0, 1.0))
			for side: String in [".L", ".R"]:
				_arm(g, sk, side, Vector3(0.8, -0.45, 0.3).lerp(Vector3(0.45, 0.9, 0.1), pump),
					Vector3(0.05, 1.0, 0.25).lerp(Vector3(0.2, 1.0, 0.05), pump), rise)
		&"clap":
			# Held together for a moment each beat, or the meeting falls between two drawn frames.
			var c := smoothstep(0.15, 0.95, 0.5 + 0.5 * cos(phase * 2.0))
			for side: String in [".L", ".R"]:
				_build_clap_arm(g, sk, side, c)
		&"bow":
			var bend := smoothstep(0.0, 0.35, t) * smoothstep(0.0, 0.35, length - t)
			_bend(g, sk, "Abdomen", deg_to_rad(28.0) * bend)
			_bend(g, sk, "Torso", deg_to_rad(30.0) * bend)
			_bend(g, sk, "Neck", deg_to_rad(10.0) * bend)
			# The arms keep hanging straight down: turned with the back, they stood out behind it.
			for side: String in [".L", ".R"]:
				_arm(g, sk, side, Vector3(0.16, -1.0, 0.0), Vector3(0.08, -1.0, 0.08), bend)
		&"arms_crossed":
			# The elbows ahead of the body, so the forearms lie on the chest rig and not in it, the left one over the right.
			_arm(g, sk, ".R", Vector3(0.15, -0.76, 0.62), Vector3(-0.97, 0.04, 0.1))
			_arm(g, sk, ".L", Vector3(0.15, -0.72, 0.68), Vector3(-0.96, 0.16, 0.24))
		&"hands_on_hips":
			for side: String in [".L", ".R"]:
				_arm(g, sk, side, Vector3(0.87, -0.43, -0.25), Vector3(-0.7, -0.63, 0.35))
		&"dance":
			_dance(g, sk, phase)


## The thumbs up, the salute, the shrug, the nod and the ground sit at [param phase] of their clip, eased by [param k].
static func _build_gesture(id: StringName, g: Array, sk: Skeleton3D, k: float, phase: float) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	match id:
		&"thumbs_up":
			# The fist held out level beside the chest, so the thumb stands clear of the body from the front and the side.
			_arm(g, sk, ".R", Vector3(0.6, -0.5, 0.5), Vector3(0.3, 0.2 + 0.08 * sin(phase * 2.0), 1.0), k)
			_build_roll_hand(g, sk, ".R", Vector3.UP, k)
			_build_thumb_fist(g, sk, ".R", k)
			# The other arm straight down the side.
			_arm(g, sk, ".L", Vector3(0.12, -1.0, 0.0), Vector3(0.04, -1.0, 0.05), k)
		&"salute":
			_arm(g, sk, ".R", Vector3(0.9, 0.16, 0.32), Vector3(-0.68, 0.79, 0.12))
			# Palm down and a little ahead, the hand flat on along the forearm to the brow.
			_build_roll_hand(g, sk, ".R", Vector3(0.0, -0.6, -0.8), 1.0)
			_build_flat_hand(g, sk, ".R", Vector3(0.82, 0.52, 0.16), 1.0)
			# The other arm straight down the side.
			_arm(g, sk, ".L", Vector3(0.12, -1.0, 0.0), Vector3(0.04, -1.0, 0.05))
		&"shrug":
			# The shoulders up, the elbows by the ribs, the forearms out with the palms up, the head on one side.
			for side: String in [".L", ".R"]:
				var o := 1.0 if side == ".L" else -1.0
				_lift_shoulder(g, sk, side, 0.6 * k)
				_arm(g, sk, side, Vector3(0.18, -1.0, 0.0), Vector3(0.8, 0.08, 0.6), k)
				_build_roll_hand(g, sk, side, Vector3(0.6 * o, 0.0, -0.8), k)
				_build_flat_hand(g, sk, side, Vector3(0.85 * o, 0.0, 0.5), k)
			var neck := sk.find_bone("Neck")
			if neck >= 0:
				GSHumanoidClips._move_subtree(g, sk, neck, GSHumanoidClips._about(g[neck].origin, Basis(Vector3.BACK, deg_to_rad(14.0) * k)))
		&"nod":
			# Two dips of the head.
			var dip := (0.5 - 0.5 * cos(phase * 2.0)) * k
			_bend(g, sk, "Torso", deg_to_rad(8.0) * dip)
			_bend(g, sk, "Neck", deg_to_rad(20.0) * dip)
			_bend(g, sk, "Head", deg_to_rad(25.0) * dip)
		&"sit":
			_build_sit(g, sk)


## On the ground: the knees up, the feet flat ahead, the hands on the knees, the back a little reclined. The hips come down
## to where the feet stay at the height they stood at.
static func _build_sit(g: Array, sk: Skeleton3D) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	var body := sk.find_bone("Body")
	var thigh := sk.find_bone("UpperLeg.L")
	var knee := sk.find_bone("LowerLeg.L")
	var foot := sk.find_bone("Foot.L")
	if body < 0 or thigh < 0 or knee < 0 or foot < 0:
		return
	var upper: float = (g[knee].origin - g[thigh].origin).length()
	var lower: float = (g[foot].origin - g[knee].origin).length()
	var thigh_dir := Vector3(0.0, 0.56, 0.83).normalized()
	var shin_dir := Vector3(0.0, -0.75, 0.66).normalized()
	# The hip's height over the ankle, standing now and seated then.
	var stood: float = g[thigh].origin.y - g[foot].origin.y
	var seated := -(upper * thigh_dir.y + lower * shin_dir.y)
	var ankles := {}
	for side: String in [".L", ".R"]:
		ankles[side] = g[sk.find_bone("Foot" + side)].origin.y
	GSHumanoidClips._move_subtree(g, sk, body, Transform3D(Basis.IDENTITY, Vector3(0.0, seated - stood, 0.0)))
	for side: String in [".L", ".R"]:
		# A foot hung off the root stayed: it comes down too first, or the shin is read from the lowered knee to a foot still
		# at its old height, and is laid pointing up.
		var hung := sk.find_bone("Foot" + side)
		GSHumanoidClips._move_subtree(g, sk, hung, Transform3D(Basis.IDENTITY, Vector3(0.0, ankles[side] + seated - stood - g[hung].origin.y, 0.0)))
		var o := 1.0 if side == ".L" else -1.0
		GSHumanoidClips._place_leg(g, sk, side, Vector3(0.12 * o, thigh_dir.y, thigh_dir.z), shin_dir, lower)
		# A foot hung off the root does not move with the body; one under it did, and is put back.
		var at := sk.find_bone("Foot" + side)
		GSHumanoidClips._move_subtree(g, sk, at, Transform3D(Basis.IDENTITY, Vector3(0.0, ankles[side] - g[at].origin.y, 0.0)))
	_bend(g, sk, "Abdomen", deg_to_rad(-8.0))
	for side: String in [".L", ".R"]:
		_arm(g, sk, side, Vector3(0.25, -0.7, 0.65), Vector3(-0.12, 0.0, 0.95))


## A two-beat step: the hips swing over one foot and dip on each beat while the other foot lifts and taps down, the chest
## turns against them and the bent arms pump in turn.
static func _dance(g: Array, sk: Skeleton3D, phase: float) -> void:
	var sway := sin(phase)
	_build_dance_legs(g, sk, sway, 0.5 + 0.5 * cos(phase * 2.0))
	var torso := sk.find_bone("Torso")
	if torso >= 0:
		var turn := Basis(Vector3.UP, 0.3 * sway) * Basis(Vector3.BACK, 0.1 * sway)
		GSHumanoidClips._move_subtree(g, sk, torso, GSHumanoidClips._about(g[torso].origin, turn))
	_bend(g, sk, "Neck", deg_to_rad(8.0) * cos(phase * 2.0))
	for side: String in [".L", ".R"]:
		var lift := 0.5 + 0.5 * sin(phase if side == ".L" else phase + PI)
		_arm(g, sk, side, Vector3(0.65, -0.8 + 0.75 * lift, 0.35), Vector3(0.15, 0.25 + 0.75 * lift, 0.65))


## The dance's hips and feet: [param sway] -1 to 1 is whose foot the weight is over (left at 1), [param dip] 0 to 1 how far
## the knees give.
static func _build_dance_legs(g: Array, sk: Skeleton3D, sway: float, dip: float) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	var body := sk.find_bone("Body")
	var thigh := sk.find_bone("UpperLeg.L")
	var knee := sk.find_bone("LowerLeg.L")
	var foot := sk.find_bone("Foot.L")
	if body < 0 or thigh < 0 or knee < 0 or foot < 0 or sk.find_bone("Foot.R") < 0:
		return
	var lower: float = (g[foot].origin - g[knee].origin).length()
	var leg: float = (g[knee].origin - g[thigh].origin).length() + lower
	var ankles := {".L": g[foot].origin, ".R": g[sk.find_bone("Foot.R")].origin}
	var hips: Vector3 = g[body].origin
	# The hips up from the idle's bent knees to a nearly straight leg, by the leg's own length: a drop from the idle was a squat.
	var stand: float = g[thigh].origin.y - g[foot].origin.y
	var by := Vector3(0.1 * sway * leg, leg * (DANCE_STAND - DANCE_DIP * dip) - stand, 0.0)
	GSHumanoidClips._move_subtree(g, sk, body, GSHumanoidClips._about(hips, Basis(Vector3.BACK, 0.08 * sway)))
	GSHumanoidClips._move_subtree(g, sk, body, Transform3D(Basis.IDENTITY, by))
	for side: String in [".L", ".R"]:
		var o := 1.0 if side == ".L" else -1.0
		var at := sk.find_bone("Foot" + side)
		var stood: Vector3 = ankles[side]
		# A foot hung off the root stayed where it was: it goes with the hips first, or the shin is read from a moved knee.
		GSHumanoidClips._move_subtree(g, sk, at, Transform3D(Basis.IDENTITY, stood + by - g[at].origin))
		var free := smoothstep(0.1, 0.9, -sway * o)
		var step := Vector3((0.06 + 0.08 * free) * o, 0.1 * free, 0.08 * free) * leg
		GSHumanoidClips._leg_to(g, sk, side, stood + step, Vector3(0.3 * o, 0.0, 1.0), lower)


## Both [param upper] and [param fore] are written for the left arm (X outward): the right arm
## flips X. Each moves from where the bone points now to the wanted direction by [param k].
static func _arm(g: Array, sk: Skeleton3D, side: String, upper: Vector3, fore: Vector3, k: float = 1.0) -> void:
	var u := sk.find_bone("UpperArm" + side)
	var l := sk.find_bone("LowerArm" + side)
	var h := sk.find_bone("Middle1" + side)
	if u < 0 or l < 0 or h < 0:
		return
	var o := 1.0 if side == ".L" else -1.0
	var now: Vector3 = (g[l].origin - g[u].origin).normalized()
	var want := Vector3(upper.x * o, upper.y, upper.z).normalized()
	var _a := GSHumanoidClips._turn_subtree(g, sk, u, now, now.slerp(want, k))
	now = (g[h].origin - g[l].origin).normalized()
	want = Vector3(fore.x * o, fore.y, fore.z).normalized()
	var _b := GSHumanoidClips._turn_subtree(g, sk, l, now, now.slerp(want, k))


## Both arms down the sides. The kit's unarmed idle holds them far out, so an arm a gesture does not pose
## (both of them in a nod) stood out from the body for the whole action.
static func _build_hung_arms(g: Array, sk: Skeleton3D) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	for side: String in [".L", ".R"]:
		_arm(g, sk, side, Vector3(0.16, -1.0, 0.0), Vector3(0.08, -1.0, 0.08))


## One arm of the clap, [param open] 0 (palms together on the middle line) to 1 (apart). The forearm is aimed so the
## hand stops at the middle: a fixed direction carried each hand past it, and the two arms crossed.
static func _build_clap_arm(g: Array, sk: Skeleton3D, side: String, open: float) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	var l := sk.find_bone("LowerArm" + side)
	var h := sk.find_bone("Middle1" + side)
	if l < 0 or h < 0:
		return
	var upper := Vector3(0.22, -0.75, 0.6)
	_arm(g, sk, side, upper, Vector3(-0.5, 0.35, 0.8))
	var o := 1.0 if side == ".L" else -1.0
	var reach: float = (g[h].origin - g[l].origin).length()
	var inward := clampf((g[l].origin.x * o - reach * lerpf(CLAP_MET, CLAP_APART, open)) / reach, -0.5, 0.95)
	var rest := Vector2(0.3, 0.95).normalized() * sqrt(1.0 - inward * inward)
	_arm(g, sk, side, upper, Vector3(-inward, rest.x, rest.y))
	_build_roll_hand(g, sk, side, Vector3.UP, 1.0)
	# The hand straight ahead, not on along the forearm's inward slant: hands that met at the wrist crossed at the tips.
	var ahead := Vector3(0.0, rest.x, rest.y).normalized()
	_build_flat_hand(g, sk, side, ahead, 1.0)


## The forearm and hand turned about the forearm's own line until the knuckles run from the little finger to the index
## along [param up]: [method _arm] aims a bone and leaves its roll to chance.
static func _build_roll_hand(g: Array, sk: Skeleton3D, side: String, up: Vector3, k: float) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	var l := sk.find_bone("LowerArm" + side)
	var h := sk.find_bone("Middle1" + side)
	# The knuckles, not the first bones: those all start at the wrist, where there is no line to roll by.
	var index := sk.find_bone("Index2" + side)
	var little := sk.find_bone("Pinky2" + side)
	if l < 0 or h < 0 or index < 0 or little < 0:
		return
	var axis: Vector3 = (g[h].origin - g[l].origin).normalized()
	var have := Plane(axis).project(g[index].origin - g[little].origin)
	var want := Plane(axis).project(up)
	if have.length_squared() < 0.000001 or want.length_squared() < 0.000001:
		return
	var angle := have.signed_angle_to(want, axis) * k
	GSHumanoidClips._move_subtree(g, sk, l, GSHumanoidClips._about(g[l].origin, Basis(axis, angle)))


## The fingers laid out straight along [param ahead] (skeleton space, not mirrored), by [param k].
static func _build_flat_hand(g: Array, sk: Skeleton3D, side: String, ahead: Vector3, k: float) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	var along := ahead.normalized()
	for finger: String in ["Index", "Middle", "Pinky"]:
		_build_aim_finger(g, sk, finger + "1" + side, finger + "2" + side, along, k)
		_build_aim_finger(g, sk, finger + "2" + side, finger + "3" + side, along, k)
		_build_aim_finger(g, sk, finger + "3" + side, "", along, k)


## The four fingers curled into the palm and the thumb stood up.
static func _build_thumb_fist(g: Array, sk: Skeleton3D, side: String, k: float) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	var l := sk.find_bone("LowerArm" + side)
	var h := sk.find_bone("Middle1" + side)
	if l < 0 or h < 0:
		return
	var ahead: Vector3 = (g[h].origin - g[l].origin).normalized()
	var across := Vector3.RIGHT if side == ".R" else Vector3.LEFT
	var axis := ahead.cross(across).normalized()
	# The first bone of each finger is the palm and stays with the forearm; the two after it curl.
	for finger: String in ["Index", "Middle", "Ring", "Pinky"]:
		_build_aim_finger(g, sk, finger + "1" + side, finger + "2" + side, ahead.rotated(axis, deg_to_rad(10.0)), k)
		_build_aim_finger(g, sk, finger + "2" + side, finger + "3" + side, ahead.rotated(axis, deg_to_rad(100.0)), k)
		_build_aim_finger(g, sk, finger + "3" + side, "", ahead.rotated(axis, deg_to_rad(185.0)), k)
	var thumb := Vector3(0.0, 1.0, 0.15).normalized()
	_build_aim_finger(g, sk, "Thumb1" + side, "Thumb2" + side, thumb, k)
	_build_aim_finger(g, sk, "Thumb2" + side, "", thumb, k)


## [param bone] turned until its child [param tip] (no tip: a finger's last bone, along its own length) lies along
## [param want], by [param k].
static func _build_aim_finger(g: Array, sk: Skeleton3D, bone: String, tip: String, want: Vector3, k: float) -> void:  # perf-lint: allow untyped_array the pose list every helper here takes; once per skeleton
	var i := sk.find_bone(bone)
	if i < 0:
		return
	var j := sk.find_bone(tip) if not tip.is_empty() else -1
	if not tip.is_empty() and (j < 0 or sk.get_bone_parent(j) != i):
		return
	var now: Vector3 = (g[j].origin - g[i].origin if j >= 0 else g[i].basis.y).normalized()
	var _t := GSHumanoidClips._turn_subtree(g, sk, i, now, now.slerp(want, k))


static func _lift_shoulder(g: Array, sk: Skeleton3D, side: String, amount: float) -> void:
	var s := sk.find_bone("Shoulder" + side)
	var u := sk.find_bone("UpperArm" + side)
	if s < 0 or u < 0:
		return
	var now: Vector3 = g[u].origin - g[s].origin
	var _t := GSHumanoidClips._turn_subtree(g, sk, s, now, now + Vector3(0.0, now.length() * amount, 0.0))


## [param bone] and everything under it bent forward by [param angle] about the figure's left-right axis.
static func _bend(g: Array, sk: Skeleton3D, bone: String, angle: float) -> void:
	var i := sk.find_bone(bone)
	if i >= 0:
		GSHumanoidClips._move_subtree(g, sk, i, GSHumanoidClips._about(g[i].origin, Basis(Vector3.RIGHT, angle)))
