class_name GSHumanoidPoseMath
extends RefCounted

## Skeleton-space pose arithmetic the synthesised clips of [GSHumanoidClips] are built from: local and global bone transforms, subtree moves, leg placement.

## Longest gap in seconds between a made air clip's foot keys ([method _feet_on_legs]).
const FOOT_KEY_STEP := 1.0 / 60.0


## Lays one leg along [param thigh_dir] from the hip and [param shin_dir] from the knee (both in
## skeleton space), and puts the foot (and the knee's pole target) where the shin now ends,
## [param shin] from the knee (measured from the pose when 0).
static func _place_leg(g: Array, skeleton: Skeleton3D, side: String, thigh_dir: Vector3, shin_dir: Vector3, shin: float = 0.0) -> void:
	var thigh := skeleton.find_bone("UpperLeg" + side)
	var knee := skeleton.find_bone("LowerLeg" + side)
	var foot := skeleton.find_bone("Foot" + side)
	if thigh < 0 or knee < 0 or foot < 0:
		return
	var shin_was: Vector3 = g[foot].origin - g[knee].origin
	if shin <= 0.0:
		shin = shin_was.length()
	var knee_was: Vector3 = g[knee].origin
	var foot_was: Vector3 = g[foot].origin
	# The foot does not follow the leg on this rig, so where the shin points is carried by hand:
	# the thigh's turn swings it round with the knee.
	var turned := _turn_subtree(g, skeleton, thigh, g[knee].origin - g[thigh].origin, thigh_dir)
	var _k := _turn_subtree(g, skeleton, knee, turned * shin_was, shin_dir)
	var ankle: Vector3 = g[knee].origin + shin_dir.normalized() * shin
	_move_subtree(g, skeleton, foot, Transform3D(Basis.IDENTITY, ankle - foot_was))
	var pole := skeleton.find_bone("PoleTarget" + side)
	if pole >= 0:
		_move_subtree(g, skeleton, pole, Transform3D(Basis.IDENTITY, g[knee].origin - knee_was))


## Bends one leg of pose [param g] so its ankle lands on [param ankle] (skeleton space, cut to the leg's reach), the knee
## toward [param pole], with a shin of [param lower].
static func _leg_to(g: Array, skeleton: Skeleton3D, side: String, ankle: Vector3, pole: Vector3, lower: float) -> void:  # perf-lint: allow untyped_array pose lists of transforms, made with the clips, never per frame
	var thigh := skeleton.find_bone("UpperLeg" + side)  # perf-lint: allow string_build once per clip when the clips are made, never per frame
	var knee := skeleton.find_bone("LowerLeg" + side)  # perf-lint: allow string_build once per clip when the clips are made, never per frame
	if thigh < 0 or knee < 0:
		return
	var hip: Vector3 = (g[thigh] as Transform3D).origin
	var upper: float = ((g[knee] as Transform3D).origin - hip).length()
	var to := ankle - hip
	var reach := clampf(to.length(), 0.001, (upper + lower) * 0.999)
	var along := to.normalized()
	var cos_hip := clampf((upper * upper + reach * reach - lower * lower) / (2.0 * upper * reach), -1.0, 1.0)
	var out := pole - along * along.dot(pole)
	if out.is_zero_approx():
		out = Vector3.UP
	var knee_at := hip + (along * cos_hip + out.normalized() * sqrt(1.0 - cos_hip * cos_hip)) * upper
	_place_leg(g, skeleton, side, knee_at - hip, hip + along * reach - knee_at, lower)


## The left leg of a slide: how straight it is out in front (share of its length) and how far its toes come up (radians).
const SLIDE_LEG_OUT := 0.97
const SLIDE_TOES_UP := 0.45
## How far ahead of the hip the other foot is folded, as a share of the leg.
const SLIDE_LEG_UNDER := 0.12
## How far a slide's body is laid back (radians): turned about its head, so the hips go ahead under it and the head stays
## in its hit zone. At 0 the hips sit under a level chest and the slide reads as a kneeling squat.
const SLIDE_LEAN := 0.42


