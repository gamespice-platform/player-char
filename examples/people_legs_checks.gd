class_name GSPeopleLegsChecks
extends RefCounted

## The suite's legs sections (heading, backward, wall feet, first-person body), split out to keep
## people_selftest under the file-size gate. Reports through the suite's `_section` and `_check`.

const DT := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("legs follow the way you move")
	await _check_walk(Vector3(0, 0, 1.6), "backward")
	await _check_walk(Vector3(1.6, 0, 0), "strafing right")
	await _check_walk(Vector3(0, 0, -1.6), "forward")
	await _check_crouch_strafe(Vector3(1.6, 0, 0), "right")
	await _check_crouch_strafe(Vector3(-1.6, 0, 0), "left")
	await _check_floor()
	await _check_floor_lift()
	_check_air_feet()
	await _check_takeoff_feet()
	await _check_far_skip()
	await _check_ranges()
	await _check_offscreen()
	await _check_layers()
	await _check_wall()
	suite._section("your own body in first person")
	await _check_own_view()


func _figure() -> GSHumanoidFigure:
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	return g


## Jump, fall and land keep each foot control (an IK bone off the root, the shoe skinned to it) on the end of the leg
## they draw. Grounded with a drop read after the body was already lowered, the fall's left control stayed up two shins
## off its leg; the jump and the landing keyed theirs up to a shin off. Either way the shoe stretched like a cane.
func _check_air_feet() -> void:
	var g := _figure()
	var sk := g.skeleton()
	var anim: AnimationPlayer = g.get("_anim")
	var worst := 0.0
	var where := ""
	var widest := {}
	for clip: StringName in [GSHumanoidClips.JUMP, GSHumanoidClips.FALL, GSHumanoidClips.LAND]:
		if not anim.has_animation(clip):
			continue
		var a := anim.get_animation(clip)
		var t := 0.0
		while t <= a.length:
			sk.reset_bone_poses()
			for k in a.get_track_count():
				var bone := sk.find_bone(String(a.track_get_path(k).get_concatenated_subnames()))
				if bone < 0:
					continue
				if a.track_get_type(k) == Animation.TYPE_POSITION_3D:
					sk.set_bone_pose_position(bone, a.position_track_interpolate(k, t))
				elif a.track_get_type(k) == Animation.TYPE_ROTATION_3D:
					sk.set_bone_pose_rotation(bone, a.rotation_track_interpolate(k, t))
			sk.force_update_all_bone_transforms()
			var apart := sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin.distance_to(sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin)
			widest[clip] = maxf(float(widest.get(clip, 0.0)), apart)
			for names: Array in GSHumanoidLegs.LEGS:
				var lower := sk.find_bone(names[1])
				var foot := sk.find_bone(names[2])
				var end := sk.get_bone_global_rest(lower).affine_inverse() * sk.get_bone_global_rest(foot).origin
				var gap := (sk.get_bone_global_pose(foot).origin - sk.get_bone_global_pose(lower) * end).length() / end.length()
				if gap > worst:
					worst = gap
					where = "%s %s at %.2f s" % [clip, names[2], t]
			t += 0.05
	suite._check(worst <= 0.3, "jump, fall and land keep each foot on the end of its leg (worst %.2f shins off, %s)" % [worst, where])
	# The kit's jump ended and its land began in a split wider than the tucked fall between them, so the legs shot apart and back at each change.
	var split := float(widest.get(GSHumanoidClips.FALL, 0.0)) + 0.05
	suite._check(float(widest.get(GSHumanoidClips.JUMP, INF)) <= split and float(widest.get(GSHumanoidClips.LAND, INF)) <= split,
			"the jump and the landing open the legs no wider than the fall between them (%s)" % widest)
	g.queue_free()


## A running gun figure that takes off keeps each foot on its leg through the jump as drawn, not only in the clip alone:
## the FC GPU probe read the shoe 0.37-0.56 shins off its leg at 0.16 s into every jump after a run (the clip by itself 0.26).
func _check_takeoff_feet() -> void:
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.8)
	g.set_hold(GSHumanoidFigure.Hold.GUN)
	await suite.get_tree().physics_frame
	var sk := g.skeleton()
	var worst := 0.0
	var where := ""
	var run := Vector3(0, 0, -5.0)
	for i in 100:
		var air := i >= 60
		g.set_motion({"on_floor": not air, "alive": true, "vertical": 4.0 if air else 0.0, "velocity": run})
		g.animate(run.length(), DT)
		if not air:
			continue
		sk.force_update_all_bone_transforms()
		for names: Array in GSHumanoidLegs.LEGS:
			var lower := sk.find_bone(names[1])
			var foot := sk.find_bone(names[2])
			var end := sk.get_bone_global_rest(lower).affine_inverse() * sk.get_bone_global_rest(foot).origin
			var gap := (sk.get_bone_global_pose(foot).origin - sk.get_bone_global_pose(lower) * end).length() / end.length()
			if gap > worst:
				worst = gap
				where = "%s %s, frame %d of the air" % [g.clip, names[2], i - 60]
	suite._check(worst <= 0.3, "a run into a jump keeps each foot on the end of its leg as drawn (worst %.2f shins off, %s)" % [worst, where])
	g.queue_free()
	# The next check's camera is read afresh only on a later frame (GSHumanoidFrames reads the eye once a frame).
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame

