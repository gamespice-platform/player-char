class_name GSPlayerBodyBreak
extends Node3D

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
	if body == null or world == null or p_rules == null:
		return null

	if parts == 0 or not p_rules.breaks(lethal, critical or parts > 0):
		return null

	var meshes := visible_meshes(body)
	var skinned := GSPlayerRagdoll.skinned_meshes(body)

	if meshes.is_empty() and skinned.is_empty():
		return null

	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed

	if not skinned.is_empty():
		return _break_skinned(body, world, p_rules, skinned, direction, rng, parts)

	var chosen: Array[MeshInstance3D] = []

	if p_rules.mode == GSPlayerBreakRules.Mode.EXPLODE:
		chosen = meshes
	elif parts > 0:
		chosen = _meshes_of_parts(body, meshes, parts)
	else:
		var limbs := limbs_of(body, meshes, p_rules.limb_names)
		# Shuffled with the seeded stream, never with shuffle(): Array.shuffle uses the
		# global generator, which no two viewers share.
		for i in range(limbs.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var swap := limbs[i]
			limbs[i] = limbs[j]
			limbs[j] = swap
		for i in range(mini(p_rules.limbs, limbs.size())):
			chosen.append(limbs[i])

	if chosen.is_empty():
		return null

	var made := GSPlayerBodyBreak.new()
	made.name = "BodyBreak"
	made.rules = p_rules
	world.add_child(made)

	var centre := body.global_position + Vector3(0.0, 1.0, 0.0)
	var along := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.ZERO

	for mesh in chosen:
		made._add_piece(mesh, centre, along, rng)
		mesh.visible = false

	if p_rules.mode == GSPlayerBreakRules.Mode.EXPLODE:
		body.visible = false

	GSLog.debug(CHANNEL, "body broke", {
		"mode": GSPlayerBreakRules.Mode.keys()[p_rules.mode],
		"pieces": made.piece_count(),
	})

	return made


## A skinned body comes apart by its bones: each limb is baked out of the skin where posed into a tumbling mesh
## and its top bones shrink to nothing. EXPLODE takes every limb and the head; the torso stays as the ragdoll's.
## Baked, not copied: a skinned mesh copied without its skeleton draws its bind pose.
static func _break_skinned(
	body: Node3D, world: Node, p_rules: GSPlayerBreakRules, skinned: Array[MeshInstance3D],
	direction: Vector3, rng: RandomNumberGenerator, parts: int = -1
) -> GSPlayerBodyBreak:
	var skeleton := skinned[0].get_node(skinned[0].skeleton) as Skeleton3D
	var R := GSPlayerRagdoll.Role
	var named := {R.HEAD: "head", R.ARM_L: "arm", R.ARM_R: "arm", R.LEG_L: "leg", R.LEG_R: "leg"}
	var roles: Array[int] = []
	var told := parts > 0 and p_rules.mode != GSPlayerBreakRules.Mode.EXPLODE
	for role: int in PART_OF_ROLE:
		if told and parts & int(PART_OF_ROLE[role]) == 0:
			continue
		if p_rules.limb_names.has(named[role]) and not bones_of_role(skeleton, role).is_empty():
			roles.append(role)
	for i in range(roles.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := roles[i]
		roles[i] = roles[j]
		roles[j] = swap
	var count := roles.size() if told or p_rules.mode == GSPlayerBreakRules.Mode.EXPLODE else mini(p_rules.limbs, roles.size())
	if count == 0:
		return null

	var made := GSPlayerBodyBreak.new()
	made.name = "BodyBreak"
	made.rules = p_rules
	world.add_child(made)
	# The body's own middle, from where its parts join it: a metre up was over a small body's arms and head alike, which
	# threw them the same way, and an arm flew beside the head.
	var centre := Vector3.ZERO
	for role: int in roles:
		var top := bones_of_role(skeleton, role)[0]
		centre += skeleton.global_transform * skeleton.get_bone_global_pose(top).origin
	centre /= roles.size()
	var along := direction.normalized() if direction.length_squared() > 0.0001 else Vector3.ZERO

	for k in range(count):
		var bones := bones_of_role(skeleton, roles[k])
		for mesh in skinned:
			var baked := bake_bones(mesh, skeleton, bones, p_rules.cap_color)
			if baked != null:
				_build_stump(skeleton, bones, baked)
				made._add_piece(baked, centre, along, rng)
				baked.free()
		for bone in bones:
			var parent := skeleton.get_bone_parent(bone)
			if parent < 0 or not bones.has(parent):
				skeleton.set_bone_pose_scale(bone, Vector3.ONE * 0.001)

	GSLog.debug(CHANNEL, "skinned body broke", {"pieces": made.piece_count()})
	return made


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
	if native != null:
		return _bake_native(native, mesh, skeleton, bind_bone, wanted, cap)
	# One baked surface per source surface, with its vertex colours and its own material: a team body's shader dyes by
	# vertex colour, and a piece without it was dyed whole (the navy cloth limb on the floor, FC judge fc_swat D1).
	var parts: Array[Array] = []
	var count := 0
	var middle := Vector3.ZERO
	for surface: Dictionary in GSSkinSurfaces.of(mesh.mesh):
		var verts: PackedVector3Array = surface["verts"]
		var normals: PackedVector3Array = surface["normals"]
		var uvs: PackedVector2Array = surface["uvs"]
		var colors: PackedColorArray = surface.get("colors", PackedColorArray())
		var vb: PackedInt32Array = surface["bones"]
		var vw: PackedFloat32Array = surface["weights"]
		var index: PackedInt32Array = surface["index"]
		var strongest: PackedInt32Array = surface["strongest"]
		var by_bind: Array[PackedInt32Array] = surface["by_bind"]
		var per: int = surface["per"]
		var out_v := PackedVector3Array()
		var out_n := PackedVector3Array()
		var out_uv := PackedVector2Array()
		var out_c := PackedColorArray()
		var coloured := colors.size() == verts.size() and not colors.is_empty()
		var poses := {}
		# Each vertex skinned once, though about six triangles share it.
		var seen := PackedByteArray()
		var at := PackedVector3Array()
		var facing := PackedVector3Array()
		var _s := seen.resize(verts.size())
		var _a := at.resize(verts.size())
		var _f := facing.resize(verts.size())
		for first in mini(wanted.size(), by_bind.size()):
			if wanted[first] == 0:
				continue
			for t in by_bind[first]:
				var b1 := strongest[index[t + 1]]
				var b2 := strongest[index[t + 2]]
				if b1 < 0 or b1 >= wanted.size() or wanted[b1] == 0 or b2 < 0 or b2 >= wanted.size() or wanted[b2] == 0:
					continue
				for c in 3:
					var v := index[t + c]
					if seen[v] == 0:
						var skinned_at := _skinning(v, per, vb, vw, bind_bone, skin, skeleton, poses)
						at[v] = to_world * (skinned_at * verts[v])
						facing[v] = ((to_world.basis * skinned_at.basis) * (normals[v] if v < normals.size() else Vector3.UP)).normalized()
						seen[v] = 1
					out_v.append(at[v])
					out_n.append(facing[v])
					out_uv.append(uvs[v] if v < uvs.size() else Vector2.ZERO)
					if coloured:
						out_c.append(colors[v])
					middle += at[v]
		if out_v.is_empty():
			continue
		count += out_v.size()
		parts.append([int(surface.get("surface", 0)), out_v, out_n, out_uv, out_c])
	if count == 0:
		return null
	middle /= float(count)
	_centre_parts(parts, middle)
	return _make_piece(mesh, parts, middle)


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


static func _centre_parts(parts: Array[Array], middle: Vector3) -> void:
	for part: Array in parts:
		var about: PackedVector3Array = part[1]
		for i in about.size():
			about[i] -= middle
		part[1] = about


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


## A vertex's skinning transform (weighted bone poses times bind poses), in skeleton space.
static func _skinning(v: int, per: int, vb: PackedInt32Array, vw: PackedFloat32Array, bind_bone: PackedInt32Array,
		skin: Skin, skeleton: Skeleton3D, poses: Dictionary) -> Transform3D:
	var sum_basis := Basis(Vector3.ZERO, Vector3.ZERO, Vector3.ZERO)
	var sum_origin := Vector3.ZERO
	var total := 0.0
	for k in per:
		var w := vw[v * per + k]
		if w <= 0.0:
			continue
		var bind := vb[v * per + k]
		if bind < 0 or bind >= bind_bone.size() or bind_bone[bind] < 0:
			continue
		if not poses.has(bind):
			poses[bind] = skeleton.get_bone_global_pose(bind_bone[bind]) * skin.get_bind_pose(bind)
		var t: Transform3D = poses[bind]
		sum_basis = Basis(sum_basis.x + t.basis.x * w, sum_basis.y + t.basis.y * w, sum_basis.z + t.basis.z * w)
		sum_origin += t.origin * w
		total += w
	if total <= 0.0:
		return Transform3D.IDENTITY
	return Transform3D(Basis(sum_basis.x / total, sum_basis.y / total, sum_basis.z / total), sum_origin / total)


## Every visible mesh under [param body], in tree order.
static func visible_meshes(body: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	_collect(body, out)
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


static func _collect(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		var mesh := node as MeshInstance3D
		# Not a skinned mesh: copied without its skeleton it draws its bind pose, so a critical
		# on a skinned person threw a whole standing body across the room as one "limb". A
		# skinned body has no separate limbs to take off; its death is the ragdoll's.
		if mesh.visible and mesh.mesh != null and mesh.skin == null:
			out.append(mesh)

	for child in node.get_children():
		# A top_level child (shot effects in world space) does not move with the body.
		# Nor a worn model's own nodes: they are not limbs of this body.
		if child is GSHumanoidWorn or child.has_meta(STUMP) or child is Node3D and (not (child as Node3D).visible or (child as Node3D).top_level):
			continue
		_collect(child, out)


func piece_count() -> int:
	return _pieces.size()


func _add_piece(source: MeshInstance3D, centre: Vector3, along: Vector3, rng: RandomNumberGenerator) -> void:
	# A baked limb is not in the tree, and its own transform is the world one.
	var at := source.global_transform if source.is_inside_tree() else source.transform

	var piece := RigidBody3D.new()
	piece.collision_layer = 0
	piece.collision_mask = rules.collision_mask
	add_child(piece)
	piece.global_transform = Transform3D(at.basis.orthonormalized(), at.origin)

	var copy := MeshInstance3D.new()
	copy.mesh = source.mesh
	copy.material_override = source.material_override
	for i in range(source.get_surface_override_material_count()):
		copy.set_surface_override_material(i, source.get_surface_override_material(i))
	# The scale stays on the copy, not the body: a RigidBody3D's own scale is reset by the
	# physics server every step.
	copy.scale = at.basis.get_scale()
	piece.add_child(copy)

	var bounds := source.mesh.get_aabb()
	var size := (bounds.size * at.basis.get_scale()).abs()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(maxf(size.x, 0.05), maxf(size.y, 0.05), maxf(size.z, 0.05))
	shape.shape = box
	shape.position = bounds.get_center() * at.basis.get_scale()
	piece.add_child(shape)

	var outward := at.origin - centre
	outward = outward.normalized() if outward.length_squared() > 0.0001 else Vector3.UP
	var jitter := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.5, 1.0), rng.randf_range(-1.0, 1.0))
	piece.linear_velocity = (
		(outward + jitter * 0.4).normalized() * rules.force
		+ along * rules.push
		+ Vector3.UP * rules.lift
	)
	piece.angular_velocity = Vector3(
		rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)
	) * rules.spin

	_pieces.append(piece)
	_sizes.append(copy.scale)


func _process(delta: float) -> void:
	advance(delta)


## Ages the pieces; public so a suite can drive it without waiting.
func advance(delta: float) -> void:
	_age += delta

	if rules == null or _age < rules.lifetime:
		return

	var left := 1.0 - clampf((_age - rules.lifetime) / maxf(rules.fade, 0.01), 0.0, 1.0)

	if left <= 0.0:
		queue_free()
		return

	_shrink(left)


# hot-script: chooses the library (GSSimRagdollFade.shrink, one call for every piece) or the script fallback
func _shrink(left: float) -> void:
	if _fade == null and ClassDB.class_exists(&"GSSimRagdollFade") and GSPlayerRagdoll.native_pose:
		_plan_fade()

	if _fade != null:
		_fade.shrink(left)
		return

	for i in range(_pieces.size()):
		var piece := _pieces[i]
		if is_instance_valid(piece) and piece.get_child_count() > 0:
			(piece.get_child(0) as Node3D).scale = _sizes[i] * left


# hot-script: runs once, at the pieces' first faded tick
func _plan_fade() -> void:
	var pieces: Array[Node3D]
	pieces.assign(_pieces)
	_fade = ClassDB.instantiate(&"GSSimRagdollFade")
	_fade.pieces(pieces, PackedVector3Array(_sizes))


func describe() -> Dictionary:
	return {"pieces": _pieces.size(), "age": _age}
