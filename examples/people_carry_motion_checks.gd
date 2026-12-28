extends RefCounted

## The people suite's carry-in-motion section: a chosen rifle carried through stand, run, sprint, slide, jump, wall run and ladder, stepped frame by frame on a script-posed and a native-posed figure, measuring what footage shows going wrong:
## the gun turning 60 to 120 degrees between frames, the support hand let go (a flat paddle beside the gun) or off the fore-end, the barrel through the thigh while running, the gun straight up on a ladder,
## and a stance change snapping the gun. Reports through the suite's `_section` and `_check`; always nine checks.
## A second figure has been hit once before it starts: a flinch's gain once stayed on the carry and doubled it over every later pose.

const DT := 1.0 / 60.0
## The most a carried gun may turn in one 60 Hz frame: a stride sways it a few degrees, a flip is 60 or more.
const MAX_TURN_DEG := 20.0
## The most a stance change (ready, fire, sprint) may turn the carried gun in one 60 Hz frame: an ease, not a snap.
const MAX_SHIFT_TURN_DEG := 6.0
## The furthest the support hand's grip bone may sit from the fore-end it was sent to (metres on a 1.8 m figure).
const MAX_OFF_FORE_END := 0.05
## The least room between the barrel's axis and a thigh bone's: a thigh about 0.07 m round plus a barrel's 0.02.
const MIN_THIGH_ROOM := 0.09
## How far ahead of the grip the barrel is measured (metres on a 1.8 m figure): a rifle's muzzle.
const BARREL := 0.6
## The most a crouch-walking rifle's barrel may point below level (degrees): the folded chest hung it vertical, muzzle to the floor
## (FC footage, swat), before the class's crouch lift.
const MAX_CROUCH_DOWN_DEG := 40.0
## The wall run's wall, 0.3 m to the right of the figure's path.
const WALL_X := 0.3
## The most the barrel may stand off level, up or down, through a ladder climb (the climb clip's raised arms aimed it at the sky).
const MAX_CLIMB_BARREL_DEG := 45.0
## How far a slide leans the head back past a stand's lean (degrees): below the least it reads as a kneeling squat with the chest
## level (it sat at 0); past the most it is on its back. The splayed seat once seen at 16 was both legs apart, not the lean.
const MIN_SLIDE_LEAN_BACK_DEG := 12.0
const MAX_SLIDE_LEAN_BACK_DEG := 28.0
## The most a sliding figure's head may be pitched off level, up or down (degrees): a held gun left it 25 up, one after a hit 68.
const MAX_SLIDE_HEAD_DEG := 12.0
## A run or sprint's legs, as a share of figure height: hips at least this far over the lowest ankle (a stand is 0.24 to 0.27, a run dips to 0.21, a "seated" pose is near 0.1),
## ankles never wider than this (a run reaches 0.46; a split is past 0.7). Frames a stretch gets to blend in before its legs are measured:
## the first frames out of a stand or slide dip the hips to 0.14 and spread the feet to 0.6 for under five frames (a blend, not a pose).
const SETTLE_FRAMES := 6
const MIN_RUN_HIP := 0.15
const MAX_RUN_SPREAD := 0.6

