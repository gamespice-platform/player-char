class_name GSPlayerViewArms
extends "gs_player_view_arms_unarmed.gd"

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


## The debug draw list's stand-in when [member debug_pose] is off (never appended to).
const _NO_DRAWN: Array = []


## Advances the arms; [param speed] is the player's ground speed, which drives the crawl.
func tick(speed: float, delta: float) -> void:
	if _arms == null or not shown or _build_stage != _BUILD_DONE:
		return

	if _arms is GSHumanoidFigure:
		(_arms as GSHumanoidFigure).animate(0.0 if _holding() else speed, delta)
	elif _arms.has_method("animate"):  # perf-lint: allow dynamic_call a factory's own arms node, duck-typed
		_arms.call("animate", 0.0 if _holding() else speed, delta)

	_swap_begin()
	_ticks += 1
	_hands_tick = true
	_hands_for = null
	_advance_sway(speed, delta)

	if not _fitted and _ticks >= FIT_TICKS and is_inside_tree():
		_fit()

	var skeleton: Skeleton3D = (_arms as GSHumanoidFigure).skeleton() if _arms is GSHumanoidFigure else null

	if skeleton != null:
		# Scales are written when they differ from the last write: the clip never drives scale, so a bone keeps it between ticks.
		if _scaled_skeleton != skeleton:
			_scaled_skeleton = skeleton
			_scaled_bones = false
			_mitt_sent = NAN
			_left_sent = Vector4(NAN, 0.0, 0.0, 0.0)
		if not _scaled_bones:
			_scaled_bones = true
			for i in _bones:
				skeleton.set_bone_pose_scale(i, Vector3.ONE * 0.001)

		# Eased: a weapon swap set the next weapon's scale in one frame, and the elbow jumped 0.1 m mid-holster.
		_fore = move_toward(_fore, clampf(forearm_scale, 0.2, 1.5) if _holding() else 1.0, FORE_RATE * delta)
		var fore := _fore

		# Real hands draw in the mitts' place: the kit's fingers shrink to the wrist, where the forearm still ends, and its
		# palm (forearm-weighted) is left undrawn by the material. The fingers alone left the palm on, a fist around the real hand.
		var real := _real_on()
		var mitt := 0.001 if real else (hand_scale if _holding() else 1.0) / fore
		if mitt != _mitt_sent:
			_mitt_sent = mitt
			for i in _fingers:
				skeleton.set_bone_pose_scale(i, Vector3.ONE * mitt)
			if _detail_on and _arms is GSHumanoidFigure and (_arms as GSHumanoidFigure).mesh() != null:
				(_arms as GSHumanoidFigure).mesh().set_instance_shader_parameter(&"palm_from", _palm_x if real else 0.0)

		_fold = move_toward(_fold, 1.0 if _left_hidden() else 0.0, delta / swap_ease if swap_ease > 0.0 else 1.0)
		_scale_left(skeleton, fore)
		_hold_trunk(skeleton, delta)
		_delta = delta
		_reach(skeleton)
		_swap_blend(skeleton, delta)
	_place_hands(skeleton)
	_arm_frame_end()
	_hands_tick = false
	_hands_for = null
	_apply_draw_depth()
	_show_when_fitted()


## With [member hide_until_fitted], the arms show once fitted and posed one tick past [constant FIT_TICKS].
func _show_when_fitted() -> void:
	if _arms != null and hide_until_fitted:
		_arms.visible = shown and _fitted and _ticks > FIT_TICKS