## The legs of a body off the floor, degrees from straight down: left thigh and shin, right thigh and shin, ahead positive.
## Every shin hangs back from its knee: a shin ahead of a level thigh is a chair's.
## Both ankles are a little above a standing body's: the body hangs at standing height, so a longer leg is in the floor on the frame it lands.
const HANG_LEGS := Vector4(46.0, -50.0, 14.0, -70.0)
const TUCK_LEGS := Vector4(48.0, -62.0, 26.0, -80.0)
## Share of its shin's lean a foot off the floor turns with, toes down, from the stance's flat foot ([method _build_flat_feet]).
## Much more and the shoe hangs so far under its ankle that the toes are in the floor as the body lands.
const AIR_TOES := 0.2
## Share of the way to its standing place an ankle brought up out of the floor is drawn in, once it was this far under (kit metres).
const LAND_DRAW_IN := 0.25
const LAND_DRAW_DEPTH := 0.03
## GameSpice Sim's class behind [method _air_pose].
const AIR_POSE_CLASS := &"GSSimAirPose"


## The tracks [method _set_legs] rewrites, its legs and the bones of [param also], with the feet keyed off their own ankles first:
## a leg is laid by where its foot is, and one keyed off the shin's end (the tucked fall's) turned the shin 57 degrees too far ahead, straight down under the floor.
static func _build_tracks(slide: Animation, skeleton: Skeleton3D, also: PackedStringArray) -> Dictionary:  # perf-lint: allow untyped_array made with the clips, never per frame
	_feet_on_legs(slide, skeleton)
	var tracks := _leg_tracks(slide, skeleton)
	for bone in also:
		for type: int in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
			var t := slide.find_track(NodePath("%s:%s" % [_skeleton_prefix(slide), bone]), type)
			if t >= 0 and skeleton.find_bone(bone) >= 0:
				tracks[t] = skeleton.find_bone(bone)
	return tracks


## Gives every key of [param slide] the legs [param posed] makes of its pose (in place, once, when the clips are made):
## [method _slide_pose], [method _hang_pose] or [method _tuck_pose]. The other bones are left alone but for those named in [param also].
# hot-script: runs once when the clips are made, reading and writing engine Animation keys; the air poses it asks for are native
static func _set_legs(slide: Animation, skeleton: Skeleton3D, posed: Callable, also: PackedStringArray = []) -> void:
	var tracks := _build_tracks(slide, skeleton, also)
	var poses := _leg_poses(slide, skeleton, tracks, posed)
	for t in tracks:
		for k in slide.track_get_key_count(t):
			var local: Transform3D = poses[slide.track_get_key_time(t, k)][tracks[t]]
			var turned := slide.track_get_type(t) == Animation.TYPE_ROTATION_3D
			slide.track_set_key_value(t, k, local.basis.get_rotation_quaternion() if turned else local.origin)


## The bone each leg track of [param clip] turns or moves, by track.
# hot-script: runs once when the clips are made, finding engine Animation tracks by name
static func _leg_tracks(clip: Animation, skeleton: Skeleton3D) -> Dictionary[int, int]:
	var prefix := _skeleton_prefix(clip)
	var tracks: Dictionary[int, int] = {}  # perf-lint: allow alloc once when the clips are made, never per frame
	for bone: String in ["UpperLeg", "LowerLeg", "Foot", "PoleTarget"]:
		for side: String in [".L", ".R"]:
			var i := skeleton.find_bone(bone + side)  # perf-lint: allow string_build once when the clips are made, never per frame
			for type: int in [Animation.TYPE_ROTATION_3D, Animation.TYPE_POSITION_3D]:
				var t := clip.find_track(NodePath("%s:%s%s" % [prefix, bone, side]), type)  # perf-lint: allow string_build once when the clips are made, never per frame
				if i >= 0 and t >= 0:
					tracks[t] = i
	return tracks


## What [param posed] makes of [param clip]'s pose at every key time of [param tracks]: all worked out before a key is written, so none is built on another's result.
# hot-script: runs once when the clips are made, sampling engine Animation tracks
static func _leg_poses(clip: Animation, skeleton: Skeleton3D, tracks: Dictionary[int, int], posed: Callable) -> Dictionary[float, Array]:
	var rests := []  # perf-lint: allow alloc once when the clips are made, never per frame
	for i in skeleton.get_bone_count():
		rests.append(skeleton.get_bone_rest(i))
	var rest_g := _globals(rests, skeleton)
	var poses: Dictionary[float, Array] = {}  # perf-lint: allow alloc once when the clips are made, never per frame
	for t in tracks:
		for k in clip.track_get_key_count(t):
			var at := clip.track_get_key_time(t, k)
			if not poses.has(at):
				poses[at] = posed.call(_locals(clip, at, skeleton), rest_g, skeleton)  # perf-lint: allow dynamic_call once per key when the clips are made, never per frame
	return poses