## Holding a gun, the walk and run carry a drawn ankle (the end of the leg: the foot bones are IK controls) under
## the floor; the legs lift it back to its rest height, walking ahead, strafing and turning, at a short body's speeds.
func _check_floor() -> void:
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(9), 1.372)
	g.set_hold(GSHumanoidFigure.Hold.GUN)
	var sk := g.skeleton()
	var legs: Array = []
	for names: Array in GSHumanoidLegs.LEGS:
		var lower := sk.find_bone(names[1])
		legs.append([lower, sk.get_bone_global_rest(lower).affine_inverse() * sk.get_bone_global_rest(sk.find_bone(names[2])).origin])
	var to_fig := g.global_transform.affine_inverse() * sk.global_transform
	var rest: float = minf((to_fig * sk.get_bone_global_rest(sk.find_bone("Foot.L")).origin).y, (to_fig * sk.get_bone_global_rest(sk.find_bone("Foot.R")).origin).y)
	var low := INF
	var sunk := 0
	for i in 240:
		var off := deg_to_rad(90.0 * (i / 60))
		var speed := 2.58 if (i / 30) % 2 == 0 else 5.74
		g.set_motion({"on_floor": true, "alive": true, "velocity": Vector3(sin(off), 0, -cos(off)) * speed})
		g.animate(speed, DT)
		sk.force_update_all_bone_transforms()
		for leg: Array in legs:
			var y := (to_fig * sk.get_bone_global_pose(leg[0]) * (leg[1] as Vector3)).y - rest
			low = minf(low, y)
			sunk += 1 if y < -0.005 else 0
	suite._check(sunk == 0 and low > -0.005, "a gun walk and run keep the drawn ankles out of the floor (lowest %.3f m from rest, %d frames under)" % [low, sunk])
	g.queue_free()
	await suite.get_tree().process_frame


## An origin drawn under the tread it stands over (interpolated across a step's riser) has the body raised onto the
## floor, at once and only by the gap, mid-hop too; past the reach, above the floor, swimming or with no mask it stays
## where it is. Between animate calls (a far body's skipped frames) the lift follows the moved origin.
func _check_floor_lift() -> void:
	var step := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(4.0, 0.3, 4.0)
	step.add_child(box)
	suite.add_child(step)
	step.position = Vector3(40.0, 0.15, 0.0)
	var g := _figure()
	var body := g.get_node("Body") as Node3D
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	var lifts: Array[float] = []
	var ground := {"on_floor": true, "vertical": 0.0, "velocity": Vector3.ZERO}
	var swim := {"on_floor": false, "swimming": true, "vertical": 0.0, "velocity": Vector3.ZERO}
	var air := {"on_floor": false, "vertical": 3.0, "velocity": Vector3.ZERO}
	for case: Array in [[0.1, ground, 1], [-0.3, ground, 1], [0.35, ground, 1], [0.1, swim, 1], [0.1, ground, 0], [0.1, air, 1]]:
		g.global_position = Vector3(40.0, case[0], 0.0)
		g.floor_mask = case[2]
		g.set_motion(case[1])
		for i in (30 if case[1] == air else 3):
			g.animate(0.0, DT)
		lifts.append(g.floor_lift)
	suite._check(is_equal_approx(snappedf(lifts[0], 0.001), 0.2) and is_equal_approx(body.position.y, lifts[0]),
		"floor lift: an origin 0.2 m under the tread draws the body on it (%.3f m, model at %.3f)" % [lifts[0], body.position.y])
	suite._check(lifts[1] == 0.0 and lifts[2] == 0.0 and lifts[3] == 0.0 and lifts[4] == 0.0,
		"floor lift: none past the reach, above the floor, swimming or with no mask (%s)" % [lifts])
	suite._check(is_equal_approx(snappedf(lifts[5], 0.001), 0.2) and g.state in [GSPlayerAnimState.JUMP, GSPlayerAnimState.FALL],
		"floor lift: drawn mid-hop across the riser, still on the tread (%.3f m, state %s)" % [lifts[5], g.state])
	g.set_motion(ground)
	g.animate(0.0, DT)
	g.global_position = Vector3(40.0, -0.1, 0.0)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(is_equal_approx(snappedf(g.floor_lift, 0.001), 0.4) and is_equal_approx(body.position.y, g.floor_lift),
		"floor lift: moved without an animate call, the lift follows (%.3f m, model at %.3f)" % [g.floor_lift, body.position.y])
	g.floor_mask = 1
	g.queue_free()
	step.queue_free()
	await suite.get_tree().process_frame


