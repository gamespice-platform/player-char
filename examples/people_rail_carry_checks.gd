extends RefCounted

## The people suite's Rail Rifle carry section (Fatal Contact owner footage): a crouch-run under the gun carry must not
## open the legs wider than the hips are high, and the support hand must close round the fore-end, its fingers curled
## side by side, not fanned out wider than the same hand hangs open. A figure drawn again after hidden frames must start from the held stance, the hips up and the hand on the fore-end.

const DT := 1.0 / 60.0
const FRAMES := 150
const SPEED := 4.0
## The widest a crouch-run's feet may stand apart, as the half angle from the hips to the farther-apart ankles.
const MAX_HALF_ANGLE := deg_to_rad(36.0)
## The most the curled fingers' index-to-pinky fan may exceed the unarmed hand's (degrees).
const MAX_EXTRA_SPLAY := deg_to_rad(5.0)
## The least a finger's three segments bend together to count as wrapped (radians).
const MIN_WRAP := 2.0
## The first frame drawn after the body was hidden (first person to third): the farthest the support hand may sit off the
## fore-end (FC real match: 0.632 m, the hips 0.85 of standing); its hips may sit no lower than the steady sprint's stride.
const MAX_SHOWN_GAP := 0.05
const HIDDEN_FRAMES := 45
## The motion the body was last drawn in before it was hidden.
const HIDDEN_IN := {
	"sprinting": {"sprinting": true},
	"sliding": {"crouched": true, "crouch": 1.0, "sliding": true},
	"crouched": {"crouched": true, "crouch": 1.0},
}

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a Rail Rifle crouch-run keeps the legs under the hips and the support fingers wrapped")
	var world := Node3D.new()
	suite.add_child(world)
	var armed := _run_figure(world, true)
	var bare := _run_figure(world, false)
	suite._check(float(armed.half) <= MAX_HALF_ANGLE,
		"a crouch-run under the sniper carry stands its feet %.1f degrees either side of the hips (at most %.0f)" % [rad_to_deg(armed.half), rad_to_deg(MAX_HALF_ANGLE)])
	var extra: float = float(armed.splay) - float(bare.splay)
	suite._check(extra <= MAX_EXTRA_SPLAY,
		"the carry's support fingers fan %.1f degrees index to pinky, %.1f more than the hand hangs open (at most %.0f more)" % [rad_to_deg(armed.splay), rad_to_deg(extra), rad_to_deg(MAX_EXTRA_SPLAY)])
	suite._check(float(armed.wrap) >= MIN_WRAP,
		"the carry's support fingers are curled (least finger bend %.2f rad, at least %.1f)" % [armed.wrap, MIN_WRAP])
	suite._section("a figure drawn again after hidden frames starts from the held stance, not the pose frozen when hidden")
	var stale := _shown_after_swap(world, false)
	var fresh := _shown_after_swap(world, true)
	suite._check(stale > 0.5, "without resume the first frame back still holds the swap %.2f (the frozen pose the real match showed)" % stale)
	suite._check(fresh < 0.01, "after resume the first frame back holds the swap %.2f (at most 0.01)" % fresh)
	suite._section("a Rail Rifle sprinter drawn again after moving unseen stands at the hips and grips the fore-end on that first frame")
	var was := GSHumanoidNativeLegs.native
	for native in [false, true]:
		GSHumanoidNativeLegs.native = native
		for hid: String in HIDDEN_IN:
			var back := _sprint_shown_again(world, HIDDEN_IN[hid])
			var legs := ("native" if native else "script") + " legs, hidden " + hid
			suite._check(float(back.hips) >= float(back.low),
				"%s: the first frame back stands the hips %.3f m high (the steady sprint's stride, at least %.3f m)" % [legs, back.hips, back.low])
			suite._check(float(back.gap) <= MAX_SHOWN_GAP,
				"%s: the first frame back has the support hand %.3f m off the fore-end (at most %.2f)" % [legs, back.gap, MAX_SHOWN_GAP])
	GSHumanoidNativeLegs.native = was
	world.queue_free()
	await suite.get_tree().process_frame


