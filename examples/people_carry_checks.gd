class_name GSPeopleCarryChecks
extends RefCounted

## The suite's gun-carry section ([GSHumanoidCarryPose]), split out to keep people_selftest under the file-size
## gate. Reports through the suite's `_section` and `_check`.

const DT := 1.0 / 60.0
const SNIPER_HAND_OVER_SHOULDER_M := 0.0
const SNIPER_MAX_DOWN_DEG := 12.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a gun carried as others see it")
	var f := GSHumanoidFigure.new()
	suite.add_child(f)
	f.build(GSHumanoidLook.stock(9), 1.8)
	f.set_hold(GSHumanoidFigure.Hold.GUN)
	_frames(f, 0.0, 20)
	suite._check(f.carry.weight > 0.99 and f.carry.style != null and f.carry.style.id == &"rifle",
		"a gun is carried as a rifle until the game says otherwise (%s)" % f.carry.describe())
	suite._check(not f.carry.support_grip.is_finite(), "an implicit carry leaves the other hand to the clip")
	var gun := _gun(f)
	var want := f.carry.style.ready_grip * (f.height / 1.8)
	suite._check(gun.origin.distance_to(want) < 0.08, "standing, the gun hand is at the low ready (%s, want %s)" % [gun.origin, want])
	var muzzle := -gun.basis.z.normalized()
	suite._check(muzzle.z < -0.7 and muzzle.y < -0.03, "and the muzzle points ahead and down (%s)" % muzzle)

	f.carry.set_class(&"rifle")
	_frames(f, 0.0, 15)
	suite._check(f.carry.support_grip.is_finite() and f.carry.describe()["support"], "a rifle the game chose: the other hand takes the foregrip")
	_frames(f, 6.0, 30)
	suite._check(f.sprint_blend < 0.01, "sprinting with a carry: the carry swings the gun, not a second sprint (%.2f)" % f.sprint_blend)
	var sprint := _gun(f)
	suite._check(-sprint.basis.z.normalized().x < -0.2, "and sprinting it is carried across the body (%s)" % -sprint.basis.z)

	var a := _gun(f).origin
	_frames(f, 4.0, 9)
	var b := _gun(f).origin
	suite._check(a.distance_to(b) > 0.005, "running, the gun sways with the stride (%.3f m)" % a.distance_to(b))

	# FC rifle judge D3/D4: a bot firing on the run flipped between the level hold and the sprint carry, the flash beside the hand.
	f.carry.fired()
	_frames(f, 4.0, 18)
	var on_run := -_gun(f).basis.z.normalized()
	suite._check(f.carry.aim > 0.99 and absf(on_run.y) < 0.2 and on_run.x > -0.2,
		"a shot while still running holds the gun level, not across the body (aim %.2f, muzzle %s)" % [f.carry.aim, on_run])

	_finger_switch(f)
	f.carry.fired()
	_frames(f, 0.0, 18)
	var aimed := _gun(f)
	suite._check(f.carry.aim > 0.99 and absf(-aimed.basis.z.normalized().y) < 0.2, "a shot shoulders it level (aim %.2f, muzzle %s)" % [f.carry.aim, -aimed.basis.z])
	_frames(f, 0.0, 120)
	suite._check(f.carry.aim < 0.01, "and it comes back down to the ready (%.2f)" % f.carry.aim)

	_aim_release(f)

	f.carry.reloading = true
	_frames(f, 0.0, 30)
	suite._check(f.carry.reload > 0.99 and f.carry.support_grip.is_finite(), "reloading rolls it in and the other hand goes for the magazine")
	f.carry.reloading = false
	_frames(f, 0.0, 30)
	f.carry.switching = true
	_free_path(f)
	suite._check(f.carry.swap > 0.99 and not f.carry.support_grip.is_finite(), "changing weapon lowers it, the other hand off it")
	_free_hand(f)
	f.carry.switching = false

	_bolt(f)

	f.set_motion({"swimming": true})
	_frames(f, 2.0, 30)
	suite._check(f.carry.weight < 0.01, "swimming: no carry (%.2f)" % f.carry.weight)
	f.set_motion({})
	_frames(f, 0.0, 30)
	f.carry.set_class(null)
	_frames(f, 0.0, 30)
	suite._check(f.carry.weight < 0.01, "a class of none: the clip's arms alone (%.2f)" % f.carry.weight)
	f.carry.set_class(&"pistol")
	_frames(f, 0.0, 20)
	suite._check(f.carry.weight > 0.99 and f.carry.style.id == &"pistol", "a pistol by name")
	suite._check(GSHumanoidCarry.for_class(&"knife") == null and GSHumanoidCarry.for_class(&"carbine").id == &"rifle"
			and GSHumanoidCarry.for_class(&"launcher").id == &"launcher" and GSHumanoidCarry.for_class(&"minigun").id == &"heavy",
		"a class held without a stance has none; a carbine reads as a rifle; a launcher is its own class, a minigun heavy")
	_heavy(f)
	_fore_end_reach(f)
	_sniper_hold(f)
	_wall_pull(f)
	f.queue_free()
	await suite.get_tree().process_frame
	await preload("res://examples/people_carry_motion_checks.gd").new(suite).run()