## Far from the camera the clip advances every fourth frame; in between the legs' turn stays drawn, and a frame that
## changes neither clip nor turn leaves the poses exactly as they were (no rewrite to dirty the skeleton).
func _check_far_skip() -> void:
	var cam := Camera3D.new()
	suite.add_child(cam)
	cam.position = Vector3(0, 1.6, 60.0)
	cam.make_current()
	var g := _figure()
	var sk := g.skeleton()
	var root := sk.find_bone("Root")
	var hips := sk.find_bone("Hips")
	var velocity := Vector3(1.6, 0, 0)
	var held := 0
	var drifted := 0
	var steps: Array[int] = []
	for i in 90:
		var before := [sk.get_bone_pose_rotation(root), sk.get_bone_pose_rotation(hips)]
		var twist := g.legs.twist
		g.set_motion({"on_floor": true, "velocity": velocity})
		g.animate(velocity.length(), DT)
		if i < 60 or g.anim_step == 1:
			continue
		steps.append(g.anim_step)
		if g.legs.twist == twist and g._frame % g.anim_step != 0:
			held += 1
			if not (sk.get_bone_pose_rotation(root) == before[0] and sk.get_bone_pose_rotation(hips) == before[1]):
				drifted += 1
	suite._check(steps.size() == 30 and steps.min() == 4 and held >= 15 and drifted == 0,
		"far off, a skipped frame with a steady turn keeps the root and hips as drawn (%d of %d held, %d moved)" % [held, steps.size(), drifted])
	var turned := absf(g.legs.twist) > 0.5
	suite._check(turned, "and the root is still turned by the legs (twist %.2f)" % g.legs.twist)
	# Stopping eases the twist back on skipped frames too: the drawn turn follows it.
	var root_was := sk.get_bone_pose_rotation(root)
	for i in 3:
		g.set_motion({"on_floor": true, "velocity": Vector3.ZERO})
		g.animate(0.0, DT)
		if g._frame % g.anim_step == 0:
			break
	suite._check(not sk.get_bone_pose_rotation(root).is_equal_approx(root_was), "a turn that changes on a skipped frame is redrawn")
	# The client's frame-step ranges are read live: no far band is every second frame, no near band every frame.
	GSHumanoidFrames.forget_camera()
	g.animate(0.0, DT)
	var by_default := g.anim_step
	GSHumanoidFigure.anim_far_range = 0.0
	GSHumanoidFrames.forget_camera()
	g.animate(0.0, DT)
	var no_far := g.anim_step
	GSHumanoidFigure.anim_near_range = 80.0
	GSHumanoidFrames.forget_camera()
	g.animate(0.0, DT)
	var near := g.anim_step
	GSHumanoidFigure.anim_near_range = GSHumanoidFigure.ANIM_NEAR
	GSHumanoidFigure.anim_far_range = GSHumanoidFigure.ANIM_FAR
	suite._check(by_default == 4 and no_far == 2 and near == 1,
		"frame-step ranges: at 60 m every 4th by default (%d), anim_far_range 0 every 2nd (%d), anim_near_range 80 every frame (%d)" % [by_default, no_far, near])
	g.queue_free()
	cam.queue_free()
	await suite.get_tree().process_frame


