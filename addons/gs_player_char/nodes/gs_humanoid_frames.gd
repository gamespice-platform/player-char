class_name GSHumanoidFrames
extends RefCounted

## The figure's tuning base, by path: naming GSHumanoidFigure here closed a parser cycle Godot 4.7 never frees.
const Tuning := preload("gs_humanoid_figure_tuning.gd")

## Measures a figure's body: where its hand sits, how tall its mesh is, and the stand-in capsule.


## The hand's frame in its bone's, from the held-gun pose: forward is the figure's forward and up
## is up there, so a weapon model made pointing down -Z points where the gun clips aim.
static func hand_frame(skeleton: Skeleton3D, anim: AnimationPlayer, model: Node3D, to_figure: Transform3D) -> Transform3D:
	var bone_global := held_pose(skeleton, anim, model, skeleton.find_bone(Tuning.HAND_BONE))
	var bone_in_figure := to_figure * bone_global
	# Wanted: in the figure's frame, -Z forward, +Y up, metres; at the bone plus the grip offset.
	var wanted := Transform3D(Basis.IDENTITY, bone_in_figure.origin + Tuning.HAND_OFFSET)
	return bone_in_figure.affine_inverse() * wanted


## Bone [param bone]'s pose in skeleton space at the held-gun pose (the first key of
## [constant GSHumanoidClips.IDLE_GUN]; the rest pose for a bone it does not key).
static func held_pose(skeleton: Skeleton3D, anim: AnimationPlayer, model: Node3D, bone: int) -> Transform3D:
	var library := anim.get_animation_library(&"")
	var gun := library.get_animation(GSHumanoidClips.IDLE_GUN) if library != null and library.has_animation(GSHumanoidClips.IDLE_GUN) else null
	var chain: Array[int] = []
	var i := bone
	while i >= 0:
		chain.push_front(i)
		i = skeleton.get_bone_parent(i)
	var global := Transform3D.IDENTITY
	for b in chain:
		var local := skeleton.get_bone_rest(b)
		if gun != null:
			var path := NodePath("%s:%s" % [model.get_path_to(skeleton), skeleton.get_bone_name(b)])
			var rt := gun.find_track(path, Animation.TYPE_ROTATION_3D)
			var pt := gun.find_track(path, Animation.TYPE_POSITION_3D)
			var q := local.basis.get_rotation_quaternion() if rt < 0 else gun.rotation_track_interpolate(rt, 0.0)
			var p := local.origin if pt < 0 else gun.position_track_interpolate(pt, 0.0)
			local = Transform3D(Basis(q).scaled(local.basis.get_scale()), p)
		global = global * local
	return global


## The body's height at rest, from its mesh (the unposed bind shape, which is standing).
static func measure(mesh: MeshInstance3D, model: Node3D) -> float:
	if mesh == null or mesh.mesh == null:
		return 1.8
	# The mesh's own transform under the model (the importer may scale the armature).
	return (to_model(mesh, model) * mesh.mesh.get_aabb()).size.y


## [param node]'s frame to [param model]'s, from the local transforms between them (no tree needed).
static func to_model(node: Node, model: Node3D) -> Transform3D:
	var out := Transform3D.IDENTITY
	while node != null and node != model:
		if node is Node3D:
			out = (node as Node3D).transform * out
		node = node.get_parent()
	return out