## Name, speed, motion keys and frames of each stretch; an airborne stretch's vertical speed falls through it.
const PHASES := [
	[&"stand", 0.0, {}, 40],
	[&"run", 4.0, {}, 40],
	[&"sprint", 6.0, {"sprinting": true}, 40],
	[&"slide", 5.0, {"sliding": true, "crouched": true}, 30],
	[&"run", 4.0, {}, 20],
	[&"jump", 4.0, {"on_floor": false}, 30],
	[&"run", 4.0, {}, 20],
	[&"wall run", 5.0, {"on_floor": false, "wall_running": true}, 40],
	[&"run", 4.0, {}, 20],
	[&"climb", 0.0, {"climbing": true, "on_floor": false, "vertical": 2.0, "aim": 0.6}, 150],
	[&"off ladder", 0.0, {"aim": 0.0}, 30],
	[&"crouch walk", 1.6, {"crouched": true}, 60],
]

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a carried rifle through run, sprint, slide, jump and wall run")
	var world := Node3D.new()
	suite.add_child(world)
	var figures: Array[GSHumanoidFigure] = [_figure(world), _figure(world)]
	var names := ["figure", "hit figure"]
	figures[1].flinch()
	# Per figure, per phase: the worst turn a frame, frames let go, the worst hand off the fore-end, the least thigh room.
	var turn := {}
	var lost := {}
	var off := {}
	var sent := {}
	var aimed := {}
	var room := {}
	var steep := {}
	var down := {}
	var lean_stand := {}
	var lean_slide := {}
	var head_slide := {}
	var hip_low := {}
	var spread := {}
	var last: Array[Basis] = [Basis(), Basis()]
	for f in figures:
		f.ladder_rung = 0.0  # The clip climb: the ladder pose stows the gun.
		_settle(f)
	for k in figures.size():
		last[k] = _gun(figures[k]).basis.orthonormalized()
	for phase: Array in PHASES:
		var label: StringName = phase[0]
		for i: int in phase[3]:
			for k in figures.size():
				var f := figures[k]
				var motion: Dictionary = (phase[2] as Dictionary).duplicate()
				motion["velocity"] = Vector3(0.0, 0.0, -float(phase[1]))
				if not bool(motion.get("on_floor", true)) and not motion.has("vertical"):
					motion["vertical"] = 3.0 - i * 0.2 if not motion.has("wall_running") else 0.0
				if motion.has("wall_running"):
					motion["wall"] = Plane(Vector3(-1.0, 0.0, 0.0), -(f.position.x + WALL_X))
				f.position += (motion["velocity"] as Vector3) * DT
				f.set_motion(motion)
				f.animate(float(phase[1]), DT)
				var g := _gun(f)
				var now := g.basis.orthonormalized()
				var key := "%s|%s" % [names[k], label]
				turn[key] = maxf(float(turn.get(key, 0.0)), rad_to_deg(now.get_rotation_quaternion().angle_to(last[k].get_rotation_quaternion())))
				last[k] = now
				var grip := f.carry.support_grip
				if not grip.is_finite():
					lost[key] = int(lost.get(key, 0)) + 1
				else:
					off[key] = maxf(float(off.get(key, 0.0)), _hand_off(f, g))
					var sk := f.skeleton()
					var hand := sk.get_bone_global_pose(sk.find_bone("Middle1.L")).origin
					sent[key] = maxf(float(sent.get(key, 0.0)), hand.distance_to(grip))
					var fore := f._to_figure().affine_inverse() * (g * (f.carry.style.support * (f.height / 1.8)))
					aimed[key] = maxf(float(aimed.get(key, 0.0)), grip.distance_to(fore))
				if label == &"stand":
					lean_stand[names[k]] = _lean(f)
				elif label == &"slide":
					lean_slide[names[k]] = maxf(float(lean_slide.get(names[k], -90.0)), _lean(f))
					head_slide[names[k]] = _head_pitch(f)
				room[key] = minf(float(room.get(key, INF)), _thigh_room(f, g))
				if (label == &"run" or label == &"sprint") and i >= SETTLE_FRAMES:
					var lm := _legs(f)
					hip_low[key] = minf(float(hip_low.get(key, INF)), lm[0])
					spread[key] = maxf(float(spread.get(key, 0.0)), lm[2])
				if label == &"crouch walk" and i >= SETTLE_FRAMES:
					var dip := -rad_to_deg(asin(clampf((-g.basis.z).normalized().y, -1.0, 1.0)))
					down[names[k]] = maxf(float(down.get(names[k], -90.0)), dip)
				if motion.has("climbing"):
					var up := rad_to_deg(asin(clampf((-g.basis.z).normalized().y, -1.0, 1.0)))
					steep[names[k]] = maxf(float(steep.get(names[k], 0.0)), absf(up))
	_check_hands(turn, lost, off, sent, aimed)
	_check_pose(room, steep, lean_stand, lean_slide, head_slide, hip_low, spread, down)
	world.queue_free()
	await suite.get_tree().process_frame
	await _shifts()


## The turn, hold and fore-end checks, from the per-key values `run` collected.
func _check_hands(turn: Dictionary, lost: Dictionary, off: Dictionary, sent: Dictionary, aimed: Dictionary) -> void:
	var turned := _worst(turn, true)
	suite._check(turned[0] < MAX_TURN_DEG, "the carried rifle never turns more than %.0f degrees in a frame (worst %.1f, %s; %s)"
		% [MAX_TURN_DEG, turned[0], turned[1], _list(turn, "%.0f")])
	var let_go := 0
	for key: String in lost:
		let_go += int(lost[key])
	suite._check(let_go == 0, "the support hand holds it every frame, running, sliding, jumping and on a wall (%d frames let go: %s)"
		% [let_go, _list(lost, "%d")])
	var reach := _worst(off, true)
	suite._check(reach[0] < MAX_OFF_FORE_END, "the support hand is on the fore-end, not beside the gun (worst %.3f m off, %s; %s; the hand off the grip it was sent: %s; that grip off the fore-end: %s)"
		% [reach[0], reach[1], _list(off, "%.2f"), _list(sent, "%.2f"), _list(aimed, "%.2f")])


