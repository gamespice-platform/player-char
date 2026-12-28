class_name GSHumanoidFigure
extends "gs_humanoid_figure_overlays.gd"

## One of the family's people, drawn: a skinned body from `people/` wearing a [GSHumanoidLook]'s colours, playing
## [GSHumanoidClips] from how it moves, holding a weapon, and handing its skeleton to [GSPlayerRagdoll] on death.
## Client side only. The upper body is written over the locomotion pose after the clip (LOD rates in docs/people.md).

## The frame, from the figure's own `_process` or the tree's ticker ([member central_tick]).
func _tick(delta: float) -> void:
	if not auto_animate or delta <= 0.0:
		if global_position != _lift_at and _lifts_between_steps():
			_lift_body()
		return
	# Measured over at least AUTO_WINDOW, not frame to frame: a body carried in physics ticks or snapshots stands still on the frames between, and a per-frame measure flips the clip
	# (and pays its crossfade and stride match) several times a tick. A stop shows after AUTO_HOLD seconds without a move.
	var at := global_position
	var stepped := at != _auto_seen
	_auto_since += delta
	_auto_still += delta
	_auto_pending += delta
	if _auto_last == Vector3.INF:
		_auto_last = at
		_auto_seen = at
		_auto_since = 0.0
		_auto_still = 0.0
		_auto_velocity = Vector3.ZERO
	elif stepped:
		_auto_seen = at
		_auto_still = 0.0
		if _auto_since >= AUTO_WINDOW:
			_auto_velocity = (at - _auto_last) / _auto_since
			_auto_last = at
			_auto_since = 0.0
	elif _auto_still > AUTO_HOLD:
		_auto_velocity = Vector3.ZERO
		_auto_last = at
		_auto_since = 0.0
	# Posed when the body steps, so each drawn place has its own pose and none is drawn twice; a body standing
	# between steps keeps the last pose (the skeleton untouched, so the engine skips the skin too) for at most
	# AUTO_POSE_GAP. A body moved every frame is posed every frame.
	if not stepped and _auto_pending < AUTO_POSE_GAP * AUTO_POSE_DUE:
		return
	var step := _auto_pending
	_auto_pending = 0.0
	var moved := _auto_velocity
	# Written into the figure's own copy, never the caller's set_motion Dictionary; copied once per
	# set_motion instead of per frame.
	if not is_same(_motion, _auto_motion):
		_auto_motion.clear()
		_auto_motion.merge(_motion)
		_motion = _auto_motion
	_motion["vertical"] = moved.y
	_motion["on_floor"] = absf(moved.y) < 1.5
	var ground := Vector2(moved.x, moved.z).length()
	if auto_smooth_time > 0.0:
		ground = lerpf(_speed, ground, 1.0 - exp(-step / auto_smooth_time))
	animate(ground, step)


# The registered body's mesh for a camera [param distance] away.
func _pick_detail(distance: float) -> void:
	var level := 0
	for far in GSHumanoidAssets.lod_distances:
		if distance > far and level + 1 < _details.size():
			level += 1
	# Swapped on a change of level only: a figure that replaced its own mesh (the view arms' stripped copy) keeps it near.
	if level != _detail:
		_detail = level
		_mesh.mesh = _details[level]


## The look changed colours only: a new material, no rebuild.
func recolour(p_look: GSHumanoidLook) -> void:
	if p_look == null:
		return
	if look == null or p_look.body != look.body or _mesh == null:
		build(p_look, height)
		return
	look = p_look
	_mesh.material_override = material_for(look)


## Puts the figure where its player is drawn, facing [param yaw_radians] at ground [param speed],
## and advances the animation by the time since the last call.
func pose(at: Vector3, yaw_radians: float, speed: float) -> void:
	global_position = at
	rotation = Vector3(0.0, yaw_radians, 0.0)
	animate(speed, frame_delta())


## Game seconds since the last call (0 on a second call in a frame), clamped to 0.1. Game time,
## not wall clock, or a slowed or recorded frame skates the feet.
func frame_delta() -> float:
	var now := Engine.get_process_frames()
	var frames := 0 if _posed_frame < 0 else now - _posed_frame
	_posed_frame = now
	var step := get_process_delta_time() if is_inside_tree() else 0.0
	return clampf(step * frames, 0.0, 0.1)