static func capsule(p_height: float, colour: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Capsule"
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	var trunk := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.32
	capsule.height = p_height
	trunk.mesh = capsule
	trunk.material_override = material
	trunk.position = Vector3(0.0, p_height * 0.5, 0.0)
	trunk.name = "torso"
	root.add_child(trunk)
	return root


## The crown of the head in the head bone's frame: straight over it at the mesh's top, upright and metre scale.
static func crown_local(skeleton: Skeleton3D, to_figure: Transform3D, height: float) -> Transform3D:
	var head_in_figure := to_figure * skeleton.get_bone_global_rest(skeleton.find_bone(Tuning.HEAD_BONE))
	var top := Vector3(head_in_figure.origin.x, height, head_in_figure.origin.z)
	return head_in_figure.affine_inverse() * Transform3D(Basis.IDENTITY, top)


## [method _half_cone]'s last answer: for which camera, on which process frame.
static var _cone_camera := 0
static var _cone_frame := -1
static var _cone := 0.0
static var _cone_cos := 1.0
static var _cone_sin := 0.0


## [method step_for_distance]'s camera for the viewport it last asked of, on which process frame, and where it stood.
static var _eye_frame := -1
static var _eye_viewport := 0
static var _eye_camera: Camera3D = null
static var _eye := Transform3D.IDENTITY


## Forgets the camera [method step_for_distance] keeps for the frame: call it after moving or swapping a camera in the
## same frame a figure was stepped (a suite does; a game's camera moves once a frame, before the figures step).
static func forget_camera() -> void:
	_eye_frame = -1
	_eye_camera = null
	_cone_frame = -1
	GSHumanoidNativeSteps.forget_camera()


## What the last [method step_for_distance] found: the figure's distance from the camera (0 with no camera) and
## whether it may be in view (true with no camera: a server or a suite draws every layer).
static var last_distance := 0.0
static var last_seen := true

## Cameras besides the figure's own viewport's that draw the figures (a second view, a picture in picture, a capture's
## orbit): a figure in any of their views counts as seen, at the nearest one's distance, so it is posed in full there.
## Freed or out-of-tree cameras are skipped; each one costs every figure step a cone test.
static var watchers: Array[Camera3D] = []


## Whether frame [param frame] of a figure is skipped (nothing written to its skeleton): only every [param step]th frame is drawn, a figure
## coming nearer or into view ([param step] below [param was_step]) is drawn at once, and a figure never drawn yet ([param drawn] false)
## is drawn at once too: its skeleton is still at the rest pose, a T in the air for up to step - 1 frames of a respawned or far bot.
static func skips(frame: int, step: int, was_step: int, drawn: bool) -> bool:
	return drawn and frame % step != 0 and step >= was_step


## How many frames apart a figure's clip is advanced at its distance from the camera ([member GSHumanoidFigure.anim_near_range],
## [member GSHumanoidFigure.anim_far_range]), times [member GSHumanoidFigure.offscreen_step] out of view, and
## [member GSHumanoidFigure.unseen_step] when nothing of it is
## drawn (hidden, or out of view past its shadow's range); also sets its shadow, draw range and LOD bias.
## [member watchers] count as cameras too.
static func step_for_distance(figure: Node3D, mesh: MeshInstance3D) -> int:
	last_distance = 0.0
	last_seen = true
	var viewport := figure.get_viewport() if figure.is_inside_tree() else null
	if viewport == null:
		return 1
	# The viewport's camera and where it stands are read once a frame, not once a figure (32 figures step in one frame).
	var frame := Engine.get_process_frames()
	var viewport_id := viewport.get_instance_id()
	if frame != _eye_frame or viewport_id != _eye_viewport:
		_eye_frame = frame
		_eye_viewport = viewport_id
		_eye_camera = viewport.get_camera_3d()
		_eye = _eye_camera.global_transform if _eye_camera != null else Transform3D.IDENTITY
	var camera := _eye_camera
	if camera == null or not is_instance_valid(camera):
		return 1
	var placed := figure.global_transform
	var at := placed.origin
	var eye := _eye
	var d := eye.origin.distance_to(at)
	var tall: float = figure.get(&"height") if figure is Tuning else 1.8
	var centre := at + placed.basis.y.normalized() * tall * 0.5
	var shown := figure.is_visible_in_tree()
	var seen := shown and _in_cone(camera, eye, centre, tall)
	for other: Variant in watchers:
		if not is_instance_valid(other) or not (other as Camera3D).is_inside_tree() or other == camera:
			continue
		var other_eye := (other as Camera3D).global_transform
		d = minf(d, other_eye.origin.distance_to(at))
		seen = seen or (shown and _in_cone(other as Camera3D, other_eye, centre, tall))
	var shadow_range := Tuning.shadow_range
	var shadowed := shadow_range <= 0.0 or d <= shadow_range
	if mesh != null:
		var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadowed else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and mesh.cast_shadow != shadow:
			mesh.cast_shadow = shadow
		# Read live, so a client's cvar reaches the figures already built.
		if mesh.visibility_range_end != Tuning.draw_range:
			mesh.visibility_range_end = Tuning.draw_range
		if mesh.lod_bias != Tuning.lod_bias:
			mesh.lod_bias = Tuning.lod_bias
	var near := Tuning.anim_near_range
	var far := Tuning.anim_far_range
	var step := 1 if near <= 0.0 or d <= near else (2 if far <= 0.0 or d <= far else 4)
	last_distance = d
	last_seen = seen
	if not last_seen:
		if not shown or not shadowed:
			step = Tuning.LAZY_STEP if Tuning.lazy_unseen else Tuning.unseen_step
		else:
			step *= Tuning.offscreen_step
	return step


## Whether a sphere of [param radius] about [param center] may be in [param camera]'s view. Tests a cone round the
## view's diagonal, so a sphere near a corner counts as in view; an orthogonal camera always sees it.
static func in_view(camera: Camera3D, center: Vector3, radius: float) -> bool:
	return _in_cone(camera, camera.global_transform, center, radius)


## [method in_view] with the camera's global transform [param eye] already read (a figure step reads it once).
static func _in_cone(camera: Camera3D, eye: Transform3D, center: Vector3, radius: float) -> bool:
	if camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return true
	var to := center - eye.origin
	var dist := to.length()
	if dist <= radius:
		return true
	var cosine := to.dot(-eye.basis.z.normalized()) / dist
	# acos(cosine) <= cone + asin(r / d), compared as cosines (both angles under a right angle, so the sum is under pi):
	# cos(cone + asin(x)) = cos(cone) sqrt(1 - x^2) - sin(cone) x, with no acos or asin per figure.
	_half_cone(camera)
	var x := radius / dist
	return cosine >= _cone_cos * sqrt(1.0 - x * x) - _cone_sin * x


## The view cone's half angle round its diagonal: from the field of view and the viewport's aspect, worked out once
## a frame per camera (32 figures stepping in one frame all ask for it).
static func _half_cone(camera: Camera3D) -> float:
	var frame := Engine.get_process_frames()
	var id := camera.get_instance_id()
	if id == _cone_camera and frame == _cone_frame:
		return _cone
	var size := camera.get_viewport().get_visible_rect().size
	var aspect := size.x / maxf(size.y, 1.0)
	var t := tan(deg_to_rad(camera.fov) * 0.5)
	var diagonal := t * sqrt(1.0 + aspect * aspect) if camera.keep_aspect == Camera3D.KEEP_HEIGHT else t * sqrt(1.0 + 1.0 / (aspect * aspect))
	_cone = atan(diagonal)
	_cone_cos = cos(_cone)
	_cone_sin = sin(_cone)
	_cone_camera = id
	_cone_frame = frame
	return _cone