## [param locals] as a slide: the body laid back under its own head ([constant SLIDE_LEAN]), then the legs of [method _slide_pose].
static func _build_slide_pose(locals: Array, rest_g: Array, skeleton: Skeleton3D) -> Array:  # perf-lint: allow untyped_array made with the clips, never per frame
	var g := _globals(locals, skeleton)
	var body := skeleton.find_bone("Body")
	var head := skeleton.find_bone("Head")
	if body >= 0 and head >= 0:
		var at := (g[head] as Transform3D).origin
		var back := _about(at, Basis(Vector3.RIGHT, -SLIDE_LEAN))
		_move_subtree(g, skeleton, body, back)
		# The feet hang off the root, not the shins: left behind, each shin was turned from where it no longer pointed and the front shoe hung over the floor.
		for side: String in [".L", ".R"]:
			var ankle := skeleton.find_bone("Foot" + side)
			if ankle >= 0:
				var from: Vector3 = (g[ankle] as Transform3D).origin
				_move_subtree(g, skeleton, ankle, Transform3D(Basis.IDENTITY, back * from - from))
		_move_subtree(g, skeleton, head, _about(at, Basis(Vector3.RIGHT, SLIDE_LEAN)))
	return _slide_pose(_back_to_locals(g, skeleton), rest_g, skeleton)


## [param locals] with the legs of a slide: the left one out in front with the heel down, the right one folded under, both feet at the height they stand at in the rest pose [param rest_g].
static func _slide_pose(locals: Array, rest_g: Array, skeleton: Skeleton3D) -> Array:  # perf-lint: allow untyped_array pose lists of transforms, made with the clips, never per frame
	var g := _globals(locals, skeleton)
	for side: String in [".L", ".R"]:
		var thigh := skeleton.find_bone("UpperLeg" + side)  # perf-lint: allow string_build once per key when the clips are made, never per frame
		var knee := skeleton.find_bone("LowerLeg" + side)  # perf-lint: allow string_build once per key when the clips are made, never per frame
		var foot := skeleton.find_bone("Foot" + side)  # perf-lint: allow string_build once per key when the clips are made, never per frame
		if thigh < 0 or knee < 0 or foot < 0:
			continue
		var hip: Vector3 = (g[thigh] as Transform3D).origin
		var floor_y: float = (rest_g[foot] as Transform3D).origin.y
		var lower: float = ((rest_g[foot] as Transform3D).origin - (rest_g[knee] as Transform3D).origin).length()
		var span: float = ((g[knee] as Transform3D).origin - hip).length() + lower
		if side == ".L":
			var ahead := sqrt(maxf(pow(span * SLIDE_LEG_OUT, 2.0) - pow(hip.y - floor_y, 2.0), 0.0))
			_leg_to(g, skeleton, side, Vector3(hip.x, floor_y, hip.z + ahead), Vector3.UP, lower)
			_move_subtree(g, skeleton, foot, _about((g[foot] as Transform3D).origin, Basis(Vector3.RIGHT, -SLIDE_TOES_UP)))
		else:
			_leg_to(g, skeleton, side, Vector3(hip.x * 0.6, floor_y, hip.z + span * SLIDE_LEG_UNDER), Vector3(signf(hip.x) * 0.8, 0.5, 1.0), lower)
	return _back_to_locals(g, skeleton)


## [param locals] with each ankle that is under the height it stands at in the rest pose [param rest_g] brought up to it, the knee bent ahead to make room.
## A landing straightens its legs as the body rises from it: with that rise taken out ([method GSHumanoidClips._ground]) both shoes went into the floor.
static func _build_soled_pose(locals: Array, rest_g: Array, skeleton: Skeleton3D) -> Array:  # perf-lint: allow untyped_array pose lists of transforms, made with the clips, never per frame
	var g := _globals(locals, skeleton)
	for side: String in [".L", ".R"]:
		var knee := skeleton.find_bone("LowerLeg" + side)  # perf-lint: allow string_build once per key when the clips are made, never per frame
		var foot := skeleton.find_bone("Foot" + side)  # perf-lint: allow string_build once per key when the clips are made, never per frame
		if knee < 0 or foot < 0:
			continue
		var stood: Vector3 = (rest_g[foot] as Transform3D).origin
		var ankle: Vector3 = (g[foot] as Transform3D).origin
		if ankle.y < stood.y:
			var lower: float = (stood - (rest_g[knee] as Transform3D).origin).length()
			# Brought up alone, the ankles opened wider than the fall the landing comes out of.
			var in_by := LAND_DRAW_IN * clampf((stood.y - ankle.y) / LAND_DRAW_DEPTH, 0.0, 1.0)
			_leg_to(g, skeleton, side, Vector3(lerpf(ankle.x, stood.x, in_by), stood.y, lerpf(ankle.z, stood.z, in_by)), Vector3.BACK, lower)
	return _back_to_locals(g, skeleton)


