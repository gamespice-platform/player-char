extends "gs_humanoid_figure_native.gd"

## [GSHumanoidFigure]'s support hand: where it goes, the arm solved to it, stretched and closed round the gun, split out to
## keep each file small.

## Where the support hand goes: the weapon's foregrip, [constant Vector3.INF] when the gun is held with one hand or none. In world space; called every frame by the held weapon, since it moves with the gun.
## Kept in skeleton space ([member _support_local]): the body moves before the next arm IK, and a world point leaves the hand where the gun was a frame earlier (0.1 m behind the fore-end at a run).
func set_support_grip(point: Vector3) -> void:
	support_point = point
	_grip_age = 0
	_support_local = _skeleton.global_transform.affine_inverse() * point \
		if point.is_finite() and _skeleton != null and _skeleton.is_inside_tree() else Vector3.INF


## The weapon model's own fore-end node for the support hand, with [param offset] in its space; null for none. Read at the arm IK every frame, from the gun hand's pose this frame when the node hangs off
## a [BoneAttachment3D] of this skeleton (a world-space point is read off last frame's gun, and may be judged out of reach, leaving the hand off the fore-end).
## Without the node, or while it is hidden, the hand goes to [member support_point].
func set_support_node(node: Node3D, offset: Vector3 = Vector3.ZERO) -> void:
	support_node = node
	support_node_offset = offset


## Solves the support arm on the current pose.
func _apply_support() -> void:
	GSSimFigureSteps.figure_support(self)


## The bones from the root down to the support arm's parent, cached by the support arm's upper-arm bone.
func _support_chain_from(first: int) -> PackedInt32Array:
	var chain: Variant = _support_chains.get(first)
	if chain == null:
		chain = GSHumanoidIk.chain_to(_skeleton, _skeleton.get_bone_parent(first))
		_support_chains[first] = chain
	return chain


## The support arm's bone indices if [param clip_id] keys them (a bone no track writes keeps last frame's pose), else empty; cached per clip.
# hot-script: rules runs once at load or setup: bone lists and measures of a body, cached. Per-tick work here: WRITE IT IN RUST.
func _support_bones_for(clip_id: StringName) -> Array[int]:
	if _support_cache.has(clip_id):
		return _support_cache[clip_id]
	var bones := GSHumanoidIk.keyed_bones(_skeleton, _model, _anim.get_animation(clip_id), SUPPORT_BONES)
	_support_cache[clip_id] = bones
	return bones


## [method _support_bones_for] packed for `GSSimFigurePose.upper`, cached per clip.
func _support_packed_for(clip_id: StringName) -> PackedInt32Array:
	var packed: Variant = _support_packed.get(clip_id)
	if packed == null:
		packed = PackedInt32Array(_support_bones_for(clip_id))
		_support_packed[clip_id] = packed
	return packed


## Skeleton space to the figure's frame: the skeleton's own transform under the model, then the
## model's turn and scale.
# hot-script: hook asked only for a figure that overrides it. Per-tick work here: WRITE IT IN RUST.
func _to_figure() -> Transform3D:
	return GSSimFigureSteps.figure_space(self)
