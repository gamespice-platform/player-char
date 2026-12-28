extends "gs_humanoid_figure_ticking.gd"

## [GSHumanoidFigure]'s body: the skinned model built from `people/` for a [GSHumanoidLook] (parts found, skeleton quieted,
## clips and material wired, scaled to height, bones indexed), dropped again before a rebuild, and the shared asset lookups
## behind it ([GSHumanoidAssets]).


## Builds the figure for [param p_look], [param p_height] metres tall, feet at this node's origin,
## facing -Z.
func build(p_look: GSHumanoidLook, p_height: float = 1.8) -> void:
	look = p_look if p_look != null else GSHumanoidLook.stock(0)
	height = p_height
	_forget_body()

	# A body whose file is absent or unreadable (a pack without the people, a native build that never imported them) is drawn as the next stock person, never as nothing.
	var body := GSHumanoidAssets.available_body(look.body)
	if body != &"" and body != look.body:
		GSLog.warn(CHANNEL, "body unavailable; drawing a stock person instead", {"body": String(look.body), "instead": String(body)})
		look = GSHumanoidLook.make(body, look.skin, look.hair, look.top, look.bottom)
	if body != &"":
		_model = GSHumanoidAssets.scene(body_path(body)).instantiate() as Node3D

	if _model == null:
		# A capsule rather than nothing: an invisible player is worse than a grey one.
		GSLog.warn(CHANNEL, "no body model; drawing a capsule", {"body": String(look.body)})
		_model = GSHumanoidFrames.capsule(height, look.top)
		add_child(_model)
		from_art = false
		return

	_model.name = "Body"
	add_child(_model)
	from_art = true
	_find_parts()
	_quiet_skeleton()
	_prepare_animation()
	_follow_legs()
	_step_tell()
	_fit_to_height()
	_index_bones()
	_start_native_clips()
	_measure_arm_base(GSHumanoidCarryPose.ARM_BONES)
	_measure_arm_base(SUPPORT_BONES)

	_play(GSHumanoidClips.IDLE, 1.0)
	_advance_clip(0.0)
	_wear_again()


## Lets GameSpice Sim's fused lower draw the legs as a follower of their pose in the air and just after a landing instead
## of under the rate cap ([member limb_turn_accel] and the settings beside it), and on the floor too with [member leg_even_time].
## An older library has no such calls and keeps the cap.
# native-twin: GSSimTurnLimit.set_accel
func _follow_legs() -> void:
	if _turn_limit._n != null and _turn_limit._n.has_method(&"set_accel"):  # perf-lint: allow dynamic_call once a body or a changed setting
		_turn_limit._n.call(&"set_accel", deg_to_rad(limb_turn_accel) if limb_turn_rate > 0.0 else 0.0, limb_turn_brake,  # perf-lint: allow dynamic_call once a body or a changed setting
				foot_plant_height, deg_to_rad(slow_turn_accel), slow_turn_speed, land_follow_time)
	if _turn_limit._n != null and _turn_limit._n.has_method(&"set_even"):  # perf-lint: allow dynamic_call once a body or a changed setting
		_turn_limit._n.call(&"set_even", leg_even_time, leg_even_speed_time,  # perf-lint: allow dynamic_call once a body or a changed setting
				deg_to_rad(floor_turn_accel))
	if legs._n != null:
		legs._n.set(&"ankle_deg", ankle_deg)  # perf-lint: allow dynamic_call once a body or a changed setting
	if _traverse != null:
		_traverse.set(&"ankle_deg", ankle_deg)  # perf-lint: allow dynamic_call once a body or a changed setting


