extends RefCounted

## The people suite's moving-foregrip section: a game hands the figure its gun's foregrip in world space each frame ([method GSHumanoidFigure.set_support_grip]), then the body moves before the next arm IK.
## The hand must land on the gun as drawn after that move, not where the gun was a frame earlier (a hand 0.1 m behind the fore-end at a run).
## Run on a script-posed and a native-posed figure; always five checks.

const DT := 1.0 / 60.0
## FC's run speed, where the owner saw the hand come off the rifle.
const SPEED := 5.7
const FRAMES := 40
## The most the moving hand may sit further off the fore-end than the same stride run in place (metres, 1.8 m figure).
const MAX_EXTRA := 0.02
## The most a handed-over foregrip may shift in skeleton space when the body moves 1 m before the IK (metres).
const MAX_SHIFT := 0.001
## How far short of the gun a game's reach clamp may hand the foregrip over (metres): FC fc_swat's measured gap.
const SHORT := 0.25
## How far the stale-grip check moves the fore-end node off the carry's own foregrip (metres).
const OFF_CARRY := 0.1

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
	# Handed over once and never again (a held weapon that stopped ticking): let go after a few drawn frames, the carry's own grip held.
	for _i in GSHumanoidFigure.GRIP_FRESH_STEPS + 2:
		f.animate(0.0, DT)
	suite._check(not f._handed(), "a foregrip not handed over again for %d drawn frames is let go (the hand goes to the carry's own grip)"
		% (GSHumanoidFigure.GRIP_FRESH_STEPS + 2))
	f.set_support_grip(_fore_end(f))
	suite._check(f._handed(), "a foregrip handed over again is held at once")
	f.queue_free()
	_node_checks(world, still)
	world.queue_free()
	await suite.get_tree().process_frame


## The weapon model's own fore-end node ([method GSHumanoidFigure.set_support_node]): with a world point handed over
## 0.25 m short of the gun (a game's reach clamp, FC fc_swat), the hand still lands on the node; hidden, the point wins.
func _node_checks(world: Node3D, still: Dictionary) -> void:
	var was := GSHumanoidNativeLegs.native
	var worst := 0.0
	for native in [false, true]:
		GSHumanoidNativeLegs.native = native
		var f := _figure(world)
		var fore := _socket(f)
		var velocity := Vector3(0.0, 0.0, -SPEED)
		for _i in FRAMES:
			f.set_support_grip(fore.global_position + f.global_basis.z * SHORT)
			f.set_support_node(fore)
			fore.get_parent().transform = f.carry._hand_frame
			f.position += velocity * DT
			f.set_motion({"velocity": velocity})
			f.animate(SPEED, DT)
			var hand := _palm(f)
			worst = maxf(worst, hand.distance_to(f.skeleton().global_transform * f._support_node_local()))
		f.queue_free()
	GSHumanoidNativeLegs.native = was
	var base := 0.0
	for name: String in still:
		base = maxf(base, float(still[name]))
	suite._check(worst < base + MAX_EXTRA,
		"a fore-end node beats a foregrip handed over %.2f m short: the running hand is %.3f m off the node (in place, on the point: %.3f)" % [SHORT, worst, base])
	var g := _figure(world)
	var node := _socket(g)
	var point := _fore_end(g) + g.global_basis.z * SHORT
	g.set_support_grip(point)
	g.set_support_node(node)
	var on_node := g._support_target()
	node.visible = false
	var hidden := g._support_target()
	var wanted := g.skeleton().global_transform.affine_inverse() * point
	suite._check(on_node.is_finite() and hidden.distance_to(wanted) < MAX_SHIFT and on_node.distance_to(wanted) > 0.1,
		"the support hand targets the fore-end node when shown (%.3f m from the handed point) and the handed point when it is hidden (%.4f m)"
		% [on_node.distance_to(wanted), hidden.distance_to(wanted)])
	_out_of_tree_check(world, g, node)
	g.queue_free()
	_stale_node_check(world, base)


