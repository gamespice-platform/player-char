class_name GSHumanoidStand
extends GSHumanoidPoseMath

## Stands a registered body's clips up when they are built ([method GSHumanoidClips.retarget]): the kit's people stand on
## deeply bent knees, which a body with real proportions draws as a squat. Runs once per body, on the clip build, never per frame.

## The clips [method stand] straightens: the ones on both feet, not crouched, sat, lying, falling or climbing.
const STANDING: Array[StringName] = [GSHumanoidClips.IDLE, GSHumanoidClips.IDLE_GUN, GSHumanoidClips.WALK,
	GSHumanoidClips.WALK_GUN, GSHumanoidClips.RUN, GSHumanoidClips.RUN_GUN, GSHumanoidClips.SLASH, GSHumanoidClips.STAB, GSHumanoidClips.PUNCH,
	GSHumanoidClips.HIT, GSHumanoidClips.WAVE, GSHumanoidClips.YES, GSHumanoidClips.NO, GSHumanoidClips.SPRINT,
	&"ual_idle", &"ual_walk", &"ual_jog"]
## The most the sprint clip leans the trunk forward (degrees from upright, hips to head). The clip's own 34 sat the head 0.65 m over the lowest foot
## against the walk's 0.79 (FC real match, 1.37 m bodies: 0.78 to 0.95 against 1.04 to 1.11, read as a lunge); past this the hips are pitched back (every retargeted body; the kit's own body keeps the clip).
const SPRINT_MAX_LEAN := 15.0
## How far ahead of or behind the pelvis a sprinting stance foot may plant, over the leg's length (hip to ankle). The kit's clip plants it 0.51 of a leg
## off (FC real match, military and swat: a front-split lunge); the stride is drawn shorter about the pelvis, foot and leg together, and the stride table
## then plays it faster, so the cadence rises and the feet still do not skate. A real sprinter lands about a third of a leg ahead. Registered bodies only (the clip build's stand-up above 0).
const SPRINT_REACH := 0.32
## The same limit for the runs ([constant GSHumanoidClips.RUN], [constant GSHumanoidClips.RUN_GUN]). At the sprint's 0.32 the gun run a full-speed bot plays had a
## shorter stride than its walk and stepped over five times a second to keep its feet still on the ground: the "pacey" run.
const RUN_REACH := 0.38
## A foot within this much of a leg of the clip's lowest foot is planted (stance), not swinging.
const SPRINT_STANCE := 0.08
## The most a sprinting foot may pitch from its rest pose (degrees); the clip's trailing foot folds flat behind the shin (a twisted ankle on FC's military and swat bodies).
const SPRINT_MAX_ANKLE := 35.0
## How much of a leg's length a stood-up leg may reach across, so the knee keeps a little bend and never snaps straight.
const STAND_REACH := 0.97
## The clips a registered body's stride and ankles are limited in ([method limit_sprint_reach], [method limit_sprint_ankles]): every clip a bot runs in, not
## only the sprint (FC's bots run aiming, the gun run, at sprint pace).
const STRIDE_LIMITED: Array[StringName] = [GSHumanoidClips.SPRINT, GSHumanoidClips.RUN_GUN, GSHumanoidClips.RUN]


## [param library]'s [constant STANDING] clips (in place) with the hips raised [param amount] of the way from each key's height back to the rest's, and the legs
## solved again so every ankle stays where it was. The kit's people stand on bent knees, which a cartoon body carries but a body with real proportions draws as a squat.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func stand(library: AnimationLibrary, skeleton: Skeleton3D, amount: float) -> void:
	var body := skeleton.find_bone("Body") if skeleton != null else -1
	if library == null or body < 0 or amount <= 0.0:
		return
	var legs: Array = []
	for side in [".L", ".R"]:
		var thigh := skeleton.find_bone("UpperLeg" + side)
		var knee := skeleton.find_bone("LowerLeg" + side)
		var foot := skeleton.find_bone("Foot" + side)
		if thigh >= 0 and knee >= 0 and foot >= 0:
			# The drawn ankle is the shin's end: the foot bones hang off the root.
			legs.append([thigh, knee, skeleton.get_bone_global_rest(knee).affine_inverse() * skeleton.get_bone_global_rest(foot).origin])
	if legs.is_empty():
		return
	var rest_y := skeleton.get_bone_global_rest(body).origin.y
	for clip in STANDING:
		if library.has_animation(clip):
			_stand_clip(library.get_animation(clip), skeleton, body, legs, rest_y, amount)