func _bolt(f: GSHumanoidFigure) -> void:
	f.carry.set_class(&"sniper")
	_frames(f, 0.0, 130)
	f.carry.fired()
	_frames(f, 0.0, 40)
	var worked := _gun(f)
	_frames(f, 0.0, 40)
	var settled := _gun(f)
	suite._check(f.carry.style.bolt > 0.0 and worked.basis.x.angle_to(settled.basis.x) > deg_to_rad(5.0),
		"a sniper works its bolt after a shot: the gun rolls (%.1f degrees off its hold)" % rad_to_deg(worked.basis.x.angle_to(settled.basis.x)))
	_frames(f, 0.0, 130)
	var rifle_style := GSHumanoidCarry.for_class(&"rifle")
	suite._check(rifle_style.bolt == 0.0 and f.carry.aim < 0.01, "a rifle has no bolt to work; the sniper is back at the ready")
	f.carry.set_class(&"rifle")


## The long gun at the ready, standing and running (FC third-person rail rifle): the gun hand no higher than the shoulder
## (a long stock behind a hand at the face stood over the shoulder as a dark block) and the muzzle near level, not
## tipped to the floor by the running chest.
func _sniper_hold(f: GSHumanoidFigure) -> void:
	f.carry.set_class(&"sniper")
	var sk := f.skeleton()
	var shoulder_bone := sk.find_bone("UpperArm.R")
	for speed: float in [0.0, 5.0]:
		_frames(f, speed, 60)
		var worst_down := 0.0
		var worst_over := -1.0
		for _i in 30:
			_frames(f, speed, 1)
			var gun := _gun(f)
			var shoulder := (f._to_figure() * sk.get_bone_global_pose(shoulder_bone)).origin
			worst_down = maxf(worst_down, rad_to_deg(asin(clampf(gun.basis.z.normalized().y, -1.0, 1.0))))
			worst_over = maxf(worst_over, gun.origin.y - shoulder.y)
		var what := "standing" if speed == 0.0 else "running"
		suite._check(worst_over < SNIPER_HAND_OVER_SHOULDER_M,
			"a sniper %s: the gun hand at the ready is not above the shoulder (%+.3f m over, under %.2f)" % [what, worst_over, SNIPER_HAND_OVER_SHOULDER_M])
		suite._check(worst_down < SNIPER_MAX_DOWN_DEG,
			"a sniper %s: the muzzle stays near level, not toward the floor (%.0f deg down, under %.0f)" % [what, worst_down, SNIPER_MAX_DOWN_DEG])
	f.carry.set_class(&"rifle")
	_frames(f, 0.0, 60)


## A wall ahead pulls the gun back along its barrel by [member GSHumanoidCarryPose.wall_pull], so the muzzle stops at
## the wall; drawn on the native path's figure too (it falls back to the script arm while pulled).
func _wall_pull(f: GSHumanoidFigure) -> void:
	f.carry.set_class(&"sniper")
	_frames(f, 0.0, 60)
	var free := _gun(f)
	f.carry.wall_pull = 0.1
	_frames(f, 0.0, 3)
	var pulled := _gun(f)
	var back := (pulled.origin - free.origin).dot(free.basis.z.normalized())
	suite._check(back > 0.08 and back < 0.12, "a near wall draws the gun back along its barrel (%.3f m of 0.1)" % back)
	f.carry.wall_pull = 0.4
	_frames(f, 0.0, 3)
	pulled = _gun(f)
	back = (pulled.origin - free.origin).dot(free.basis.z.normalized())
	var up := rad_to_deg(asin(clampf(free.basis.z.normalized().y, -1.0, 1.0)) - asin(clampf(pulled.basis.z.normalized().y, -1.0, 1.0)))
	suite._check(back > 0.08, "a close wall still draws the gun back (%.3f m)" % back)
	suite._check(up > 15.0, "and raises the muzzle past the hand's reach (%.1f deg)" % up)
	f.carry.wall_pull = 0.0
	_frames(f, 0.0, 60)
	suite._check(_gun(f).origin.distance_to(free.origin) < 0.02, "and it comes back out when the wall is gone (%.3f m)" % _gun(f).origin.distance_to(free.origin))
	f.carry.set_class(&"rifle")
	_frames(f, 0.0, 20)