## Hands [member draw_depth] and the eye to the arms' and real hands' material (instance uniforms of [GSViewArmsMaterial]).
func _apply_draw_depth() -> void:
	if not _detail_on or not is_inside_tree():
		return
	var camera := get_viewport().get_camera_3d()
	var depth := draw_depth if camera != null and _holding() else 1.0
	var eye := camera.global_position if camera != null else Vector3.ZERO
	var sent := Vector4(depth, eye.x, eye.y, eye.z)
	var k := lens()
	# The sleeve's print magnification (GSViewArmsMaterial's team shader, draw_print): the lens, the arms' held scale and
	# the forearm stretch, so an atlas patch reads at the body's own print size. Never coarser than the body's own cut
	# (at least 1): a held scale under 1 made the tiles larger, and every FC judge frame called the print too large.
	var print_scale := maxf(1.0, k * _fore * (_arms.global_transform.basis.get_scale().y if _arms != null else 1.0))
	if sent == _depth_sent and k == _lens_sent and absf(print_scale - _print_sent) < 0.01:
		return
	_depth_sent = sent
	_lens_sent = k
	_print_sent = print_scale
	_depth_meshes.clear()
	if _arms is GSHumanoidFigure and (_arms as GSHumanoidFigure).mesh() != null:
		_depth_meshes.append((_arms as GSHumanoidFigure).mesh())
	for hand in _hands:
		if is_instance_valid(hand) and hand.mesh_instance() != null:
			_depth_meshes.append(hand.mesh_instance())
	for m in _depth_meshes:
		m.set_instance_shader_parameter(&"draw_depth", depth)
		m.set_instance_shader_parameter(&"draw_eye", eye)
		m.set_instance_shader_parameter(&"draw_lens", k)
	if _arms is GSHumanoidFigure and (_arms as GSHumanoidFigure).mesh() != null:
		(_arms as GSHumanoidFigure).mesh().set_instance_shader_parameter(&"draw_print", print_scale)


## The real hands are drawn: built, a weapon held, and the arms up.
func _real_on() -> bool:
	return real_hands and _hands.size() == 2 and _holding() and _grip.is_valid()


var _scaled_skeleton: Skeleton3D
var _scaled_bones := false
var _mitt_sent := NAN


## Seats the posed head bone at this node's origin; the clip already lies the person head toward -Z.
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


func _advance_sway(speed: float, delta: float) -> void:
	var run := clampf(speed / 6.0, 0.0, 1.0)
	_phase += delta * (TAU * 0.25 + run * TAU * 2.0)
	var breath := sin(_phase * 0.5) * breath_amplitude
	var step := run * bob_amplitude
	_sway = Vector3(cos(_phase) * step * 0.5, breath + absf(sin(_phase)) * step, 0.0) if _holding() else Vector3.ZERO

	if _fitted and _arms != null:
		_arms.position = _base + _sway * 0.5


## Two-bone IK of each hand onto the grip, after the clip: the firing arm (right, as the people hold a gun) and, for a two-hand grip, the left.
func _reach(skeleton: Skeleton3D) -> void:
	if not _holding() or not _grip.is_valid() or not (_arms is GSHumanoidFigure):
		if not _extended.is_empty():  # a reach let go puts its stretch back, else the arm keeps it
			_reset_reach(skeleton)
		return

	var figure := _arms as GSHumanoidFigure

	if _right.is_empty():
		_right = GSHumanoidIk.keyed_bones(skeleton, figure.body_node(), _clip_of(figure), ["UpperArm.R", "LowerArm.R", "Middle1.R"])
		_left = GSHumanoidIk.keyed_bones(skeleton, figure.body_node(), _clip_of(figure), ["UpperArm.L", "LowerArm.L", "Middle1.L"])
		_extend_scale = _arm_scale(skeleton, _right)

	_reset_reach(skeleton)
	_arm_frame(skeleton)

	var targets := _wrist_targets(_grip)
	var right_target: Vector3 = targets[0]
	var support_target: Vector3 = targets[1]
	right_target = _unarmed_right(right_target)
	_lean(skeleton, figure, right_target, support_target)

	var to_skeleton := skeleton.global_transform.affine_inverse()
	var out := to_skeleton.basis * (figure.global_transform.basis * elbow_pole)
	# Only the debug draw reads it: no array made per frame otherwise.
	var drawn: Array = [] if debug_pose else _NO_DRAWN

	if not _reacher_tried:
		_reacher_tried = true
		if native_reach and ClassDB.class_exists(&"GSSimViewArms") and ClassDB.class_has_method(&"GSSimViewArms", &"reach_arm"):
			_reacher = ClassDB.instantiate(&"GSSimViewArms")
	if _reacher != null:
		_reach_native_frame(skeleton)

	if not _right.is_empty():
		_stretch_upper(skeleton, _right, right_target)
		if _reacher != null:
			_reach_native(skeleton, true, right_target, right_target, out, _REACH_EXTEND | _REACH_CLEAR)
		else:
			reach_extended_right = _extend(skeleton, _right, right_target)
			var pole := _clear_pole(skeleton, _right, to_skeleton * right_target, _steady_pole(skeleton, _right, to_skeleton * right_target, out), true)
			pole = _slew_pole(_last_pole_right, (to_skeleton * right_target) - _arm_pose(skeleton, _right[0]).origin, pole, _pole_speed_right)
			_pole_speed_right = _slewed_speed
			_last_pole_right = pole
			GSHumanoidIk.two_bone(skeleton, _right, to_skeleton * right_target, pole, 1.0)
			hand_gap_right = _gap(skeleton, _right, right_target)
		if debug_pose:
			drawn.append([_grip.grip_world(), right_target, "Middle1.R"])

	if not _left.is_empty() and not _left_hidden():
		if _grip.is_two_hand() and not _runs_left():
			_stretch_upper(skeleton, _left, support_target)
		var rest := figure.global_transform * (_base + LEFT_REST)
		var target := rest
		if _unarmed() or _runs_left():
			target = _free_left_target()
		elif _grip.is_two_hand() and _reacher != null:
			# The native reach stretches and slides itself: the same steps as the script's below.
			target = _reach_native(skeleton, false, support_target, right_target + (support_target - _grip.support_world()), _left_out(to_skeleton, figure, out),
					_REACH_EXTEND | _REACH_SLIDE | _REACH_CLEAR)
		elif _grip.is_two_hand():
			reach_extended_left = _extend(skeleton, _left, support_target)
			# What the stretch could not cover slides toward the firing hand, as before it.
			target = _slide_to_reach(skeleton, _left, support_target, right_target + (support_target - _grip.support_world()))
		if _reacher == null:
			_reach_left_script(skeleton, figure, to_skeleton, out, target)
		elif not _grip.is_two_hand() or _runs_left():
			_reach_native(skeleton, false, target, target, _left_out(to_skeleton, figure, out), _REACH_CLEAR if _grip.is_two_hand() else _REACH_UNWIND)
		if debug_pose:
			drawn.append([_grip.support_world() if _grip.is_two_hand() else rest, target, "Middle1.L"])

	_stretch_binds(skeleton)

	if debug_pose:
		if _pose_debug == null:
			_pose_debug = GSViewArmsPoseDebug.new()
			add_child(_pose_debug)
		_pose_debug.draw(skeleton, drawn)


