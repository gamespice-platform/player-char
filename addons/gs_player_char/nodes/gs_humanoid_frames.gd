class_name GSHumanoidFrames
extends RefCounted

## The figure's tuning base, by path: naming GSHumanoidFigure here closed a parser cycle Godot 4.7 never frees.
const Tuning := preload("gs_humanoid_figure_tuning.gd")

## Measures a figure's body: where its hand sits, how tall its mesh is, and the stand-in capsule.


## The hand's frame in its bone's, from the held-gun pose: forward is the figure's forward and up
## is up there, so a weapon model made pointing down -Z points where the gun clips aim.
# hot-script: rules runs once at load or setup: bone lists and measures of a body, cached. Per-tick work here: WRITE IT IN RUST.
static func hand_frame(skeleton: Skeleton3D, anim: AnimationPlayer, model: Node3D, to_figure: Transform3D) -> Transform3D:
	var bone_global := held_pose(skeleton, anim, model, skeleton.find_bone(Tuning.HAND_BONE))
	var bone_in_figure := to_figure * bone_global
	# Wanted: in the figure's frame, -Z forward, +Y up, metres; at the bone plus the grip offset.
	var wanted := Transform3D(Basis.IDENTITY, bone_in_figure.origin + Tuning.HAND_OFFSET)
	return bone_in_figure.affine_inverse() * wanted


## Bone [param bone]'s pose in skeleton space at the held-gun pose (the first key of
## [constant GSHumanoidClips.IDLE_GUN]; the rest pose for a bone it does not key).
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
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
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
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
# hot-script: rules runs once per figure. Per-tick work here: WRITE IT IN RUST.
static func crown_local(skeleton: Skeleton3D, to_figure: Transform3D, height: float) -> Transform3D:
	var head_in_figure := to_figure * skeleton.get_bone_global_rest(skeleton.find_bone(Tuning.HEAD_BONE))
	var top := Vector3(head_in_figure.origin.x, height, head_in_figure.origin.z)
	return head_in_figure.affine_inverse() * Transform3D(Basis.IDENTITY, top)


## Cameras besides the figure's own viewport's that draw the figures (a second view, a picture in picture, a capture's
## orbit): a figure in any of their views counts as seen, at the nearest one's distance, so it is posed in full there.
## Freed or out-of-tree cameras are skipped; each one costs every figure step a cone test.
static var watchers: Array[Camera3D] = []


## Drops the frame's cached camera, for a suite that moves one twice in a frame.
static func forget_camera() -> void:
	GSHumanoidNativeSteps.forget_camera()