## Advances the animation by [param delta] at ground [param speed]. [method pose] calls it; a suite or a contact sheet calls it to step time exactly.
func animate(speed: float, delta: float) -> void:
	GSHumanoidFigureBatch.animate_all([self], PackedFloat64Array([speed]), PackedFloat64Array([delta]), 1)


# The stages [GSHumanoidFigureBatch] runs, one native call a stage for all figures; the `_st_` fields carry over.

## What the native mind decided, from entry [param i] of [param out], read back for
## the stages that pose the figure ([param facing] is the figure's own), and the carry and arms eased by it.
func _mind_done(out: PackedFloat64Array, i: int, facing: Basis) -> bool:
	var bits := int(out[i + GSHumanoidNativeMind.Out.BITS])
	state = GSHumanoidNativeMind.STATES[int(out[i])]
	crouch_amount = out[i + GSHumanoidNativeMind.Out.CROUCH]
	_fold = out[i + GSHumanoidNativeMind.Out.FOLD]
	_sprint = out[i + GSHumanoidNativeMind.Out.SPRINT]
	_climb = out[i + GSHumanoidNativeMind.Out.CLIMB]
	_support_weight = out[i + GSHumanoidNativeMind.Out.SUPPORT]
	_sprint_clip = bits & GSHumanoidNativeMind.OUT_SPRINT_CLIP != 0
	if bits & GSHumanoidNativeMind.OUT_STOP != 0:
		stop_action()
	if bits & GSHumanoidNativeCarry.OUT_STEPPED != 0:
		carry.stepped(out, i + GSHumanoidNativeMind.Out.COUNT if bits & GSHumanoidNativeCarry.OUT_CHANGED != 0 else -1)
	else:
		carry.step(_st_delta, bits & GSHumanoidNativeMind.OUT_CARRYING != 0)
	_tell_sprint()
	var standing := bits & GSHumanoidNativeMind.OUT_STANDING != 0
	arms.fist_to = 1.0 if hold == Hold.MELEE and standing else 0.0
	if not standing:
		arms.charge = -1.0
	arms.step(_st_delta, bits & GSHumanoidNativeMind.OUT_PUMPING != 0, _speed, _stride_fraction() if _anim != null else -1.0)
	if _anim == null:
		return false
	_st_facing = facing
	legs.travel = out[i + GSHumanoidNativeMind.Out.TWIST]
	legs.along_speed = out[i + GSHumanoidNativeMind.Out.ALONG]
	legs.backward = bits & GSHumanoidNativeMind.OUT_BACKWARD != 0
	var which := int(out[i + GSHumanoidNativeMind.Out.CLIP])
	var named: StringName
	if which >= 0:
		named = GSHumanoidNativeMind.CLIPS[which]
	elif which == GSHumanoidNativeMind.CLIP_ACTION:
		named = _action_full
	else:
		named = downed_clips[&"propped" if which == GSHumanoidNativeMind.CLIP_PROPPED else &"crawl"]
	_st_wanted = _want(named, out[i + GSHumanoidNativeMind.Out.RATE])
	if which < 0:
		_tuck_in_air()
	GSHumanoidSideStep.choose(legs, _st_wanted, _anim, _st_delta)
	if overlay != &"":
		_overlay_time += _st_delta * _overlay_rate
		if _overlay_stopping:
			_stop_time += _st_delta
	_st_up = _skeleton_up()
	return true


## The clip and its rate, queued on [param group] for one `GSSimClipBatch` call ([method _clip_done]).
func _step_clip(group: Array) -> void:  # perf-lint: allow untyped_array the batch's flat call list
	_play(_st_wanted[0], _st_wanted[1])
	if _action_from >= 0.0 and clip == _action_full:
		_seek_clip(_action_from)
		_action_from = -1.0
	if _clips == null:
		return
	_set_clip_detail(_st_far > ANIM_FAR)
	var args := _stride_args(legs.along_speed if _motion.has("velocity") else _st_speed, _st_delta)  # perf-lint: allow alloc the native call's argument row
	group.append_array([_clips, clip, args[0], args[1], args[2], args[3], args[4], args[5]])  # perf-lint: allow alloc the native call row