## The support elbow's pole (skeleton space): the firing one mirrored, or [member support_elbow_pole] for a two-hand grip that sets one.
func _left_out(to_skeleton: Transform3D, figure: GSHumanoidFigure, out: Vector3) -> Vector3:
	if _grip.is_two_hand() and support_elbow_pole.is_finite() and support_elbow_pole.length_squared() > 0.000001:
		return to_skeleton.basis * (figure.global_transform.basis * support_elbow_pole)
	return Vector3(-out.x, out.y, out.z)


## The support arm's elbow, solve and gap in script, toward [param target] (world): the specification [method _reach_native] matches to the bit.
func _reach_left_script(skeleton: Skeleton3D, figure: GSHumanoidFigure, to_skeleton: Transform3D, out: Vector3, target: Vector3) -> void:
	var left_out := _left_out(to_skeleton, figure, out)
	var left_pole := _steady_pole(skeleton, _left, to_skeleton * target, left_out)
	if _grip.is_two_hand():
		left_pole = _clear_pole(skeleton, _left, to_skeleton * target, left_pole, false)
	elif absf(_turn_left) > 0.5:
		# The support hand let go (a reload's mag hand): the turn it had eased to unwinds the same way, not in one frame.
		var line := (to_skeleton * target - _arm_pose(skeleton, _left[0]).origin).normalized()
		_turn_left = lerpf(_turn_left, 0.0, GSViewArmsClear.EASE)
		if line.is_normalized():
			left_pole = left_pole.rotated(line, deg_to_rad(_turn_left))
	left_pole = _slew_pole(_last_pole_left, (to_skeleton * target) - _arm_pose(skeleton, _left[0]).origin, left_pole, _pole_speed_left)
	_pole_speed_left = _slewed_speed
	_last_pole_left = left_pole
	GSHumanoidIk.two_bone(skeleton, _left, to_skeleton * target, left_pole, 1.0)
	hand_gap_left = _gap(skeleton, _left, target)


