class_name GSViewHand
extends Node3D

## A first-person hand with five jointed fingers: one skinned mesh (palm, thumb and four fingers, three joints each) on its own small skeleton, built from tapered capsules at life size.
## [GSPlayerViewArms] puts one on each wrist and closes it on the weapon with a [GSViewHandPoses] grip. Made here, so free to use (CC0, like the people kit).
## Hand frame: origin at the wrist, +Y to the fingers, +Z out of the palm, +X to the thumb (a left hand mirrors the right, thumb at -X). A finger's curl turns each joint toward the palm.

## The fingers in pose order; a pose gives each three joint curls (degrees).
const FINGERS: Array[StringName] = [&"thumb", &"index", &"middle", &"ring", &"pinky"]
## Each finger's knuckle in the hand frame (metres, a right hand) and its three segment lengths, base to tip.
const KNUCKLES: Array[Vector3] = [Vector3(0.031, 0.022, 0.007), Vector3(0.0425, 0.088, 0.0), Vector3(0.0138, 0.092, 0.0),
	Vector3(-0.016, 0.088, 0.0), Vector3(-0.0425, 0.079, 0.0)]
const SEGMENTS: Array[Vector3] = [Vector3(0.042, 0.032, 0.026), Vector3(0.042, 0.025, 0.021), Vector3(0.046, 0.029, 0.022),
	Vector3(0.043, 0.027, 0.021), Vector3(0.034, 0.021, 0.019)]
## Segment radius at the knuckle and at the tip, per finger. A gloved hand, broader than a bare one, but neighbouring fingers leave at least [constant FINGER_GAP] between them at the knuckles:
## much larger radii overlap the fingers at their bases and the support hand reads as one flat paddle.
const RADII: Array[Vector2] = [Vector2(0.015, 0.0105), Vector2(0.0119, 0.0095), Vector2(0.0123, 0.0098),
	Vector2(0.0117, 0.0094), Vector2(0.0105, 0.0084)]
## The least clear gap between two neighbouring fingers' knuckle capsules (metres).
const FINGER_GAP := 0.004
## How the fingers fan out at rest (degrees about the palm normal; + toward the thumb).
const SPLAY: Array[float] = [0.0, 4.0, 0.0, -4.0, -9.0]
## The thumb's rest direction from its base, and the way its joints bend (across the palm).
const THUMB_DIR := Vector3(0.62, 0.72, 0.3)
const THUMB_BEND := Vector3(-0.55, 0.15, 0.82)
## The palm's cross sections from wrist to knuckles: y, half width, half thickness (metres). The first two taper into a round wrist below the heel, so the glove narrows into the sleeve, not a flat block.
## About 10.4 cm across at the knuckles, just covering the index and pinky bases (wider reads as a paddle). The first four are the cuff as its own shape: a flared mouth over the sleeve,
## then a strap standing proud of the wrist above it (the glove's waist), so the cuff reads as a band with an edge, not a colour change on a smooth tube.
const PALM: Array[Vector3] = [Vector3(-0.064, 0.028, 0.023), Vector3(-0.056, 0.026, 0.021), Vector3(-0.047, 0.03, 0.025), Vector3(-0.0415, 0.029, 0.024),
	Vector3(-0.037, 0.027, 0.021), Vector3(-0.03, 0.034, 0.025), Vector3(0.0, 0.038, 0.024), Vector3(0.03, 0.048, 0.022),
	Vector3(0.065, 0.052, 0.019), Vector3(0.088, 0.05, 0.016), Vector3(0.097, 0.044, 0.013)]
## Rings below this y are the wrist cuff (the glove shader's band).
const CUFF_Y := -0.04
## The knuckle heads on the back of the hand, per finger past the thumb: offset from the finger's base and half size
## (metres, scaled by the finger's radius against the middle's). On the wrist bone, so they stay put as a finger closes.
const KNUCKLE_OFFSET := Vector3(0.0, -0.003, -0.013)
const KNUCKLE_SIZE := Vector3(0.0105, 0.009, 0.007)
const KNUCKLE_RINGS := 5
## The middle and end knuckles: a bump on the back of each finger joint past the first, as a share of the finger's radius there (half size across, along and out of the back),
## on the segment below the joint so it rides the bend. Without them a closed finger is one smooth tube and a gloved hand reads as a mitten.
const JOINT_KNUCKLE := Vector3(0.62, 0.5, 0.34)
## How far each segment swells at its middle against its ends, so the segments read apart rather than as one tube.
const SEGMENT_SWELL := 1.07
## Vertices around each ring of a capsule or the palm, and rings in each rounded end.
const AROUND := 12
const CAP_RINGS := 3