## [param library]'s sprint clip (in place) with its trunk leaned no further than [constant SPRINT_MAX_LEAN] as a person holding a gun is drawn (the gun clip's
## abdomen to head over the clip's hips, which is what the figure plays): where a frame leans more, the hips are pitched back by the excess. The thighs hang off
## the body, not the hips, so the legs and their planted feet stay where the clip put them. Once per body, on the clip build.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func upright_sprint(library: AnimationLibrary, skeleton: Skeleton3D) -> void:
	if library == null or skeleton == null or not library.has_animation(GSHumanoidClips.SPRINT):
		return
	var hips := skeleton.find_bone("Hips")
	var head := skeleton.find_bone("Head")
	if hips < 0 or head < 0:
		return
	var animation := library.get_animation(GSHumanoidClips.SPRINT)
	var track := animation.find_track(NodePath("%s:Hips" % _skeleton_prefix(animation)), Animation.TYPE_ROTATION_3D)
	if track < 0:
		return
	var held: Array[int] = []
	var held_locals: Array = []
	if library.has_animation(GSHumanoidClips.IDLE_GUN):
		var gun := _locals(library.get_animation(GSHumanoidClips.IDLE_GUN), 0.0, skeleton)
		for bone_name in ["Abdomen", "Torso", "Neck", "Head"]:
			var bone := skeleton.find_bone(bone_name)
			if bone >= 0:
				held.append(bone)
				held_locals.append(gun[bone])
	var limit := deg_to_rad(SPRINT_MAX_LEAN)
	var parent := skeleton.get_bone_parent(hips)
	for k in animation.track_get_key_count(track):
		var time := animation.track_get_key_time(track, k)
		var locals := _locals(animation, time, skeleton)
		var drawn := locals.duplicate()
		for i in held.size():
			drawn[held[i]] = held_locals[i]
		var g := _globals(drawn, skeleton)
		var up: Vector3 = (g[head] as Transform3D).origin - (g[hips] as Transform3D).origin
		var flat := Vector3(up.x, 0.0, up.z)
		var lean := atan2(flat.length(), up.y)
		if lean <= limit or flat.is_zero_approx():
			continue
		var turn := Basis(Vector3.UP.cross(flat).normalized(), -(lean - limit))
		var pb: Basis = (g[parent] as Transform3D).basis if parent >= 0 else Basis.IDENTITY
		var hips_g: Basis = pb * (locals[hips] as Transform3D).basis
		animation.track_set_key_value(track, k, (pb.inverse() * turn * hips_g).get_rotation_quaternion().normalized())