## [param locals] with the legs of a body falling free: one knee a little ahead, both shins trailing.
# native-twin: GSSimAirPose.pose
static func _hang_pose(locals: Array, rest_g: Array, skeleton: Skeleton3D) -> Array:  # perf-lint: allow untyped_array pose lists of transforms, made with the clips, never per frame
	return _air_pose(locals, rest_g, skeleton, HANG_LEGS)


## [param locals] with the legs of a crouch-jump: knees up, shins folded back.
# native-twin: GSSimAirPose.pose
static func _tuck_pose(locals: Array, rest_g: Array, skeleton: Skeleton3D) -> Array:  # perf-lint: allow untyped_array pose lists of transforms, made with the clips, never per frame
	return _air_pose(locals, rest_g, skeleton, TUCK_LEGS)


## [param named] in [param library], made from its own [param crouch] so the head stays where the crouched hull has it. Once, when the clips are made.
static func _make_air_tuck(library: AnimationLibrary, skeleton: Skeleton3D, crouch: StringName, named: StringName) -> void:
	if not library.has_animation(crouch):
		return
	var made := library.get_animation(crouch).duplicate(true) as Animation
	_set_legs(made, skeleton, _tuck_pose)
	if library.has_animation(named):
		library.remove_animation(named)
	var _t := library.add_animation(named, made)


## [param locals] with its thighs and shins at [param legs] ([constant HANG_LEGS]) and the feet turned with the shins, made in
## GameSpice Sim; as given without it. The object is made here, not shared: clips are made on a worker.
# native-twin: GSSimAirPose.pose
static func _air_pose(locals: Array, rest_g: Array, skeleton: Skeleton3D, legs: Vector4) -> Array:  # perf-lint: allow untyped_array pose lists of transforms, made with the clips, never per frame
	if not ClassDB.class_exists(AIR_POSE_CLASS):
		return locals
	var parents := PackedInt32Array()  # perf-lint: allow alloc once per key when the clips are made, never per frame
	for i in skeleton.get_bone_count():
		parents.append(skeleton.get_bone_parent(i))
	var bones := PackedInt32Array()  # perf-lint: allow alloc once per key when the clips are made, never per frame
	for side: String in [".L", ".R"]:
		for bone: String in ["UpperLeg", "LowerLeg", "Foot", "PoleTarget"]:
			bones.append(skeleton.find_bone(bone + side))  # perf-lint: allow string_build once per key when the clips are made, never per frame
	var twin: Object = ClassDB.instantiate(AIR_POSE_CLASS)
	return twin.call(&"pose", locals, rest_g, parents, bones, legs, AIR_TOES)  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed


## Turns bone [param bone] (and everything under it) about its own origin so that
## [param from_dir] points along [param to_dir]: the shortest turn, in skeleton space. Returns it.
# hot-script: rules runs once per clip library. Per-tick work here: WRITE IT IN RUST.
static func _turn_subtree(g: Array, skeleton: Skeleton3D, bone: int, from_dir: Vector3, to_dir: Vector3) -> Basis:
	var a := from_dir.normalized()
	var b := to_dir.normalized()
	if a.is_zero_approx() or b.is_zero_approx() or a.is_equal_approx(b):
		return Basis.IDENTITY
	var turn := Basis(Quaternion(a, b))
	_move_subtree(g, skeleton, bone, _about(g[bone].origin, turn))
	return turn


## Points bone [param bone] at its child [param child] along [param to_dir].
static func _point_bone(g: Array, skeleton: Skeleton3D, bone: String, child: String, to_dir: Vector3) -> void:
	var i := skeleton.find_bone(bone)
	var j := skeleton.find_bone(child)
	if i < 0 or j < 0:
		return
	var _t := _turn_subtree(g, skeleton, i, g[j].origin - g[i].origin, to_dir)


