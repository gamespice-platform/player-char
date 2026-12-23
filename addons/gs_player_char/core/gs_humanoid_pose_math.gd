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


## Turns bone [param bone] (and everything under it) about its own origin so that
## [param from_dir] points along [param to_dir]: the shortest turn, in skeleton space. Returns it.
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


static func _globals(locals: Array, skeleton: Skeleton3D) -> Array:
	var out := []
	out.resize(locals.size())
	for i in locals.size():
		_global_of(i, locals, skeleton, out)
	return out


static func _global_of(i: int, locals: Array, skeleton: Skeleton3D, out: Array) -> Transform3D:
	if out[i] != null:
		return out[i]
	var parent := skeleton.get_bone_parent(i)
	var g: Transform3D = locals[i] if parent < 0 else _global_of(parent, locals, skeleton, out) * (locals[i] as Transform3D)
	out[i] = g
	return g


static func _back_to_locals(globals: Array, skeleton: Skeleton3D) -> Array:
	var out := []
	for i in globals.size():
		var parent := skeleton.get_bone_parent(i)
		out.append(globals[i] if parent < 0 else (globals[parent] as Transform3D).affine_inverse() * (globals[i] as Transform3D))
	return out


## [param by] applied to bone [param bone] and everything under it, in skeleton space.
static func _move_subtree(globals: Array, skeleton: Skeleton3D, bone: int, by: Transform3D) -> void:
	for i in globals.size():
		var j := i
		while j >= 0 and j != bone:
			j = skeleton.get_bone_parent(j)
		if j == bone:
			globals[i] = by * (globals[i] as Transform3D)


## A turn [param basis] about the point [param at].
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


## The thighs and shins of [param clip] (in place) eased into [param into]'s opening pose over the clip's last [param share], or out of it over the first.
## A clip that ends on another pose than the next one opens with shoots the legs apart between the two.
static func _ease_legs(clip: Animation, into: Animation, share: float, at_end: bool) -> void:
	var span := maxf(clip.length * share, 0.001)
	for t in clip.get_track_count():
		if clip.track_get_type(t) != Animation.TYPE_ROTATION_3D:
			continue
		var bone := String(clip.track_get_path(t).get_concatenated_subnames())
		var other := into.find_track(clip.track_get_path(t), Animation.TYPE_ROTATION_3D)
		if other < 0 or not (bone.begins_with("UpperLeg") or bone.begins_with("LowerLeg")):
			continue
		var to := into.rotation_track_interpolate(other, 0.0)
		for k in clip.track_get_key_count(t):
			var time := clip.track_get_key_time(t, k)
			var away := (clip.length - time if at_end else time) / span
			var v := clip.track_get_key_value(t, k) as Quaternion
			clip.track_set_key_value(t, k, v.slerp(to, 1.0 - smoothstep(0.0, 1.0, away)).normalized())