## [param library]'s [param clip] (in place; sprint by default, gun run and run too, [constant STRIDE_LIMITED]) with its stride drawn shorter: every key's feet pulled toward the pelvis along the stride
## (fore and back only, no sideways splay) by one factor, so the stance foot plants within [constant SPRINT_REACH] of a leg ([constant RUN_REACH] for a run), each leg re-bent with the knee squared over it (`_bend_leg` square). The IK foot
## controls move (the boot is skinned to them) and the shin follows. The kit's long stride otherwise splits the legs and sits the hips down (a run squat). Once per body, on the clip build.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func limit_sprint_reach(library: AnimationLibrary, skeleton: Skeleton3D, clip: StringName = GSHumanoidClips.SPRINT) -> void:
	if library == null or skeleton == null or not library.has_animation(clip):
		return
	var legs: Array = []
	for side in [".L", ".R"]:
		var thigh := skeleton.find_bone("UpperLeg" + side)
		var knee := skeleton.find_bone("LowerLeg" + side)
		var foot := skeleton.find_bone("Foot" + side)
		if thigh < 0 or knee < 0 or foot < 0:
			return
		legs.append([thigh, knee, skeleton.get_bone_global_rest(knee).affine_inverse() * skeleton.get_bone_global_rest(foot).origin, foot,
			skeleton.find_bone("PoleTarget" + side)])
	var leg_len := skeleton.get_bone_global_rest(legs[0][0]).origin.distance_to(skeleton.get_bone_global_rest(legs[0][3]).origin)
	var animation := library.get_animation(clip)
	var prefix := _skeleton_prefix(animation)
	var written: Array = []
	for leg: Array in legs:
		written.append([leg[0], Animation.TYPE_ROTATION_3D])
		written.append([leg[1], Animation.TYPE_ROTATION_3D])
		written.append([leg[3], Animation.TYPE_POSITION_3D])
		if leg[4] >= 0:
			written.append([leg[4], Animation.TYPE_POSITION_3D])
	var at := {}
	for w: Array in written:
		var t := animation.find_track(NodePath("%s:%s" % [prefix, skeleton.get_bone_name(w[0])]), w[1])
		for k in (animation.track_get_key_count(t) if t >= 0 else 0):
			at[animation.track_get_key_time(t, k)] = true
	if at.is_empty() or leg_len <= 0.0:
		return
	var times: Array = at.keys()
	times.sort()
	var frames: Array = []
	var lowest := INF
	for time: float in times:
		var g := _globals(_locals(animation, time, skeleton), skeleton)
		frames.append(g)
		for leg: Array in legs:
			lowest = minf(lowest, (g[leg[3]] as Transform3D).origin.y)
	# The farthest a planted foot sits from the pelvis along the stride (z: the kit's people face along it).
	var far := 0.0
	for g: Array in frames:
		var pelvis: float = ((g[legs[0][0]] as Transform3D).origin.z + (g[legs[1][0]] as Transform3D).origin.z) * 0.5
		for leg: Array in legs:
			var foot: Vector3 = (g[leg[3]] as Transform3D).origin
			if foot.y <= lowest + SPRINT_STANCE * leg_len:
				far = maxf(far, absf(foot.z - pelvis))
	# A stride already short enough is still bent again: its knees are squared over its feet.
	var reach := SPRINT_REACH if clip == GSHumanoidClips.SPRINT else RUN_REACH
	var shrink := minf(1.0, reach * leg_len / maxf(far, 0.001))
	var poses: Array = []
	for g: Array in frames:
		var pelvis: float = ((g[legs[0][0]] as Transform3D).origin.z + (g[legs[1][0]] as Transform3D).origin.z) * 0.5
		for leg: Array in legs:
			var foot: Transform3D = g[leg[3]]
			var by := Vector3(0.0, 0.0, pelvis + (foot.origin.z - pelvis) * shrink - foot.origin.z)
			var knee_was: Vector3 = (g[leg[1]] as Transform3D).origin
			var ankle: Vector3 = (g[leg[1]] as Transform3D) * (leg[2] as Vector3) + by
			_bend_leg(g, skeleton, leg, ankle, true)
			_move_subtree(g, skeleton, leg[3], Transform3D(Basis.IDENTITY, by))
			if leg[4] >= 0:
				_move_subtree(g, skeleton, leg[4], Transform3D(Basis.IDENTITY, (g[leg[1]] as Transform3D).origin - knee_was))
		poses.append(_back_to_locals(g, skeleton))
	_write_poses(animation, prefix, skeleton, written, times, poses)


## How far the lower ankle may rise and fall over a gait, in leg lengths: about a jog's flight and a walk's heel-off.
const GAIT_FLIGHT := 0.12
## How far the hips may rise and fall over a gait, in leg lengths, per clip. The kit's run travels 0.4 of a leg and its walk 0.3, so a body popped up every step.
const GAIT_BOB := {GSHumanoidClips.RUN: 0.08, GSHumanoidClips.RUN_GUN: 0.08, GSHumanoidClips.WALK: 0.12, GSHumanoidClips.WALK_GUN: 0.12}
## The hips' height is set by the lower leg at this share of its length; the ankle is then pulled in to [constant STAND_REACH], which lifts a trailing heel.
const GAIT_REACH := 1.03
## The fastest a knee may open, in degrees per second of clip: the figure turns a limb 700 a second at most and plays the run about twice as fast,
## so a knee that opens faster lands still bent (FC: 115 degrees under a planted foot).
const GAIT_KNEE_OPENING := 360.0
## How far over the ground an early-opened swing leg keeps its ankle, in leg lengths.
const GAIT_CLEARANCE := 0.06


