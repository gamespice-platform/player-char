extends RefCounted

## The suite's melee-swing smoothness section ([method GSHumanoidFigure.swing]), split out to keep people_selftest under
## the file-size gate. No bone may turn more than the filmstrip's bone_pop gate (90 degrees over 1/15 s, GSClipMetrics) in a
## punch, a slash or a stab, however the swings are repeated. Reports through the suite's `_section` and `_check`.

const DT := 1.0 / 60.0
## The gate's span in frames at 60 fps (1/15 s) and its limit in degrees.
const SPAN := 4
const LIMIT := 90.0
## Seconds of swinging per case, and the frames each further swing is thrown on (the last lands inside the one before).
const SECONDS := 3.5
const SWING_AT := [0, 60, 80]

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a melee swing never pops a bone")
	for look_seed in [3, 4]:
		var cases := [
			["punch", GSHumanoidFigure.Hold.NONE, &""],
			["slash", GSHumanoidFigure.Hold.MELEE, &""],
			["stab", GSHumanoidFigure.Hold.MELEE, GSHumanoidClips.STAB],
		]
		for c: Array in cases:
			var f := GSHumanoidFigure.new()
			suite.add_child(f)
			f.build(GSHumanoidLook.stock(look_seed), 1.8)
			f.set_hold(c[1])
			var worst := _worst_step(f, c[2])
			suite._check(worst <= LIMIT, "%s (look %d): biggest bone turn over 1/15 s is %.1f degrees (limit %.0f)" % [c[0], look_seed, worst, LIMIT])
			f.queue_free()


## The biggest turn of any bone over [constant SPAN] frames while [param which] is swung at [constant SWING_AT].
func _worst_step(f: GSHumanoidFigure, which: StringName) -> float:
	var sk := f.skeleton()
	var hist: Array = []
	var worst := 0.0
	for frame in int(SECONDS / DT):
		if frame in SWING_AT:
			f.swing(which)
		f.animate(0.0, DT)
		var cur: Array[Quaternion] = []
		for b in sk.get_bone_count():
			cur.append(sk.get_bone_pose_rotation(b))
		hist.append(cur)
		if hist.size() > SPAN:
			var old: Array[Quaternion] = hist.pop_front()
			if frame > 30:
				for b in cur.size():
					var a := rad_to_deg(old[b].angle_to(cur[b]))
					if a > worst:
						worst = a
						print("DBG ", which, " frame ", frame, " bone ", sk.get_bone_name(b), " ", a, " overlay ", f.overlay, " t ", f._overlay_time)
	return worst