## Leans the arms toward whichever hand target (firing or support) is furthest out of its arm's reach, a step at a time, by up to [member max_lean] in all.
func _lean(skeleton: Skeleton3D, figure: GSHumanoidFigure, target: Vector3, support_target: Vector3) -> void:
	if _right.is_empty() or max_lean <= 0.0 or not _fitted:
		_leaned = Vector3.ZERO
		return

	# At most two goals (the firing hand, then a two-hand grip's support), held in locals: no arrays made per frame.
	var both := not _left.is_empty() and _grip.is_two_hand() and not _left_hidden() and support_target.is_finite()
	var to_local := skeleton.global_transform.basis.inverse()
	var shoulder_0 := skeleton.global_transform * _arm_pose(skeleton, _right[0]).origin
	var reach_0 := _reach_local(skeleton, _right)
	var shoulder_1 := Vector3.ZERO
	var reach_1 := 0.0
	if both:
		shoulder_1 = skeleton.global_transform * _arm_pose(skeleton, _left[0]).origin
		reach_1 = _reach_local(skeleton, _left)

	var lean := Vector3.ZERO

	for step in 8:
		var worst := 0.0
		var toward := Vector3.ZERO

		for i in (2 if both else 1):
			var to: Vector3 = (support_target - (shoulder_1 + lean)) if i == 1 else (target - (shoulder_0 + lean))
			var local := to_local * to
			var far: float = (local.length() - (reach_1 if i == 1 else reach_0) * LEAN_SLACK) * to.length() / maxf(local.length(), 0.0001)

			if far > worst:
				worst = far
				toward = to.normalized()

		if worst <= 0.001:
			break

		lean += toward * worst * 0.6

		if lean.length() > max_lean:
			lean = lean.normalized() * max_lean
			break

	lean = _lean_kept_behind(lean, shoulder_0, shoulder_1 if both else shoulder_0)

	# Eased only as the lean shrinks: more lean than needed still reaches. A lean that has to grow is taken at once,
	# or the support hand slid off a two-hand grip drawn after a one-hand one (grenade_launcher draw 0.26 m for 4 frames).
	if lean.length() >= _leaned.length():
		_leaned = lean
	else:
		_leaned = _leaned.move_toward(lean, LEAN_RATE * _delta)
	figure.global_position += _leaned


## The point on the segment from [param from] to [param to] nearest [param from] that the arm can reach (or [param to]).
func _slide_to_reach(skeleton: Skeleton3D, bones: Array[int], from: Vector3, to: Vector3) -> Vector3:
	if bones.is_empty():
		return from

	var inverse := skeleton.global_transform.affine_inverse()
	var shoulder := _arm_pose(skeleton, bones[0]).origin
	var radius := _reach_local(skeleton, bones)
	var d := inverse * to - inverse * from
	var f := inverse * from - shoulder

	if f.length() <= radius or d.length_squared() < 0.000001:
		return from

	var a := d.length_squared()
	var b := 2.0 * f.dot(d)
	var disc := b * b - 4.0 * a * (f.length_squared() - radius * radius)

	# A line that misses the reach ends at its nearest point to the shoulder, where the hit point would be as the line
	# grazes the reach. Answering [param to] there jumped the hand to the firing hand whenever the sway took the line
	# off the reach, and it flickered between the two from frame to frame.
	if disc < 0.0:
		return from + (to - from) * clampf(-b / (2.0 * a), 0.0, 1.0)

	return from + (to - from) * clampf((-b - sqrt(disc)) / (2.0 * a), 0.0, 1.0)


## Moves the arm's shoulder joint (the upper arm's pose position) out toward [param target] (world) by what the arm is
## still short of it, up to [method _extend_limit_to] (never into view); the metres moved (figure space), 0 when it reaches already.
func _extend(skeleton: Skeleton3D, bones: Array[int], target: Vector3) -> float:
	if not extend_reach or bones.size() < 3 or not target.is_finite():
		return 0.0
	var to := skeleton.global_transform.affine_inverse() * target - _arm_pose(skeleton, bones[0]).origin
	var short := to.length() - _reach_local(skeleton, bones)
	if not (short > 0.0):
		return 0.0
	var limit := _extend_limit_to(skeleton, bones[0], target)
	if limit >= 0.0:
		short = minf(short, limit)
	if not (short > 0.0):
		return 0.0
	var parent := skeleton.get_bone_parent(bones[0])
	var basis := _arm_pose(skeleton, parent).basis if parent >= 0 else Basis.IDENTITY
	skeleton.set_bone_pose_position(bones[0], skeleton.get_bone_pose_position(bones[0]) + basis.inverse() * (to.normalized() * short))
	_extended.append(bones[0])
	return short