## Hands GameSpice Sim the pose the arm named by [param names] (upper, lower) is solved from: shoulder, upper and lower
## arm at the held-gun idle. Solved from the clip's pose instead, the upper arm rolled over 100 degrees in a frame when the
## clip changed.
# native-twin: GSSimFigurePose.arm_base
func _measure_arm_base(names: Array[String]) -> void:
	if not hold_arm_roll or _skeleton == null or _pose_n == null or not _pose_n.has_method(&"arm_base"):  # perf-lint: allow dynamic_call once a body, an older library
		return
	var upper := _skeleton.find_bone(names[0])
	var lower := _skeleton.find_bone(names[1])
	if upper < 0 or lower < 0 or _skeleton.get_bone_parent(lower) != upper:
		return
	_pose_n.call(&"arm_base", upper,  # perf-lint: allow dynamic_call once a body
			GSHumanoidFrames.held_pose(_skeleton, _anim, _model, _skeleton.get_bone_parent(upper)),
			GSHumanoidFrames.held_pose(_skeleton, _anim, _model, upper),
			GSHumanoidFrames.held_pose(_skeleton, _anim, _model, lower))


## The model a rebuild took off, for [method _wear_again].
var _worn_scene: Node3D = null


## Wears [param scene], an uploaded humanoid model (a loaded GLB's root), over this body until [method clear_model]: scaled to
## [member height] and posed as the body is, whatever its rig. The scene is kept and freed here, also on a failure. The body's
## mesh, hidden, stays for first person, the held weapon and what a death takes apart.
func wear_model(scene: Node3D) -> GSResult:
	clear_model()
	if _skeleton == null or _mesh == null or _mesh.mesh == null:
		if scene != null:
			scene.free()
		return GSResult.fail(GSError.CODE_STATE, "the figure has no body to wear it on")
	var tall := (GSHumanoidFrames.to_model(_skeleton, _model).affine_inverse() * GSHumanoidFrames.to_model(_mesh, _model) * _mesh.mesh.get_aabb()).size.y
	var made := GSHumanoidWorn.make(scene, _skeleton, tall)
	if not made.ok:
		if scene != null:
			scene.free()
		return made
	_worn = made.value
	_skeleton.add_child(_worn)
	_mesh.set_meta(GSHumanoidWorn.COVERED, true)
	_worn_step()
	return made


## Takes the worn model off: the body is drawn again.
func clear_model() -> void:
	if _worn == null:
		return
	if _worn.get_parent() != null:
		_worn.get_parent().remove_child(_worn)
	_worn.queue_free()
	_worn = null
	if _mesh != null:
		_mesh.remove_meta(GSHumanoidWorn.COVERED)
		_mesh.visible = true


## Whether an uploaded model is worn.
func wears_model() -> bool:
	return _worn != null


func _wear_again() -> void:
	if _worn_scene == null:
		return
	var scene := _worn_scene
	_worn_scene = null
	var worn := wear_model(scene)
	if not worn.ok:
		GSLog.warn(CHANNEL, worn.error.message)


## Finds the skeleton and meshes of the new body and folds the detail meshes into one instance. The engine's skeleton looks for modifiers in its own process every frame by default;
## a figure writes its own pose, so a skeleton with no [SkeletonModifier3D] under it is set to manual ([member skeleton_self_process] keeps the default).
## A modifier added under it later turns the per-frame process back on.
func _quiet_skeleton() -> void:
	if _skeleton == null or skeleton_self_process:
		return
	for child: Node in _skeleton.get_children():
		if child is SkeletonModifier3D:
			return
	_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	if not _skeleton.child_entered_tree.is_connected(_on_skeleton_child):
		_skeleton.child_entered_tree.connect(_on_skeleton_child)


func _on_skeleton_child(node: Node) -> void:
	var skeleton := node.get_parent() as Skeleton3D
	if node is SkeletonModifier3D and skeleton != null:
		skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE


func _find_parts() -> void:
	_skeleton = _model.find_children("*", "Skeleton3D", true, false).front() as Skeleton3D
	var meshes := _model.find_children("*", "MeshInstance3D", true, false)
	_mesh = meshes.front() as MeshInstance3D if not meshes.is_empty() else null
	_details.clear()
	_detail = 0
	if GSHumanoidLook.registered.has(look.body):
		_details = GSHumanoidAssets.detail_meshes(_model)
	if not _details.is_empty():
		# One instance swaps its mesh by distance, so the ragdoll, the gibs and the own view see one body, not three.
		_mesh = _model.find_child("LOD0", true, false) as MeshInstance3D
		for other: MeshInstance3D in meshes:
			if other != _mesh:
				other.get_parent().remove_child(other)
				other.free()
		# The clips' tracks name `CharacterArmature/Skeleton3D`; a body from another exporter has its own names.
		_skeleton.name = "Skeleton3D"
		if _skeleton.get_parent() != _model:
			_skeleton.get_parent().name = "CharacterArmature"


