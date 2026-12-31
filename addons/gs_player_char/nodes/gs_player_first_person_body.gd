class_name GSPlayerFirstPersonBody
extends RefCounted

## Lets a first-person player see their own body when they look down. Local player only; presentation only.
## The head casts its shadow but is not drawn (the camera is inside it and would see back-faces), and the body
## sits [member back_offset] behind the eye, else the camera is in the chest.

## Name fragments that make a mesh part of the head, matched like
## [member GSPlayerBreakRules.limb_names] against the mesh and its ancestors. Hats and
## faces hang off the head mount, so they go with it.
var head_names: PackedStringArray = PackedStringArray(["head", "face", "hat", "hair", "eye"])

## When not empty, only meshes whose names (or an ancestor's) contain one of these stay drawn; the rest cast
## their shadow only, like the head. Empty is the old behaviour (everything but the head).
## Set the legs (["leg", "foot", "shoe", "boot"]) for a box body, whose torso an eye-height camera looks into.
var shown_names: PackedStringArray = PackedStringArray()

## Metres the body is pulled back behind the eye, along the body's own facing.
var back_offset: float = 0.22

## False (the `cl_legs` setting, see [GSOwnBodySetting]): nothing of the body is drawn, only its shadow, and it is not pulled back.
var own_body_shown: bool = true:
	set(value):
		if value == own_body_shown:
			return
		own_body_shown = value
		var body := _body
		if body != null and is_instance_valid(body):
			restore()
			apply(body)

var _hidden: Array[MeshInstance3D] = []
var _was: Array[int] = []
var _body: Node3D = null
var _moved: Vector3 = Vector3.ZERO


## Shows [param body] in first person. Idempotent; [method restore] undoes it.
func apply(body: Node3D) -> void:
	GSSimRagdollBodies.apply_first(self, body)


## Puts the body back the way it was drawn: the head drawn, the body where it stood.
func restore() -> void:
	GSSimRagdollBodies.restore_first(self)


## The meshes it stopped drawing. For a suite and for describe().
func hidden_count() -> int:
	return _hidden.size()


func describe() -> Dictionary:
	return {"applied": _body != null, "head_meshes": _hidden.size(), "back_offset": back_offset, "shown": shown_names}
