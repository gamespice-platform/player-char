extends "gs_humanoid_figure_native.gd"

## [GSHumanoidFigure]'s support hand: where it goes, the arm solved to it, stretched and closed round the gun, split out to
## keep each file small.

## Shared empties handed to the native calls, so none is built per tick (read only).
const _NO_ARGS: Array = []
const _NO_HOLD: Array = [null, null, null, 0, null, null]
static var _no_ints := PackedInt32Array()
static var _no_bytes := PackedByteArray()
static var _no_floats := PackedFloat64Array()
static var _no_table := PackedFloat32Array()
## The bone [method _support_node_at]'s last point is on, -1 for none.
var _node_bone := -1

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


## [member support_node]'s point in skeleton space as drawn this frame; INF when there is none or it is hidden.
func _support_node_local() -> Vector3:
	var point := _support_node_at()
	return _skeleton.get_bone_global_pose(_node_bone) * point if _node_bone >= 0 else point


## [method _support_node_local] in the space of the bone the node hangs off, left in [member _node_bone]; -1 there for a point in
## skeleton space.
func _support_node_at() -> Vector3:
	_node_bone = -1
	if _skeleton == null or not is_instance_valid(support_node) or not support_node.is_visible_in_tree():
		return Vector3.INF
	var rel := Transform3D.IDENTITY
	var walk: Node = support_node
	while walk != null and walk != _skeleton:
		if walk is BoneAttachment3D:
			var bone := (walk as BoneAttachment3D).bone_idx
			if bone >= 0 and walk.get_parent() == _skeleton:
				_node_bone = bone
				return rel * support_node_offset
			break
		rel = (walk as Node3D).transform * rel if walk is Node3D else rel
		walk = walk.get_parent()
	# A body or gun being built or freed is out of the tree, where a global transform is an error and identity.
	if not _skeleton.is_inside_tree() or not support_node.is_inside_tree():
		return Vector3.INF
	return _skeleton.global_transform.affine_inverse() * (support_node.global_transform * support_node_offset)


## Two-bone IK on the left arm toward [member support_point], blended by the support weight, after the clip,
## the overlays and the aim so it lands on the gun wherever they put it. Only on bones the clip keys (a bone no
## track writes keeps last frame's pose, and the turn would add up).
func _apply_support() -> void:
	if _skeleton == null or downed:
		return
	var weight := maxf(_support_weight, carry.free_weight()) * _regrip_blend
	var target := _support_target() if weight > 0.0 else Vector3.INF
	if not target.is_finite() and not _handed():
		weight = carry.free_weight()
		target = carry.free_hand(_skeleton, _to_figure(), height / 1.8) if weight > 0.0 else Vector3.INF
	if not target.is_finite():
		return
	var bones := _support_bones_for(clip)
	if bones.is_empty():
		return
	var chain := _support_chain(bones)
	if _pose_n != null:
		_pose_n.call(&"support", _skeleton, PackedInt32Array(bones), chain, target,
			_to_figure().basis.inverse() * SUPPORT_POLE, weight)
		_wrap_w = _wrap_weight()
		_close_support()
		return
	GSHumanoidIk.two_bone_under(_skeleton, bones, GSHumanoidIk.chain_pose(_skeleton, chain), target,
		_to_figure().basis.inverse() * SUPPORT_POLE, weight)
	_wrap_w = _wrap_weight()
	_close_support()


## The support arm stretched to the grip and the hand closed round it, after the IK: [method _reach_support] and
## [method _wrap_support], or [member _hold_n] for both.
func _close_support() -> void:
	if _hold_n == null:
		_reach_support(_reach_weight())
		_wrap_support()
		return
	_fill_hold(GSHumanoidNativeSupport.HELD)
	var bones := _support_packed_for(clip)
	_hold_n.call(&"hold", _skeleton, bones, _support_chain_from(bones[0]) if not bones.is_empty() else _no_ints,  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		_hold_values, carry.support_grip)


