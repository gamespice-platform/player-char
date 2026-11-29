class_name GSHumanoidClipFamilies
extends RefCounted

## Which clip stands in for a missing one. A body (an avatar base, an uploaded rig) need not carry every family clip:
## a missing run plays the walk, a missing sprint the run, and so on down to idle. Pure data and static.

## Clip to the clips tried after it, in order. Every chain ends in idle except the gameplay clips a game owns.
const FALLBACKS := {
	GSHumanoidClips.IDLE_GUN: [GSHumanoidClips.IDLE],
	GSHumanoidClips.WALK_GUN: [GSHumanoidClips.WALK, GSHumanoidClips.IDLE],
	GSHumanoidClips.RUN_GUN: [GSHumanoidClips.RUN, GSHumanoidClips.WALK, GSHumanoidClips.IDLE],
	GSHumanoidClips.SPRINT: [GSHumanoidClips.RUN, GSHumanoidClips.WALK, GSHumanoidClips.IDLE],
	GSHumanoidClips.RUN: [GSHumanoidClips.WALK, GSHumanoidClips.IDLE],
	GSHumanoidClips.WALK: [GSHumanoidClips.IDLE],
	GSHumanoidClips.CROUCH_WALK: [GSHumanoidClips.CROUCH, GSHumanoidClips.WALK, GSHumanoidClips.IDLE],
	GSHumanoidClips.CROUCH: [GSHumanoidClips.IDLE],
	GSHumanoidClips.SLIDE: [GSHumanoidClips.CROUCH, GSHumanoidClips.IDLE],
	GSHumanoidClips.FALL: [GSHumanoidClips.JUMP, GSHumanoidClips.IDLE],
	GSHumanoidClips.JUMP: [GSHumanoidClips.FALL, GSHumanoidClips.IDLE],
	GSHumanoidClips.LAND: [GSHumanoidClips.IDLE],
	GSHumanoidClips.SWIM: [GSHumanoidClips.FALL, GSHumanoidClips.IDLE],
	GSHumanoidClips.CLIMB: [GSHumanoidClips.IDLE],
	GSHumanoidClips.CRAWL: [GSHumanoidClips.CROUCH_WALK, GSHumanoidClips.CROUCH, GSHumanoidClips.IDLE],
}

## The families a base must carry itself; everything else falls back to one of these.
const REQUIRED := [GSHumanoidClips.IDLE, GSHumanoidClips.WALK, GSHumanoidClips.RUN, GSHumanoidClips.JUMP,
	GSHumanoidClips.FALL, GSHumanoidClips.LAND, GSHumanoidClips.DEATH]


## The clip to play for [param wanted]: itself when [param has] it ([code]func(StringName) -> bool[/code]),
## else the first of its family that is there, else idle; [code]&""[/code] when there is not even idle.
static func resolve(wanted: StringName, has: Callable) -> StringName:
	if bool(has.call(wanted)):
		return wanted
	for other: StringName in FALLBACKS.get(wanted, []):
		if bool(has.call(other)):
			return other
	return GSHumanoidClips.IDLE if bool(has.call(GSHumanoidClips.IDLE)) else &""


## The required families [param has] lacks, sorted.
static func missing_required(has: Callable) -> PackedStringArray:
	var out := PackedStringArray()
	for clip_id: StringName in REQUIRED:
		if not bool(has.call(clip_id)):
			out.append(String(clip_id))
	out.sort()
	return out