## [param library]'s [param clip] (in place) with level hips: the feet's flight held to [constant GAIT_FLIGHT], the hips' travel to [constant GAIT_BOB], as high as
## the lower leg reaches. A run keeps its own hip curve, scaled (it sinks into each stance); a walk's hips ride over the standing leg. Every key gets the same rule, so
## nothing jumps where the feet swap. Registered bodies only, the last of the leg passes; once per body, on the clip build.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func level_gait(library: AnimationLibrary, skeleton: Skeleton3D, clip: StringName) -> void:
	if library == null or skeleton == null or not library.has_animation(clip):
		return
	var body := skeleton.find_bone("Body")
	var legs := leg_bones(skeleton)
	var animation := library.get_animation(clip)
	var times := key_times(animation)
	if body < 0 or legs.is_empty() or times.is_empty():
		return
	var upper := skeleton.get_bone_global_rest(legs[0][0]).origin.distance_to(skeleton.get_bone_global_rest(legs[0][1]).origin)
	var lower := (legs[0][2] as Vector3).length()
	var leg_len := upper + lower
	var frames: Array = []
	var hips: PackedFloat32Array = []
	var lows: PackedFloat32Array = []
	# Per leg, per key: the ankle, and the hip over the body bone's height.
	var ankles: Array = [PackedVector3Array(), PackedVector3Array()]
	var thighs: Array = [PackedVector3Array(), PackedVector3Array()]
	for time: float in times:
		var g := _globals(_locals(animation, time, skeleton), skeleton)
		frames.append(g)
		hips.append((g[body] as Transform3D).origin.y)
		for i in 2:
			ankles[i].append((g[legs[i][1]] as Transform3D) * (legs[i][2] as Vector3))
			thighs[i].append((g[legs[i][0]] as Transform3D).origin - Vector3.UP * hips[-1])
		lows.append(minf(ankles[0][-1].y, ankles[1][-1].y))
	# The kit's planted ankles sink under the floor, and the figure lifts them back onto it: a stance leg bent after the hips were set.
	var ground := maxf(Array(lows).min(), skeleton.get_bone_global_rest(legs[0][3]).origin.y)
	var heights := _gait_hips(hips, lows, ankles, thighs, leg_len, clip, ground)
	for i in 2:
		for k in times.size():
			var hip: Vector3 = thighs[i][k] + Vector3.UP * heights[k]
			thighs[i][k] = hip
			ankles[i][k] = hip + (ankles[i][k] - hip).limit_length(leg_len * STAND_REACH)
	for i in 2:
		_open_early(times, thighs[i], ankles[i], ground + leg_len * GAIT_CLEARANCE, upper, lower)
	var poses: Array = []
	for k in times.size():
		var g: Array = frames[k]
		_move_subtree(g, skeleton, body, Transform3D(Basis.IDENTITY, Vector3.UP * (heights[k] - hips[k])))
		for i in 2:
			# The foot hangs off the root, so it did not move with the hips: carried from where the shin ended before.
			var leg: Array = legs[i]
			var foot: Transform3D = g[leg[3]]
			var was: Vector3 = (g[leg[1]] as Transform3D) * (leg[2] as Vector3) - Vector3.UP * (heights[k] - hips[k])
			put_ankle(g, skeleton, leg, ankles[i][k])
			_move_subtree(g, skeleton, leg[3], Transform3D(Basis.IDENTITY, foot.origin + ankles[i][k] - was - (g[leg[3]] as Transform3D).origin))
		poses.append(_back_to_locals(g, skeleton))
	_write_poses(animation, _skeleton_prefix(animation), skeleton, [[body, Animation.TYPE_POSITION_3D]] + leg_tracks(legs), times, poses)


## The body bone's height per key for [method level_gait]; [param ankles] (changed) come down with the flight, the lowest onto [param ground].
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _gait_hips(hips: PackedFloat32Array, lows: PackedFloat32Array, ankles: Array, thighs: Array, leg_len: float, clip: StringName, ground: float) -> PackedFloat32Array:
	var lowest: float = Array(lows).min()
	var flight: float = Array(lows).max() - lowest
	# The pull in to STAND_REACH afterwards lifts the heel again by up to the difference, so that much of the flight is left for it.
	var drop := maxf(0.0, 1.0 - leg_len * (GAIT_FLIGHT - (GAIT_REACH - STAND_REACH)) / maxf(flight, 0.0001))
	var bob: float = leg_len * float(GAIT_BOB.get(clip, GAIT_FLIGHT))
	var peak: float = Array(hips).max()
	var share := minf(1.0, bob / maxf(peak - float(Array(hips).min()), 0.0001))
	var runs := STRIDE_LIMITED.has(clip)
	var caps: PackedFloat32Array = []
	var top := INF
	for k in hips.size():
		for i in 2:
			ankles[i][k] += Vector3.UP * (ground - lowest - (lows[k] - lowest) * drop)
		var low := 0 if ankles[0][k].y <= ankles[1][k].y else 1
		var to: Vector3 = ankles[low][k] - thighs[low][k]
		var reach := leg_len * GAIT_REACH
		caps.append(to.y + sqrt(maxf(0.0, reach * reach - to.x * to.x - to.z * to.z)))
		top = minf(top, caps[k] + ((peak - hips[k]) * share if runs else bob))
	var heights: PackedFloat32Array = []
	for k in hips.size():
		heights.append(top - (peak - hips[k]) * share if runs else minf(caps[k], top))
	return heights