func _frames(f: GSHumanoidFigure, speed: float, n: int) -> void:
	for _i in n:
		f.animate(speed, DT)


## Stopping after a run changes the clip underneath: no finger turns more than a stride's worth in one frame.
func _finger_switch(f: GSHumanoidFigure) -> void:
	var sk := f.skeleton()
	var bones := PackedInt32Array()
	for n in ["Pinky1.R", "Thumb1.R", "Index1.R", "Middle1.R", "Ring1.R", "Pinky2.R", "Index2.R"]:
		if sk.find_bone(n) >= 0:
			bones.append(sk.find_bone(n))
	var last: Array[Quaternion] = []
	for b in bones:
		last.append(sk.get_bone_pose_rotation(b))
	var worst := 0.0
	for speed in [0.0, 0.0, 1.5, 1.5, 4.0, 4.0, 0.0, 0.0]:
		for _i in 20:
			f.animate(speed, DT)
			for i in bones.size():
				var q := sk.get_bone_pose_rotation(bones[i])
				worst = maxf(worst, rad_to_deg(q.angle_to(last[i])))
				last[i] = q
	suite._check(not bones.is_empty() and worst < 25.0, "switching clips under a carry never pops a finger (%.1f deg in a frame)" % worst)


## The gun's frame (the hand's frame for a weapon model) in the figure's.
func _gun(f: GSHumanoidFigure) -> Transform3D:
	var sk := f.skeleton()
	var hand := sk.get_bone_global_pose(sk.find_bone(GSHumanoidFigure.HAND_BONE))
	return f._to_figure() * hand * f.carry._hand_frame


## Changing weapon, the other hand hangs at the thigh ([method GSHumanoidCarryPose.free_hand]), not in the gun clip's pose.
func _free_hand(f: GSHumanoidFigure) -> void:
	var sk := f.skeleton()
	var wrist := f._to_figure() * sk.get_bone_global_pose(sk.find_bone("Middle1.L")).origin
	var chest := f._to_figure() * sk.get_bone_global_pose(sk.find_bone("Torso")).origin
	var hang := wrist - chest
	suite._check(hang.y < -0.3 and hang.x < -0.08 and hang.x > -0.35 and absf(hang.z) < 0.15,
		"and the free hand hangs beside the thigh, not out from the body (%s from the chest)" % hang)


## Through the change the free hand travels from the gun to the thigh in one sweep: no frame where it drops into the
## gun clip's arm and snaps back (a jump of more than 11 cm a frame; released at half the swap it was 0.13, now 0.10), and never out wide of the body.
func _free_path(f: GSHumanoidFigure) -> void:
	var sk := f.skeleton()
	var bone := sk.find_bone("Middle1.L")
	var chest_bone := sk.find_bone("Torso")
	var was := Vector3.INF
	var step := 0.0
	var wide := 0.0
	for _i in 30:
		f.animate(0.0, DT)
		var to := f._to_figure()
		var at := to * sk.get_bone_global_pose(bone).origin - to * sk.get_bone_global_pose(chest_bone).origin
		if was.is_finite():
			step = maxf(step, at.distance_to(was))
		wide = minf(wide, at.x)
		was = at
	suite._check(step < 0.11 and wide > -0.4,
		"and the free hand sweeps from the gun to the thigh without a snap (%.3f m a frame at most, %.2f m out)" % [step, -wide])


func _aim_release(f: GSHumanoidFigure) -> void:
	f.carry.raised = true
	_frames(f, 0.0, 20)
	f.carry.fired()
	f.carry.raised = false
	_frames(f, 0.0, 30)
	suite._check(f.carry.aim < 0.01, "letting go of aim after a shot lowers it at once, not after the hold (%.2f)" % f.carry.aim)
	_flinch(f)