## The support hand's size against its own when it is on a bolt handle.
const CYCLE_HAND_SIZE := 0.55

## The firing and support hand poses for [param grip] from [member hand_poses] (the support one empty for one hand):
## its kind's, a rifle's for an unknown kind, a knife's blended toward the throw's pinch by [member throw_grip].
func _grip_hands(grip: GSViewGrip) -> Array:
	# One tick reads it twice (the wrist targets, then the hands' seating) with nothing between that could change it.
	if _hands_tick and _hands_for == grip:
		return _hands_memo
	var out := _grip_hands_now(grip)
	if _hands_tick:
		_hands_for = grip
		_hands_memo = out
	return out


func _grip_hands_now(grip: GSViewGrip) -> Array:
	var rifle: Dictionary = hand_poses.get(GSViewHandPoses.RIFLE, {})
	var entry: Dictionary = hand_poses.get(grip.kind, rifle)
	var firing: Dictionary = entry.get(&"firing", rifle.get(&"firing", {}))
	if grip.kind == GSViewHandPoses.KNIFE and throw_grip > 0.0:
		var pinch: Dictionary = hand_poses.get(GSViewHandPoses.KNIFE_THROW, {})
		firing = GSViewHandPoses.blend(firing, pinch.get(&"firing", {}), clampf(throw_grip, 0.0, 1.0))
	var support: Dictionary = entry.get(&"support", {})
	# A reload's magazine (GSViewReload) or any other held part: its own support pose for as long as the host names it.
	if grip.support_kind != &"" and hand_poses.has(grip.support_kind):
		support = (hand_poses[grip.support_kind] as Dictionary).get(_SUPPORT_KEY, support)
	if support.is_empty() and grip.is_two_hand():
		support = rifle.get(&"support", {})
	if cycle_grip > 0.0 and grip.is_two_hand() and not support.is_empty():
		var pinch_hand: Dictionary = (hand_poses.get(GSViewHandPoses.KNIFE_THROW, {}) as Dictionary).get(&"firing", {})
		# Only the digits close to the pinch; the hand keeps the support grip's own orientation and place.
		var target := support.duplicate()
		for key: StringName in _DIGIT_KEYS:
			if pinch_hand.has(key):
				target[key] = pinch_hand[key]
		support = GSViewHandPoses.blend(support, target, clampf(cycle_grip, 0.0, 1.0))
	# The firing hand on a turn-bolt's knob closes to the same pinch: kept wrapped round a grip that is not there, it drew as
	# a fingerless fist on the knob (FC judge, sniper bolt cycle).
	if bolt_grip > 0.0 and not firing.is_empty():
		firing = GSViewHandPoses.blend(firing, _bolt_pinch(firing), clampf(bolt_grip, 0.0, 1.0))
	# One pair reused: _grip_hands' memo is the only holder, and it is re-pointed on every fresh read.
	_hands_pair[0] = firing
	_hands_pair[1] = support if grip.is_two_hand() else _NO_HAND
	return _hands_pair


## The firing pose [param firing] with its digits closed to the knife throw's pinch, kept for the pose it was built from:
## built once per firing pose, not per frame of a bolt's cycle.
func _bolt_pinch(firing: Dictionary) -> Dictionary:  # perf-lint: allow untyped_array a hand pose is GSViewHandPoses' untyped document
	if is_same(_bolt_pinch_of, firing):
		return _bolt_pinch_to
	var pinch_hand: Dictionary = (hand_poses.get(GSViewHandPoses.BOLT_KNOB, {}) as Dictionary).get(&"firing", {})  # perf-lint: allow all once per firing pose, off the poses document
	_bolt_pinch_of = firing
	_bolt_pinch_to = firing.duplicate()  # perf-lint: allow alloc once per firing pose
	for key: StringName in _DIGIT_KEYS:
		if pinch_hand.has(key):
			_bolt_pinch_to[key] = pinch_hand[key]
	if pinch_hand.has(&"size"):
		_bolt_pinch_to[&"size"] = pinch_hand[&"size"]
	return _bolt_pinch_to


