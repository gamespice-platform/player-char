class_name GSHumanoidSideStep
extends GSHumanoidPoseMath

## A registered body's side steps: each stride clip made again twice with the feet swung [constant YAW] to the left and to the right of where the hips
## point, one leg passing in front of the other. A strafe was the forward run with the whole pelvis turned 80 degrees off the chest, so a strafer
## coming at you was drawn edge on; with these the hips turn only what the feet do not. Built once per body, on the clip build.

## The stride clips, by the side they step to; [constant BASE] is the way back. The endings are the clips' own (an overlay reads `_gun`).
const LEFT := {
	GSHumanoidClips.WALK: &"left_walk", GSHumanoidClips.WALK_GUN: &"left_walk_gun", GSHumanoidClips.RUN: &"left_run",
	GSHumanoidClips.RUN_GUN: &"left_run_gun", GSHumanoidClips.CROUCH_WALK: &"left_crouch_walk", GSHumanoidClips.SPRINT: &"left_sprint",
}
const RIGHT := {
	GSHumanoidClips.WALK: &"right_walk", GSHumanoidClips.WALK_GUN: &"right_walk_gun", GSHumanoidClips.RUN: &"right_run",
	GSHumanoidClips.RUN_GUN: &"right_run_gun", GSHumanoidClips.CROUCH_WALK: &"right_crouch_walk", GSHumanoidClips.SPRINT: &"right_sprint",
}
const BASE := {
	&"left_walk": GSHumanoidClips.WALK, &"left_walk_gun": GSHumanoidClips.WALK_GUN, &"left_run": GSHumanoidClips.RUN,
	&"left_run_gun": GSHumanoidClips.RUN_GUN, &"left_crouch_walk": GSHumanoidClips.CROUCH_WALK, &"left_sprint": GSHumanoidClips.SPRINT,
	&"right_walk": GSHumanoidClips.WALK, &"right_walk_gun": GSHumanoidClips.WALK_GUN, &"right_run": GSHumanoidClips.RUN,
	&"right_run_gun": GSHumanoidClips.RUN_GUN, &"right_crouch_walk": GSHumanoidClips.CROUCH_WALK, &"right_sprint": GSHumanoidClips.SPRINT,
}
## How far from the hips' own forward a side clip's feet travel, radians.
const YAW := deg_to_rad(45.0)
## The side clip plays past this much travel off the facing, and until it is back under [constant EXIT] (radians).
const ENTER := deg_to_rad(50.0)
const EXIT := deg_to_rad(35.0)
## Seconds the hips and the crossfade take between a stride and its side step, together, so the feet's own direction holds.
const SECONDS := 0.15


## The stride [param clip] is a side step of, or [param clip] itself.
static func base(clip: StringName) -> StringName:
	return BASE.get(clip, clip)


## Whether [param a] and [param b] are one stride stepped to different sides: the same timing, so one may be faded to the other where it is.
static func same_stride(a: StringName, b: StringName) -> bool:
	return a != b and (BASE.has(a) or BASE.has(b)) and base(a) == base(b)


## The turn that lays [param clip]'s own direction of travel along the figure's forward, for its distance table.
static func along(clip: StringName) -> Transform3D:
	if not BASE.has(clip):
		return Transform3D.IDENTITY
	return Transform3D(Basis(Vector3.UP, -YAW if LEFT[BASE[clip]] == clip else YAW), Vector3.ZERO)


## Picks the side step for this step: [param wanted]'s clip (its first entry, in place) becomes the side clip when [param legs] travel far enough off the
## facing and [param animations] has it, and the hips give back what the feet now do.
static func choose(legs: GSHumanoidLegs, wanted: Array, animations: AnimationPlayer, dt: float) -> void:
	var off := absf(legs.travel)
	var side := signf(legs.travel)
	var to: StringName = &""
	if off >= (EXIT if legs.side == side else ENTER):
		to = (LEFT if side > 0.0 else RIGHT).get(wanted[0], &"")
	if to != &"" and animations != null and animations.has_animation(to):
		wanted[0] = to
		legs.step_to(side, dt)
	else:
		legs.step_to(0.0, dt)


## Adds both side steps of every stride clip [param library] has. Knees bend forward over the feet; hips and everything above stay.
static func make(library: AnimationLibrary, skeleton: Skeleton3D) -> void:
	if library == null or skeleton == null:
		return
	var legs := GSHumanoidStand.leg_bones(skeleton)
	if legs.is_empty():
		return
	for clip: StringName in LEFT:
		if not library.has_animation(clip):
			continue
		# Sampling the clip is most of the cost, so both sides are made from one reading of it.
		var source := GSHumanoidRunStride.for_side(library.get_animation(clip), skeleton)
		var times := GSHumanoidStand.key_times(source)
		var read: Array = []
		for time: float in times:
			read.append(_globals(_locals(source, time, skeleton), skeleton))
		for side: Dictionary in [LEFT, RIGHT]:
			if library.has_animation(side[clip]):
				library.remove_animation(side[clip])
			var _e := library.add_animation(side[clip], _stepped(source, times, read, skeleton, legs, YAW if side == LEFT else -YAW))


## A copy of [param animation] with each ankle's fore-and-aft swing turned by [param yaw] about the middle of the swing. The sideways offset under
## each hip stays, so the stance is as wide as the clip's and the planted foot still travels back in a straight line.
static func _stepped(animation: Animation, times: Array, read: Array, skeleton: Skeleton3D, legs: Array, yaw: float) -> Animation:
	var made: Animation = animation.duplicate(true)
	var poses: Array = []
	var low := INF
	var high := -INF
	for held: Array in read:
		var g: Array = held.duplicate()
		poses.append(g)
		for leg: Array in legs:
			var z := ((g[leg[1]] as Transform3D) * (leg[2] as Vector3)).z
			low = minf(low, z)
			high = maxf(high, z)
	var middle := (low + high) * 0.5
	for i in poses.size():
		var g: Array = poses[i]
		for leg: Array in legs:
			var ankle: Vector3 = (g[leg[1]] as Transform3D) * (leg[2] as Vector3)
			var swing := ankle.z - middle
			GSHumanoidStand.put_ankle(g, skeleton, leg, Vector3(ankle.x + swing * sin(yaw), ankle.y, middle + swing * cos(yaw)))
		poses[i] = _back_to_locals(g, skeleton)
	GSHumanoidStand._write_poses(made, _skeleton_prefix(animation), skeleton, GSHumanoidStand.leg_tracks(legs), times, poses)
	return made
