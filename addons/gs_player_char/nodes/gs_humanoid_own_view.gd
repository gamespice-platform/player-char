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

const OWN_CLASS := &"GSSimOwnView"
## Degrees down where the body starts trailing back; the full trail clears the hips from a 100-degree view at 80 degrees down.
const LOOK_DOWN_FROM := 40.0
const LOOK_DOWN_FULL := 85.0

var mode: int = THIRD
## False (the `cl_legs` setting off): in first person nothing of the body is drawn, only its shadow, with no shrunk bones, cap or shadow copy.
var shown: bool = true
var hide_head: bool = false
## Metres (at 1.8 m tall) the body trails behind the eye as the view tips from [constant LOOK_DOWN_FROM] to 85 degrees down ([method back_for]): over the cut waist, the hip cap fills the screen and reads as a face. 0 for a game that places the body itself.
var look_down_back: float = 1.0
## Colour of the disc that closes the cut waist in LEGS mode (the look's top: the hem left at the waist).
var cap_colour := Color("2f3a4f"):
	set(value):
		cap_colour = value
		if is_instance_valid(_cap):
			(_cap.material_override as StandardMaterial3D).albedo_color = value
## Visual layers the first-person shadow (the shadow-only copy, or the mesh while `cl_legs` hides it) is drawn on
## instead of the mesh's, 0 for the mesh's: a game's own-body layer, which the eye's flashlight leaves out of its
## [member Light3D.shadow_caster_mask] so it does not throw your own head and shoulders on the wall in front of you.
var shadow_layers: int = 0
## The mesh's own layers while [member shadow_layers] stands in for them, 0 when they are its own.
var _mesh_layers: int = 0
## The bones shrunk now. `GSSimOwnView` keeps it.
var _shrunk := PackedInt32Array()
## gs-sim's class that does this view's work every frame, one for all, null without the library: then nothing is hidden.
static var _native: RefCounted = null
static var _asked := false
var _cap: MeshInstance3D = null
var _shadow: Skeleton3D = null


## gs-sim's own-view class, or null without the library.
static func _sim() -> RefCounted:
	if not _asked:
		_asked = true
		if ClassDB.class_exists(OWN_CLASS):
			_native = ClassDB.instantiate(OWN_CLASS)
	return _native


## Hides, caps and shadows what this view asks for, after the clip: a clip may key a scale, so the figure's native step
## does the same every frame while something is hidden.
# native-twin: GSSimOwnView.apply
func apply(skeleton: Skeleton3D, mesh: MeshInstance3D) -> void:
	if skeleton != null and _sim() != null:
		_native.call(&"apply", self, skeleton, mesh)


## The hidden bones at full size, for a solve made between two steps of the figure: a collapsed shoulder gives the arm's
## IK nothing to solve on. [method reshrink] takes it back.
# native-twin: GSSimOwnView.scale_hidden
func unshrink(skeleton: Skeleton3D) -> void:
	if _sim() != null:
		_native.call(&"scale_hidden", self, skeleton, false)


# native-twin: GSSimOwnView.scale_hidden
func reshrink(skeleton: Skeleton3D) -> void:
	if _sim() != null:
		_native.call(&"scale_hidden", self, skeleton, true)


## Every bone at its own size again, for a respawn, then what this view hides.
# native-twin: GSSimOwnView.mend
func mend(skeleton: Skeleton3D, mesh: MeshInstance3D) -> void:
	if skeleton == null:
		return
	var cleared := GSPlayerBodyBreak.clear_stumps(skeleton)
	if _sim() != null:
		_native.call(&"mend", self, cleared, mesh)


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
## Builds the disc over the hips' open end, called once by `GSSimOwnView.apply`.
func _make_cap(skeleton: Skeleton3D, hips: int, abdomen: int, left: int, right: int) -> void:
	var attach := BoneAttachment3D.new()
	attach.name = "OwnHipCap"
	attach.bone_name = "Hips"
	skeleton.add_child(attach)
	var disc := CylinderMesh.new()
	disc.height = 0.02
	disc.radial_segments = 16
	disc.rings = 1
	var width := (skeleton.get_bone_global_rest(left).origin - skeleton.get_bone_global_rest(right).origin).length()
	disc.top_radius = width * 0.6
	disc.bottom_radius = width * 0.6
	var material := StandardMaterial3D.new()
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = cap_colour
	_cap = MeshInstance3D.new()
	_cap.mesh = disc
	_cap.material_override = material
	_cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	attach.add_child(_cap)
	_cap.position = skeleton.get_bone_global_rest(hips).affine_inverse() * skeleton.get_bone_global_rest(abdomen).origin


func _drop_cap() -> void:
	if is_instance_valid(_cap):
		_drop(_cap.get_parent())
	_cap = null


static func _drop(node: Node) -> void:
	if node.get_parent() != null:
		node.get_parent().remove_child(node)
	node.queue_free()


## Builds the copy that casts the whole body's shadow, called once by `GSSimOwnView.apply`.
func _make_shadow(skeleton: Skeleton3D, mesh: MeshInstance3D) -> void:
	_shadow = _shadow_of(skeleton, mesh)


func _drop_shadow() -> void:
	if is_instance_valid(_shadow):
		_drop(_shadow)
	_shadow = null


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
