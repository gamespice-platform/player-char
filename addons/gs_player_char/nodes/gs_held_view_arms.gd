class_name GSHeldViewArms
extends Node3D

## The worn body's first-person arms holding a view model's weapon, replacing its placeholder arms. Duck-typed view model: it emits `hands_reached(anchor, grip, fore, pose)` and has a `show_arms`
## switch (zee's ZeeViewModel has both), so this addon needs no weapon pack. Use: `held := GSHeldViewArms.new()`, `add_child(held)`,
## `held.attach(camera, view_model, look, BODY_HEIGHT)`, then each frame `held.present(alive and not third_person, speed, delta)`.

## Poses held in one hand; every other pose takes the support hand to the forend.
const ONE_HAND: Array[StringName] = [&"melee", &"thrown", &"fists"]

## The nearest a view model's hands frame brings the grip to the eye, metres: nearer, a life-size hand covers the view.
const GRIP_MIN_DISTANCE := 0.36
## Metres, in the anchor's frame, a pistol's hands sit below the view model's grip point.
const PISTOL_DROP := 0.055
## And this much further below them the support hand's point: its pose wraps the firing hand from above its point, so level with it covers the slide.
const PISTOL_SUPPORT_DROP := 0.05
## Added to the minimum distances with real hands, whose wrist sits this far behind the grip the fingers close on.
const REAL_HAND_SETBACK := 0.06
## The nearest an aimed sidearm comes: at 0 its glove fills the screen. A long gun comes to the eye.
const AIMED_SIDEARM_MIN_DISTANCE := 0.28
## [member GSPlayerViewArms.hand_min_depth] at the hip and down the sights.
const HAND_MIN_DEPTH := 0.28
const AIMED_HAND_MIN_DEPTH := 0.1
## Fatal Contact's first-person arms, as [method tune] writes them.
const TUNING: Dictionary[StringName, Variant] = {&"support_elbow_pole": Vector3(0.25, -1.5, -0.1), &"support_forearm_girth": 1.0,
	&"hand_min_depth": HAND_MIN_DEPTH, &"arm_girth": 0.74, &"forearm_taper": 0.88, &"swap_ease": 0.15, &"reach_extend_max": 0.7,
	&"hand_max_life": 3.5, &"sleeve_smooth_levels": 2}

var arms: GSPlayerViewArms = null
var camera: Camera3D = null
var view_model: Node3D = null
var _grip: GSViewGrip = null

## [signal hands_reached]'s pose names to the hands' kinds: without it every weapon was held as a rifle, and a pistol vanished behind two rifle hands.
const POSE_KINDS: Dictionary[StringName, StringName] = {&"rifle": GSViewHandPoses.RIFLE, &"pistol": GSViewHandPoses.PISTOL, &"heavy": GSViewHandPoses.LAUNCHER,
	&"melee": GSViewHandPoses.KNIFE, &"thrown": GSViewHandPoses.GRENADE, &"fists": GSViewHandPoses.FISTS}


## The grip [param old] becomes when a view model reports its hands: one hand for [constant ONE_HAND] poses,
## two otherwise. Reuses [param old] while the anchor and the hand count stay.
static func grip_for(old: GSViewGrip, anchor: Node3D, grip: Vector3, fore: Vector3, pose: StringName) -> GSViewGrip:
	var one := pose in ONE_HAND
	var made := old
	if made == null or made.anchor != anchor or made.is_two_hand() == one:
		made = GSViewGrip.one_hand(anchor, grip) if one else GSViewGrip.two_hand(anchor, grip, fore)
	made.grip = grip
	if not one:
		made.support = fore
	# Set on every call: a reused grip outlives the weapon it was made for.
	made.kind = POSE_KINDS.get(pose, GSViewHandPoses.RIFLE)
	# A fist centred on zee's grip point swallows a pistol seen from behind: the hands sit lower, under the slide. The support point is never ahead
	# of or above them (a fore point along the bore lays the left forearm over the gun); it still follows a reload down to the magazine.
	if made.kind == GSViewHandPoses.PISTOL:
		made.grip.y -= PISTOL_DROP
		if not one:
			made.support = Vector3(fore.x, minf(fore.y, made.grip.y - PISTOL_SUPPORT_DROP), maxf(fore.z, grip.z))
	return made


## Gives [param rig] the family's first-person arms ([constant TUNING]). Call before [method GSPlayerViewArms.build].
static func tune(rig: GSPlayerViewArms) -> void:
	for key in TUNING:
		rig.set(key, TUNING[key])