var _bolt_pinch_of: Dictionary = {}  # perf-lint: allow untyped_array the hand pose it was built from (an untyped document)
var _bolt_pinch_to: Dictionary = {}  # perf-lint: allow untyped_array the pinched copy of that pose


const _SUPPORT_KEY: StringName = &"support"
const _DIGIT_KEYS: Array[StringName] = [&"thumb", &"index", &"middle", &"ring", &"pinky", &"spread"]
const _MIRROR_KEYS: Array[StringName] = [&"fingers", &"palm"]
const _NO_HAND: Dictionary = {}


## A right-hand pose for the left hand: its directions mirrored across the weapon's vertical plane.
static func _mirrored(hand: Dictionary) -> Dictionary:
	var out := hand.duplicate()
	for key: StringName in _MIRROR_KEYS:
		if out.has(key):
			var v: Vector3 = out[key]
			out[key] = Vector3(-v.x, v.y, v.z)
	return out


## [method _mirrored] of [param hand], built again only when the pose it came from is another dictionary (the tick's
## free-hand fist was a fresh copy every frame).
func _mirrored_cached(hand: Dictionary) -> Dictionary:  # perf-lint: allow untyped_array a hand pose row
	if not is_same(hand, _mirror_from):
		_mirror_from = hand
		_mirror_out = _mirrored(hand)
	return _mirror_out


## The real hands' world size: [method hand_life_size] in this node's scale.
func _hand_world_size() -> float:
	return hand_life_size() * global_transform.basis.get_scale().y


## A hand pose's own size against the arms' (its `size`, 1 when it has none).
static func _pose_size(pose: Dictionary) -> float:
	return float(pose.get(&"size", 1.0))


## Where each wrist (the kit's finger roots) goes on [param grip], world: [firing, support] (support INF for one hand).
## Real hands put the wrist where the hand's grip point lands on the weapon; the mitts take [member palm_offset].
func wrist_targets(grip: GSViewGrip) -> Array[Vector3]:
	return _wrist_targets(grip).duplicate()


## [method wrist_targets] into [member _wrists], reused: the tick reads it at once and keeps nothing.
func _wrist_targets(grip: GSViewGrip) -> Array[Vector3]:
	var basis := global_transform.basis
	if not (real_hands and _hands.size() == 2):
		var mirrored := basis * Vector3(-palm_offset.x, palm_offset.y, palm_offset.z)
		_wrists[0] = grip.grip_world() + basis * palm_offset
		_wrists[1] = grip.support_world() + mirrored if grip.is_two_hand() else Vector3.INF
		return _kept_deep(_wrists)
	var hands := _grip_hands(grip)
	var s := _hand_world_size()
	var centre: Vector3 = (hands[0] as Dictionary).get(&"centre", Vector3.ZERO)  # perf-lint: allow dynamic_call a Dictionary read, not a property
	var right := grip.grip_world() - _hand_frame(0, hands[0], grip.hand_forward_world(0), grip.hand_up_world(0)) * (centre * s * _pose_size(hands[0]))
	var left := Vector3.INF
	if grip.is_two_hand():
		var c: Vector3 = (hands[1] as Dictionary).get(&"centre", Vector3.ZERO)  # perf-lint: allow dynamic_call a Dictionary read, not a property
		left = grip.support_world() - _hand_frame(1, hands[1], grip.hand_forward_world(1), grip.hand_up_world(1)) * (Vector3(-c.x, c.y, c.z) * s * _pose_size(hands[1]))
	_wrists[0] = right
	_wrists[1] = left
	return _kept_deep(_wrists)


## [param targets] with each finite one closer to the eye than [member hand_min_depth] moved out along the view's forward to it.
func _kept_deep(targets: Array[Vector3]) -> Array[Vector3]:
	if hand_min_depth <= 0.0:
		return targets
	var to_local := global_transform.affine_inverse()
	var ahead := -global_transform.basis.z.normalized()
	for i in targets.size():
		var p := targets[i]
		if not p.is_finite():
			continue
		var depth := -(to_local * p).z
		if depth < hand_min_depth:
			targets[i] = p + ahead * (hand_min_depth - depth)
	return targets