## [param ankles] (changed) of one leg let down along the leg ahead of each landing and lifted early behind each push-off, so its knee opens no faster than [constant GAIT_KNEE_OPENING],
## the swinging ankle let down no lower than [param least].
# hot-script: rules runs when a figure or look is built or changes. Per-tick work here: WRITE IT IN RUST.
static func _open_early(times: Array, thighs: PackedVector3Array, ankles: PackedVector3Array, least: float, upper: float, lower: float) -> void:
	var last := times.size() - 1
	var knees: PackedFloat32Array = []
	for k in times.size():
		knees.append(_knee_angle(thighs[k], ankles[k], upper, lower))
	# Twice round: the clip loops, so a landing just after its start opens the knee before its end.
	for _round in 2:
		knees[last] = maxf(knees[last], knees[0])
		for k in range(last - 1, -1, -1):
			knees[k] = maxf(knees[k], knees[k + 1] - deg_to_rad(GAIT_KNEE_OPENING) * (float(times[k + 1]) - float(times[k])))
	for k in times.size():
		var leg := ankles[k] - thighs[k]
		var far := sqrt(upper * upper + lower * lower - 2.0 * upper * lower * cos(knees[k]))
		if far <= leg.length() + 0.0001 or leg.y >= 0.0:
			continue
		var along := leg.normalized()
		ankles[k] = thighs[k] + along * minf(far, (minf(ankles[k].y, least) - thighs[k].y) / along.y)
	# The floor stops a standing foot from being let down: it pushes off no faster instead, the heel leaving a little early.
	for k in times.size():
		knees[k] = _knee_angle(thighs[k], ankles[k], upper, lower)
	for _round in 2:
		for k in range(1, times.size()):
			knees[k] = minf(knees[k], knees[k - 1] + deg_to_rad(GAIT_KNEE_OPENING) * (float(times[k]) - float(times[k - 1])))
		knees[0] = minf(knees[0], knees[last])
	for k in times.size():
		var reach := sqrt(upper * upper + lower * lower - 2.0 * upper * lower * cos(knees[k]))
		ankles[k] = thighs[k] + (ankles[k] - thighs[k]).limit_length(reach)


## The angle of the knee, in radians, of a leg whose hip and ankle are at [param hip] and [param ankle].
# hot-script: rules runs when a figure or look is built or changes. Per-tick work here: WRITE IT IN RUST.
static func _knee_angle(hip: Vector3, ankle: Vector3, upper: float, lower: float) -> float:
	var far := hip.distance_to(ankle)
	return acos(clampf((upper * upper + lower * lower - far * far) / (2.0 * upper * lower), -1.0, 1.0))


## The crouched clips [method square_knees] squares on a registered body: their kit knees swing out past the hips (a splayed squat run). The runs too: low-tier run frames
## read the knees bowed out past the hips. The walks too, with the feet drawn in: squared over feet planted wider than the hips, the knees still read over a hip width apart
## in the walk and crouch walk, and cross inward where a foot steps under the body. The jump, fall and landing too: a nearly straight leg's knee sat a hair to one side,
## and the foot hold bends a landing leg the way its knee points, so it threw that knee out and the foot in under the body.
const SQUARED: Array[StringName] = [GSHumanoidClips.CROUCH, GSHumanoidClips.CROUCH_WALK, &"ual_crouch_walk",
	GSHumanoidClips.RUN, GSHumanoidClips.RUN_GUN, GSHumanoidClips.SPRINT, &"ual_jog", GSHumanoidClips.WALK, GSHumanoidClips.WALK_GUN,
	GSHumanoidClips.JUMP, GSHumanoidClips.FALL, GSHumanoidClips.LAND]
## How much of an ankle's sideways reach out past its own hip [method square_knees] keeps (0 puts it under the hip).
const FEET_OUT := 0.35
## How far from the body's middle line [method square_knees] keeps an ankle, as a share of the way out to its own hip: both feet
## on the one line drew two legs as a single thin column seen from the front.
const FEET_CLEAR := 0.6


