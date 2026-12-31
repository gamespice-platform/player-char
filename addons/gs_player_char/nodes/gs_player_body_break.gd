class_name GSPlayerBodyBreak
extends GSSimPlayerBodyBreakNode

## A body coming apart: the chosen meshes, copied into tumbling pieces that land, lie a while, and shrink away.
## See [GSPlayerBreakRules] for how much. Originals are copied and hidden (the player may be freed mid-flight);
## pieces hang off [param world] and free themselves. Not for a server: needs a physics world.

const CHANNEL := "player.break"
## A lidded piece's lid surface, and the mark on the stump left behind.
const LID := "lid"
const STUMP := &"gs_stump"

## The bit of each part in [member GSPlayerDeath.parts], as GameSpice Sim's `GSSimSever` answers them.
const PART_OF_ROLE := {
	GSPlayerRagdoll.Role.HEAD: 1, GSPlayerRagdoll.Role.ARM_L: 2, GSPlayerRagdoll.Role.ARM_R: 4,
	GSPlayerRagdoll.Role.LEG_L: 8, GSPlayerRagdoll.Role.LEG_R: 16,
}

var rules: GSPlayerBreakRules = null

var _pieces: Array[RigidBody3D] = []
var _age: float = 0.0
var _sizes: Array[Vector3] = []
# GameSpice Sim's fade of the pieces (GSSimRagdollFade), made at the first faded tick; null without it.
var _fade: Object = null


## Breaks [param body] apart under [param world]. Returns the node holding the pieces, or
## null when the rules say this death breaks nothing. [param p_seed] should derive from the
## death (victim id and tick) so every viewer agrees.
##
## [param parts] is what the server said comes off ([member GSPlayerDeath.parts]): exactly those, 0 for nothing,
## whatever [param critical] and the seed say. -1, a game that decides no parts, has the seed pick.
static func break_apart(
	body: Node3D,
	world: Node,
	p_rules: GSPlayerBreakRules,
	origin: Vector3,
	direction: Vector3,
	p_seed: int,
	lethal: bool = true,
	critical: bool = true,
	parts: int = -1
) -> GSPlayerBodyBreak:
	return GSSimRagdollBodies.break_apart(body, world, p_rules, direction, p_seed, lethal, critical, parts)


## Copies of the stumps on [param from] onto [param to], a skeleton with the same bones (the ragdoll's).
static func attach_stumps(from: Skeleton3D, to: Skeleton3D) -> void:
	for child in from.get_children():
		if child.has_meta(STUMP):
			to.add_child(child.duplicate())


## Every stump off [param skeleton], for a body made whole.
static func clear_stumps(skeleton: Skeleton3D) -> Skeleton3D:
	for child in skeleton.get_children():
		if child.has_meta(STUMP):
			skeleton.remove_child(child)
			child.queue_free()
	return skeleton


## Every bone of [param role] on [param skeleton] (by [method GSPlayerRagdoll.role_of_name]) and
## every bone under them: an arm's fingers, a leg's foot.
static func bones_of_role(skeleton: Skeleton3D, role: int) -> PackedInt32Array:
	return GSSimRagdollBodies.bones_of_role(skeleton, role)


## The triangles of [param mesh] that [param bones] move (every corner's strongest bone among
## them), baked where they are posed now into a plain mesh in world space. Null when there are
## none, or the mesh's arrays cannot be read. [param cap] lids the cut in that colour (native only); clear leaves it open.
static func bake_bones(mesh: MeshInstance3D, skeleton: Skeleton3D, bones: PackedInt32Array, cap := Color.TRANSPARENT) -> MeshInstance3D:
	return GSSimRagdollBodies.bake_bones(mesh, skeleton, bones, cap)


## Every visible mesh under [param body], in tree order.
static func visible_meshes(body: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	out.assign(GSSimRagdollBodies.visible_meshes(body))
	return out


## The meshes in [param meshes] whose own name or an ancestor's (up to [param body]) holds
## one of [param names].
static func limbs_of(
	body: Node, meshes: Array[MeshInstance3D], names: PackedStringArray
) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []

	for mesh in meshes:
		var node: Node = mesh
		var found := false

		while node != null and not found:
			var lower := String(node.name).to_lower()
			for fragment in names:
				if fragment != "" and lower.contains(fragment.to_lower()):
					found = true
					break
			if node == body:
				break
			node = node.get_parent()

		if found:
			out.append(mesh)

	return out


func piece_count() -> int:
	return _pieces.size()


func _add_piece(source: MeshInstance3D, centre: Vector3, along: Vector3, rng: RandomNumberGenerator) -> void:
	GSSimRagdollBodies.add_piece(self, source, centre, along, rng)


# hot-script: runs once, at the pieces' first faded tick
func describe() -> Dictionary:
	return {"pieces": _pieces.size(), "age": _age}