## Hit while carrying: the flinch moves the body, never the gun's arms. A bot under fire flinches nearly every frame,
## and the hit clip's arms under the carry drew the rifle hanging at the hip and the other hand pointing out.
func _flinch(f: GSHumanoidFigure) -> void:
	var before := _gun(f).origin
	var off := 0.0
	var held := true
	for _i in 4:
		f.flinch()
		for _j in 8:
			f.animate(0.0, DT)
			off = maxf(off, _gun(f).origin.distance_to(before))
			held = held and f.carry.support_grip.is_finite()
	# The body's flinch moves a held gun about 0.12 m; the hit clip's arms threw it 0.53 m and let go of the support.
	suite._check(off < 0.2 and held, "a flinch keeps the gun in both hands (%.3f m off the ready, support %s)" % [off, held])
	_frames(f, 0.0, 40)


## A launcher or minigun (the heavy class) is carried at the chest in two hands, not one-handed at the hip.
func _heavy(f: GSHumanoidFigure) -> void:
	f.carry.set_class(&"heavy")
	_frames(f, 0.0, 30)
	var g := _gun(f)
	var want := f.carry.style.ready_grip * (f.height / 1.8)
	suite._check(g.origin.y > 1.05 * f.height / 1.8 and g.origin.y < 1.4 * f.height / 1.8,
		"a heavy gun is held at the chest, not the hip (hand y %.2f)" % g.origin.y)
	suite._check(g.origin.distance_to(want) < 0.08, "and the hand is on its grip (%s, want %s)" % [g.origin, want])
	suite._check(f.carry.support_grip.is_finite() and f.carry.describe()["support"], "a heavy gun is two-handed: the support hand takes the fore-end")
	var support := g * (f.carry.style.support * (f.height / 1.8))
	suite._check(f.carry.support_grip.is_finite() and support.y < g.origin.y + 0.05 and support.z < g.origin.z,
		"the support point is ahead of the grip, no higher than it (%s)" % support)
	suite._check(-g.basis.z.normalized().y < 0.25, "the muzzle is not cocked up over the shoulder (%s)" % -g.basis.z)
	f.carry.set_class(&"rifle")


## The longest a fore-end can sit ahead of the gun hand (metres on a 1.8 m figure) for each class before the support arm, stretched as far
## as [constant GSHumanoidFigure.REACH_STRETCH] lets it, cannot take it: the weapon packs' guns put the fore-end 0.3 to 0.45 m ahead of the grip,
## a minigun or launcher 0.65 m. A carry that holds the gun out of the other shoulder's reach leaves the hand in the air (fc-weapons 2026-12-14: 11 guns,
## the left hand 0.3 to 0.65 m short of the fore-end).
const FORE_END := {&"rifle": 0.32, &"smg": 0.25, &"shotgun": 0.35, &"sniper": 0.32, &"heavy": 0.35}
## The share of the stretched arm a hand may be asked to reach: the elbow never quite straightens.
const REACH_MARGIN := 0.93


func _fore_end_reach(f: GSHumanoidFigure) -> void:
	var sk := f.skeleton()
	var rest := 0.0
	var at := sk.find_bone("Middle1.L")
	var shoulder_bone := sk.find_bone("UpperArm.L")
	while at >= 0 and at != shoulder_bone:
		rest += sk.get_bone_rest(at).origin.length()
		at = sk.get_bone_parent(at)
	var reach := rest * GSHumanoidFigure.REACH_STRETCH * REACH_MARGIN * f.height / 1.8
	for kind: StringName in FORE_END:
		f.carry.set_class(kind)
		for stance in [&"ready", &"aim"]:
			f.carry.raised = stance == &"aim"
			_frames(f, 0.0, 80)
			var g := _gun(f)
			var s := f.height / 1.8
			var point := g * Vector3(0.0, f.carry.style.support.y * s, -float(FORE_END[kind]) * s)
			var shoulder: Vector3 = f._to_figure() * sk.get_bone_global_pose(shoulder_bone).origin
			var miss := point.distance_to(shoulder) - reach
			suite._check(miss <= 0.0, "%s, %s: a fore-end %.2f m ahead of the grip is within the support arm's reach (%+.0f cm, shoulder %.2f of %.2f m)"
					% [kind, stance, FORE_END[kind], -miss * 100.0, point.distance_to(shoulder), reach])
	f.carry.raised = false
	f.carry.set_class(&"rifle")
	_frames(f, 0.0, 40)