## The thigh room, ladder barrel, slide lean and run hips and feet checks, from the per-key worst values `run` collected.
func _check_pose(room: Dictionary, steep: Dictionary, lean_stand: Dictionary, lean_slide: Dictionary, head_slide: Dictionary, hip_low: Dictionary, spread: Dictionary, down: Dictionary) -> void:
	var thigh := _worst(room, false)
	suite._check(thigh[0] > MIN_THIGH_ROOM, "the barrel stays clear of the thighs (least %.3f m between the axes, %s; %s)"
		% [thigh[0], thigh[1], _list(room, "%.2f")])
	var climb := _worst(steep, true)
	suite._check(not steep.is_empty() and climb[0] < MAX_CLIMB_BARREL_DEG, "on a ladder the barrel stays within %.0f degrees of level, not up at the sky (worst %.1f, %s; %s)"
		% [MAX_CLIMB_BARREL_DEG, climb[0], climb[1], _list(steep, "%.0f")])
	var back := {}
	var head := 0.0
	for n: String in lean_slide:
		back[n] = float(lean_slide[n]) - float(lean_stand.get(n, 0.0))
		head = maxf(head, absf(float(head_slide[n])))
	suite._check(_worst(back, false)[0] > MIN_SLIDE_LEAN_BACK_DEG and _worst(back, true)[0] < MAX_SLIDE_LEAN_BACK_DEG,
		"a slide leans the body back past a stand, not flat (%s degrees, %.0f to %.0f)" % [_list(back, "%.1f"), MIN_SLIDE_LEAN_BACK_DEG, MAX_SLIDE_LEAN_BACK_DEG])
	suite._check(not head_slide.is_empty() and head < MAX_SLIDE_HEAD_DEG, "a sliding figure looks ahead, its head within %.0f degrees of level (%s)"
		% [MAX_SLIDE_HEAD_DEG, _list(head_slide, "%.1f")])
	var hip := _worst(hip_low, false)
	var wide := _worst(spread, true)
	suite._check(not hip_low.is_empty() and hip[0] > MIN_RUN_HIP and wide[0] < MAX_RUN_SPREAD,
		"a run or sprint keeps the hips up and the feet together, no seat or split (hip %.2f over the ankle, least %.2f, %s; feet %.2f apart, most %.2f, %s; shares of height)"
		% [hip[0], MIN_RUN_HIP, hip[1], wide[0], MAX_RUN_SPREAD, wide[1]])
	var low := _worst(down, true)
	suite._check(not down.is_empty() and low[0] < MAX_CROUCH_DOWN_DEG, "a crouch-walking rifle's barrel is not hung muzzle-down (%.1f degrees below level at most, cap %.0f; %s)"
		% [low[0], MAX_CROUCH_DOWN_DEG, _list(down, "%.0f")])


## Stance changes: a figure standing at the ready fires, stops, sprints and fires out of the sprint. Each change eases the gun across in frames, never snaps it (FC footage: a rifle low across the chest swung forward
## over three captured frames).
func _shifts() -> void:
	suite._section("a carried rifle eased between ready, fire and sprint")
	var world := Node3D.new()
	suite.add_child(world)
	var figures: Array[GSHumanoidFigure] = [_figure(world)]
	var steps := [
		[&"ready to fire", {}, 2.0, true],
		[&"fire to ready", {}, 0.0, false],
		[&"ready to sprint", {"sprinting": true}, 6.0, false],
		[&"sprint to fire", {}, 2.0, true],
	]
	var worst := {}
	for k in figures.size():
		var f := figures[k]
		_settle(f)
		var last := _gun(f).basis.orthonormalized().get_rotation_quaternion()
		for s: Array in steps:
			var motion: Dictionary = (s[1] as Dictionary).duplicate()
			motion["velocity"] = Vector3(0.0, 0.0, -float(s[2]))
			for i in 90:
				if bool(s[3]) and i % 6 == 0 and i < 40:
					f.carry.fired()
				f.set_motion(motion)
				f.animate(float(s[2]), DT)
				var now := _gun(f).basis.orthonormalized().get_rotation_quaternion()
				var key := "figure|%s" % s[0]
				worst[key] = maxf(float(worst.get(key, 0.0)), rad_to_deg(now.angle_to(last)))
				last = now
	var w := _worst(worst, true)
	suite._check(w[0] < MAX_SHIFT_TURN_DEG, "a stance change turns the carried rifle at most %.0f degrees a frame (worst %.1f, %s; %s)"
		% [MAX_SHIFT_TURN_DEG, w[0], w[1], _list(worst, "%.1f")])
	world.queue_free()
	await suite.get_tree().process_frame


