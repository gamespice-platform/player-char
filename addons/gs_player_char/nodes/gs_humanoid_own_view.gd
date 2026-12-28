## Which of a figure's bones are shrunk away so its own player can look down at it from inside the
## head, and a shadow-only copy that keeps the whole person's shadow while they are gone.
## One per [GSHumanoidFigure]: [member GSHumanoidFigure.hide_head] and [member GSHumanoidFigure.first_person].
class_name GSHumanoidOwnView
extends RefCounted

## Drawn whole (the head only if [member hide_head] is off).
const THIRD := 0
## First person, legs and hips only: everything from the belly up is gone.
const LEGS := 1
## First person, the whole body but the head, neck and arms (the view model draws the arms).
const BODY := 2

const HIDDEN_BONES := {LEGS: ["Abdomen"], BODY: ["Neck", "Shoulder.L", "Shoulder.R"]}
const GONE := Vector3.ONE * 0.001
## Degrees down where the body starts trailing back; the full trail clears the hips from a 100-degree view at 80 degrees down.
const LOOK_DOWN_FROM := 40.0
const LOOK_DOWN_FULL := 85.0

var mode: int = THIRD
## False (the `cl_legs` setting off): in first person nothing of the body is drawn, only its shadow, with no shrunk bones, cap or shadow copy.
var shown: bool = true
var hide_head: bool = false
## Metres (at 1.8 m tall) the body trails behind the eye as the view tips from [constant LOOK_DOWN_FROM] to 85 degrees down ([method back_for]): over the cut waist, the hip cap fills the screen and reads as a face. 0 for a game that places the body itself.
var look_down_back: float = 1.0
## Colour of the disc that closes the cut waist in LEGS mode (the look's top: the hem left at the waist); set before [method apply] in that mode.
var cap_colour := Color("2f3a4f")
## Visual layers the first-person shadow (the shadow-only copy, or the mesh while `cl_legs` hides it) is drawn on
## instead of the mesh's, 0 for the mesh's: a game's own-body layer, which the eye's flashlight leaves out of its
## [member Light3D.shadow_caster_mask] so it does not throw your own head and shoulders on the wall in front of you.
var shadow_layers: int = 0
## The mesh's own layers while [member shadow_layers] stands in for them, 0 when they are its own.
var _mesh_layers: int = 0
var _shrunk: Array[int] = []
var _want_next: Array[int] = []
## [method apply]'s cached bone lookup and what it was looked up for.
var _hide_bones: Array[int] = []
var _hide_skel: int = 0
var _hide_count: int = -1
var _hide_mode: int = -1
var _hide_head: bool = false
const _NO_NAMES: Array = []
var _cap: MeshInstance3D = null
var _shadow: Skeleton3D = null


## The bones shrunk this frame, after the clip: a clip may key a scale, so this is written every frame while hidden.
func apply(skeleton: Skeleton3D, mesh: MeshInstance3D) -> void:
	if skeleton == null:
		return
	# Everyone but the player at the eye: drawn whole, with nothing left to put back.
	if mode == THIRD and not hide_head and _cap == null and _shadow == null and _mesh_layers == 0 and _shrunk.is_empty():
		if mesh != null and mesh.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		return
	var live := effective()
	# Bone ids looked up by name only when the skeleton, its bone count or the mode change, not every frame.
	var skel_id := skeleton.get_instance_id()
	var count := skeleton.get_bone_count()
	if skel_id != _hide_skel or count != _hide_count or live != _hide_mode or hide_head != _hide_head:
		_hide_skel = skel_id
		_hide_count = count
		_hide_mode = live
		_hide_head = hide_head
		_hide_bones.clear()
		# Every other person on the screen is drawn whole: nothing to look up.
		if hide_head or live != THIRD:
			for bone_name: String in HIDDEN_BONES.get(live, _NO_NAMES):
				var bone := skeleton.find_bone(bone_name)
				if bone >= 0:
					_hide_bones.append(bone)
			var head := skeleton.find_bone("Head")
			if head >= 0:
				_hide_bones.append(head)
	# Double-buffered with _shrunk: this frame's set is built in last frame's array.
	var want := _want_next
	want.clear()
	want.append_array(_hide_bones)
	# Put back only what this class shrank: a head a critical took off stays off until mend.
	for bone in _shrunk:
		if not bone in want:
			skeleton.set_bone_pose_scale(bone, Vector3.ONE)
	for bone in want:
		skeleton.set_bone_pose_scale(bone, GONE)
	_want_next = _shrunk
	_shrunk = want
	_sync_cap(skeleton)
	_sync_shadow(skeleton, mesh)
	if mesh != null and mode != THIRD and not shown:
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	_sync_layers(mesh)


## The mesh on [member shadow_layers] while it only casts a shadow, on its own layers otherwise.
func _sync_layers(mesh: MeshInstance3D) -> void:
	if mesh == null:
		return
	var only := mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and shadow_layers != 0
	if only and mesh.layers != shadow_layers:
		_mesh_layers = mesh.layers if _mesh_layers == 0 else _mesh_layers
		mesh.layers = shadow_layers
	elif not only and _mesh_layers != 0:
		mesh.layers = _mesh_layers
		_mesh_layers = 0


## After a step that posed (returned as [param posed]), the hidden bones back at full size for the next one; [method apply]
## shrinks them again after it. A collapsed shoulder gave the arm's IK and ease nothing to solve on, and the garbage pose eased into third person.
func unshrink(skeleton: Skeleton3D, posed: bool) -> bool:
	if posed:
		for bone in _shrunk:
			skeleton.set_bone_pose_scale(bone, Vector3.ONE)
	return posed


