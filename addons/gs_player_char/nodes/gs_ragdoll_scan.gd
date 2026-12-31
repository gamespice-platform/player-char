class_name GSRagdollScan
extends RefCounted

## The ragdoll's base, for its [enum GSPlayerRagdoll.Role]: naming GSPlayerRagdoll here closed a parser cycle.
const State := preload("gs_player_ragdoll_state.gd")

## Reads a figure for [GSPlayerRagdoll]: which meshes it has and which body part each is.
## The public entry points are the static methods on [GSPlayerRagdoll].


## The visible skinned meshes under [param figure] that are drawn by one skeleton (the first one
## found), or none. A skinned figure falls by its bones: see [method _copy_skeleton].
static func skinned_meshes(figure: Node, hidden := false) -> Array[MeshInstance3D]:
	return GSSimRagdollBodies.scan(figure, hidden, true)


## Every visible mesh under [param figure], minus top_level subtrees (effects that do not move with it);
## [param hidden] keeps hidden ones too, for a first-person body hidden by set_drawn that still leaves a corpse.
static func meshes_of(figure: Node, hidden := false) -> Array[MeshInstance3D]:
	return GSSimRagdollBodies.scan(figure, hidden, false)


## The role a mesh plays, from its own name and its ancestors' up to [param figure].
static func role_of(figure: Node, mesh: Node) -> int:
	return GSSimRagdollBodies.role_of(figure, mesh)


## The role one name says, or OTHER. Case and separators do not matter.
static func role_of_name(text: String) -> int:
	return GSSimRagdollBodies.role_of_name(text)


## Meshes by role. An OTHER mesh joins the role whose meshes' centre is nearest its own.
static func group_by_role(figure: Node, meshes: Array[MeshInstance3D]) -> Dictionary:
	return GSSimRagdollBodies.group_by_role(figure, meshes)


## Groups [param meshes] by the role [param role_fn] gives each; an OTHER mesh joins the nearest group.
static func group(meshes: Array[MeshInstance3D], role_fn: Callable) -> Dictionary:
	var groups := {}
	var others: Array[MeshInstance3D] = []
	for mesh in meshes:
		var role: int = role_fn.call(mesh)
		if role == State.Role.OTHER:
			others.append(mesh)
			continue
		if not groups.has(role):
			groups[role] = [] as Array[MeshInstance3D]
		(groups[role] as Array[MeshInstance3D]).append(mesh)

	for mesh in others:
		var at := _centre(mesh)
		var best := -1
		var best_d := INF
		for role: int in groups:
			for other: MeshInstance3D in groups[role]:
				var d := at.distance_squared_to(_centre(other))
				if d < best_d:
					best_d = d
					best = role
		if best < 0:
			best = State.Role.TORSO
			if not groups.has(best):
				groups[best] = [] as Array[MeshInstance3D]
		(groups[best] as Array[MeshInstance3D]).append(mesh)
	return groups


static func _centre(mesh: MeshInstance3D) -> Vector3:
	return mesh.global_transform * mesh.mesh.get_aabb().get_center()