## This tick's row for `GSSimSupportHand` in [member _hold_values] ([constant GSHumanoidNativeSupport.VALUES]), the weights as
## [method _reach_weight] and [method _wrap_support] work them out for a finite grip; [param bits] says the rest.
func _fill_hold(bits: int) -> void:
	_hold_values.resize(GSHumanoidNativeSupport.VALUES)
	_hold_values.fill(0.0)
	var reach_w := 0.0
	var seat_w := 0.0
	if not downed and carry.style != null and carry.style.two_handed:
		var given := support_point.is_finite()
		var share := clampf(_support_weight, 0.0, 1.0) * clampf(carry.weight, 0.0, 1.0)
		var swap := 1.0 - clampf(carry.swap, 0.0, 1.0)
		reach_w = share * (1.0 - (0.0 if _handed() else clampf(carry.reload, 0.0, 1.0))) * swap
		if given or carry.style.support.length() < CUP_REACH:
			seat_w = share * swap
		if not given:
			bits |= GSHumanoidNativeSupport.REACH_ON_GRIP | GSHumanoidNativeSupport.SEAT_ON_GRIP
	if reach_w > 0.0 or seat_w > 0.0 or _wrap_w > 0.0:
		if _game_grip() or (carry.swap >= GSHumanoidCarryPose.FREE_FROM and carry.free_weight() > 0.0):
			_put_hold(0, _support_target())
		else:
			bits |= GSHumanoidNativeSupport.AT_GRIP
		_put_hold(3, _to_figure().basis.inverse() * SUPPORT_POLE)
		_put_hold(6, _skeleton.global_basis.inverse() * Vector3.UP)
	_hold_values[9] = reach_w
	_hold_values[10] = _wrap_w
	_hold_values[11] = seat_w
	_hold_values[12] = bits
	if _wrap_w > 0.0:
		_wrap.tell(_hold_n, _skeleton, _model, _anim, GSHumanoidCarryPose.GRIP_CLIP)


func _put_hold(at: int, v: Vector3) -> void:
	_hold_values[at] = v.x
	_hold_values[at + 1] = v.y
	_hold_values[at + 2] = v.z


## This figure's entries for `GSSimFigureBatch.hold`, after [method _apply_upper] queued it; empty ones for a script figure.
func _queue_hold(calls: Array, rows: PackedFloat64Array) -> PackedFloat64Array:
	if _hold_n == null:
		_hold_values.resize(GSHumanoidNativeSupport.VALUES)
		calls.append_array(_NO_HOLD)
	else:
		var bones: PackedInt32Array = _no_ints
		if _st_held:
			_fill_hold(GSHumanoidNativeSupport.HELD)
			bones = _support_packed_for(clip)
		else:
			_hold_values.resize(GSHumanoidNativeSupport.VALUES)
			_hold_values.fill(0.0)
			_put_hold(0, carry.support_grip)
		var drawn := _anim.get_animation(clip) if _st_held else null
		calls.append(_hold_n)
		calls.append(carry._ease)
		calls.append(_skeleton)
		calls.append(drawn.get_instance_id() if drawn != null else 0)
		calls.append(bones)
		calls.append(_support_chain_from(bones[0]) if not bones.is_empty() else _no_ints)
	rows.append_array(_hold_values)
	return rows


## A foregrip the straightened support arm falls short of: the forearm and hand lengthen (at most [constant REACH_STRETCH])
## so the wrist lands on it, a long gun's fore-end being past a short arm's reach. Set from the rest offsets each tick
## (the clip does not key them), so it never builds up, and put back to rest when the grip is not held.
func _reach_support(weight: float) -> void:
	var bones := _support_bones_for(clip)
	if bones.size() < 3:
		return
	var links := _reach_links_for(bones)
	var rest: float = _reach_rest[bones[0]]
	var k := 1.0
	if weight > 0.0 and rest > 0.01:
		var shoulder := GSHumanoidIk.global_pose(_skeleton, bones[0]).origin
		var want := _support_target().distance_to(shoulder)
		if want > rest:
			k = 1.0 + (minf(want / rest, REACH_STRETCH) - 1.0) * clampf(weight, 0.0, 1.0)
	if k == 1.0 and not _reached:
		return
	_reached = k != 1.0
	for link in links:
		_skeleton.set_bone_pose_position(link, _skeleton.get_bone_rest(link).origin * k)