## The local pose of every bone of [param skeleton] in [param animation] at [param time]: the
## clip's keys where it has them, the rest where it does not. Indexed by bone.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _locals(animation: Animation, time: float, skeleton: Skeleton3D) -> Array:
	var prefix := _skeleton_prefix(animation)
	var out := []
	for i in skeleton.get_bone_count():
		var rest := skeleton.get_bone_rest(i)
		var path := NodePath("%s:%s" % [prefix, skeleton.get_bone_name(i)])
		var rt := animation.find_track(path, Animation.TYPE_ROTATION_3D)
		var pt := animation.find_track(path, Animation.TYPE_POSITION_3D)
		var st := animation.find_track(path, Animation.TYPE_SCALE_3D)
		var q := rest.basis.get_rotation_quaternion() if rt < 0 else animation.rotation_track_interpolate(rt, time)
		var p := rest.origin if pt < 0 else animation.position_track_interpolate(pt, time)
		var s := rest.basis.get_scale() if st < 0 else animation.scale_track_interpolate(st, time)
		out.append(Transform3D(Basis(q).scaled(s), p))
	return out


# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _globals(locals: Array, skeleton: Skeleton3D) -> Array:
	var out := []
	out.resize(locals.size())
	for i in locals.size():
		_global_of(i, locals, skeleton, out)
	return out


# hot-script: rules runs once at load or setup: converting an uploaded action clip or building clips. Per-tick work here: WRITE IT IN RUST.
static func _global_of(i: int, locals: Array, skeleton: Skeleton3D, out: Array) -> Transform3D:
	if out[i] != null:
		return out[i]
	var parent := skeleton.get_bone_parent(i)
	var g: Transform3D = locals[i] if parent < 0 else _global_of(parent, locals, skeleton, out) * (locals[i] as Transform3D)
	out[i] = g
	return g


# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _back_to_locals(globals: Array, skeleton: Skeleton3D) -> Array:
	var out := []
	for i in globals.size():
		var parent := skeleton.get_bone_parent(i)
		out.append(globals[i] if parent < 0 else (globals[parent] as Transform3D).affine_inverse() * (globals[i] as Transform3D))
	return out


## [param by] applied to bone [param bone] and everything under it, in skeleton space.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _move_subtree(globals: Array, skeleton: Skeleton3D, bone: int, by: Transform3D) -> void:
	for i in globals.size():
		var j := i
		while j >= 0 and j != bone:
			j = skeleton.get_bone_parent(j)
		if j == bone:
			globals[i] = by * (globals[i] as Transform3D)


## A turn [param basis] about the point [param at].
# hot-script: rules runs once per clip library. Per-tick work here: WRITE IT IN RUST.
static func _about(at: Vector3, basis: Basis) -> Transform3D:
	return Transform3D(Basis.IDENTITY, at) * Transform3D(basis, Vector3.ZERO) * Transform3D(Basis.IDENTITY, -at)


## One key per bone at [param time]: rotation and position from [param locals], on the tracks
## [param like] uses (same node path), so the made clip binds where the kit's do.
static func _write_pose(made: Animation, like: Animation, locals: Array, skeleton: Skeleton3D, time: float) -> void:
	var prefix := _skeleton_prefix(like)
	for i in locals.size():
		var path := NodePath("%s:%s" % [prefix, skeleton.get_bone_name(i)])
		var local: Transform3D = locals[i]
		var rt := made.add_track(Animation.TYPE_ROTATION_3D)
		made.track_set_path(rt, path)
		var _r := made.rotation_track_insert_key(rt, time, local.basis.get_rotation_quaternion().normalized())
		var pt := made.add_track(Animation.TYPE_POSITION_3D)
		made.track_set_path(pt, path)
		var _p := made.position_track_insert_key(pt, time, local.origin)


## The node path in front of the bone names in [param animation]'s tracks
## (`CharacterArmature/Skeleton3D`).
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _skeleton_prefix(animation: Animation) -> String:
	for t in animation.get_track_count():
		var path := animation.track_get_path(t)
		if path.get_subname_count() > 0:
			return String(path.get_concatenated_names())
	return "Skeleton3D"


