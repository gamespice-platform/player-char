extends RefCounted

## The people suite's Rail Rifle carry section (Fatal Contact owner footage): a crouch-run under the gun carry must not
## open the legs wider than the hips are high, and the support hand must close round the fore-end, its fingers curled
## side by side, not fanned out wider than the same hand hangs open. Always three checks.

const DT := 1.0 / 60.0
const FRAMES := 150
const SPEED := 4.0
## The widest a crouch-run's feet may stand apart, as the half angle from the hips to the farther-apart ankles.
const MAX_HALF_ANGLE := deg_to_rad(36.0)
## The most the curled fingers' index-to-pinky fan may exceed the unarmed hand's (degrees).
const MAX_EXTRA_SPLAY := deg_to_rad(5.0)
## The least a finger's three segments bend together to count as wrapped (radians).
const MIN_WRAP := 2.0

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
