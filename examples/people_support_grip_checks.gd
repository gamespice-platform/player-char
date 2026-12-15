extends RefCounted

## The people suite's moving-foregrip section: a game hands the figure its gun's foregrip in world space each frame
## ([method GSHumanoidFigure.set_support_grip]), then the body moves before the next arm IK. The hand must land on the
## gun as drawn after that move, not where the gun was a frame earlier (FC's Rail Rifle: the hand 0.1 m behind the
## fore-end at a run). Run on a script-posed and a native-posed figure; always two checks.

const DT := 1.0 / 60.0
## FC's run speed, where the owner saw the hand come off the rifle.
const SPEED := 5.7
const FRAMES := 40
## The most the moving hand may sit further off the fore-end than the same stride run in place (metres, 1.8 m figure).
const MAX_EXTRA := 0.02
## The most a handed-over foregrip may shift in skeleton space when the body moves 1 m before the IK (metres).
const MAX_SHIFT := 0.001

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a foregrip handed over in world space stays on the gun while the body moves")
	var world := Node3D.new()
	suite.add_child(world)
	var was := GSHumanoidNativeLegs.native
	var still := {}
	var moving := {}
	for native in [false, true]:
		GSHumanoidNativeLegs.native = native
		var name := "native" if native else "script"
		still[name] = _worst_off(_figure(world), false)
		moving[name] = _worst_off(_figure(world), true)
	GSHumanoidNativeLegs.native = was
	var extra := 0.0
	for name: String in moving:
		extra = maxf(extra, float(moving[name]) - float(still[name]))
	suite._check(extra < MAX_EXTRA, "running at %.1f m/s puts the hand no further off the fore-end than running in place (worst %.3f m more; moving %s, in place %s)"
		% [SPEED, extra, _list(moving), _list(still)])
	var f := _figure(world)
	f.set_support_grip(_fore_end(f))
	var handed := f._support_target()
	f.position += Vector3(1.0, 0.0, -1.0)
	var shift := f._support_target().distance_to(handed)
	suite._check(handed.is_finite() and shift < MAX_SHIFT,
		"a handed-over foregrip is held relative to the body: moving it 1.4 m shifts the hand's target %.4f m (under %.3f)" % [shift, MAX_SHIFT])
	f.queue_free()
	world.queue_free()
	await suite.get_tree().process_frame


func _figure(world: Node3D) -> GSHumanoidFigure:
	var f := GSHumanoidFigure.new()
	world.add_child(f)
	f.build(GSHumanoidLook.stock(9), 1.8)
	f.set_hold(GSHumanoidFigure.Hold.GUN)
	f.carry.set_class(&"rifle")
	f.set_motion({})
	for _i in 30:
		f.animate(0.0, DT)
	return f


## The worst distance, in metres, between the support hand and the fore-end of the gun as drawn, over [constant FRAMES]
## run frames; each frame the foregrip is handed over first, as a game's held weapon does, then the body [param moves].
func _worst_off(f: GSHumanoidFigure, moves: bool) -> float:
	var worst := 0.0
	var velocity := Vector3(0.0, 0.0, -SPEED)
	for _i in FRAMES:
		f.set_support_grip(_fore_end(f))
		if moves:
			f.position += velocity * DT
		f.set_motion({"velocity": velocity})
		f.animate(SPEED, DT)
		var sk := f.skeleton()
		var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Middle1.L")).origin
		worst = maxf(worst, hand.distance_to(_fore_end(f)))
	f.queue_free()
	return worst


## The carried gun's fore-end in world space, as drawn now.
static func _fore_end(f: GSHumanoidFigure) -> Vector3:
	var sk := f.skeleton()
	var gun := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(GSHumanoidFigure.HAND_BONE)) * f.carry._hand_frame
	return gun * (f.carry.style.support * (f.height / 1.8))


static func _list(by: Dictionary) -> String:
	var parts := PackedStringArray()
	for key: String in by:
		parts.append("%s %.3f" % [key, by[key]])
	return ", ".join(parts)