## [param library]'s [param clips] (in place, every one it has) with each key's legs bent again to the same ankles, the knee squared over the foot
## ([method _bend_leg] square), the pole targets carried with the knees. Feet, hips and upper body stay. Registered bodies only; once per body, on the clip build.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func square_knees(library: AnimationLibrary, skeleton: Skeleton3D, clips: Array[StringName] = SQUARED) -> void:
	if library == null or skeleton == null:
		return
	var legs := leg_bones(skeleton)
	if legs.is_empty():
		return
	for clip in clips:
		if not library.has_animation(clip):
			continue
		var animation := library.get_animation(clip)
		var prefix := _skeleton_prefix(animation)
		var times := key_times(animation)
		if times.is_empty():
			continue
		var poses: Array = []
		for time: float in times:
			var g := _globals(_locals(animation, time, skeleton), skeleton)
			var middle := ((g[(legs[0] as Array)[0]] as Transform3D).origin.x + (g[(legs[1] as Array)[0]] as Transform3D).origin.x) * 0.5
			for leg: Array in legs:
				var ankle: Vector3 = (g[leg[1]] as Transform3D) * (leg[2] as Vector3)
				var hip_x: float = (g[leg[0]] as Transform3D).origin.x
				var side := signf(hip_x - middle)
				var out := (ankle.x - hip_x) * side
				var drawn := ankle
				if out > 0.0:
					drawn.x = hip_x + side * out * FEET_OUT
				else:
					drawn.x = middle + side * maxf((ankle.x - middle) * side, absf(hip_x - middle) * FEET_CLEAR)
				put_ankle(g, skeleton, leg, drawn)
			poses.append(_back_to_locals(g, skeleton))
		_write_poses(animation, prefix, skeleton, leg_tracks(legs), times, poses)


## The least a run keeps each ankle from the body's middle line, on average over the clip, as a share of the hips' rest height. A rig with narrow hips
## (FC military: 0.19 of that height apart, where swat's are 0.25) ran with one boot hiding the other, so from the front it had one leg.
const RUN_LANE := 0.155


## [param library]'s [param clip] (in place) with each ankle moved out to [constant RUN_LANE] where its mean over the clip is nearer the middle: one shift per leg for
## every key, so the stride keeps its shape. Wide-hipped bodies are left alone. Registered bodies' walks and runs only; once per body, on the clip build.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func keep_run_lane(library: AnimationLibrary, skeleton: Skeleton3D, clip: StringName) -> void:
	if library == null or skeleton == null or not library.has_animation(clip):
		return
	var legs := leg_bones(skeleton)
	var animation := library.get_animation(clip)
	var times := key_times(animation)
	if legs.is_empty() or times.is_empty():
		return
	var hip_l: Vector3 = skeleton.get_bone_global_rest((legs[0] as Array)[0]).origin
	var hip_r: Vector3 = skeleton.get_bone_global_rest((legs[1] as Array)[0]).origin
	var middle := (hip_l.x + hip_r.x) * 0.5
	var sides: PackedFloat32Array = [signf(hip_l.x - middle), signf(hip_r.x - middle)]
	var shifts: PackedFloat32Array = [0.0, 0.0]
	var frames: Array = []
	for time: float in times:
		var g := _globals(_locals(animation, time, skeleton), skeleton)
		frames.append(g)
		for i in 2:
			var leg: Array = legs[i]
			var ankle: Vector3 = (g[leg[1]] as Transform3D) * (leg[2] as Vector3)
			shifts[i] += (ankle.x - middle) * sides[i] / times.size()
	for i in 2:
		shifts[i] = maxf(0.0, hip_l.y * RUN_LANE - shifts[i]) * sides[i]
	if shifts[0] == 0.0 and shifts[1] == 0.0:
		return
	var poses: Array = []
	for g: Array in frames:
		for i in 2:
			var leg: Array = legs[i]
			put_ankle(g, skeleton, leg, (g[leg[1]] as Transform3D) * (leg[2] as Vector3) + Vector3.RIGHT * shifts[i])
		poses.append(_back_to_locals(g, skeleton))
	_write_poses(animation, _skeleton_prefix(animation), skeleton, leg_tracks(legs), times, poses)


## Both legs as [thigh, knee, the shin's end in the knee's frame, foot, pole target (-1 without one)]; empty when a bone is missing.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func leg_bones(skeleton: Skeleton3D) -> Array:
	var legs: Array = []
	for side in [".L", ".R"]:
		var thigh := skeleton.find_bone("UpperLeg" + side)
		var knee := skeleton.find_bone("LowerLeg" + side)
		var foot := skeleton.find_bone("Foot" + side)
		if thigh < 0 or knee < 0 or foot < 0:
			return []
		legs.append([thigh, knee, skeleton.get_bone_global_rest(knee).affine_inverse() * skeleton.get_bone_global_rest(foot).origin, foot,
			skeleton.find_bone("PoleTarget" + side)])
	return legs


