class_name GSPlayerViewArms
extends "gs_player_view_arms_pass.gd"

## Your own arms in first person: put it under the camera's yaw pivot (not its pitch, or the arms swing with the look).
## [method set_downed] plays the crawl; [method set_held] poses the arms on a weapon mesh the host supplies ([GSViewGrip]).
## The head, neck and legs are shrunk away so only the arms and a little torso show; a game's own arms come from [member arms_factory].



## The bone-name prefixes of the arms and hands in the stock and registered kits.
const ARM_BONES: Array[String] = ["Shoulder.", "UpperArm.", "LowerArm.", "Hand", "Thumb", "Index", "Middle", "Ring", "Pinky"]


## A [member hide_vertex_fn] that keeps only the arms and hands: a team body's chest rig, pouches and helmet strap
## never cross the view.
static func not_arm(bone_name: StringName, _rest: Vector3) -> bool:
	var named := String(bone_name)
	for prefix: String in ARM_BONES:
		if named.begins_with(prefix):
			return false
	return true


## Builds the arms (once; a new [param p_look] rebuilds). Hidden until [method set_downed] says otherwise.
func build(p_look: GSHumanoidLook = null, p_height: float = 1.8) -> void:
	build_begin(p_look, p_height)
	if _build_stage == _BUILD_CLIPS: _build_stage = _BUILD_FIGURE  # the figure builds the clips itself; a worker wait would only spin
	while not build_step():
		pass


## Starts a [method build] that [method build_step] finishes over several calls, one stage each (the figure, then its
## mesh strip and material, then the real hands, then the mode), so a host warming rigs off-screen spreads one rig's
## cost over frames. A factory's arms are made here whole. The result is the same as [method build]'s.
func build_begin(p_look: GSHumanoidLook = null, p_height: float = 1.8) -> void:
	own_look = p_look if p_look != null else GSHumanoidLook.stock(0)
	look = _override if _override != null else own_look
	drawn_look = look
	if long_sleeves and sleeve_colour.a > 0.0 and not GSHumanoidLook.registered.has(look.body):
		drawn_look = look.copy()  # perf-lint: allow alloc once per build
		drawn_look.top = sleeve_colour
	height = p_height
	_clear()
	_build_stage = _BUILD_CLIPS
	_clips_asked = false

	if arms_factory.is_valid():
		_arms = arms_factory.call(look, height) as Node3D
		if _arms is GSHumanoidFigure:
			(_arms as GSHumanoidFigure).floor_mask = 0
			(_arms as GSHumanoidFigure).at_eye = true
		if _arms != null:
			add_child(_arms)
			_build_stage = _BUILD_FINISH


## Runs the next stage of a build started by [method build_begin]; true once the arms are built (and when no build is
## pending). [method tick] leaves the arms alone until then.
func build_step() -> bool:
	match _build_stage:
		_BUILD_CLIPS:
			# The clip set builds on a worker (one body a call with no threads), so the figure finds it ready, not a 280 ms stall.
			if not _clips_asked:
				_clips_asked = true
				GSHumanoidAssets.prepare_libraries([drawn_look.body])
			if GSHumanoidAssets.poll_libraries():
				_build_stage = _BUILD_FIGURE
		_BUILD_FIGURE:
			_build_figure()
			_build_stage = _BUILD_DRESS
		_BUILD_DRESS:
			# The mesh strip is the dearest stage of a first build: a piece of it a call (see [method _strip_begin]).
			if not _strip_begun:
				_strip_begin(_arms as GSHumanoidFigure)
				_strip_begun = true
			if _strip_phase():
				_strip_begun = false
				_build_dress(_arms as GSHumanoidFigure)
				_build_stage = _BUILD_HANDS
		_BUILD_HANDS:
			var figure := _arms as GSHumanoidFigure
			if real_hands and figure.skeleton() != null and figure.mesh() != null:
				_make_hands(figure)
			_build_stage = _BUILD_FINISH
		_BUILD_FINISH:
			_build_stage = _BUILD_DONE
			_fitted = false
			_ticks = 0
			_apply_mode()
			return true
		_:
			return true
	return false


## Whether a build started by [method build_begin] still has stages to run.
func building() -> bool:
	return _build_stage != _BUILD_DONE