## The matched rate [param matched] that `GSSimClipBatch` returned for this figure's queued clip step.
func _clip_done(matched: float) -> void:
	_stride_done(matched)


## The overlays, then the upper body as one native row ([method _apply_upper]). While a cut is still eased out, or a change of weapon
## has let the fore-end go, the four native steps run one by one, since each reads the pose the one before it left.
func _step_upper() -> void:
	var delta := _st_delta
	_apply_overlays()
	_apply_secondary(delta)
	if _apply_upper(_st_seen, _st_far, _st_up):
		return
	if _st_seen:
		_apply_aim()
	_ease.step(_skeleton, delta)
	legs.apply(_skeleton, _st_up)
	if _st_seen and _st_far <= ANIM_FAR:
		_apply_carry()
	if _st_seen and _st_far <= SUPPORT_RANGE:
		_apply_support()
	if _st_seen and _st_far <= ANIM_FAR:
		carry.ease_due(_skeleton, _anim.get_animation(clip))
		# The ease turned the spine and gun arm under the solved support hand: solve it again on the eased gun.
		if carry.eased and _st_far <= SUPPORT_RANGE:
			_apply_support()


## The arms, swim and crawl, then the row of the legs' native step ([method _lower_native]).
func _step_lower() -> void:
	var seen := _st_seen
	var delta := _st_delta
	if seen and _st_far <= ANIM_FAR and hold != Hold.GUN:
		arms.apply(_skeleton, _model, _anim.get_animation(clip), _to_figure())
		arms.close_hands(_skeleton, _model, _anim)
	_apply_swim(delta)
	_apply_crawl_feet(_st_speed, delta)  # After the body's tilt: a plant is a world point.
	# Then the legs' own pose turns no faster than they are drawn before the foot hold reads it: the hold then pins a foot where it
	# is drawn, not where a clip raced at the matched rate would put it. Held back after the hold, a planted foot skates.
	var wall_up := _st_facing.y.normalized()
	var on_wall := wall_run.step(_motion, delta, is_inside_tree())  # Eased, not flipped: a flip pops legs and arm.
	if seen and _st_far <= ANIM_FAR and on_wall > 0.0:
		wall_run.apply(_skeleton, _model, _anim.get_animation(clip), _to_figure(), hold == Hold.NONE, hold != Hold.GUN)
	var moving := _step_move_pose(seen and _st_far <= ANIM_FAR, delta)
	# Air clips are drawn as posed: their foot controls sit on each leg's end ([method GSHumanoidPoseMath._feet_on_legs]), and a knee held back from the take-off's tuck leaves the shoe half a shin off it.
	# Not while the wall run is still eased in: its run clip gives way to the fall clip the frame the run ends, and lifting the limit with it
	# draws the arms as posed, the support hand jumping far across in one frame.
	# A reshaped run's planted leg sweeps as fast as the ground goes by: held under that it is dragged along ([method GSHumanoidRunStride.leg_turn]).
	var rate := maxf(deg_to_rad(limb_turn_rate), _leg_turns.get(clip, 0.0) * _st_speed) if limb_turn_rate > 0.0 and seen and moving <= 0.0 and (on_wall > 0.0 or not clip in AIR_CLIPS) else 0.0
	# Off the floor the legs are drawn as posed even while the stride's clip still plays (a take-off's first frames): see
	# [member air_legs_free]: neither the stride limit nor the turn limit holds them.
	_air_legs = moving > 0.0 or air_legs_free and seen and on_wall <= 0.0 and not (downed or seated or driving) \
			and "on_floor" in _motion and not bool(_motion["on_floor"]) \
			and not ("wall_running" in _motion and bool(_motion["wall_running"])) \
			and state != GSPlayerAnimState.SWIM and state != GSPlayerAnimState.CLIMB
	# On the pose as drawn: a floor IK let go on landing turns no faster than a clip.
	var striking := overlay in STRIKE_CLIPS or arms.release_at < 1.0
	var arm_rate := deg_to_rad(strike_turn_rate) if striking else (deg_to_rad(arm_turn_rate) if arm_turn_rate > 0.0 and seen else -1.0)
	_lower_native(seen, delta, on_wall, wall_up, rate, arm_rate)


