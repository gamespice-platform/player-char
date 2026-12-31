class_name GSPlayerRagdoll
extends "gs_player_ragdoll_pass.gd"

## One dead body: the figure's meshes copied onto rigid bodies joined at hips, shoulders and neck,
## pushed per the death, settling and fading. Parts are named head, torso, arm, leg (left/right);
## other meshes ride the nearest part. Built by [GSPlayerRagdolls]; seeded from the death, never randf().

## How far down a face plant's up axis is when it goes limp (a suite compares it with the 0.64 it was).
static var plank_let_go_up := PLANK_LET_GO_UP
var _body_native := GSSimRagdollBodies.new()


## Builds a body from [param figure] under [param world], or null when the style is HIDE or the
## figure has no meshes. [param velocity] is how the player was moving, carried into the fall.
## The figure is hidden; a game shows it again on respawn.
static func build(
	figure: Node3D,
	world: Node,
	p_rules: GSPlayerRagdollRules,
	p_reaction: GSPlayerDeathReaction,
	p_death: GSPlayerDeath,
	velocity: Vector3 = Vector3.ZERO
) -> GSPlayerRagdoll:
	return GSSimRagdollBodies.build(figure, world, p_rules, p_reaction, p_death, velocity)


## The visible skinned meshes under [param figure] drawn by one skeleton, or none.
static func skinned_meshes(figure: Node, hidden := false) -> Array[MeshInstance3D]:
	return GSRagdollScan.skinned_meshes(figure, hidden)


## Every visible mesh under [param figure], minus top_level subtrees; [param hidden] keeps hidden ones.
static func meshes_of(figure: Node, hidden := false) -> Array[MeshInstance3D]:
	return GSRagdollScan.meshes_of(figure, hidden)


## The role a mesh plays, from its own name and its ancestors' up to [param figure].
static func role_of(figure: Node, mesh: Node) -> int:
	return GSRagdollScan.role_of(figure, mesh)


## The role one name says, or OTHER. Case and separators do not matter.
static func role_of_name(text: String) -> int:
	return GSRagdollScan.role_of_name(text)


## Meshes by role. An OTHER mesh joins the role whose meshes' centre is nearest its own.
static func group_by_role(figure: Node, meshes: Array[MeshInstance3D]) -> Dictionary:
	return GSRagdollScan.group_by_role(figure, meshes)


## What lies between [param a] and [param b], found from either end. Map collision is one-sided
## triangles and a ray that meets the back of one reports nothing, so one cast misses a wall
## crossed the wrong way.
static func crossing(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, mask: int) -> Dictionary:
	return GSPlayerRagdollMath.crossing(space, a, b, mask)


## The plank becomes the jointed body before it has landed: tipped past [constant PLANK_LET_GO_UP], or stalled.
func _let_go() -> void:
	GSSimRagdollBodies.release_plank(self)


## Lets a frozen body move again (a shot into it), simulating for up to another
## [member GSPlayerRagdollRules.max_sim_time].
func wake() -> void:
	GSSimRagdollBodies.wake(self)


## Stops every part where it lies. Frozen bodies cost nothing to keep.
func freeze_all() -> void:
	GSSimRagdollBodies.freeze_all(self)


## Starts fading now, over [param seconds]. The cap's way to make room.
func expire(seconds: float) -> void:
	GSSimRagdollBodies.expire(self, seconds)


func _land(at: Vector3, strength: float) -> void:
	GSSimRagdollBodies.land(self, at, strength)


## Turns the one rigid piece into the jointed body where it lies, moving as it moved.
# hot-script: runs once a body, when a face plant lets go
## The parts, for a suite or a game that wants to look: each a [Node3D] (a [RigidBody3D] unless
## the style is TOPPLE).
func part_nodes() -> Array[Node3D]:
	return GSSimRagdollBodies.part_nodes(self)


## The copied skeleton a skinned body is drawn with, or null for a body of rigid meshes.
func skeleton_copy() -> Skeleton3D:
	return _skel


func part_count() -> int:
	return _parts.size()


func joint_count() -> int:
	var n := 0
	for part in _parts:
		if part.joint != null:
			n += 1
	return n


## Where the body's middle is now.
func centre() -> Vector3:
	var torso := _part(Role.TORSO)
	if torso == null:
		return global_position
	return _part_centre(torso)


func describe() -> Dictionary:
	return {
		"style": GSPlayerRagdollRules.style_name(style),
		"reaction": String(reaction.id) if reaction != null else "",
		"parts": _parts.size(),
		"joints": joint_count(),
		"age": snappedf(age, 0.01),
		"settled": settled,
		"moving": snappedf(float(_poser.fastest()) if _armed else 0.0, 0.01),
		"landed": landed,
		"expiring": expiring,
		"skinned": _skel != null,
	}