# hot-script: kill replay only, a few bone writes on the player's own body
## [method unshrink] taken back, for a solve made between two steps of the figure.
func reshrink(skeleton: Skeleton3D) -> void:
	for bone in _shrunk:
		skeleton.set_bone_pose_scale(bone, GONE)


## Every bone at its own size again, for a respawn, then what this view hides.
func mend(skeleton: Skeleton3D, mesh: MeshInstance3D) -> void:
	if skeleton == null:
		return
	for i in skeleton.get_bone_count():
		skeleton.set_bone_pose_scale(i, Vector3.ONE)
	_shrunk.clear()
	apply(GSPlayerBodyBreak.clear_stumps(skeleton), mesh)


## The mode that is drawn: [member mode], or [constant THIRD] while [member shown] is off.
func effective() -> int:
	return mode if shown else THIRD


## How far behind its origin the body is drawn for a view [param pitch_radians] (down negative): 0 outside first person.
func back_for(pitch_radians: float) -> float:
	if effective() == THIRD or not is_finite(pitch_radians):
		return 0.0
	var down := clampf(-rad_to_deg(pitch_radians), 0.0, 90.0)
	return look_down_back * clampf((down - LOOK_DOWN_FROM) / (LOOK_DOWN_FULL - LOOK_DOWN_FROM), 0.0, 1.0)


## The shadow copy's skeleton, or null outside first person.
func shadow() -> Skeleton3D:
	return _shadow if is_instance_valid(_shadow) else null


## Without the belly the hips are an open tube seen from above: a flat disc on the hips bone, as wide as the stance, closes it.
func _sync_cap(skeleton: Skeleton3D) -> void:
	if effective() != LEGS and _cap == null:
		return
	var hips := skeleton.find_bone("Hips")
	var abdomen := skeleton.find_bone("Abdomen")
	var left := skeleton.find_bone("UpperLeg.L")
	var right := skeleton.find_bone("UpperLeg.R")
	if effective() != LEGS or hips < 0 or abdomen < 0 or left < 0 or right < 0:
		if is_instance_valid(_cap):
			_drop(_cap.get_parent())
		_cap = null
		return
	if not is_instance_valid(_cap):
		var attach := BoneAttachment3D.new()
		attach.name = "OwnHipCap"
		attach.bone_name = "Hips"
		skeleton.add_child(attach)
		var disc := CylinderMesh.new()
		disc.height = 0.02
		disc.radial_segments = 16
		disc.rings = 1
		_cap = MeshInstance3D.new()
		_cap.mesh = disc
		_cap.material_override = StandardMaterial3D.new()
		_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		attach.add_child(_cap)
		var hips_rest := skeleton.get_bone_global_rest(hips)
		var width := (skeleton.get_bone_global_rest(left).origin - skeleton.get_bone_global_rest(right).origin).length()
		var radius := width * 0.6
		disc.top_radius = radius
		disc.bottom_radius = radius
		_cap.position = hips_rest.affine_inverse() * skeleton.get_bone_global_rest(abdomen).origin
	var material := _cap.material_override as StandardMaterial3D
	material.albedo_color = cap_colour
	material.cull_mode = BaseMaterial3D.CULL_DISABLED


## Out of the tree now, freed at the end of the frame: a body copied into a ragdoll this same frame must not
## take the hip cap or the shadow skeleton with it.
static func _drop(node: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()


func _sync_shadow(skeleton: Skeleton3D, mesh: MeshInstance3D) -> void:
	var wanted := effective() != THIRD and mesh != null
	if mesh != null:
		var cast := GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if wanted else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if mesh.cast_shadow != cast:
			mesh.cast_shadow = cast
	if not wanted:
		if is_instance_valid(_shadow):
			_drop(_shadow)
		_shadow = null
		return
	if not is_instance_valid(_shadow):
		_shadow = _shadow_of(skeleton, mesh)
	var body := _shadow.get_child(0) as MeshInstance3D
	var layers := shadow_layers if shadow_layers != 0 else (_mesh_layers if _mesh_layers != 0 else mesh.layers)
	if body != null and body.layers != layers:
		body.layers = layers
	for i in skeleton.get_bone_count():
		_shadow.set_bone_pose_position(i, skeleton.get_bone_pose_position(i))
		_shadow.set_bone_pose_rotation(i, skeleton.get_bone_pose_rotation(i))
		_shadow.set_bone_pose_scale(i, Vector3.ONE if i in _shrunk else skeleton.get_bone_pose_scale(i))


static func _shadow_of(skeleton: Skeleton3D, mesh: MeshInstance3D) -> Skeleton3D:
	var copy := Skeleton3D.new()
	copy.name = "OwnShadow"
	for i in skeleton.get_bone_count():
		copy.add_bone(skeleton.get_bone_name(i))
		copy.set_bone_parent(i, skeleton.get_bone_parent(i))
		copy.set_bone_rest(i, skeleton.get_bone_rest(i))
	copy.transform = skeleton.transform
	var body := MeshInstance3D.new()
	body.mesh = mesh.mesh
	body.skin = mesh.skin
	body.material_override = mesh.material_override
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	body.layers = mesh.layers
	copy.add_child(body)
	body.transform = mesh.transform if mesh.get_parent() == skeleton else Transform3D.IDENTITY
	body.skeleton = NodePath("..")
	skeleton.get_parent().add_child(copy)
	return copy


func describe() -> Dictionary:
	return {"mode": mode, "shown": shown, "shadow_layers": shadow_layers, "hide_head": hide_head, "shrunk": _shrunk.size(), "shadow": shadow() != null, "look_down_back": look_down_back}