## Clips drawn without the limb turn limit.
const AIR_CLIPS: Array[StringName] = [GSHumanoidClips.JUMP, GSHumanoidClips.FALL, GSHumanoidClips.LAND, GSHumanoidClips.AIR_TUCK]


## The physics space the wall probe casts into, taken once on entering the tree (a cold path) so the 8 Hz probe does no lookup.
func _enter_tree() -> void:
	_wall_space = get_world_3d().direct_space_state
	if _mind != null:
		_mind.call(&"set_space", _wall_space)


func _exit_tree() -> void:
	_wall_space = null
	if _mind != null:
		_mind.call(&"set_space", null)


## Leaves the row `GSSimFigureSteps` takes for the legs after the upper body (wall, stride limit, floor, turn limit, resettle): the short
## [member _told_args] off the walls ([member _lower_short]), else [member _lower_args] with the plan's.
func _lower_native(seen: bool, delta: float, weight: float, up: Vector3, rate: float, arm_rate: float) -> void:
	legs.wall_weight = clampf(weight, 0.0, 1.0)
	_st_plan = 0
	var lift_before := floor_lift
	if legs.wall_weight <= 0.0 and wall_run.weight <= 0.0:
		_lift_body()
		_lower_short = _told_row(seen, delta, lift_before, rate, arm_rate)
		if _lower_short:
			return
	_lower_short = false
	# The wall in skeleton space before the body is lifted.
	var wall: Plane = legs._n.feet_wall(_skeleton, wall_run.wall) if legs.wall_weight > 0.0 and legs._n != null else wall_run.wall
	var on := legs.wall_weight > 0.0 and wall.normal != Vector3.ZERO
	var to_skel := _skeleton.global_transform.affine_inverse() if on else Transform3D.IDENTITY
	_lift_body()
	var wall_at := to_skel * wall
	var up_at := (to_skel.basis * up).normalized()
	var a := _lower_args
	a[0] = legs.wall_weight if on else 0.0
	a[1] = rate
	a[2] = delta
	# 3, 4, 6 and 7 are the floor plan's own, written by the native step from the row behind this one.
	a[5] = FOOT_HOLD_HEIGHT
	a[8] = FOOT_HOLD_RELEASE
	a[9] = floor_lift
	a[10] = arm_rate
	a[11] = 1.0 if _air_legs else 0.0
	a[12] = 1.0 if seen and wall_run.weight <= 0.0 else 0.0
	a[13] = wall_at.normal.x
	a[14] = wall_at.normal.y
	a[15] = wall_at.normal.z
	a[16] = wall_at.d
	a[17] = up_at.x
	a[18] = up_at.y
	a[19] = up_at.z
	_plan_row(seen, delta, lift_before)


## Everything else about how the player moves, as [method GSPlayerAnimState.advance] reads it, plus `downed`,
## `wall_running`, `sliding`, `velocity` (world; turns the legs), `wall` (a world [Plane]), `seated`
## ([method seat_height]), `driving` and `aim` (radians, up positive; left out, it stays).
func set_motion(motion: Dictionary) -> void:
	_motion = motion
	sprinting = bool(motion.get("sprinting", false))
	downed = bool(motion.get("downed", false))
	propped = downed and bool(motion.get("propped", false))
	seated = bool(motion.get("seated", false))
	driving = bool(motion.get("driving", false))
	if motion.has("aim"):
		aim(float(motion["aim"]))


## Where the player looks, up or down, in radians (up positive; `deg_to_rad` a controller's
## `state.pitch`). Drawn on the next [method animate]: waist and chest bend by it, held to
## [constant AIM_LIMIT].
func aim(pitch_radians: float) -> void:
	aim_pitch = clampf(pitch_radians, -AIM_LIMIT, AIM_LIMIT) if is_finite(pitch_radians) else 0.0
	_view_pitch = pitch_radians if is_finite(pitch_radians) else 0.0