## Puts every key of [param animation]'s foot controls on the end of its own leg as the clip draws it (in place, once, when the clips are made). The foot bones are IK controls off the root
## with the shoe skinned to them: a control keyed away from the shin's end (jump and landing tucks) stretches the shoe off the leg like a cane. Posed by arithmetic from the rests
## ([method _locals]), not on [param skeleton]: it is a bare node out of the tree, built on a worker, whose global poses are stale there.
static func _feet_on_legs(animation: Animation, skeleton: Skeleton3D) -> void:
	var prefix := _skeleton_prefix(animation)
	var rests := []  # perf-lint: allow alloc once per clip when the clips are made, never per frame
	for i in skeleton.get_bone_count():
		rests.append(skeleton.get_bone_rest(i))
	var rest_g := _globals(rests, skeleton)
	var placed: Dictionary[int, PackedVector3Array] = {}  # perf-lint: allow alloc once per clip when the clips are made, never per frame
	for side in [".L", ".R"]:
		var lower := skeleton.find_bone("LowerLeg" + side)  # perf-lint: allow string_build once per clip when the clips are made, never per frame
		var foot := skeleton.find_bone("Foot" + side)  # perf-lint: allow string_build once per clip when the clips are made, never per frame
		var t := animation.find_track(NodePath("%s:Foot%s" % [prefix, side]), Animation.TYPE_POSITION_3D)  # perf-lint: allow string_build once per clip when the clips are made, never per frame
		if lower < 0 or foot < 0 or t < 0 or skeleton.get_bone_parent(foot) < 0:
			continue
		var end: Vector3 = (rest_g[lower] as Transform3D).affine_inverse() * (rest_g[foot] as Transform3D).origin
		# Between sparse keys the shin turns away from a foot drawn in a straight line.
		for step in ceili(animation.length / FOOT_KEY_STEP):
			var time := step * FOOT_KEY_STEP
			var _k := animation.position_track_insert_key(t, time, animation.position_track_interpolate(t, time))
		var at := PackedVector3Array()  # perf-lint: allow alloc once per foot when the clips are made, never per frame
		for k in animation.track_get_key_count(t):
			var g := _globals(_locals(animation, animation.track_get_key_time(t, k), skeleton), skeleton)
			at.append((g[skeleton.get_bone_parent(foot)] as Transform3D).affine_inverse() * ((g[lower] as Transform3D) * end))  # perf-lint: allow alloc once per key when the clips are made, never per frame
		placed[t] = at
	for t: int in placed:
		for k in placed[t].size():
			animation.track_set_key_value(t, k, placed[t][k])


## The landing [param land] of [param library], if there is one: its feet flat as [param idle]'s and, with a skeleton, no ankle under the floor.
static func _build_landing(library: AnimationLibrary, land: StringName, idle: Animation, skeleton: Skeleton3D) -> void:
	if not library.has_animation(land):
		return
	_build_flat_feet(library.get_animation(land), idle)
	if skeleton != null:
		_set_legs(library.get_animation(land), skeleton, _build_soled_pose)


## Turns the feet of [param clip] (in place, once, when the clips are made) as [param stance] opens with them, flat on the floor.
## The kit's fall and landing point the toes down 36 to 88 degrees: a landing body stood on them, both shoes in the floor.
static func _build_flat_feet(clip: Animation, stance: Animation) -> void:
	for t in clip.get_track_count():
		if clip.track_get_type(t) != Animation.TYPE_ROTATION_3D \
				or not String(clip.track_get_path(t).get_concatenated_subnames()).begins_with("Foot"):
			continue
		var other := stance.find_track(clip.track_get_path(t), Animation.TYPE_ROTATION_3D)
		if other < 0:
			continue
		var flat := stance.rotation_track_interpolate(other, 0.0)
		for k in clip.track_get_key_count(t):
			clip.track_set_key_value(t, k, flat)


## The thighs, shins and feet of [param clip] (in place) eased into [param into]'s opening pose over the clip's last [param share], or out of it over the first.
## A clip that ends on another pose than the next one opens with shoots the legs apart between the two.
static func _ease_legs(clip: Animation, into: Animation, share: float, at_end: bool) -> void:
	var span := maxf(clip.length * share, 0.001)
	for t in clip.get_track_count():
		if clip.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(clip.track_get_path(t).get_concatenated_subnames())
		var other := into.find_track(clip.track_get_path(t), Animation.TYPE_ROTATION_3D)
		if other < 0 or not (bone.begins_with("UpperLeg") or bone.begins_with("LowerLeg") or bone.begins_with("Foot")):
			continue
		var to := into.rotation_track_interpolate(other, 0.0)
		for k in clip.track_get_key_count(t):
			var time := clip.track_get_key_time(t, k)
			var away := (clip.length - time if at_end else time) / span
			var v := clip.track_get_key_value(t, k) as Quaternion
			clip.track_set_key_value(t, k, v.slerp(to, 1.0 - smoothstep(0.0, 1.0, away)).normalized())