## The bones below the upper arm down to the one the IK aims, cached per arm with their summed rest offsets
## in [member _reach_rest].
func _reach_links_for(bones: Array[int]) -> PackedInt32Array:
	var cached: Variant = _reach_links.get(bones[0])
	if cached != null:
		return cached
	var links := PackedInt32Array()
	var at := bones[2]
	var rest := 0.0
	while at >= 0 and at != bones[0]:
		links.append(at)
		rest += _skeleton.get_bone_rest(at).origin.length()
		at = _skeleton.get_bone_parent(at)
	_reach_links[bones[0]] = links
	_reach_rest[bones[0]] = rest
	return links


## How far the support arm stretches toward its grip this tick ([method _reach_support]): a two-handed gun's foregrip, the
## game's or the carry's own fore-end, never the free hand. On the game's foregrip only, a sprint's port arms left the
## carry's own fore-end 0.1 m past the straightened arm, the hand beside the gun.
func _reach_weight() -> float:
	if downed or carry.style == null or not carry.style.two_handed:
		return 0.0
	if not support_point.is_finite() and not carry.support_grip.is_finite():
		return 0.0
	# A reload's path handed over by the game (to the well, the belt) is reached as the fore-end is: unstretched, a heavy
	# gun's belt stop was 0.16 m past the arm and the palm hung 0.07 m off it (FC headless_figure_support_seat, lmg, launcher).
	var reload := 0.0 if _handed() else clampf(carry.reload, 0.0, 1.0)
	return clampf(_support_weight, 0.0, 1.0) * clampf(carry.weight, 0.0, 1.0) * (1.0 - reload) \
		* (1.0 - clampf(carry.swap, 0.0, 1.0))


## How far the support hand is closed round a held gun this tick: on a gun's own foregrip only (not the carry's
## guess, the free hand or the reload path), with the support and carry weights.
func _wrap_weight() -> float:
	if downed or carry.style == null or not carry.style.two_handed or not (support_point.is_finite() or _cup()):
		return 0.0
	return clampf(_support_weight, 0.0, 1.0) * clampf(carry.weight, 0.0, 1.0) * (1.0 - clampf(carry.reload, 0.0, 1.0)) \
		* (1.0 - clampf(carry.swap, 0.0, 1.0))


## The support hand rolled palm up under the fore-end and its fingers closed round it ([member _wrap]), after the IK.
func _wrap_support() -> void:
	# The palm goes to the point at the IK's own weight, not the wrap's: the wrap eases off through a reload, and the
	# wrist then sat on the reload's path with the palm 0.1 m past it (FC headless_figure_support_seat).
	var seat_w := 0.0
	if (support_point.is_finite() or _cup()) and not downed and carry.style != null and carry.style.two_handed:
		seat_w = clampf(_support_weight, 0.0, 1.0) * clampf(carry.weight, 0.0, 1.0) * (1.0 - clampf(carry.swap, 0.0, 1.0))
	if _wrap_w <= 0.0 and seat_w <= 0.0:
		return
	var up := _skeleton.global_basis.inverse() * Vector3.UP
	_wrap.apply(_skeleton, _model, _anim, GSHumanoidCarryPose.GRIP_CLIP, up, _wrap_w)
	var bones := _support_bones_for(clip)
	var target := _support_target()
	var pole := _to_figure().basis.inverse() * SUPPORT_POLE
	if bones.size() >= 3 and _wrap.reseat(_skeleton, bones, _support_chain(bones), target, PALM_SEAT, pole, seat_w):
		_wrap.apply(_skeleton, _model, _anim, GSHumanoidCarryPose.GRIP_CLIP, up, _wrap_w)
		# The roll again turned the palm round the forearm (0.05 m off the reload's path as the wrap eased back in): the
		# palm is seated once more, the roll kept.
		_wrap.reseat(_skeleton, bones, _support_chain(bones), target, PALM_SEAT, pole, seat_w)


