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


## The cut's lid again (two-sided, [method GSPlayerBreakRules.flesh]), riding the bone the limb was cut from: without it
## the stump left on the body is an open shell. [method clear_stumps] takes it off.
# hot-script: once a death that takes a part off, one surface copy
static func _build_stump(skeleton: Skeleton3D, bones: PackedInt32Array, baked: MeshInstance3D) -> void:
	var from := baked.mesh as ArrayMesh
	var mesh := ArrayMesh.new()
	for i in from.get_surface_count():
		if from.surface_get_name(i) != LID:
			continue
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, from.surface_get_arrays(i))
		mesh.surface_set_material(mesh.get_surface_count() - 1, from.surface_get_material(i))
	# The top of the longest chain: a leg's foot target hangs off the root on some rigs.
	var at := -1
	var most := 0
	for bone in bones:
		var parent := skeleton.get_bone_parent(bone)
		if parent < 0 or bones.has(parent):
			continue
		var under := 0
		for other in bones:
			var p := other
			while p >= 0 and p != bone:
				p = skeleton.get_bone_parent(p)
			under += 1 if p == bone else 0
		if under > most:
			most = under
			at = parent
	if at < 0 or mesh.get_surface_count() == 0:
		return
	var holder := BoneAttachment3D.new()
	holder.name = "Stump"
	holder.set_meta(STUMP, true)
	skeleton.add_child(holder)
	holder.bone_name = skeleton.get_bone_name(at)
	var cut := MeshInstance3D.new()
	cut.name = "Stump"
	cut.mesh = mesh
	var bone_world := skeleton.global_transform * skeleton.get_bone_global_pose(at)
	cut.transform = bone_world.affine_inverse() * Transform3D(Basis.IDENTITY, baked.position)
	holder.add_child(cut)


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


## The rigid meshes of [param parts]: a mesh is the part its own name says, or its nearest ancestor's that names one.
# hot-script: once a death that takes a part off, over a figure's few rigid meshes
static func _meshes_of_parts(body: Node, meshes: Array[MeshInstance3D], parts: int) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []  # perf-lint: allow alloc once a death
	for mesh in meshes:
		var node: Node = mesh
		var part := 0
		while node != null and node != body and part == 0:
			part = int(PART_OF_ROLE.get(GSPlayerRagdoll.role_of_name(node.name), 0))
			node = node.get_parent()
		if parts & part != 0:
			out.append(mesh)
	return out


## Every bone of [param role] on [param skeleton] (by [method GSPlayerRagdoll.role_of_name]) and
## every bone under them: an arm's fingers, a leg's foot.
static func bones_of_role(skeleton: Skeleton3D, role: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in skeleton.get_bone_count():
		var mine := GSPlayerRagdoll.role_of_name(skeleton.get_bone_name(i)) == role
		var p := skeleton.get_bone_parent(i)
		while not mine and p >= 0:
			if out.has(p):
				mine = true
			p = skeleton.get_bone_parent(p)
		if mine:
			out.append(i)
	# A bone listed before its parent: once more, now that the parents are in.
	for i in skeleton.get_bone_count():
		if out.has(i):
			continue
		var p := skeleton.get_bone_parent(i)
		while p >= 0:
			if out.has(p):
				out.append(i)
				break
			p = skeleton.get_bone_parent(p)
	return out


## The triangles of [param mesh] that [param bones] move (every corner's strongest bone among
## them), baked where they are posed now into a plain mesh in world space. Null when there are
## none, or the mesh's arrays cannot be read. [param cap] lids the cut in that colour (native only); clear leaves it open.
static func bake_bones(mesh: MeshInstance3D, skeleton: Skeleton3D, bones: PackedInt32Array, cap := Color.TRANSPARENT) -> MeshInstance3D:
	var skin := mesh.skin
	if mesh.mesh == null or skin == null:
		return null
	var bind_bone := _bind_bones(skin, skeleton)
	# A lookup per bind, not a search of the bones per corner; triangles come from the kept arrays.
	var wanted := PackedByteArray()
	var _r := wanted.resize(bind_bone.size())
	for b in bind_bone.size():
		wanted[b] = 1 if bind_bone[b] >= 0 and bones.has(bind_bone[b]) else 0
	var to_world := skeleton.global_transform
	var native := GSSkinSurfaces.native_of(mesh.mesh)
	if native == null:
		return null
		return null
	return _bake_native(native, mesh, skeleton, bind_bone, wanted, cap)


## The skeleton bone of each bind of [param skin], by index or by name; -1 for one the skeleton lacks.
static func _bind_bones(skin: Skin, skeleton: Skeleton3D) -> PackedInt32Array:
	var bind_bone := PackedInt32Array()
	for b in skin.get_bind_count():
		var bone := skin.get_bind_bone(b)
		bind_bone.append(bone if bone >= 0 else skeleton.find_bone(skin.get_bind_name(b)))
	return bind_bone


## [method bake_bones] by the native surfaces [param native] holds; null when no triangle is on the bones.
static func _bake_native(native: RefCounted, mesh: MeshInstance3D, skeleton: Skeleton3D, bind_bone: PackedInt32Array, wanted: PackedByteArray, cap: Color) -> MeshInstance3D:
	var skin := mesh.skin
	var found: Array = native.call(&"bake_capped" if cap.a > 0.0 and native.has_method(&"bake_capped") else &"bake", skeleton, skin, bind_bone, wanted, skeleton.global_transform)  # perf-lint: allow all the native class is optional; its answer is mixed
	if found.is_empty():
		return null
	var middle: Vector3 = found.pop_front()
	var parts: Array[Array] = []  # perf-lint: allow alloc one list a baked limb, not a frame
	parts.assign(found)
	return _make_piece(mesh, parts, middle, cap)


## The baked surfaces as one piece placed at [param middle]: a piece spins about where it is, not the origin.
## [param parts] is [source surface, verts about the middle, normals, uvs, colours] per surface; surface -1 is the cut's lid, in [param cap].
static func _make_piece(mesh: MeshInstance3D, parts: Array[Array], middle: Vector3, cap := Color.TRANSPARENT) -> MeshInstance3D:
	var baked := ArrayMesh.new()
	var piece := MeshInstance3D.new()
	piece.mesh = baked
	piece.position = middle
	# An override on the whole piece would paint the lid too, so a lidded piece takes it surface by surface.
	var lidded := false
	for part: Array in parts:
		lidded = lidded or int(part[0]) < 0
	piece.material_override = null if lidded else mesh.material_override
	for part: Array in parts:
		var arrays_out := []
		var _r2 := arrays_out.resize(Mesh.ARRAY_MAX)
		arrays_out[Mesh.ARRAY_VERTEX] = part[1]
		arrays_out[Mesh.ARRAY_NORMAL] = part[2]
		arrays_out[Mesh.ARRAY_TEX_UV] = part[3]
		if not (part[4] as PackedColorArray).is_empty():
			arrays_out[Mesh.ARRAY_COLOR] = part[4]
		baked.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_out)
		var material: Material = mesh.material_override
		if int(part[0]) < 0:
			material = GSPlayerBreakRules.flesh(cap)
		elif material == null:
			material = mesh.get_active_material(int(part[0]))
		if int(part[0]) < 0:
			baked.surface_set_name(baked.get_surface_count() - 1, LID)
		if piece.material_override == null:
			baked.surface_set_material(baked.get_surface_count() - 1, material)
	# Not in the tree: [method _add_piece] takes its transform as the world one.
	return piece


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
