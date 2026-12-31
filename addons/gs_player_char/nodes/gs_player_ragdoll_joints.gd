extends "gs_player_ragdoll_limbs.gd"

## [GSPlayerRagdoll]'s waist and cone joints. A skinned body is two parts at the middle, chest and hips, so
## the trunk bends; each cone joint is braked before a step carries a part past it.

## True splits a skinned body's trunk into chest and hips, so it bends; false is the stiff trunk a suite compares with.
static var waist := true
## False leaves the cone joints' stops to the physics engine alone (the baseline a suite compares with).
static var cone_brake := true
## False lets a wall that holds one part back pull it off the body (the baseline a suite compares with).
static var keep_joined := true

## The hips' share of the trunk's mass.
const HIPS_SHARE := 0.6
## A leg's cone is centred no further than this share of its span from the pose the leg died in: an engine that
## starts a joint outside its cone closes the whole gap in one step.
const CONE_START := 0.85
## How much of the way back into its cone the engine turns a part in one step. The engine adds the swing about both
## axes, so an arm 5 degrees past its 95 reads as twice past: at the stock 0.3 one step threw it back at 25 rad/s.
const CONE_BIAS := 0.1
static var cone_bias := CONE_BIAS


var _links: Array[Link] = []
var _tied_to: Object = null
var _ties_native := false


## Gives the poser [member _links], once for each poser and again when they are remade.
func _tie_native() -> void:
	_tied_to = _poser
	var parents: Array[RigidBody3D] = []
	var children: Array[RigidBody3D] = []
	var in_parent := PackedVector3Array()
	var in_child := PackedVector3Array()
	for link in _links:
		parents.append(link.parent)
		children.append(link.child)
		in_parent.append(link.in_parent)
		in_child.append(link.in_child)
	_ties_native = _poser.links(parents, children, in_parent, in_child)


## The part [param part]'s cone hangs from: the hips for a leg when the body has them, else [param torso].
func _parent_of(part: Part, torso: Part) -> Part:
	if part.role == Role.LEG_L or part.role == Role.LEG_R:
		var hips := _part(Role.HIPS)
		if hips != null:
			return hips
	return torso


func _part_centre(part: Part) -> Vector3:
	return part.body.global_transform * part.local_centre