## Tells [param model] the drawn size of [param rig]'s arms and places its gun as the family does, for the aim fraction [param aim] and the reported
## [param pose]. Call each frame after [signal hands_reached] has said the pose. The gun stays at its authored depth (`hands_depth_comp` 0: given back
## in full it sat 1.5 m out, small behind the arms).
static func size_model(rig: GSPlayerViewArms, model: Node, aim: float = 0.0, pose: StringName = &"") -> void:
	if model == null or not &"hands_scale" in model:
		return
	var setback := REAL_HAND_SETBACK if rig.real_hands else 0.0
	var t := clampf(aim, 0.0, 1.0)
	model.set(&"hands_scale", rig.held_scale)
	model.set(&"hands_min_distance", lerpf(GRIP_MIN_DISTANCE, AIMED_SIDEARM_MIN_DISTANCE if pose == &"pistol" else 0.0, t) + setback)
	if &"hands_min_depth" in model:
		model.set(&"hands_min_depth", lerpf(HAND_MIN_DEPTH, AIMED_HAND_MIN_DEPTH, t) + setback)
	if &"hands_depth_comp" in model:
		model.set(&"hands_depth_comp", 0.0)


## Builds the arms of [param look] at [param height] and takes the hands from [param p_view_model].
## Turns the view model's own arms off. Call once, after this node is in the tree.
func attach(p_camera: Camera3D, p_view_model: Node3D, look: GSHumanoidLook, height: float) -> void:
	camera = p_camera
	view_model = p_view_model
	top_level = true
	visible = false
	arms = GSPlayerViewArms.new()
	arms.name = "ViewArms"
	arms.hide_until_fitted = true
	add_child(arms)
	arms.build(look, height)
	if view_model != null and view_model.has_signal(&"hands_reached"):
		view_model.connect(&"hands_reached", _on_hands_reached)
	fit_view_model(view_model, arms.held_scale)
	_view_arms_off()


## Asks [param model] for its grip in a hands frame sized to arms drawn at [param arms_scale] of life size (`hands_scale` and `hands_min_distance`, zee's and fc-weapons'). Its weapon is drawn
## metres away and several times its size: a life-size arm reaching it draws a doll's hand at the end of a huge sleeve, and life size told while the arms are drawn at
## [constant GSPlayerViewArms.HELD_SCALE] leaves the forearms short of the hands at the screen's edge. Leaves a size or distance a game already set.
static func fit_view_model(model: Node, arms_scale: float = GSPlayerViewArms.HELD_SCALE) -> void:
	if model == null:
		return
	if &"hands_scale" in model and is_equal_approx(float(model.get(&"hands_scale")), 1.0) and arms_scale > 0.0:
		model.set(&"hands_scale", arms_scale)
	if &"hands_min_distance" in model and float(model.get(&"hands_min_distance")) <= 0.0:
		# A life-size distance: arms drawn smaller fill the same view from that much nearer.
		model.set(&"hands_min_distance", GRIP_MIN_DISTANCE * (arms_scale if arms_scale > 0.0 else 1.0))


## How many times further off than [param anchor] the weapon is drawn, for [member GSPlayerViewArms.draw_depth]: a zee view model's hands frame is
## its drawn gun (the sibling "Animated") shrunk about the eye, so arms on it drew over all of the gun and hid a pistol. 1 for any other anchor.
static func drawn_depth(anchor: Node3D) -> float:
	if anchor == null or anchor.name != &"HandsFrame" or not anchor.is_inside_tree():
		return 1.0
	var animated := anchor.get_parent().get_node_or_null(^"Animated") as Node3D
	if animated == null:
		return 1.0
	var s := animated.global_basis.y.length() / maxf(anchor.global_basis.y.length(), 0.000001)
	return s if is_finite(s) and s >= 1.0 else 1.0


## Follows the camera and draws the arms on the last grip while [param wanted] (and the view model is drawn).
## [param speed] is the body's ground speed, for the arms' sway.
func present(wanted: bool, speed: float, delta: float) -> void:
	if arms == null or camera == null or not is_instance_valid(camera):
		return
	_view_arms_off()
	var drawn := view_model != null and is_instance_valid(view_model) and view_model.is_visible_in_tree()
	if not drawn:
		_grip = null
	var on := wanted and _grip != null
	global_position = camera.global_position
	global_rotation = Vector3(camera.global_rotation.x, camera.global_rotation.y, 0.0)
	visible = on
	arms.set_held(_grip if on else null)
	arms.draw_depth = drawn_depth(_grip.anchor) if on else 1.0
	arms.tick(speed, delta)


func _on_hands_reached(anchor: Node3D, grip: Vector3, fore: Vector3, pose: StringName) -> void:
	_grip = grip_for(_grip, anchor, grip, fore, pose)


func _view_arms_off() -> void:
	# Read before write: present calls this every frame, and the view model's setter runs on every write.
	if view_model != null and is_instance_valid(view_model) and &"show_arms" in view_model and view_model.get(&"show_arms") != false:
		view_model.set(&"show_arms", false)