## The tracks [method put_ankle] changes, for [method _write_poses].
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func leg_tracks(legs: Array) -> Array:
	var written: Array = []
	for leg: Array in legs:
		written.append([leg[0], Animation.TYPE_ROTATION_3D])
		written.append([leg[1], Animation.TYPE_ROTATION_3D])
		written.append([leg[3], Animation.TYPE_POSITION_3D])
		if leg[4] >= 0:
			written.append([leg[4], Animation.TYPE_POSITION_3D])
	return written


## Every time any track of [param animation] has a key at, in order.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func key_times(animation: Animation) -> Array:
	var at := {}
	for track in animation.get_track_count():
		for k in animation.track_get_key_count(track):
			at[animation.track_get_key_time(track, k)] = true
	var times: Array = at.keys()
	times.sort()
	return times


## Leg [param leg] ([method leg_bones]) of [param g] bent so its ankle is at [param to], the knee over the foot, the foot and the pole target carried along.
# hot-script: rules runs once per clip library. Per-tick work here: WRITE IT IN RUST.
static func put_ankle(g: Array, skeleton: Skeleton3D, leg: Array, to: Vector3) -> void:
	var knee_was: Vector3 = (g[leg[1]] as Transform3D).origin
	var ankle: Vector3 = (g[leg[1]] as Transform3D) * (leg[2] as Vector3)
	_bend_leg(g, skeleton, leg, to, true)
	if not to.is_equal_approx(ankle):
		_move_subtree(g, skeleton, leg[3], Transform3D(Basis.IDENTITY, to - ankle))
	if leg[4] >= 0:
		_move_subtree(g, skeleton, leg[4], Transform3D(Basis.IDENTITY, (g[leg[1]] as Transform3D).origin - knee_was))


## Replaces the [param written] tracks' keys with [param poses] (one local pose per time of [param times]).
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _write_poses(animation: Animation, prefix: String, skeleton: Skeleton3D, written: Array, times: Array, poses: Array) -> void:
	for w: Array in written:
		var path := NodePath("%s:%s" % [prefix, skeleton.get_bone_name(w[0])])
		var t := animation.find_track(path, w[1])
		if t < 0:
			t = animation.add_track(w[1])
			animation.track_set_path(t, path)
		for k in range(animation.track_get_key_count(t) - 1, -1, -1):
			animation.track_remove_key(t, k)
		for i in times.size():
			var local: Transform3D = poses[i][w[0]]
			var value: Variant = local.origin if w[1] == Animation.TYPE_POSITION_3D else local.basis.get_rotation_quaternion().normalized()
			var _k := animation.track_insert_key(t, times[i], value)


## [param library]'s [param clip] (in place, the sprint by default) with each foot's rotation held within [constant SPRINT_MAX_ANKLE] of its rest pose, so the trailing
## boot never folds flat behind the shin (the gun run's pitched its toe 85 degrees down and past: FC real match, military and swat).
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func limit_sprint_ankles(library: AnimationLibrary, skeleton: Skeleton3D, clip: StringName = GSHumanoidClips.SPRINT) -> void:
	if library == null or skeleton == null or not library.has_animation(clip):
		return
	var animation := library.get_animation(clip)
	var prefix := _skeleton_prefix(animation)
	for name in ["Foot.L", "Foot.R"]:
		var foot := skeleton.find_bone(name)
		if foot < 0:
			continue
		var t := animation.find_track(NodePath("%s:%s" % [prefix, skeleton.get_bone_name(foot)]), Animation.TYPE_ROTATION_3D)
		var rest := skeleton.get_bone_rest(foot).basis.get_rotation_quaternion()
		for k in (animation.track_get_key_count(t) if t >= 0 else 0):
			var q: Quaternion = animation.track_get_key_value(t, k)
			var angle := rest.angle_to(q)
			if angle > deg_to_rad(SPRINT_MAX_ANKLE):
				animation.track_set_key_value(t, k, rest.slerp(q, deg_to_rad(SPRINT_MAX_ANKLE) / angle).normalized())


# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _stand_clip(animation: Animation, skeleton: Skeleton3D, body: int, legs: Array, rest_y: float, amount: float) -> void:
	var prefix := _skeleton_prefix(animation)
	var written: Array = [[body, Animation.TYPE_POSITION_3D]]
	for leg: Array in legs:
		written.append([leg[0], Animation.TYPE_ROTATION_3D])
		written.append([leg[1], Animation.TYPE_ROTATION_3D])
	var at := {}
	for w: Array in written:
		var t := animation.find_track(NodePath("%s:%s" % [prefix, skeleton.get_bone_name(w[0])]), w[1])
		for k in (animation.track_get_key_count(t) if t >= 0 else 0):
			at[animation.track_get_key_time(t, k)] = true
	if at.is_empty():
		return
	var times: Array = at.keys()
	times.sort()
	var poses: Array = []
	for time: float in times:
		poses.append(_stood(_globals(_locals(animation, time, skeleton), skeleton), skeleton, body, legs, rest_y, amount))
	_write_poses(animation, prefix, skeleton, written, times, poses)


## The local pose of [param g] (skeleton space, changed) stood up as [method stand] does: the hips raised, but no higher than lets each leg reach
## its ankle at [constant STAND_REACH] of its length, and each leg bent again in the plane its knee was in.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _stood(g: Array, skeleton: Skeleton3D, body: int, legs: Array, rest_y: float, amount: float) -> Array:
	var rise := (rest_y - (g[body] as Transform3D).origin.y) * amount
	var ankles: Array[Vector3] = []
	for leg: Array in legs:
		var knee: Transform3D = g[leg[1]]
		var hip: Vector3 = (g[leg[0]] as Transform3D).origin
		var ankle: Vector3 = knee * (leg[2] as Vector3)
		ankles.append(ankle)
		var to := ankle - hip
		var reach := ((knee.origin - hip).length() + (ankle - knee.origin).length()) * STAND_REACH
		# How far the hip can go straight up before this leg is stretched past its reach.
		var room := to.y * to.y - to.length_squared() + reach * reach
		rise = minf(rise, to.y + sqrt(room) if room >= 0.0 else 0.0)
	if rise <= 0.0:
		return _back_to_locals(g, skeleton)
	_move_subtree(g, skeleton, body, Transform3D(Basis.IDENTITY, Vector3.UP * rise))
	for i in legs.size():
		_bend_leg(g, skeleton, legs[i], ankles[i])
	return _back_to_locals(g, skeleton)


## Leg [param leg] ([thigh, knee, the shin's end in the knee's frame]) of [param g] (skeleton space, changed) bent again so the shin's end reaches
## [param ankle], the knee kept in the plane it was in; [param square] turns that plane upright through the hip and the ankle, so the knee bends straight
## forward over the foot, never out to the side (the gun run's swing knee stood 1.9 of the hips' width out of line: FC real match, military, a bow-legged squat).
static func _bend_leg(g: Array, skeleton: Skeleton3D, leg: Array, ankle: Vector3, square := false) -> void:  # hot-script: rules runs once per clip library. Per-tick work here: WRITE IT IN RUST.
	var thigh: int = leg[0]
	var knee: int = leg[1]
	var hip: Vector3 = (g[thigh] as Transform3D).origin
	var knee_was: Vector3 = (g[knee] as Transform3D).origin
	var upper := (knee_was - hip).length()
	var lower := ((g[knee] as Transform3D) * (leg[2] as Vector3) - knee_was).length()
	var to := ankle - hip
	var along := to.normalized()
	var reach := clampf(to.length(), 0.001, (upper + lower) * 0.999)
	# Straight ahead, not where the knee was: a nearly straight leg's knee is on the line to the ankle, and what is left of it pointed anywhere (the walk's knees fell inward).
	var bend := Vector3.BACK if square else knee_was - hip
	var pole := bend - along * along.dot(bend)
	if pole.is_zero_approx():
		pole = Vector3.BACK - along * along.dot(Vector3.BACK)
	var cos_hip := clampf((upper * upper + reach * reach - lower * lower) / (2.0 * upper * reach), -1.0, 1.0)
	var knee_at := hip + (along * cos_hip + pole.normalized() * sqrt(1.0 - cos_hip * cos_hip)) * upper
	var _t := _turn_subtree(g, skeleton, thigh, knee_was - hip, knee_at - hip)
	var bent: Transform3D = g[knee]
	var _s := _turn_subtree(g, skeleton, knee, bent * (leg[2] as Vector3) - bent.origin, ankle - bent.origin)