## The client's ranges are read live by figures already built, and past [member GSHumanoidFigure.lift_range] a moved
## body stands on the floor only on the frames its clip steps (0, the default, lifts it every frame).
func _check_ranges() -> void:
	var cam := Camera3D.new()
	suite.add_child(cam)
	cam.position = Vector3(0, 1.6, 60.0)
	cam.make_current()
	var step := StaticBody3D.new()
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	(box.shape as BoxShape3D).size = Vector3(4.0, 0.3, 4.0)
	step.add_child(box)
	suite.add_child(step)
	step.position = Vector3(0.0, 0.15, 0.0)
	var g := _figure()
	g.global_position = Vector3(0.0, 0.1, 0.0)
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	# The first frame is always drawn (a figure never drawn is at its rest pose), so the mesh is read once it has been.
	g.animate(0.0, DT)
	var mesh := g.mesh()
	g.animate(0.0, DT)
	var defaults := mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and mesh.visibility_range_end == GSHumanoidFigure.DRAW_RANGE
	GSHumanoidFigure.shadow_range = 0.0
	GSHumanoidFigure.draw_range = 50.0
	GSHumanoidFigure.lod_bias = 0.2
	g.animate(0.0, DT)
	suite._check(defaults and mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and mesh.visibility_range_end == 50.0 \
			and is_equal_approx(mesh.lod_bias, 0.2),
		"ranges: at 60 m no shadow by default; shadow_range 0 casts one, draw_range and lod_bias reach the built mesh")
	GSHumanoidFigure.shadow_range = GSHumanoidFigure.SHADOW_RANGE
	GSHumanoidFigure.draw_range = GSHumanoidFigure.DRAW_RANGE
	GSHumanoidFigure.lod_bias = GSHumanoidFigure.LOD_BIAS
	GSHumanoidFigure.lift_range = 20.0
	for i in 4:
		g.animate(0.0, DT)
	var first := g.floor_lift
	g.global_position = Vector3(0.0, -0.1, 0.0)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	var held := g.floor_lift
	for i in 4:
		g.animate(0.0, DT)
	var stepped := g.floor_lift
	GSHumanoidFigure.lift_range = 0.0
	g.global_position = Vector3(0.0, 0.0, 0.0)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(is_equal_approx(snappedf(first, 0.001), 0.2) and held == first and is_equal_approx(snappedf(stepped, 0.001), 0.4) \
			and is_equal_approx(snappedf(g.floor_lift, 0.001), 0.3),
		"lift_range 20 at 60 m: the lift waits for a clip step (%.3f, held %.3f, stepped %.3f); 0 follows every frame (%.3f)" % [first, held, stepped, g.floor_lift])
	g.queue_free()
	step.queue_free()
	cam.queue_free()
	await suite.get_tree().process_frame


## Out of view (behind the camera) the step doubles; hidden, or out of view past the shadow's range, nothing of it is
## drawn and it is posed every [constant GSHumanoidFigure.UNSEEN_STEP] frames.
func _check_offscreen() -> void:
	var cam := Camera3D.new()
	suite.add_child(cam)
	cam.position = Vector3(0, 1.6, 10.0)
	cam.make_current()
	var g := _figure()
	var steps := []
	for facing in [0.0, PI]:
		cam.rotation = Vector3(0, facing, 0)
		GSHumanoidFrames.forget_camera()
		g.animate(0.0, DT)
		steps.append(g.anim_step)
	g.visible = false
	g.animate(0.0, DT)
	steps.append(g.anim_step)
	g.visible = true
	cam.position = Vector3(0, 1.6, 60.0)
	cam.rotation = Vector3(0, PI, 0)
	GSHumanoidFrames.forget_camera()
	g.animate(0.0, DT)
	steps.append(g.anim_step)
	var lazy: int = GSHumanoidFigure.LAZY_STEP
	suite._check(steps == [1, 2, lazy, lazy], "in view near 1, behind the camera 2, hidden and far behind not posed at all (got %s)" % [steps])
	GSHumanoidFigure.lazy_unseen = false
	GSHumanoidFrames.forget_camera()
	g.animate(0.0, DT)
	suite._check(g.anim_step == GSHumanoidFigure.UNSEEN_STEP, "with lazy_unseen off, far behind every 8th frame")
	GSHumanoidFigure.lazy_unseen = true
	# A second view's camera facing it (a capture's orbit, a picture in picture) counts as seen, at its own distance.
	var watcher := Camera3D.new()
	suite.add_child(watcher)
	watcher.position = Vector3(0, 1.6, 3.0)
	GSHumanoidFrames.watchers.append(watcher)
	g.animate(0.0, DT)
	var watched := [g.anim_step, g._step_seen]
	GSHumanoidFrames.watchers.clear()
	watcher.queue_free()
	suite._check(watched == [1, true], "a watcher 3 m in front of a figure far behind the camera: step 1, seen (got %s)" % [watched])
	g.set_motion({"on_floor": true, "velocity": Vector3(1.6, 0, 0)})
	for i in 40:
		g.animate(1.6, DT)
	# Unseen, it is not posed at all (lazy_unseen), so frames only owe time; stop on one the 4th-frame step would skip.
	while (g._frame + 1) % 4 != 1:
		g.animate(1.6, DT)
	var owed_before: float = g._owed
	cam.rotation = Vector3.ZERO
	GSHumanoidFrames.forget_camera()
	g.animate(1.6, DT)
	suite._check(g.anim_step == 4 and g._frame % 4 != 0 and owed_before > 0.0 and g._owed == 0.0,
		"turning to face it advances the clip on a frame that would have been skipped (step %d, frame %d, owed %.3f)" % [g.anim_step, g._frame, g._owed])
	g.queue_free()
	cam.queue_free()
	await suite.get_tree().process_frame