## Whether the support hand holds the carry's own cup grip under the gun hand ([constant CUP_REACH]): no foregrip handed
## over, and the style's support point beside the grip, not out on a fore-end.
func _cup() -> bool:
	return not support_point.is_finite() and carry.support_grip.is_finite() and carry.style != null \
		and carry.style.support.length() < CUP_REACH


## Where the support hand goes in skeleton space: the gun's drawn fore-end node, else its foregrip as handed over, else the
## carry's. The node wins over a stale foregrip: FC parks a thinned bot's gun, and the hand went to the carry's guess.
func _support_target() -> Vector3:
	# Past FREE_FROM of a change of weapon the fore-end is let go: the palm rides the carry's free hand, seated less and less.
	var held := carry.free_hand(_skeleton, _to_figure(), height / 1.8) if carry.swap >= GSHumanoidCarryPose.FREE_FROM and carry.free_weight() > 0.0 else _support_on_node()
	if not held.is_finite():
		held = (_support_local if _support_local.is_finite() else _handed_local()) if _handed() else carry.support_grip
	# That change lowers the hand from where it was, not from the carry's guess (0.22 m off on a rifle).
	if held.is_finite() and carry.swap < GSHumanoidCarryPose.FREE_FROM:
		carry._last_grip = held
	return held


## The handed-over foregrip in skeleton space; the carry's own grip while the skeleton is out of the tree.
func _handed_local() -> Vector3:
	if not _skeleton.is_inside_tree():
		return carry.support_grip
	return _skeleton.global_transform.affine_inverse() * support_point


## [member support_node]'s point when set, drawn, carried two-handed and no reload moves the hand or change of weapon frees it; else INF.
func _support_on_node() -> Vector3:
	return _support_node_local() if support_node != null and carry.reload <= 0.0 and carry.style != null and carry.style.two_handed \
		and not (carry.swap >= GSHumanoidCarryPose.FREE_FROM and carry.free_weight() > 0.0) else Vector3.INF


## Whether the game's own grip is held (a fore-end node drawn, or a fresh foregrip), not the carry's guess.
func _game_grip() -> bool:
	return _handed() or _support_on_node().is_finite()


## Whether a foregrip handed over is the one to hold. The first frame after [method resume] it was read off the gun as frozen
## when hidden (a crouch, a slide), so the carry's own grip, solved from this frame's gun hand, is held instead. A change
## of weapon past [constant GSHumanoidCarryPose.FREE_FROM] lets it go to [method GSHumanoidCarryPose.free_hand].
func _handed() -> bool:
	return support_point.is_finite() and not (carry.swap >= GSHumanoidCarryPose.FREE_FROM and carry.free_weight() > 0.0) \
		and (_step_native.grip_fresh(_step_slot) if _step_slot >= 0 else not _grip_stale and _grip_age <= GRIP_FRESH_STEPS)


## The bones from the root down to the support arm's parent, cached per arm.
func _support_chain(bones: Array[int]) -> PackedInt32Array:
	return _support_chain_from(bones[0])


## [method _support_chain] by the support arm's upper-arm bone.
func _support_chain_from(first: int) -> PackedInt32Array:
	var chain: Variant = _support_chains.get(first)
	if chain == null:
		chain = GSHumanoidIk.chain_to(_skeleton, _skeleton.get_bone_parent(first))
		_support_chains[first] = chain
	return chain


## The support arm's bone indices if [param clip_id] keys them (a bone no track writes keeps last frame's pose), else empty; cached per clip.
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
func _to_figure() -> Transform3D:
	if _frame_tf_ok:
		return _frame_tf
	var skel_to_model := _model.global_transform.affine_inverse() * _skeleton.global_transform if _model.is_inside_tree() and absf(_model.global_basis.determinant()) > 1e-9 else Transform3D.IDENTITY
	var out := Transform3D(_model_basis, _model_origin) * skel_to_model
	if _frame_tf_on:
		_frame_tf = out
		_frame_tf_ok = true
	return out