## A figure or its gun out of the tree (built or freed mid-step) gives no node point rather than one read off a missing transform.
func _out_of_tree_check(world: Node3D, g: GSHumanoidFigure, node: Node3D) -> void:
	node.visible = true
	var loose := Node3D.new()
	g.set_support_node(loose)
	var no_node := g._support_node_at()
	world.remove_child(g)
	g.set_support_node(node)
	g._support_local = Vector3.INF
	var target := g._support_target()
	world.add_child(g)
	loose.free()
	suite._check(not no_node.is_finite() and target.is_finite(),
		"a support node outside the tree gives no point (%s), and a figure outside it still has a target (%s)" % [no_node, target])


## A held gun that stops ticking (FC thins a far or unseen bot's gun) stops handing the foregrip over; the last point goes stale and is let go after [constant GSHumanoidFigure.GRIP_FRESH_STEPS].
## With the gun's fore-end node set, the hand stays on it: on the stale grip alone it goes to the carry's guess at the hip.
func _stale_node_check(world: Node3D, base: float) -> void:
	var was := GSHumanoidNativeLegs.native
	var worst := 0.0
	var velocity := Vector3(0.0, 0.0, -SPEED)
	for native in [false, true]:
		GSHumanoidNativeLegs.native = native
		var f := _figure(world)
		var fore := _socket(f)
		# Off the carry's own foregrip, so the hand on the carry's guess shows.
		fore.position += Vector3(0.0, -OFF_CARRY, 0.0)
		f.set_support_node(fore)
		f.set_support_grip(fore.global_position + Vector3(25.0, 0.0, 0.0))
		for i in FRAMES:
			fore.get_parent().transform = f.carry._hand_frame
			f.position += velocity * DT
			f.set_motion({"velocity": velocity})
			f.animate(SPEED, DT)
			if i > GSHumanoidFigure.GRIP_FRESH_STEPS + 2:
				# The node as the figure reads it, from this frame's gun-hand bone (its own global transform is a frame behind).
				worst = maxf(worst, _palm(f).distance_to(f.skeleton().global_transform * f._support_node_local()))
		f.queue_free()
	GSHumanoidNativeLegs.native = was
	suite._check(worst < base + MAX_EXTRA,
		"a stale foregrip with the fore-end node set keeps the hand on the node: %.3f m off over a %d-frame run (in place, on the point: %.3f)"
		% [worst, FRAMES, base])


## A fore-end node hung off the gun hand as a game's held weapon is: a [BoneAttachment3D] on the hand bone, the gun's
## frame under it, the node at the carry's foregrip.
static func _socket(f: GSHumanoidFigure) -> Node3D:
	var sk := f.skeleton()
	var at := BoneAttachment3D.new()
	at.bone_name = GSHumanoidFigure.HAND_BONE
	sk.add_child(at)
	var gun := Node3D.new()
	gun.transform = f.carry._hand_frame
	at.add_child(gun)
	var fore := Node3D.new()
	fore.position = f.carry.style.support * (f.height / 1.8)
	gun.add_child(fore)
	return fore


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
		var hand := _palm(f)
		worst = maxf(worst, hand.distance_to(_fore_end(f)))
	f.queue_free()
	return worst


## Where the support hand meets the fore-end, in world space as drawn now: [constant GSHumanoidFigure.PALM_SEAT] of the way
## from the wrist (the arm's end) to the middle knuckle, the point the figure seats on the grip (gs-player-char 108).
static func _palm(f: GSHumanoidFigure) -> Vector3:
	var sk := f.skeleton()
	var wrist := sk.find_bone("Middle1.L")
	var knuckle := sk.get_bone_children(wrist)[0]
	return (sk.global_transform * sk.get_bone_global_pose(wrist)).origin.lerp(
		(sk.global_transform * sk.get_bone_global_pose(knuckle)).origin, GSHumanoidFigure.PALM_SEAT)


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