static func _yaw_of(basis: Basis) -> float:
	var z := basis.z
	return atan2(z.x, z.z)


## Carried at [param velocity] (world), the foot it stands on stays put and the hips turn toward
## the way it goes while the chest keeps facing -Z.
func _check_walk(velocity: Vector3, who: String) -> void:
	var g := _figure()
	# The hips against the chest is the legs' turn alone: the secondary layer's stride counter-turn moves the chest.
	g.secondary.amount = 0.0
	var sk := g.skeleton()
	var feet := [sk.find_bone("Foot.L"), sk.find_bone("Foot.R")]
	var ground := INF
	var start: Array = []
	var worst := 0.0
	var stances := 0
	var turn := 0.0
	var rates: Array[float] = []
	for i in 150:
		g.position += velocity * DT
		g.set_motion({"on_floor": true, "velocity": velocity})
		g.animate(velocity.length(), DT)
		sk.force_update_all_bone_transforms()
		rates.append(g.body_node().get_node("AnimationPlayer").speed_scale)
		var at: Array = feet.map(func(b: int) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(b).origin)
		var k := 0 if at[0].y < at[1].y else 1
		ground = minf(ground, at[k].y)
		if i == 120:
			var hips := sk.global_basis * sk.get_bone_global_pose(sk.find_bone("Body")).basis
			var chest := sk.global_basis * sk.get_bone_global_pose(sk.find_bone("Torso")).basis
			turn = rad_to_deg(wrapf(_yaw_of(hips) - _yaw_of(chest), -PI, PI))
		if i < 30 or at[k].y > ground + 0.02 or (not start.is_empty() and start[0] != k):
			start.clear()
			continue
		if start.is_empty():
			start = [k, at[k], i]
		elif (i - int(start[2])) * DT >= 0.1:
			var moved: Vector3 = at[k] - start[1]
			worst = maxf(worst, Vector2(moved.x, moved.z).length() / ((i - int(start[2])) * DT))
			stances += 1
	var want_turn := rad_to_deg(g.legs.twist)
	suite._check(stances > 10 and worst < 0.3, "%s: the planted foot stays put (%.2f m/s at most over %d windows)" % [who, worst, stances])
	var back := velocity.z > 1.0
	var expect := -GSHumanoidLegs.MAX_TWIST if velocity.x > 1.0 else 0.0
	suite._check(g.legs.backward == back and (rates.slice(60).all(func(r: float) -> bool: return r <= 0.0) if back else rates.slice(60).all(func(r: float) -> bool: return r >= 0.0)),
		"%s: the stride clip plays %s (backward %s)" % [who, "in reverse" if back else "forward", g.legs.backward])
	suite._check(is_equal_approx(g.legs.twist, expect) and absf(absf(turn) - absf(want_turn)) < 12.0,
		"%s: the hips turn %.0f degrees from the chest (twist %.0f, wanted %.0f)" % [who, turn, want_turn, rad_to_deg(expect)])
	g.queue_free()
	await suite.get_tree().process_frame


## Crouched and strafing at [param velocity], the legs' twist leaves the hips and the head over the spot the clip
## draws them on: the turn pivots at the hips. Turned about the floor point under them, the crouched hips (a hand
## behind it) swung the upper body sideways off the head hit zone (FC's crouch walk HeadMid got 2 of 64 shots).
func _check_crouch_strafe(velocity: Vector3, side: String) -> void:
	var g := _figure()
	g.secondary.amount = 0.0
	var sk := g.skeleton()
	for i in 120:
		g.position += velocity * DT
		g.set_motion({"on_floor": true, "velocity": velocity, "crouched": true})
		g.animate(velocity.length(), DT)
	sk.force_update_all_bone_transforms()
	var bones := [sk.find_bone("Hips"), sk.find_bone("Head")]
	var drawn: Array = bones.map(func(b: int) -> Vector3: return sk.get_bone_global_pose(b).origin)
	var twist := rad_to_deg(g.legs.twist)
	g.legs.restore(sk)
	sk.force_update_all_bone_transforms()
	var worst := 0.0
	for k in bones.size():
		var off: Vector3 = drawn[k] - sk.get_bone_global_pose(bones[k]).origin
		worst = maxf(worst, Vector2(off.x, off.z).length())
	suite._check(absf(twist) > 60.0 and worst < 0.01,
		"crouch strafing %s: the hips and head stay over the clip's spot through the %.0f degree twist (%.3f m off)" % [side, twist, worst])
	g.queue_free()
	await suite.get_tree().process_frame