## Pitch of hips to head in the figure's space, degrees (positive: the head behind the hips).
static func _lean(f: GSHumanoidFigure) -> float:
	var sk := f.skeleton()
	var t := f._to_figure()
	var d: Vector3 = t * sk.get_bone_global_pose(sk.find_bone("Head")).origin - t * sk.get_bone_global_pose(sk.find_bone("UpperLeg.L")).origin
	return rad_to_deg(atan2(d.z, d.y))


## The head's pitch off its rest in the skeleton's space, degrees (negative: looking up).
static func _head_pitch(f: GSHumanoidFigure) -> float:
	var sk := f.skeleton()
	var bone := sk.find_bone("Head")
	var turned := sk.get_bone_global_pose(bone).basis.orthonormalized() * sk.get_bone_global_rest(bone).basis.orthonormalized().inverse()
	var ahead := turned * Vector3.BACK
	return -rad_to_deg(atan2(ahead.y, ahead.z))


func _figure(world: Node3D) -> GSHumanoidFigure:
	var f := GSHumanoidFigure.new()
	world.add_child(f)
	f.build(GSHumanoidLook.stock(9), 1.8)
	f.set_hold(GSHumanoidFigure.Hold.GUN)
	f.carry.set_class(&"rifle")
	return f


func _settle(f: GSHumanoidFigure) -> void:
	f.set_motion({})
	for _i in 30:
		f.animate(0.0, DT)


## The gun's frame (the hand's frame for a weapon model) in the figure's.
static func _gun(f: GSHumanoidFigure) -> Transform3D:
	var sk := f.skeleton()
	return f._to_figure() * sk.get_bone_global_pose(sk.find_bone(GSHumanoidFigure.HAND_BONE)) * f.carry._hand_frame


## How far the support hand's grip bone is from the fore-end of the gun as finally drawn [param g], in metres.
static func _hand_off(f: GSHumanoidFigure, g: Transform3D) -> float:
	var sk := f.skeleton()
	var hand := f._to_figure() * sk.get_bone_global_pose(sk.find_bone("Middle1.L")).origin
	return hand.distance_to(g * (f.carry.style.support * (f.height / 1.8)))


## The least distance between the barrel's axis (the grip to [constant BARREL] ahead) and either thigh bone.
static func _thigh_room(f: GSHumanoidFigure, g: Transform3D) -> float:
	var sk := f.skeleton()
	var to := f._to_figure()
	var s := f.height / 1.8
	var muzzle := g.origin + (-g.basis.z).normalized() * BARREL * s
	var least := INF
	for side in ["L", "R"]:
		var hip := to * sk.get_bone_global_pose(sk.find_bone("UpperLeg." + side)).origin
		var knee := to * sk.get_bone_global_pose(sk.find_bone("LowerLeg." + side)).origin
		var near := Geometry3D.get_closest_points_between_segments(g.origin, muzzle, hip, knee)
		least = minf(least, near[0].distance_to(near[1]) / s)
	return least


## The worst value in [param by] (the most, or the least) and the key it was at.
static func _worst(by: Dictionary, most: bool) -> Array:
	var worst := 0.0 if most else INF
	var at := "none"
	for key: String in by:
		var v := float(by[key])
		if (most and v > worst) or (not most and v < worst):
			worst = v
			at = key.replace("|", ", ")
	return [worst, at]


static func _list(by: Dictionary, fmt: String) -> String:
	var parts := PackedStringArray()
	for key: String in by:
		parts.append("%s %s" % [key.replace("|", " "), fmt % by[key]])
	return ", ".join(parts) if not parts.is_empty() else "none"


## The legs of [param f] as a share of its height: [hip height over the lowest ankle, the least knee angle (degrees, 180 straight),
## the ankles' furthest spread apart].
static func _legs(f: GSHumanoidFigure) -> Array:
	var sk := f.skeleton()
	var t := f._to_figure()
	var hip_l: Vector3 = t * sk.get_bone_global_pose(sk.find_bone("UpperLeg.L")).origin
	var hip_r: Vector3 = t * sk.get_bone_global_pose(sk.find_bone("UpperLeg.R")).origin
	var foot_l: Vector3 = t * sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin
	var foot_r: Vector3 = t * sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin
	var low := minf(foot_l.y, foot_r.y)
	var knee_least := 180.0
	for side in ["L", "R"]:
		var a: Vector3 = t * sk.get_bone_global_pose(sk.find_bone("UpperLeg." + side)).origin
		var b: Vector3 = t * sk.get_bone_global_pose(sk.find_bone("LowerLeg." + side)).origin
		var c: Vector3 = t * sk.get_bone_global_pose(sk.find_bone("Foot." + side)).origin
		knee_least = minf(knee_least, rad_to_deg((a - b).angle_to(c - b)))
	return [((hip_l.y + hip_r.y) * 0.5 - low) / f.height, knee_least, foot_l.distance_to(foot_r) / f.height]