## Runs a crouch-run and returns the widest stance half angle, and (frame FRAMES) the support hand's finger fan and wrap.
func _run_figure(world: Node3D, gun: bool) -> Dictionary:
	var f := GSHumanoidFigure.new()
	world.add_child(f)
	f.build(GSHumanoidLook.stock(9), 1.8)
	if gun:
		f.set_hold(GSHumanoidFigure.Hold.GUN)
		f.carry.set_class(&"sniper")
	var dir := Vector3(0.0, 0.0, -SPEED)
	var half := 0.0
	for i in FRAMES:
		if gun:
			f.set_support_grip(preload("people_support_grip_checks.gd")._fore_end(f))
		f.position += dir * DT
		f.set_motion({"crouched": true, "velocity": dir})
		f.animate(SPEED, DT)
		if i >= 60:
			var sk := f.skeleton()
			var to := f._to_figure()
			var fl := to * sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin
			var fr := to * sk.get_bone_global_pose(sk.find_bone("Foot.R")).origin
			var hips := (to * sk.get_bone_global_pose(sk.find_bone("UpperLeg.L")).origin + to * sk.get_bone_global_pose(sk.find_bone("UpperLeg.R")).origin) * 0.5
			var high := hips.y - minf(fl.y, fr.y)
			if high > 0.0:
				half = maxf(half, atan2(fl.distance_to(fr) * 0.5, high))
	var sk := f.skeleton()
	var to := f._to_figure()
	var tips := {}
	var wrap := 99.0
	for fn: String in ["Index", "Middle", "Pinky"]:
		var a := to * sk.get_bone_global_pose(sk.find_bone(fn + "1.L")).origin
		var b := to * sk.get_bone_global_pose(sk.find_bone(fn + "3.L")).origin
		tips[fn] = (b - a).normalized()
		var bend := 0.0
		for k: String in ["1", "2", "3"]:
			var bi := sk.find_bone(fn + k + ".L")
			bend += sk.get_bone_pose_rotation(bi).angle_to(sk.get_bone_rest(bi).basis.get_rotation_quaternion())
		wrap = minf(wrap, bend)
	var splay: float = (tips["Index"] as Vector3).angle_to(tips["Pinky"])
	f.queue_free()
	return {"half": half, "splay": splay, "wrap": wrap}


## A swap held until the body is hidden, finished while it is not animated, then one frame drawn: the carry's swap blend.
func _shown_after_swap(world: Node3D, resume: bool) -> float:
	var f := GSHumanoidFigure.new()
	world.add_child(f)
	f.build(GSHumanoidLook.stock(9), 1.8)
	f.set_hold(GSHumanoidFigure.Hold.GUN)
	f.carry.set_class(&"sniper")
	f.carry.switching = true
	for i in 30:
		f.set_motion({"velocity": Vector3.ZERO})
		f.animate(0.0, DT)
	f.carry.switching = false
	if resume:
		f.resume()
	f.set_motion({"velocity": Vector3.ZERO})
	f.animate(0.0, DT)
	var swap := f.carry.swap
	f.queue_free()
	return swap


## A sprinting sniper carry, then [constant HIDDEN_FRAMES] frames moving on without being animated (the own body hidden in
## first person), then resume and one frame drawn: its hips, the steady sprint's lowest, and the support hand's gap.
func _sprint_shown_again(world: Node3D, before: Dictionary) -> Dictionary:
	var f := GSHumanoidFigure.new()
	world.add_child(f)
	f.build(GSHumanoidLook.stock(9), 1.8)
	f.set_hold(GSHumanoidFigure.Hold.GUN)
	f.carry.set_class(&"sniper")
	var dir := Vector3(0.0, 0.0, -SPEED * 1.5)
	var low := INF
	for i in 60:
		_sprint_frame(f, dir, true)
		if i >= 30:
			low = minf(low, _hips(f))
	for _i in 20:
		_sprint_frame(f, dir, true, before)
	for _i in HIDDEN_FRAMES:
		_sprint_frame(f, dir, false)
	f.resume()
	_sprint_frame(f, dir, true)
	var hand := _hand(f)
	var back := {"hips": _hips(f), "low": low, "gap": hand.distance_to(preload("people_support_grip_checks.gd")._fore_end(f))}
	f.queue_free()
	return back


func _sprint_frame(f: GSHumanoidFigure, dir: Vector3, drawn: bool, motion := {"sprinting": true}) -> void:
	f.position += dir * DT
	if not drawn:
		return
	f.set_support_grip(preload("people_support_grip_checks.gd")._fore_end(f))
	var m := motion.duplicate()
	m["velocity"] = dir
	f.set_motion(m)
	f.animate(dir.length(), DT)


## The hips' height above the figure's feet level, in the figure's own frame.
static func _hips(f: GSHumanoidFigure) -> float:
	var sk := f.skeleton()
	var to := f._to_figure()
	return (to * sk.get_bone_global_pose(sk.find_bone("UpperLeg.L")).origin + to * sk.get_bone_global_pose(sk.find_bone("UpperLeg.R")).origin).y * 0.5


static func _hand(f: GSHumanoidFigure) -> Vector3:
	var sk := f.skeleton()
	return sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Middle1.L")).origin