## Wires the clips and the material of the new body.
func _prepare_animation() -> void:
	_mind_flags = true
	_anim = _model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _anim == null:
		_anim = AnimationPlayer.new()
		_anim.name = "AnimationPlayer"
		_model.add_child(_anim)
	# Advanced here, not by the engine: see the class note.
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL

	var library := GSHumanoidAssets.library_for(look.body, _skeleton)
	if library != null:
		for name in _anim.get_animation_library_list():
			_anim.remove_animation_library(name)
		var _err := _anim.add_animation_library(&"", library)
		_idle_gun = null

	if _mesh != null:
		_mesh.material_override = material_for(look)
		_mesh.lod_bias = lod_bias
		_mesh.visibility_range_end = draw_range


## How much of [member girth] the body's depth takes (the width takes all of it): the stride is along the depth, so it stays near the legs' reach.
const DEPTH_GIRTH := 0.35


## Scales the body to the height asked for and measures where its ankles rest.
func _fit_to_height() -> void:
	# The kit faces +Z and this family's forward is -Z; scaled to the height asked for, measured
	# from the mesh rather than assumed.
	var tall := GSHumanoidFrames.measure(_mesh, _model)
	var s := height / maxf(tall, 0.01)
	# Width takes the whole girth; depth only [constant DEPTH_GIRTH] of it. Depth is the way the legs swing, so a body as deep as it is wide
	# strides 1.2 times as far as its legs reach and the hips drop into a hurdler's split at the stride's peak (real-match footage, head
	# 0.83 m over the foot against 1.08 walking).
	var depth := 1.0 + (girth - 1.0) * DEPTH_GIRTH
	_model_basis = Basis(Vector3.UP, PI).scaled(Vector3(s * girth, s, s * depth))
	_model_origin = Vector3.ZERO
	_model.transform = Transform3D(_model_basis, _model_origin)
	_floor_ankles.clear()
	if _skeleton != null:
		_skel_to_model = GSHumanoidFrames.to_model(_skeleton, _model)
		for names: Array in GSHumanoidLegs.LEGS:
			var foot := _skeleton.find_bone(names[2])
			if foot >= 0:
				_floor_ankles.append((_model.transform * _skel_to_model * _skeleton.get_bone_global_rest(foot).origin).y)
	_step_bind()


## Remembers the upper-body bones the aim and overlay clips drive.
func _index_bones() -> void:
	for bone in GSHumanoidClips.UPPER_BONES:
		var i := _skeleton.find_bone(bone) if _skeleton != null else -1
		if i >= 0:
			_upper[bone] = i
			_upper_paths[bone] = NodePath("%s:%s" % [String(_model.get_path_to(_skeleton)), bone])
	if _skeleton == null:
		return
	_upper_hands.clear()
	_upper_hands.merge(_upper)
	for finger in GSHumanoidActions.HAND_BONES:
		for side: String in [".L", ".R"]:
			var i := _skeleton.find_bone(finger + side)
			if i >= 0:
				_upper_hands[finger + side] = i
				_upper_paths[finger + side] = NodePath("%s:%s%s" % [String(_model.get_path_to(_skeleton)), finger, side])
	for i in _skeleton.get_bone_count():
		var bone := _skeleton.get_bone_name(i)
		if _skeleton.get_bone_parent(i) >= 0 and not bone in GSHumanoidTurnLimit.LEG_BONES:
			_cut_bones[bone] = i