## How high above the feet the hips are when sitting, in metres at this figure's height: a game
## puts the figure's origin this far under the seat.
func seat_height() -> float:
	var base: float = GSHumanoidAssets.sit_height()
	if _skeleton == null or base <= 0.0:
		return height * 0.25
	return base * height / maxf(GSHumanoidFrames.measure(_mesh, _model), 0.01)


## What the hand holds: [enum Hold].
func set_hold(kind: int) -> void:
	hold = kind


## A melee swing over whatever the legs are doing: [constant GSHumanoidClips.SLASH] by default,
## [constant GSHumanoidClips.STAB] or [constant GSHumanoidClips.PUNCH] for empty hands.
func swing(which: StringName = &"") -> void:
	if which == &"":
		which = GSHumanoidClips.PUNCH if hold == Hold.NONE else GSHumanoidClips.SLASH
	_start_overlay(which, 1.4)



## The knife throw's meter as the game reports it (0 to 1 while winding up, below 0 when not): the throwing arm
## cocks back over the head and the chest turns with it, further the fuller the meter.
func set_throw_charge(fraction: float) -> void:
	arms.charge = fraction if is_finite(fraction) else -1.0


## The throw itself: the arm whips forward from wherever the windup had it, and the chest turns through.
func throw_release() -> void:
	arms.charge = -1.0
	arms.release()


## A hit: the kit's flinch on the upper body, pushed past its authored pose so a third-person view reads it.
func flinch() -> void:
	if flinch_gain > 0.0: _start_overlay(GSHumanoidClips.HIT, 1.0); _overlay_gain = flinch_gain
	secondary.hit()


## A gesture over the upper body: wave, yes, no.
func emote(which: StringName) -> void:
	_start_overlay(which, 1.0)


## Plays the avatar action [param id] that began [param elapsed] seconds ago, so a late joiner lands in step. Upper body over the legs, except [constant GSHumanoidActions.FULL_BODY] ids and an uploaded clip that moves
## the legs or hips (upper body only too when the player is not standing still). A looping action holds until [method stop_action] or the player moves. False when the body has no clip.
func play_action(id: StringName, loop: bool = false, elapsed: float = 0.0) -> bool:
	var wanted := GSHumanoidActions.clip_name(id)
	if _anim == null or not _anim.has_animation(wanted):
		return false
	stop_action()
	if GSHumanoidActions.is_full_body(id):
		action = id
		_action_full = wanted
		return true
	var source := _anim.get_animation(wanted)
	var length := source.length
	if not loop and elapsed >= length:
		return true
	if bool(source.get_meta(GSHumanoidActions.META_FULL_BODY, false)) and _stands_free():
		action = id
		_action_full = wanted
		_action_from = fposmod(maxf(elapsed, 0.0), length)
		_action_left = INF if loop else length - _action_from
		return true
	_start_overlay(wanted, 1.0)
	action = id
	_overlay_loop = loop
	_overlay_blend = ACTION_BLEND_IN
	_overlay_time = maxf(elapsed, 0.0)
	return true


## Whether the legs are free for a full-body upload: on the spot, not carried, not down.
func _stands_free() -> bool:
	return not (seated or driving or downed) and (state == GSPlayerAnimState.IDLE or state == GSPlayerAnimState.CROUCH_IDLE)


## Adds the uploaded action [param id] from [param scene] (a built GLB) so [method play_action] can
## play it; the library is shared by every figure of the body. Success is false when already there.
func add_action_scene(id: StringName, scene: Node, clip: String, loop: bool = false) -> GSResult:
	if _anim == null or _skeleton == null or not _anim.has_animation(GSHumanoidClips.IDLE):
		return GSResult.fail(GSError.CODE_STATE, "this figure has no skinned body to play a clip on")
	var wanted := GSHumanoidActions.clip_name(id)
	if _anim.has_animation(wanted):
		return GSResult.success(false)
	var prefix := GSHumanoidClips._skeleton_prefix(_anim.get_animation(GSHumanoidClips.IDLE))
	var made := GSHumanoidActions.from_upload(scene, clip, _skeleton, prefix, loop, _anim.get_animation(GSHumanoidClips.IDLE))
	if not made.ok:
		return made
	var err := _anim.get_animation_library(&"").add_animation(wanted, made.value)
	if err != OK:
		return GSResult.failure(GSError.from_engine(err, "adding an uploaded action"))
	return GSResult.success(true)


