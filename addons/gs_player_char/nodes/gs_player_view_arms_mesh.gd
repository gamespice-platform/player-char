extends "gs_player_view_arms_state.gd"

const _SMOOTH := preload("gs_view_arms_smooth.gd")
const _CAP := preload("gs_view_arms_cap.gd")

## The build-time half of [GSPlayerViewArms]: stripping the figure's mesh down to arms and hands.


## The stripped meshes per source body mesh and mirror flag, as [source, two-arm, one-arm]: the strip walks every vertex in Rust,
## and it reads only the body's mesh and skeleton, never the look, so a second arms rig on the same body reuses the first one's meshes. The
## source is held, so its id cannot be reused by another mesh.
static var _strip_cache: Dictionary = {}
## The atlas spot of a stripped mesh's hand per mesh id and side.
static var _hand_uv_cache: Dictionary = {}

## The strip in progress ([method _strip_begin]): what it reads, what it fills, and the phase to run next.
const _STRIP_DONE := 0
const _STRIP_REDUCE := 1
const _STRIP_SMOOTH := 2
const _STRIP_CAP := 3
const _STRIP_FINISH := 4
var _strip_phase_at := 0
var _strip_begun := false
var _strip_surface := 0
var _strip_old: Mesh = null
var _strip_key: Array = []  # perf-lint: allow untyped_array cold build stage, not per tick
var _strip_instance: MeshInstance3D = null
var _strip_skeleton: Skeleton3D = null
var _strip_out: ArrayMesh = null
var _strip_one: ArrayMesh = null
var _strip_cut := Vector2.ZERO
var _strip_arrays: Array = []  # perf-lint: allow untyped_array a surface-arrays list, untyped by the Mesh API


## Strips the figure's mesh to arms whole: [method _strip_begin], then [method _strip_phase] until it says done.
func _strip_gear(figure: GSHumanoidFigure) -> void:
	_strip_begin(figure)
	while not _strip_phase():
		pass


## The first of the strip's phases: the cached result when this body was stripped before ([method _strip_phase] then has nothing left), else the empty meshes the phases fill.
## The strip is the dearest part of a first build, so it runs in pieces ([method GSPlayerViewArms.build_step] does one a call):
## a surface's triangles dropped and the arms reshaped, its smoothing, its cap and one-arm copy.
func _strip_begin(figure: GSHumanoidFigure) -> void:
	GSSimViewArms.strip_begin(self)


## One piece of the strip; true once it is whole (and when none is pending).
func _strip_phase() -> bool:
	return GSSimViewArms.strip_step(self)


## A sleeved forearm's radius at the elbow and over a gloved wrist (metres, life size like [GSViewHand]); the glove's
## cuff is 0.025 by 0.02, so the sleeve's end just covers it.
const SLEEVE_ELBOW_RADIUS := 0.055
const SLEEVE_WRIST_RADIUS := 0.034
## Where the kit's wrist ring lies along the elbow-to-knuckle-root axis (0 to 1).
const WRIST_BAND := Vector2(0.55, 0.7)


## Widens both arms about their bones in the bind pose: a vertex carried mostly by an UpperArm or LowerArm bone moves away from that bone's segment (joint to next joint) by [param girth],
## so the length is kept. Both segments meet at the elbow, so the two rings there move alike. The segment of a vertex on no arm bone.
const _NO_SEGMENT: Array = []  # perf-lint: allow untyped_array a [start, end] pair
