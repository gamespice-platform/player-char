class_name GSHumanoidRunStride
extends GSHumanoidPoseMath

## A registered body's runs with the legs of a runner: a short stance that sweeps back at one speed, then a flight. The kit's runs keep a foot down nearly
## all the time, so at a game's pace the body outran them: 5 and 6 steps a second, and the planted foot sliding even so (FC's sprint: 0.18 m of ground a step at 7.2 m/s).
## Only the hips' height and the legs are written; the phase is the clip's own, so the arms still swing against them. Once per body, on the clip build.

## The share of the cycle each foot is planted, per clip.
const STANCE := {GSHumanoidClips.SPRINT: 0.09, GSHumanoidClips.RUN: 0.115, GSHumanoidClips.RUN_GUN: 0.115}
## How far ahead of and behind the hips a foot plants, in leg lengths.
const REACH := 0.32
## The same two for a run's side step ([GSHumanoidSideStep]): its reach splits the feet across the view, so it is shorter, at nearly the run's pace.
const SIDE_STANCE := 0.09
const SIDE_REACH := 0.22
## How much of [constant LEAVING] and [constant LANDING] a side step keeps: a trailing leg reads as a runner's from the side, as a split from the front.
const SIDE_FOLLOW := 0.0
## How high the heel swings through, in leg lengths, per clip.
const LIFT := {GSHumanoidClips.SPRINT: 0.36, GSHumanoidClips.RUN: 0.28, GSHumanoidClips.RUN_GUN: 0.28}
## Shapes the swing's lift so it peaks early: the trailing heel comes up fast, the leading foot comes down gently.
const LIFT_EARLY := 0.8
## How much of the ground's speed a foot still has as it leaves, and has again as it lands: all of it swings the legs into a split.
const LEAVING := 0.55
const LANDING := 0.1
## The share of the cycle a foot keeps the ground's pace before it lands and after it leaves, a hair over the floor: turned to its swing on the floor's
## edge, the foot is still down for the first frames of the turn, and a leg drawn a little evened out ([member GSHumanoidFigureTuning.leg_even_time]) slides through them. Scaled by [param follow]: a side step has none, its reach is all spread.
const KEEP_PACE := 0.006
## The hips over the planted ankle, and how far they sink into each stance and rise in each flight, in leg lengths. Any lower and the stance knee squats.
const HIPS := 0.925
const DIP := 0.015
## Keys written over the cycle: the stance is an eighth of it or less and the kit keys too far apart to hold its speed.
const KEYS := 48
## How much faster than the ground passing under its hips a planted leg may turn: the thigh and shin each outrun the straight line between them.
const TURN_SPARE := 2.2
## The metadata a reshaped clip keeps: the ground one cycle covers at its stance's pace, in the skeleton's units ([method GSHumanoidStride.table_for]).
const PACE := &"gs_run_pace"


## Where a foot is [param phase] (0 to 1) of a cycle after the middle of its stance: x ahead of the hips and y over the ground, in leg lengths.
## [param follow] scales how far it swings on past [param reach].
# hot-script: rules runs once per clip library. Per-tick work here: WRITE IT IN RUST.
static func foot_at(phase: float, stance: float, reach: float, lift: float, follow: float) -> Vector2:
	var at := fposmod(phase + stance * 0.5, 1.0)
	var pace := 2.0 * reach / stance
	var leaves := stance + KEEP_PACE * follow
	var lands := 1.0 - KEEP_PACE * follow
	var swung := clampf(at, leaves, lands)
	var s := (swung - leaves) / (lands - leaves)
	var ahead := (pace * leaves - reach) * (6.0 * s * s - 4.0 * s * s * s - 1.0) - pace * (at - swung)
	ahead -= pace * follow * (lands - leaves) * (LEAVING * s * (1.0 - s) * (1.0 - s) - LANDING * s * s * (1.0 - s))
	return Vector2(ahead, lift * sin(PI * pow(maxf(at - stance, 0.0) / (1.0 - stance), LIFT_EARLY)))


## Redraws the legs of [param library]'s [param clip] (in place). The last of the leg passes but the run lane.
# hot-script: rules runs once per clip library. Per-tick work here: WRITE IT IN RUST.
static func reshape(library: AnimationLibrary, skeleton: Skeleton3D, clip: StringName) -> void:
	if library != null and skeleton != null and library.has_animation(clip) and STANCE.has(clip):
		_redraw(library.get_animation(clip), skeleton, STANCE[clip], REACH, LIFT[clip], 1.0)