## A figure in view near the camera is posed bone for bone as with no camera at all (a server's); one behind the
## camera, only its shadow drawn, is posed without the aim, the carry and the support hand.
func _check_layers() -> void:
	var cam := Camera3D.new()
	suite.add_child(cam)
	cam.position = Vector3(0, 1.6, 10.0)
	cam.make_current()
	var near := _figure()
	var behind := _figure()
	var plain := _figure()
	for g: GSHumanoidFigure in [near, behind, plain]:
		g.set_hold(GSHumanoidFigure.Hold.GUN)
		g.aim_pitch = 0.5
	var steps := []
	for i in 12:
		cam.rotation = Vector3.ZERO
		GSHumanoidFrames.forget_camera()
		near.animate(1.5, DT)
		steps.append(near.anim_step)
		cam.rotation = Vector3(0, PI, 0)
		GSHumanoidFrames.forget_camera()
		behind.animate(1.5, DT)
	suite.remove_child(cam)
	GSHumanoidFrames.forget_camera()
	var none := suite.get_viewport().get_camera_3d() == null
	for i in 12:
		plain.animate(1.5, DT)
	suite.add_child(cam)
	GSHumanoidFrames.forget_camera()
	var sk_near: Skeleton3D = near._skeleton
	var sk_plain: Skeleton3D = plain._skeleton
	var sk_behind: Skeleton3D = behind._skeleton
	var worst := 0.0
	var apart := 0.0
	for b in sk_plain.get_bone_count():
		worst = maxf(worst, sk_near.get_bone_pose_rotation(b).angle_to(sk_plain.get_bone_pose_rotation(b)))
		apart = maxf(apart, sk_behind.get_bone_pose_rotation(b).angle_to(sk_plain.get_bone_pose_rotation(b)))
	suite._check(none and steps.max() == 1 and worst < 0.002,
		"in view near, every bone is posed as with no camera, to the 0.001 rad two figures differ by anyway (worst %.6f rad, no camera %s)" % [worst, none])
	suite._check(apart > 0.05, "behind the camera the aim and the gun arm are not posed (%.3f rad off at most)" % apart)
	for g: GSHumanoidFigure in [near, behind, plain]:
		g.queue_free()
	cam.queue_free()
	await suite.get_tree().process_frame


## Running along a wall at x = -0.45 (the runner's left), the wall-side foot is on the wall plane while it
## carries the body and swings off it between steps (the far one cannot reach upright; a game rolls the body).
func _check_wall() -> void:
	var g := _figure()
	var sk := g.skeleton()
	var wall := Plane(Vector3.RIGHT, -0.45)
	var seen: Array[Vector2] = []
	for i in 140:
		g.position += Vector3(0, 0, -5.0) * DT
		g.set_motion({"on_floor": false, "vertical": 0.0, "wall_running": true, "wall": wall, "velocity": Vector3(0, 0, -5.0)})
		g.animate(5.0, DT)
		await suite.get_tree().process_frame
		if i >= 20:
			var ankle: Vector3 = GSHumanoidLegs.ankles(sk)[0]
			seen.append(Vector2(ankle.y, absf(wall.distance_to(ankle))))
	var low: float = seen.map(func(v: Vector2) -> float: return v.x).min()
	var planted := seen.filter(func(v: Vector2) -> bool: return v.x < low + 0.05)
	var worst: float = planted.map(func(v: Vector2) -> float: return v.y).max()
	var swing: float = seen.map(func(v: Vector2) -> float: return v.y).max()
	suite._check(planted.size() >= 5 and worst < 0.02 and swing > 0.05,
		"wall run: the wall-side foot is on the wall plane in %d stance frames (%.3f m at most) and swings off (%.3f m)" % [planted.size(), worst, swing])
	g.set_motion({"on_floor": true, "velocity": Vector3.ZERO})
	for i in 30:
		g.animate(0.0, DT)
		await suite.get_tree().process_frame
	var ankles := GSHumanoidLegs.ankles(sk)
	suite._check(ankles.all(func(a: Vector3) -> bool: return absf(wall.distance_to(a)) > 0.2), "off the wall the feet are under the body again")
	g.queue_free()