## A server's arm set for every player ([param p_look]), drawn in place of each one's own; null goes back to
## [member own_look]. Rebuilds only when the drawn look changes.
func set_look_override(p_look: GSHumanoidLook) -> void:
	var was := look
	_override = p_look
	if own_look != null and (_override if _override != null else own_look) != was:
		build(own_look, height)


## Shows the crawling arms while [param on]. Always the prone crawl: a player propped on their back sees the held weapon, not arms.
func set_downed(on: bool) -> void:
	_downed = on
	_apply_mode()


## Poses the arms on [param grip]'s weapon (null puts the mode away). While downed the crawl still wins; with no grip the arms are as before.
## The same grip again changes nothing and costs nothing: a host hands it over every frame (GSHeldViewArms.present), and
## re-applying the mode each time looked the figure's clip up by a recursive find_child and re-keyed both arms' bones.
# hot-script: hook runs when the held item or its fit changes, not each frame
func set_held(grip: GSViewGrip) -> void:
	if grip == _grip:
		return
	# A new weapon is a cut: the old gun's elbow side must not slew across 25 degrees a frame to the new one's (a 0.1 m a frame sweep).
	_last_pole_right = Vector3.ZERO
	_last_pole_left = Vector3.ZERO
	_pole_speed_right = 0.0
	_pole_speed_left = 0.0
	# Nor keep its clearing turn: the scan eases from it, so a fresh draw starts its elbow scan from rest, not from the
	# swivel the last weapon left.
	_turn_right = 0.0
	_turn_left = 0.0
	_swap_cut = true
	_grip = grip
	_apply_mode()


## Added to the host's weapon mount (metres, in the yaw pivot's frame) so the weapon breathes and bobs with the shoulders; the hands reach for the grip either way.
func sway() -> Vector3:
	return _sway


## `viewmodel_fov`'s hook (gs-menu's applier calls it on its `gs_view_model` group): [member hands_fov] from 4:3 degrees.
func set_hands_fov_at_4_3(horizontal: float) -> void:
	hands_fov = GSViewLens.vertical_from_horizontal_4_3(horizontal)


## [param world] moved where the arms' [method lens] draws it: what is worn on the arms (a watch, a bracelet) calls it
## on its own solved transform so it stays on the drawn wrist. Identity while the lens is 1.
func lensed(world: Transform3D) -> Transform3D:
	var k := lens()
	if k == 1.0:
		return world
	var eye := get_viewport().get_camera_3d().global_transform
	return eye * Transform3D(Basis.from_scale(Vector3(k, k, 1.0)), Vector3.ZERO) * eye.affine_inverse() * world


func _apply_mode() -> void:
	var was := shown
	shown = _downed or _grip != null

	if _arms == null:
		return

	_arms.visible = shown and not hide_until_fitted
	var held := _holding()
	if not (shown and held):
		for hand in _hands:
			hand.visible = false

	if _arms.has_method("set_motion"):
		_arms.call("set_motion", {"downed": _downed, "propped": false})
	if _arms.has_method("set_hold"):
		_arms.call("set_hold", GSHumanoidFigure.Hold.GUN if _grip != null and not _downed else GSHumanoidFigure.Hold.NONE)

	# Only a change of mode refits (the fit depends on nothing else): a refit on every weapon swap let two
	# unfitted ticks lean from where the last frame left the arms, then snapped them back, and the elbow jumped.
	if was != shown or held != _was_holding:
		_fitted = false
		_ticks = 0
	if was != shown or _grip != null or not _right.is_empty():
		_right.clear()
		_left.clear()
	_was_holding = held
	_show_when_fitted()


## Advances the arms; [param speed] is the player's ground speed, which drives the crawl. The whole tick (the clip, the swap ease, sway,
## scales, trunk hold, reach and hands) is one GameSpice Sim call that reads and writes this node's fields.
# native-twin: GSSimViewArms.tick
func tick(speed: float, delta: float) -> void:
	if _arms == null or not shown or _build_stage != _BUILD_DONE:
		return
	_native_arms()
	if _pass != null:
		_pass.tick(self, speed, delta)


## The bones of both arms and their reach's scale, read by the native tick once per skeleton.
# hot-script: hook once per skeleton, asked by the native tick
func _bind_reach(skeleton: Skeleton3D, figure: GSHumanoidFigure) -> void:
	var clip := _clip_of(figure)
	_right = GSHumanoidIk.keyed_bones(skeleton, figure.body_node(), clip, ["UpperArm.R", "LowerArm.R", "Middle1.R"])
	_left = GSHumanoidIk.keyed_bones(skeleton, figure.body_node(), clip, ["UpperArm.L", "LowerArm.L", "Middle1.L"])
	_extend_scale = _arm_scale(skeleton, _right)
	_pack_pass_bones()