## The node a held weapon hangs from: "right_hand" or "hand" ([constant HAND_BONE]), turned so its
## -Z is the way the figure faces holding a gun, +Y up, at metre scale. "head_top", "crest" or
## "hat" is the crown of the head, upright, following the head bone (hidden by [member hide_head]).
func attachment(point: StringName) -> Node3D:
	if HEAD_MOUNTS.has(point):
		return _crown_mount()
	if point != &"right_hand" and point != &"hand":
		return null
	if _hand != null and is_instance_valid(_hand):
		return _hand
	_hand = _bone_mount("Hand", HAND_BONE, Vector3(0.26, height * 0.62, -0.34))
	if _hand.get_parent() != self:
		# The weapon follows the figure's height like the grips do (a 1.4 m body keeps a 1.8 m body's rifle in proportion).
		_hand.transform = GSHumanoidFrames.hand_frame(_skeleton, _anim, _model, _to_figure()) * Transform3D(Basis.from_scale(Vector3.ONE * held_scale * height / 1.8), Vector3.ZERO)
	return _hand


func _crown_mount() -> Node3D:
	if _crown != null and is_instance_valid(_crown):
		return _crown
	_crown = _bone_mount("Crown", HEAD_BONE, Vector3(0.0, height, 0.0))
	if _crown.get_parent() != self:
		_crown.transform = GSHumanoidFrames.crown_local(_skeleton, _to_figure(), height)
	return _crown


## A node under a bone attachment, or under the figure at [param fallback] when there is no such bone.
func _bone_mount(node_name: String, bone_name: String, fallback: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = node_name
	if _skeleton == null or _skeleton.find_bone(bone_name) < 0:
		node.position = fallback
		add_child(node)
		return node
	var bone := BoneAttachment3D.new()
	bone.name = node_name + "Bone"
	bone.bone_name = bone_name
	_skeleton.add_child(bone)
	bone.add_child(node)
	return node


## The drawn model, for [GSPlayerRagdoll] (it finds the skeleton and the skinned mesh under it).
func body_node() -> Node3D:
	return _model


func skeleton() -> Skeleton3D:
	return _skeleton


func mesh() -> MeshInstance3D:
	return _mesh


## The pose as drawn now, for a replay (overlays, aim and swim tilt included); [method pose_apply]
## puts it back. See [GSHumanoidPoseRecord] for the layout.
func pose_record() -> PackedFloat32Array:
	return _mark_unheld(GSHumanoidPoseRecord.record(_skeleton, _model))


## Draws the pose between two [method pose_record]s, [param alpha] of the way to [param b]. False
## (and nothing changed) when either is from another skeleton.
func pose_apply(a: PackedFloat32Array, b: PackedFloat32Array, alpha: float) -> bool:
	if not _apply_record(a, b, alpha):
		return false
	# Two recorded rows apart the blend can carry a foot under the floor; every leg bone was just written, so the lift does not add up.
	_lift_body()
	if _on_a_floor():
		legs.on_floor(_skeleton, _model.transform * _skel_to_model, _floor_ankles, floor_lift)
	if _worn != null:
		_worn_step()
	return true


## Shows or hides the body (the local player's own, in first person). The hand stays where it
## is: a weapon model hung there hides with it.
func set_drawn(on: bool) -> void:
	if _model != null:
		_model.visible = on


func describe() -> Dictionary:
	return {
		"art": from_art,
		"body": String(look.body) if look != null else "",
		"look": look.to_dict() if look != null else {},
		"state": String(state),
		"clip": String(clip),
		"overlay": String(overlay),
		"aim": snappedf(rad_to_deg(aim_pitch), 0.1),
		"seated": seated,
		"driving": driving,
		"hold": hold,
		"carry": carry.describe(),
		"arms": arms.describe(),
		"secondary": secondary.describe(),
		"downed": downed,
		"anim_step": anim_step,
		"visible": visible,
	}