func _check_own_view() -> void:
	var g := _figure()
	var sk := g.skeleton()
	var scale_of := func(bone: String) -> float: return sk.get_bone_pose_scale(sk.find_bone(bone)).x
	g.first_person = GSHumanoidOwnView.LEGS
	g.set_motion({"on_floor": true})
	for i in 5:
		g.animate(0.0, DT)
	suite._check(scale_of.call("Abdomen") < 0.01 and scale_of.call("Head") < 0.01 and scale_of.call("UpperLeg.L") > 0.9, "legs: everything from the belly up is gone, the legs are not")
	suite._check(g._own.cap_colour == g.look.top, "legs: a kit body's hip cap is its top colour")
	# A textured body under a white top: the cap was the white top inside camo (FC footage, a white disc ringed by pouches).
	var camo := GSHumanoidAssets.dyed(Color(0.22, 0.24, 0.16), Color(0.88, 0.87, 0.84), GSHumanoidAssets.team_tint)
	suite._check(camo.get_luminance() < 0.35 and camo.g > camo.b, "legs: a registered body's cap is its texture dyed like the body, not the white top (%s)" % camo.to_html(false))
	var shadow: Skeleton3D = g._own.shadow()
	suite._check(g.mesh().cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and shadow != null and shadow.get_bone_pose_scale(shadow.find_bone("Abdomen")).x > 0.9,
		"legs: the whole person's shadow comes from a shadow-only copy")
	var low: float = GSHumanoidLegs.ankles(sk).map(func(a: Vector3) -> float: return a.y).min()
	suite._check(absf(low) < 0.12, "legs: standing, the ankles are at the feet's origin (%.3f m)" % low)
	var hip_y := func() -> float:
		return (sk.global_transform * GSHumanoidIk.global_pose(sk, sk.find_bone("UpperLeg.L")).origin).y
	var stand_hip: float = hip_y.call()
	var leg: float = stand_hip - low
	suite._check(leg > 0.2 * g.height and leg < 0.65 * g.height, "legs: standing, hip to ankle is %.2f m of a %.2f m person (0.2 to 0.65; short cartoon legs)" % [leg, g.height])
	g.set_motion({"on_floor": true, "crouched": true})
	for i in 30:
		g.animate(0.0, DT)
	var crouch_low: float = GSHumanoidLegs.ankles(sk).map(func(a: Vector3) -> float: return a.y).min()
	var crouch_hip: float = hip_y.call()
	suite._check(absf(crouch_low) < 0.12 and crouch_hip < stand_hip - 0.02, "legs: crouched, the feet stay on the floor (%.3f m) and the hips drop (%.3f to %.3f m)" % [crouch_low, stand_hip, crouch_hip])
	g.set_motion({"on_floor": true})
	for i in 30:
		g.animate(0.0, DT)
	var back_at := func(pitch_degrees: float) -> float:
		g.aim(deg_to_rad(pitch_degrees))
		g.animate(0.0, DT)
		return g.body_node().position.z
	var level: float = back_at.call(0.0)
	var down: float = back_at.call(-89.0)
	var want := g.own_look_down_back * g.height / 1.8
	suite._check(absf(level) < 0.001 and want > 0.1 and absf(down - want) < 0.01,
		"legs: looking straight down the body trails %.2f m behind the eye (want %.2f), level it does not (%.3f)" % [down, want, level])
	g.first_person = GSHumanoidOwnView.THIRD
	var third: float = back_at.call(-89.0)
	g.first_person = GSHumanoidOwnView.LEGS
	suite._check(absf(third) < 0.001, "third person looking down: the body stays under the eye (%.3f)" % third)
	back_at.call(0.0)
	g.first_person = GSHumanoidOwnView.BODY
	g.animate(0.0, DT)
	suite._check(scale_of.call("Shoulder.L") < 0.01 and scale_of.call("Neck") < 0.01 and scale_of.call("Abdomen") > 0.9, "body: the head, neck and arms are gone, the chest is not")
	g.first_person = GSHumanoidOwnView.THIRD
	g.animate(0.0, DT)
	await suite.get_tree().process_frame
	suite._check(scale_of.call("Abdomen") > 0.9 and scale_of.call("Head") > 0.9 and g._own.shadow() == null and g.mesh().cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
		"third person: whole again, its own shadow, no copy")
	g.hide_head = true
	suite._check(scale_of.call("Head") < 0.01 and scale_of.call("Neck") > 0.9, "hide_head alone still takes only the head")
	g.hide_head = false
	_check_own_shadow_layers(g)
	await _check_cl_legs(g)
	g.queue_free()


