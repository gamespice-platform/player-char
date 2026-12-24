extends RefCounted

## `GSHumanoidStand.level_gait`: the kit's run has both boots a third of a leg off the floor for half of each stride, and its run and walk throw the
## hips up and down every step. Held to `GAIT_FLIGHT` and `GAIT_BOB` leg lengths, with no knee left to snap open under a landing foot.
## Reports through the suite's `_section` and `_check`.

## How far a knee may stand off the line from its hip to its ankle seen from the front, as a share of the way out to the hip.
const KNEE_LINE := 0.1
## Room over the pass's own opening limit, for reading the knee back out of the written keys.
const OPENING_SLACK := 1.05
## The share of its width the narrow body's hips keep, and the least its run's ankles may stand off the middle, as a share of the hips' height.
const NARROW := 0.15
const LANE := 0.135

var suite: Node


func _init(host: Node) -> void:
	suite = host


## Over [param animation]'s keys, in leg lengths: the lower ankle's travel and the hips' travel; the fastest knee opening in degrees a second; and how far a knee stands off its leg's line from the front, in shares of the hip's way out.
func _gait(animation: Animation, sk: Skeleton3D) -> Dictionary:
	var legs := GSHumanoidStand.leg_bones(sk)
	var leg_len := sk.get_bone_global_rest(legs[0][0]).origin.distance_to(sk.get_bone_global_rest(legs[0][1]).origin) + (legs[0][2] as Vector3).length()
	var lows: Array[float] = []
	var hips: Array[float] = []
	var opening := 0.0
	var line := 0.0
	var knees := [0.0, 0.0]
	var last := -1.0
	for time: float in GSHumanoidStand.key_times(animation):
		var g := GSHumanoidStand._globals(GSHumanoidStand._locals(animation, time, sk), sk)
		var low := INF
		for i in 2:
			var hip: Vector3 = (g[legs[i][0]] as Transform3D).origin
			var knee: Vector3 = (g[legs[i][1]] as Transform3D).origin
			var ankle: Vector3 = (g[legs[i][1]] as Transform3D) * (legs[i][2] as Vector3)
			var bend := rad_to_deg((hip - knee).angle_to(ankle - knee))
			if last >= 0.0:
				opening = maxf(opening, (bend - float(knees[i])) / maxf(time - last, 0.001))
			knees[i] = bend
			low = minf(low, ankle.y)
			var on_line := lerpf(hip.x, ankle.x, (hip.y - knee.y) / maxf(hip.y - ankle.y, 0.001))
			line = maxf(line, absf(knee.x - on_line) / maxf(absf(hip.x), 0.001))
		last = time
		lows.append(low)
		hips.append((g[sk.find_bone("Body")] as Transform3D).origin.y)
	return {"flight": (lows.max() - lows.min()) / leg_len, "bob": (hips.max() - hips.min()) / leg_len, "opening": opening, "line": line}


func run() -> void:
	suite._section("a registered body's walk and run keep level hips")
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(4), 1.372)
	var sk := g.skeleton()
	var source: AnimationLibrary = g._anim.get_animation_library(&"") if g._anim != null else null
	for clip: StringName in [GSHumanoidClips.RUN_GUN, GSHumanoidClips.WALK_GUN]:
		if sk == null or source == null or not source.has_animation(clip):
			suite._check(false, "the stock figure has a skeleton and the clip %s" % clip)
			continue
		var library := AnimationLibrary.new()
		library.add_animation(clip, source.get_animation(clip).duplicate(true))
		if GSHumanoidStand.STRIDE_LIMITED.has(clip):
			GSHumanoidStand.limit_sprint_reach(library, sk, clip)
		var before := _gait(library.get_animation(clip), sk)
		GSHumanoidStand.level_gait(library, sk, clip)
		var after := _gait(library.get_animation(clip), sk)
		var bob: float = GSHumanoidStand.GAIT_BOB[clip]
		suite._check(float(before["bob"]) > bob * 1.5 and float(after["bob"]) <= bob + 0.005,
			"%s: the hips' travel is held (%.3f of a leg to %.3f, limit %.3f)" % [clip, before["bob"], after["bob"], bob])
		suite._check(float(after["flight"]) <= GSHumanoidStand.GAIT_FLIGHT + 0.01,
			"%s: a boot stays near the floor (%.3f of a leg to %.3f, limit %.3f)" % [clip, before["flight"], after["flight"], GSHumanoidStand.GAIT_FLIGHT])
		suite._check(float(after["line"]) <= KNEE_LINE,
			"%s: no knee falls in or out of its leg seen from the front (%.2f of the hip's way out to %.2f, limit %.2f)" % [clip, before["line"], after["line"], KNEE_LINE])
		suite._check(float(after["opening"]) <= GSHumanoidStand.GAIT_KNEE_OPENING * OPENING_SLACK,
			"%s: no knee snaps open into a landing (%.0f degrees a second to %.0f, limit %.0f)" \
			% [clip, before["opening"], after["opening"], GSHumanoidStand.GAIT_KNEE_OPENING * OPENING_SLACK])
	if sk != null and source != null and source.has_animation(GSHumanoidClips.RUN_GUN):
		_lane(source, sk)
	g.queue_free()


## A body with narrow hips runs with a boot to each side: built through [method GSHumanoidClips.retarget] on the stock rig with its thighs drawn together.
func _lane(source: AnimationLibrary, sk: Skeleton3D) -> void:
	suite._section("a narrow-hipped body's run keeps two legs seen from the front")
	var from := {}
	for bone in sk.get_bone_count():
		from[sk.get_bone_name(bone)] = sk.get_bone_rest(bone)
	for side: String in [".L", ".R"]:
		var thigh := sk.find_bone("UpperLeg" + side)
		var rest := sk.get_bone_rest(thigh)
		var parent := sk.get_bone_global_rest(sk.get_bone_parent(thigh))
		var at := parent * rest.origin
		at.x *= NARROW
		rest.origin = parent.affine_inverse() * at
		sk.set_bone_rest(thigh, rest)
	var library := AnimationLibrary.new()
	library.add_animation(GSHumanoidClips.RUN_GUN, source.get_animation(GSHumanoidClips.RUN_GUN).duplicate(true))
	var built := GSHumanoidClips.retarget(library, from, sk, 1.0).get_animation(GSHumanoidClips.RUN_GUN)
	var legs := GSHumanoidStand.leg_bones(sk)
	var hip := sk.get_bone_global_rest(legs[0][0]).origin
	var times := GSHumanoidStand.key_times(built)
	var lanes := [0.0, 0.0]
	for time: float in times:
		var g := GSHumanoidStand._globals(GSHumanoidStand._locals(built, time, sk), sk)
		for i in 2:
			var ankle: Vector3 = (g[legs[i][1]] as Transform3D) * (legs[i][2] as Vector3)
			lanes[i] += ankle.x * signf(sk.get_bone_global_rest(legs[i][0]).origin.x) / times.size()
	var narrowest := minf(lanes[0], lanes[1]) / hip.y
	suite._check(narrowest >= LANE - 0.003, "each ankle runs %.3f of the hips' height or more off the middle (%.3f, hips %.3f)" % [LANE, narrowest, absf(hip.x) / hip.y])