## The modelled glove (tools/build_view_glove.py, Blender, CC0): one surface with fingers and thumb apart, a pad under each segment, a knuckle over each joint, knuckle guard and strapped cuff,
## skinned on this hand's skeleton with each joint blended so a closed finger bends round. The capsule hand below draws blocky segments and, closed on a revolver or shotgun,
## reads as a mitten; it is only the fallback when the model is missing.
const GLOVE_PATH := "res://addons/gs_player_char/people/view_glove.glb"
## How far a vertex may stand off a finger's capsule and still be that finger's (metres): pads and knuckles stand proud of it.
const GLOVE_REACH := 0.0045
## Half width of the weight blend at the knuckle (thumb, fingers) and at the finger's other two joints (metres).
const GLOVE_BLEND := Vector3(0.01, 0.006, 0.0035)

## Right hand (false mirrors it to a left one); set before the node enters the tree, or call [method build].
var right: bool = true
## Draw the modelled glove ([constant GLOVE_PATH]); false draws the capsule hand. Set before [method build].
var modelled: bool = true
## Uniform size against life size: [GSPlayerViewArms] sets it to its held arms' scale.
var size: float = 1.0:
	set(value):
		size = value
		scale = Vector3.ONE * size
## The material the mesh draws with (the arms' own, so the hand shares their skin and the team avatars' family).
var material: Material = null:
	set(value):
		material = value
		if _mesh != null:
			_mesh.material_override = value
## Where on the arms' atlas the skin is read, so the swap and the painted bodies colour the hand as they do the arms.
var skin_uv: Vector2 = Vector2.ZERO

var _skeleton: Skeleton3D = null
## The GSSimViewHand that eases and poses the finger joints; without the library the fingers stay at rest.
var _native: Object = null
var _mesh: MeshInstance3D = null
## Bone index of each finger's three joints, in [constant FINGERS] order.
var _joints: Array = []
# The mesh being built. Packed arrays are values, so they live in members: one read out of a Dictionary is a copy.
static var _mesh_cache: Dictionary = {}


func _ready() -> void:
	if _skeleton == null:
		build()


func build() -> void:
	GSSimViewHand.build_hand(self)


## Closes the fingers to [param curls] (a [GSViewHandPoses] hand: finger name to Vector3 joint degrees, `spread` in
## degrees), easing at [param rate] (1 = at once) so a new grip folds in rather than snaps.
# hot-script: rules for tools and reports: called only by checks and tools. Per-tick work here: WRITE IT IN RUST.
func pose(curls: Dictionary, rate: float = 1.0) -> void:
	if _skeleton == null:
		build()
	if _native != null:
		_native.pose(_skeleton, curls.get(&"thumb", Vector3.ZERO), curls.get(&"index", Vector3.ZERO), curls.get(&"middle", Vector3.ZERO),
				curls.get(&"ring", Vector3.ZERO), curls.get(&"pinky", Vector3.ZERO), float(curls.get(&"spread", 0.0)), rate, right)


## The current joint curls, finger name to Vector3 degrees (what [method pose] has eased to).
func curls() -> Dictionary:  # perf-lint: allow untyped_array the finger names to their curls, built in GameSpice Sim
	return _native.curl_map() if _native != null else {}


## Where a finger's tip is, in this node's space (for tests and the pose debug).
func tip(finger: StringName) -> Vector3:
	var f := FINGERS.find(finger)
	if f < 0 or _skeleton == null:
		return Vector3.INF
	var bone: int = _joints[f][2]
	return _skeleton.transform * (_skeleton.get_bone_global_pose(bone) * Vector3(0.0, (SEGMENTS[f] as Vector3).z, 0.0))


func mesh_instance() -> MeshInstance3D:
	return _mesh