## A game's own-body layer: the first-person shadow is drawn on it alone (the eye's flashlight leaves that layer out of
## its shadow casters, so your own head is not thrown on the wall), the drawn legs keep the mesh's layers.
func _check_own_shadow_layers(g: GSHumanoidFigure) -> void:
	var own := 1 << 18
	var drawn := g.mesh().layers
	g.own_shadow_layers = own
	g.first_person = GSHumanoidOwnView.LEGS
	g.animate(0.0, DT)
	var copy := g._own.shadow().get_child(0) as MeshInstance3D if g._own.shadow() != null else null
	suite._check(copy != null and copy.layers == own and g.mesh().layers == drawn,
		"own shadow layers: the shadow copy is on the game's layer alone, the legs on the mesh's (%d)" % (copy.layers if copy != null else -1))
	g.own_body_shown = false
	g.animate(0.0, DT)
	suite._check(g.mesh().layers == own, "own shadow layers: cl_legs off, the shadow-only mesh is on the game's layer")
	g.own_body_shown = true
	g.first_person = GSHumanoidOwnView.THIRD
	g.own_shadow_layers = 0
	g.animate(0.0, DT)
	suite._check(g.mesh().layers == drawn and g.mesh().cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON,
		"own shadow layers: third person is drawn on the mesh's layers again")


## `cl_legs` off: first person draws nothing of the body (no shrunk bones, cap or shadow copy), only a shadow; on again brings the legs back.
func _check_cl_legs(g: GSHumanoidFigure) -> void:
	var sk := g.skeleton()
	var store := GSCLegsFake.new()
	GSOwnBodySetting.follow(g, store)
	g.first_person = GSHumanoidOwnView.LEGS
	g.animate(0.0, DT)
	suite._check(g.own_body_shown and sk.get_bone_pose_scale(sk.find_bone("Abdomen")).x < 0.01 and g._own.shadow() != null, "cl_legs on (default): the legs view is built")
	store.set_value(false)
	g.animate(0.0, DT)
	suite._check(not g.own_body_shown and sk.get_bone_pose_scale(sk.find_bone("Abdomen")).x > 0.9 and g._own.shadow() == null and g.mesh().cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
		"cl_legs off: nothing drawn, no shrunk bones or shadow copy, the shadow stays")
	store.set_value(true)
	g.animate(0.0, DT)
	suite._check(sk.get_bone_pose_scale(sk.find_bone("Abdomen")).x < 0.01 and g._own.shadow() != null, "cl_legs on again: the legs are back")
	g.first_person = GSHumanoidOwnView.THIRD
	g.animate(0.0, DT)
	GSOwnBodySetting.follow(g, store)
	suite._check(store.changed.get_connections().size() == 1, "following the same figure and settings twice connects once")
	var plain := GSCLegsPlain.new()
	plain.value = false
	GSOwnBodySetting.follow(g, plain)
	suite._check(not g.own_body_shown, "a settings object without a changed signal still applies")
	g.own_body_shown = true
	_check_first_person_body()


## The older first-person path (head shadow-only, body pulled back) obeys the same setting.
func _check_first_person_body() -> void:
	var body := Node3D.new()
	var chest := MeshInstance3D.new()
	chest.name = "Chest"
	chest.mesh = BoxMesh.new()
	body.add_child(chest)
	var head := MeshInstance3D.new()
	head.name = "Head"
	head.mesh = BoxMesh.new()
	body.add_child(head)
	suite.add_child(body)
	var fp := GSPlayerFirstPersonBody.new()
	var store := GSCLegsFake.new()
	GSOwnBodySetting.follow(fp, store)
	fp.apply(body)
	suite._check(chest.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and is_equal_approx(body.position.z, fp.back_offset), "first-person body, cl_legs on: body drawn and pulled back")
	store.set_value(false)
	suite._check(chest.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY and body.position == Vector3.ZERO, "first-person body, cl_legs off: shadow only, not pulled back")
	store.set_value(true)
	suite._check(chest.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON and is_equal_approx(body.position.z, fp.back_offset), "first-person body, cl_legs on again: drawn")
	fp.restore()
	body.free()


class GSCLegsPlain extends RefCounted:
	var value := true

	func get_bool(_key: StringName, _fallback: bool = false) -> bool:
		return value


class GSCLegsFake extends RefCounted:
	signal changed(key: StringName, value: Variant, reason: StringName)
	var value := true

	func get_bool(_key: StringName, _fallback: bool = false) -> bool:
		return value

	func set_value(v: bool) -> void:
		value = v
		changed.emit(GSOwnBodySetting.KEY, v, &"user")