## With [member hide_until_fitted], the arms show once fitted and posed one tick past [constant FIT_TICKS].
func _show_when_fitted() -> void:
	if _arms != null and hide_until_fitted:
		_arms.visible = shown and _fitted and _ticks > FIT_TICKS


## The real hands are drawn: built, a weapon held, and the arms up.
func _real_on() -> bool:
	return real_hands and _hands.size() == 2 and _holding() and _grip.is_valid()


var _scaled_skeleton: Skeleton3D
var _scaled_bones := false
var _mitt_sent := NAN


## Seats the posed head bone at this node's origin; the clip already lies the person head toward -Z.
# hot-script: hook runs when the held item or its fit changes, not each frame
func _fit() -> void:
	_fitted = true
	var skeleton: Skeleton3D = (_arms as GSHumanoidFigure).skeleton() if _arms is GSHumanoidFigure else null

	if skeleton == null or _head < 0:
		return

	_arms.transform = Transform3D.IDENTITY
	var head := _arms.global_transform.affine_inverse() * (skeleton.global_transform * skeleton.get_bone_global_pose(_head)).origin
	var eye := held_eye_from_head if _holding() else eye_from_head
	var basis := Basis.from_scale(Vector3(held_scale * held_spread, held_scale, held_scale)) if _holding() else Basis.IDENTITY
	_arms.transform = Transform3D(basis, -(basis * head + eye))
	_base = _arms.position


## Where each wrist (the kit's finger roots) goes on [param grip], world: [firing, support] (support INF for one hand).
## Real hands put the wrist where the hand's grip point lands on the weapon; the mitts take [member palm_offset].
## Empty without GameSpice Sim.
# native-twin: GSSimViewArms.wrist_targets
func wrist_targets(grip: GSViewGrip) -> PackedVector3Array:
	_native_arms()
	return _hander.wrist_targets(self, grip) if _hander != null else PackedVector3Array()


## Logs once each time the hands go over [member hand_max_life].
func _report_size(big: bool) -> void:
	if big and not _hand_too_big:
		GSLog.error("gs_player_char", "a first-person hand came too near the eye and was drawn smaller", {"life": snappedf(_hand_life, 0.01), "max_life": hand_max_life, "hand_scale": hand_scale, "held_scale": held_scale})
	_hand_too_big = big
	_hand_life = 0.0


## The arms node, or null before [method build].
func arms() -> Node3D:
	return _arms


## The real hands, [firing, support] ([GSViewHand]), or empty before [method build] or for a factory's own figure.
func hands() -> Array[GSViewHand]:
	var out: Array[GSViewHand] = []
	for hand in _hands:
		out.append(hand)
	return out


## Metres from each wrist (the kit's middle-finger root) to where it goes on [param grip] (the real hands' seat, or
## the grip point plus [member palm_offset] for the mitts), the worst of the two; -1 when the arms are not shown on that grip.
# native-twin: GSSimViewArms.hand_error
func hand_error(grip: GSViewGrip) -> float:
	_native_arms()
	return _hander.hand_error(self, grip) if _hander != null else -1.0


func describe() -> Dictionary:
	return {"built": _arms != null, "shown": shown, "held": _holding(), "custom": arms_factory.is_valid(), "hidden_bones": _bones.size(),
		"overridden": _override != null, "detailed": _detail_on, "run": snappedf(run, 0.01),
		"real_hands": _real_on(), "left_arm": _arms != null and shown and not _left_hidden(), "reach_extended": snappedf(maxf(reach_extended_right, reach_extended_left), 0.001)}


func _clear() -> void:
	_build_stage = _BUILD_DONE
	if _arms != null:
		remove_child(_arms)
		_arms.queue_free()
		_arms = null

	for hand in _hands:
		if is_instance_valid(hand):
			remove_child(hand)
			hand.queue_free()
	_hands.clear()
	_pass_moved = false
	_two_arm_mesh = null
	_one_arm_mesh = null
	_bones.clear()
	_fingers.clear()
	_palm_x = 0.0
	_detail_on = false
	_arm_skeleton = null
	_depth_sent = Vector4(NAN, 0.0, 0.0, 0.0)
