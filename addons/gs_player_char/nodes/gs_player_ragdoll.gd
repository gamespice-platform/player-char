class_name GSPlayerRagdoll
extends "gs_player_ragdoll_pass.gd"

## One dead body: the figure's meshes copied onto rigid bodies joined at hips, shoulders and neck,
## pushed per the death, settling and fading. Parts are named head, torso, arm, leg (left/right);
## other meshes ride the nearest part. Built by [GSPlayerRagdolls]; seeded from the death, never randf().

## How far down a face plant's up axis is when it goes limp (a suite compares it with the 0.64 it was).
static var plank_let_go_up := PLANK_LET_GO_UP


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


func _build_jointed(groups: Dictionary) -> void:
	GSSimRagdollBodies.build_jointed(self, groups)


## Gives [param part]'s body its box: [param bounds] in its own frame.
# hot-script: builds shape nodes, once per part of a body as it dies, never per tick or frame
# One path for rigid and skinned figures: a skinned part carries bones, posed to its part after
# every step ([method _pose_bones]), so every reaction tuned on block figures falls the same
# way. A PhysicalBoneSimulator3D would be a second ragdoll with its own joints; docs/ragdolls.md.

## Where the body is, per role: world points of the skinned vertices (every third, each by the bone that moves it
## most), and that bone per role. Falls back to the bones' own joints when the mesh's arrays are not readable.
# hot-script: runs once per death as the body is built, never in a tick or frame
## Puts every carried bone where its part now is.
# native-twin: GSSimRagdollPose.pose
func _pose_bones() -> void:
	if _skel == null or not native_step_available():
		return
	if _poser == null:
		_plan_native()
	_poser.pose(_skel, _skel_base.affine_inverse())


func _start_topple(figure: Node3D, forward: Vector3) -> void:
	var dir := death.direction
	dir.y = 0.0
	var fall := GSPlayerRagdollMath.unit(dir, (forward if reaction.pose == GSPlayerDeathReaction.Pose.FACE_PLANT else -forward))
	if reaction.pose == GSPlayerDeathReaction.Pose.FACE_PLANT:
		fall = forward
	var holder := _parts[0].body
	# Pivot about the edge of the footprint on the side it falls to, so it lands lying ON the
	# floor rather than half through it.
	var bounds := AABB()
	var seeded := false
	for copy in _parts[0].copies:
		var b := holder.global_transform * copy.transform * copy.mesh.get_aabb()
		bounds = b if not seeded else bounds.merge(b)
		seeded = true
	if _skel != null:
		var box := holder.global_transform * AABB(_parts[0].local_centre - _parts[0].size * 0.5, _parts[0].size)
		bounds = box if not seeded else bounds.merge(box)
	var reach := absf(fall.x) * bounds.size.x * 0.5 + absf(fall.z) * bounds.size.z * 0.5
	var centre := bounds.get_center()
	_topple_pivot = Vector3(centre.x, bounds.position.y, centre.z) + fall * reach
	var axis := Vector3.UP.cross(fall).normalized()
	if axis == Vector3.ZERO:
		axis = Vector3.RIGHT
	_topple = ClassDB.instantiate(TOPPLE_CLASS) if native_step_available() else null
	if _topple != null:
		_topple.begin(holder, _topple_pivot, axis)


# hot-script: a span round advance, whose step and pose are native
## What lies between [param a] and [param b], found from either end. Map collision is one-sided
## triangles and a ray that meets the back of one reports nothing, so one cast misses a wall
## crossed the wrong way.
static func crossing(space: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3, mask: int) -> Dictionary:
	return GSPlayerRagdollMath.crossing(space, a, b, mask)


## The plank becomes the jointed body before it has landed: tipped past [constant PLANK_LET_GO_UP], or stalled.
func _let_go() -> void:
	_jointed_on_land = false
	_plank_axis = Vector3.ZERO
	_restart_rest()
	for part in _parts:
		(part.body as RigidBody3D).angular_damp = rules.angular_damp
	_become_jointed()


## Lets a frozen body move again (a shot into it), simulating for up to another
## [member GSPlayerRagdollRules.max_sim_time].
func wake() -> void:
	GSSimRagdollBodies.wake(self)


## Stops every part where it lies. Frozen bodies cost nothing to keep.
func freeze_all() -> void:
	for part in _parts:
		var body := part.body as RigidBody3D
		if body != null:
			body.freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
			body.freeze = true
	settled = true
	settled_now.emit()


## Starts fading now, over [param seconds]. The cap's way to make room.
func expire(seconds: float) -> void:
	GSSimRagdollBodies.expire(self, seconds)


func _on_contact(_other: Node, part: Part) -> void:
	if landed or age < 0.25:
		return
	var body := part.body as RigidBody3D
	# One rigid piece stands on its own feet from the start and scrapes them as it tips: it has
	# landed when it is lying down, not when its toes touch.
	if _parts.size() == 1 and absf(body.global_basis.y.dot(Vector3.UP)) > 0.55:
		return
	var speed := body.linear_velocity.length()
	if _armed:
		var before: float = _poser.last_speed(_parts.find(part))
		if before >= 0.0:
			speed = before
	if speed < reaction.land_speed:
		return
	_land(body.global_position, clampf(speed / 4.0, 0.3, 1.0))


func _land(at: Vector3, strength: float) -> void:
	if landed:
		return
	landed = true
	for part in _parts:
		if part.body is RigidBody3D:
			(part.body as RigidBody3D).angular_damp = rules.angular_damp
	if _jointed_on_land:
		# Deferred: this runs inside the physics contact report, where added bodies land mid-step.
		_jointed_on_land = false
		_become_jointed.call_deferred()
	if reaction.land_sound != &"":
		sound.emit(reaction.land_sound, at, strength)


## Turns the one rigid piece into the jointed body where it lies, moving as it moved.
# hot-script: runs once a body, when a face plant lets go
func _become_jointed() -> void:
	if _parts.size() != 1 or not is_inside_tree():
		return
	var old := _parts[0]
	var old_body := old.body as RigidBody3D
	var v := old_body.linear_velocity
	var w := old_body.angular_velocity
	var com := old_body.global_transform * old_body.center_of_mass
	var groups := GSRagdollScan.group(old.copies, func(copy: MeshInstance3D) -> int: return int(copy.get_meta(&"gs_role", Role.OTHER)))
	if not groups.has(Role.TORSO) and _skel == null:
		return
	var carried := _carried_steps()
	_parts.clear()
	_drop_poser()
	_build_jointed(groups)
	for part in _parts:
		var body := part.body as RigidBody3D
		body.linear_velocity = v + w.cross(_part_centre(part) - com)
		body.angular_velocity = w
	if seeded:
		_start_steps(carried)
	remove_child(old_body)
	old_body.free()


## The parts, for a suite or a game that wants to look: each a [Node3D] (a [RigidBody3D] unless
## the style is TOPPLE).
func part_nodes() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for part in _parts:
		out.append(part.body)
	return out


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