## Drops the body built before and everything cached from it, for [method build] to start over.
# hot-script: runs once per body build, never on a steady frame
func _forget_body() -> void:
	if _worn != null:
		_worn_scene = _worn.take_scene()
		clear_model()
	clip = &""
	overlay = &""
	_ease.clear()
	secondary.clear()
	_turn_limit.clear()
	_stride_limit.clear()
	_hand = null
	_crown = null
	_upper.clear()
	_upper_paths.clear()
	_cut_bones.clear()
	_support_cache.clear()
	_support_chains.clear()
	_support_packed.clear()
	_rig_skeleton = null
	_overlay_tracks.clear()
	_overlay_first.clear()
	_overlay_last.clear()
	_overlay_wrote = false
	if _overlay_n != null:
		_overlay_n.call(&"forget")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	_reach_links.clear()
	_reach_rest.clear()
	_idle_gun = null
	_aim_plans.clear()
	_strides.clear()
	_leg_turns.clear()
	_machine.forget_state()
	_mind_flags = true
	if _mind != null:
		_mind.call(&"forget")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	if _model != null:
		remove_child(_model)
		_model.queue_free()
		_model = null
		_skeleton = null
		_mesh = null
		_anim = null
		_clips = null
	_step_tell()
	_lift_at = Vector3.INF


## The directory the people's files are in.
static func directory() -> String:
	return GSHumanoidAssets.directory()


## Every file a figure may load, for a preloader or a pack manifest.
static func content_paths() -> PackedStringArray:
	return GSHumanoidAssets.content_paths()


## The baked real clips' path; a figure without the file plays the made ones.
static func real_clips_path() -> String:
	return GSHumanoidAssets.real_clips_path()


static func body_path(id: StringName) -> String:
	return GSHumanoidAssets.body_path(id)


## A model by path, imported or not (see [method GSHumanoidAssets.load_model]).
static func load_model(path: String) -> PackedScene:
	return GSHumanoidAssets.load_model(path)


## A texture by path, imported or not.
static func load_texture(path: String) -> Texture2D:
	return GSHumanoidAssets.load_texture(path)


## One material per look: people with the same colours share it.
static func material_for(p_look: GSHumanoidLook) -> ShaderMaterial:
	return GSHumanoidAssets.material_for(p_look)


## How many distinct materials the looks drawn so far made: a crowd's draw-state cost.
static func material_count() -> int:
	return GSHumanoidAssets.material_count()


## Drops every shared scene, library, material, shader and atlas so a process can exit without leaking them.
static func clear_cache() -> void:
	GSHumanoidAssets.clear_cache()


## Puts back whatever a death took off: every bone at its own size again. For a respawn.
func mend() -> void:
	_turn_limit.clear()
	_stride_limit.clear()
	secondary.forget()
	_own.mend(_skeleton, _mesh)


## Drawn again after frames it was not animated (a game's own body hidden in first person): the next frame is the held
## stance, seeded like a first frame, not eased out of the pose frozen when it was hidden. Without it the first third-person
## frame after a weapon swap showed the last weapon's raised free arm and the gun at its old angle (Fatal Contact real match).
func resume() -> void:
	_blends_seeded = false
	_support_seeded = false
	if _mind != null:
		_mind.call(&"resume")  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
	_clip_seeded = false
	_grip_stale = true
	_ease.clear()
	_turn_limit.clear()
	_stride_limit.clear()
	secondary.forget()
	carry.resume()
	move_pose.clear()


## Poses one dash (`&"dash"`), launch (`&"launch"`) or wall jump (`&"wall_jump"`) from now: legs, chest lean and a launch's free arms, toward
## the next [method set_motion]'s `velocity`, eased out on its own. Call it once, on the event. False for any other name.
func play_move(named: StringName) -> bool:
	return move_pose.play(named)


## The move pose's weight after this step, its pose drawn when [param drawn]. It belongs to a body on its own feet: not downed, seated,
## driving, swimming or climbing ([method GSHumanoidFigure.set_motion]'s `alive` is the pose's own to read).
func _step_move_pose(drawn: bool, delta: float) -> float:
	var live := not (downed or seated or driving) and state != GSPlayerAnimState.SWIM and state != GSPlayerAnimState.CLIMB \
			and _skeleton != null and is_inside_tree()
	var moving := move_pose.step(_motion, global_basis, delta, live)
	if drawn and (moving > 0.0 or move_pose.posed):
		move_pose.apply(_skeleton, _to_figure(), hold == Hold.NONE, hold == Hold.NONE)
	return moving
