extends RefCounted

## Level 113's squared walk: `GSHumanoidStand.square_knees` draws a walk's feet in under the hips (`FEET_OUT`) and the knees over them, never across the middle line
## (otherwise knees read well over a hip width apart in the walk and crouch walk, crossed where a foot steps under the body). Reports through the suite's `_section` and `_check`.

var suite: Node


func _init(host: Node) -> void:
	suite = host


## The widest a knee and an ankle stand out past their own hip over [param animation]'s keys, and whether either crossed the middle.
func _widths(animation: Animation, sk: Skeleton3D) -> Dictionary:
	var out := {"knee": 0.0, "ankle": 0.0, "crossed": false, "hips": 0.0, "clear": INF}
	var foot_rel := {}
	for side in [".L", ".R"]:
		var knee := sk.find_bone("LowerLeg" + side)
		foot_rel[side] = sk.get_bone_global_rest(knee).affine_inverse() * sk.get_bone_global_rest(sk.find_bone("Foot" + side)).origin
	var times := {}
	for track in animation.get_track_count():
		for k in animation.track_get_key_count(track):
			times[animation.track_get_key_time(track, k)] = true
	for time: float in times.keys():
		var g := GSHumanoidStand._globals(GSHumanoidStand._locals(animation, time, sk), sk)
		var hl: Vector3 = (g[sk.find_bone("UpperLeg.L")] as Transform3D).origin
		var hr: Vector3 = (g[sk.find_bone("UpperLeg.R")] as Transform3D).origin
		var middle := (hl.x + hr.x) * 0.5
		out["hips"] = absf(hl.x - hr.x)
		for side in [".L", ".R"]:
			var hip: Vector3 = hl if side == ".L" else hr
			var knee_t: Transform3D = g[sk.find_bone("LowerLeg" + side)]
			var ankle: Vector3 = knee_t * (foot_rel[side] as Vector3)
			var s := signf(hip.x - middle)
			out["knee"] = maxf(out["knee"], (knee_t.origin.x - hip.x) * s)
			out["ankle"] = maxf(out["ankle"], (ankle.x - hip.x) * s)
			out["clear"] = minf(out["clear"], (ankle.x - middle) * s / absf(hip.x - middle))
			if (ankle.x - middle) * s < -0.001:
				out["crossed"] = true
	return out


func run() -> void:
	suite._section("a squared walk keeps its feet and knees under the hips")
	var g := GSHumanoidFigure.new()
	suite.add_child(g)
	g.build(GSHumanoidLook.stock(4), 1.372)
	var sk := g.skeleton()
	var anim: AnimationPlayer = g._anim
	var source: AnimationLibrary = anim.get_animation_library(&"") if anim != null else null
	if sk == null or source == null or not source.has_animation(GSHumanoidClips.WALK):
		suite._check(false, "the stock figure has a skeleton and a walk clip")
		g.queue_free()
		return
	var library := AnimationLibrary.new()
	library.add_animation(GSHumanoidClips.WALK, source.get_animation(GSHumanoidClips.WALK).duplicate(true))
	var before := _widths(library.get_animation(GSHumanoidClips.WALK), sk)
	GSHumanoidStand.square_knees(library, sk, [GSHumanoidClips.WALK])
	var after := _widths(library.get_animation(GSHumanoidClips.WALK), sk)
	suite._check(GSHumanoidClips.WALK in GSHumanoidStand.SQUARED and GSHumanoidClips.WALK_GUN in GSHumanoidStand.SQUARED,
		"the walks are squared on a registered body")
	var hips: float = after["hips"]
	suite._check(float(after["ankle"]) <= maxf(float(before["ankle"]) * GSHumanoidStand.FEET_OUT, 0.0) + 0.002,
		"a walk's ankle reaches at most %.2f of its old sideways step past the hip (%.3f to %.3f m)" % [GSHumanoidStand.FEET_OUT, before["ankle"], after["ankle"]])
	suite._check(float(after["knee"]) <= hips * 0.25 + 0.002,
		"a walk's knee stands at most a quarter hip width out past its hip (%.3f m, hips %.3f m apart; was %.3f)" % [after["knee"], hips, before["knee"]])
	suite._check(not after["crossed"], "no squared walk ankle crosses the middle line")
	suite._check(float(after["clear"]) >= GSHumanoidStand.FEET_CLEAR - 0.05,
		"a squared walk's feet stay %.2f of the way out to their hips, never on one line (%.2f; was %.2f)" % [GSHumanoidStand.FEET_CLEAR, after["clear"], before["clear"]])
	g.queue_free()