## Seats the real hands on the solved wrists and closes their fingers; hides them when they are not drawn.
func _place_hands(skeleton: Skeleton3D) -> void:
	if _hands.size() != 2:
		return
	var on := _real_on() and skeleton != null and not _right.is_empty()
	# The free arm's hand stays while the arm folds away, shrinking with it ([member _fold]).
	var left_on := on and not _left.is_empty() and (not _left_hidden() or _fold < 1.0)
	_hands[0].visible = on
	_hands[1].visible = left_on
	if not on:
		return
	var hands := _grip_hands(_grip)
	var s := _hand_world_size()
	var rate := 1.0 if finger_rate <= 0.0 else 1.0 - exp(-finger_rate * _delta)
	var big := false
	var forward := _grip.hand_forward_world(0)
	var up := _grip.hand_up_world(0)
	# The firing hand on a bolt handle keeps the support hand's size: drawn smaller it read as a different, child's hand on the
	# same arms (FC sniper judge 2026-12-07); hand_max_life still shrinks it if it nears the eye.
	big = _seat(_hands[0], 0, skeleton, _right[2], hands[0], forward, up, s, rate)
	if not left_on:
		_report_size(big)
		return
	var support: Dictionary = hands[1]
	forward = _grip.hand_forward_world(1)
	up = _grip.hand_up_world(1)
	if support.is_empty():
		# The free hand pumping in a sprint (or shown idle): a fist, knuckles to the view's front.
		support = _mirrored_cached((hand_poses.get(GSViewHandPoses.FISTS, {}) as Dictionary).get(&"firing", {}))
		forward = global_transform.basis * Vector3.FORWARD
		up = global_transform.basis * Vector3.UP
	# Reaching across to a bolt handle brings the hand near the eye; it shrinks so it stays a hand, not a paddle.
	var folded := maxf(1.0 - smoothstep(0.0, 1.0, _fold), 0.001)
	big = _seat(_hands[1], 1, skeleton, _left[2], support, forward, up, s * folded * lerpf(1.0, CYCLE_HAND_SIZE, clampf(cycle_grip, 0.0, 1.0)), rate) or big
	_report_size(big)


## Seats [param hand] on [param wrist]; true when it had to be drawn smaller to stay within [member hand_max_life].
func _seat(hand: GSViewHand, slot: int, skeleton: Skeleton3D, wrist: int, pose: Dictionary, forward: Vector3, up: Vector3, s: float, rate: float) -> bool:
	var at := skeleton.global_transform * _arm_pose(skeleton, wrist).origin
	var size := s * _pose_size(pose)
	var most := _most_hand_size(at)
	var big := size > most
	if big:
		_hand_life = maxf(_hand_life, size / most * hand_max_life)
	hand.global_transform = Transform3D(_hand_frame(slot, pose, forward, up) * minf(size, most), at)
	hand.pose(pose, rate)
	return big


## Logs once each time the hands go over [member hand_max_life].
func _report_size(big: bool) -> void:
	if big and not _hand_too_big:
		GSLog.error("gs_player_char", "a first-person hand came too near the eye and was drawn smaller", {"life": snappedf(_hand_life, 0.01), "max_life": hand_max_life, "hand_scale": hand_scale, "held_scale": held_scale})
	_hand_too_big = big
	_hand_life = 0.0


func _gap(skeleton: Skeleton3D, bones: Array[int], target: Vector3) -> float:
	return (skeleton.global_transform * _arm_pose(skeleton, bones[2]).origin).distance_to(target)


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
func hand_error(grip: GSViewGrip) -> float:
	if not shown or grip == null or not grip.is_valid() or not (_arms is GSHumanoidFigure):
		return -1.0
	var skeleton := (_arms as GSHumanoidFigure).skeleton()
	if skeleton == null:
		return -1.0
	var targets := _wrist_targets(grip)
	var pairs := [["Middle1.R", targets[0]]]
	if grip.is_two_hand():
		pairs.append(["Middle1.L", targets[1]])
	var worst := 0.0
	for pair: Array in pairs:
		var bone := skeleton.find_bone(pair[0])
		if bone < 0:
			return -1.0
		var at := skeleton.global_transform * skeleton.get_bone_global_pose(bone).origin
		worst = maxf(worst, at.distance_to(pair[1]))
	return worst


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
	_extended.clear()
	_two_arm_mesh = null
	_one_arm_mesh = null
	_bones.clear()
	_fingers.clear()
	_palm_x = 0.0
	_detail_on = false
	_arm_skeleton = null
	_depth_sent = Vector4(NAN, 0.0, 0.0, 0.0)
	_depth_meshes.clear()