## A copy of a reshaped run's [param animation] with the shorter reach its side steps are made from; any other clip comes back as it is.
# hot-script: rules runs once per clip library. Per-tick work here: WRITE IT IN RUST.
static func for_side(animation: Animation, skeleton: Skeleton3D) -> Animation:
	if not animation.has_meta(PACE):
		return animation
	var made: Animation = animation.duplicate(true)
	_redraw(made, skeleton, SIDE_STANCE, SIDE_REACH, LIFT[GSHumanoidClips.RUN], SIDE_FOLLOW)
	return made


## The leg turn, in radians a metre of ground covered, that keeps a planted foot of a reshaped [param animation] on its spot; 0 for any other clip, whose legs keep
## [member GSHumanoidFigure.limb_turn_rate] alone. FC's sprint (7.2 m/s over a 0.6 m leg) needs more than that limit's 700 degrees a second.
# hot-script: rules runs once at load or setup: worked out once per clip and cached. Per-tick work here: WRITE IT IN RUST.
static func leg_turn(animation: Animation, skeleton: Skeleton3D, to_figure: Transform3D) -> float:
	var hip := skeleton.find_bone("UpperLeg.L")
	if hip < 0 or not animation.has_meta(PACE):
		return 0.0
	return TURN_SPARE / maxf((to_figure * skeleton.get_bone_global_rest(hip)).origin.y, 0.1)


# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _redraw(animation: Animation, skeleton: Skeleton3D, stance: float, reach: float, lift: float, follow: float) -> void:
	var body := skeleton.find_bone("Body")
	var legs := GSHumanoidStand.leg_bones(skeleton)
	if body < 0 or legs.is_empty() or animation.length <= 0.0:
		return
	var hip := skeleton.get_bone_global_rest(legs[0][0]).origin
	var leg_len := hip.distance_to(skeleton.get_bone_global_rest(legs[0][1]).origin) + (legs[0][2] as Vector3).length()
	var ground := skeleton.get_bone_global_rest(legs[0][3]).origin.y
	var times: Array[float] = []
	var frames: Array[Array] = []
	var turn := Vector2.ZERO
	for k in KEYS + 1:
		times.append(animation.length * k / KEYS)
		var g := _globals(_locals(animation, times[k], skeleton), skeleton)
		frames.append(g)
		if k < KEYS:
			var apart: float = _ankle(g, legs[0]).z - _ankle(g, legs[1]).z
			turn += Vector2.from_angle(TAU * k / KEYS) * apart
	# The left foot is farthest ahead at this phase of the clip, and mid stance a quarter of a cycle later.
	var planted := turn.angle() / TAU + 0.25
	var poses: Array = []
	for k in KEYS + 1:
		var g: Array = frames[k]
		var phase := float(k) / KEYS - planted
		var middle: float = ((g[legs[0][0]] as Transform3D).origin.z + (g[legs[1][0]] as Transform3D).origin.z) * 0.5
		var feet: Array[Vector3] = []
		for i in 2:
			var at := foot_at(phase + 0.5 * i, stance, reach, lift, follow)
			feet.append(Vector3(_ankle(g, legs[i]).x, ground + at.y * leg_len, middle + at.x * leg_len))
		var high := ground + leg_len * (HIPS - DIP * cos(2.0 * TAU * phase))
		var hips: float = ((g[legs[0][0]] as Transform3D).origin.y + (g[legs[1][0]] as Transform3D).origin.y) * 0.5
		_move_subtree(g, skeleton, body, Transform3D(Basis.IDENTITY, Vector3.UP * (high - hips)))
		for i in 2:
			var from: Vector3 = (g[legs[i][0]] as Transform3D).origin
			# put_ankle carries the foot by the shin's end, which the hips have just moved: the foot goes with it first.
			_move_subtree(g, skeleton, legs[i][3], Transform3D(Basis.IDENTITY, Vector3.UP * (high - hips)))
			GSHumanoidStand.put_ankle(g, skeleton, legs[i], from + (feet[i] - from).limit_length(leg_len * GSHumanoidStand.STAND_REACH))
		poses.append(_back_to_locals(g, skeleton))
	GSHumanoidStand._write_poses(animation, _skeleton_prefix(animation), skeleton,
		[[body, Animation.TYPE_POSITION_3D]] + GSHumanoidStand.leg_tracks(legs), times, poses)
	animation.set_meta(PACE, 2.0 * reach * leg_len / stance)


# hot-script: rules runs once per clip library. Per-tick work here: WRITE IT IN RUST.
static func _ankle(g: Array, leg: Array) -> Vector3:
	return (g[leg[1]] as Transform3D) * (leg[2] as Vector3)
