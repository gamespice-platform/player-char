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
var _held_native := GSSimViewArms.new()

## [signal hands_reached]'s pose names to the hands' kinds: without it every weapon was held as a rifle, and a pistol vanished behind two rifle hands.
const POSE_KINDS: Dictionary[StringName, StringName] = {&"rifle": GSViewHandPoses.RIFLE, &"pistol": GSViewHandPoses.PISTOL, &"heavy": GSViewHandPoses.LAUNCHER,
	&"melee": GSViewHandPoses.KNIFE, &"thrown": GSViewHandPoses.GRENADE, &"fists": GSViewHandPoses.FISTS}


## The grip [param old] becomes when a view model reports its hands: one hand for [constant ONE_HAND] poses,
## two otherwise. Reuses [param old] while the anchor and the hand count stay.
static func grip_for(old: GSViewGrip, anchor: Node3D, grip: Vector3, fore: Vector3, pose: StringName) -> GSViewGrip:
	return GSSimViewArms.held_grip(old, anchor, grip, fore, pose)


## Gives [param rig] the family's first-person arms ([constant TUNING]). Call before [method GSPlayerViewArms.build].
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func tune(rig: GSPlayerViewArms) -> void:
	for key in TUNING:
		rig.set(key, TUNING[key])


## Tells [param model] the drawn size of [param rig]'s arms and places its gun as the family does, for the aim fraction [param aim] and the reported
## [param pose]. Call each frame after [signal hands_reached] has said the pose. The gun stays at its authored depth (`hands_depth_comp` 0: given back
## in full it sat 1.5 m out, small behind the arms).
static func size_model(rig: GSPlayerViewArms, model: Node, aim: float = 0.0, pose: StringName = &"") -> void:
	GSSimViewArms.held_size(rig, model, aim, pose)


## Builds the arms of [param look] at [param height] and takes the hands from [param p_view_model].
## Turns the view model's own arms off. Call once, after this node is in the tree.
func attach(p_camera: Camera3D, p_view_model: Node3D, look: GSHumanoidLook, height: float) -> void:
	_held_native.held_attach(self, p_camera, p_view_model, look, height)


## Asks [param model] for its grip in a hands frame sized to arms drawn at [param arms_scale] of life size (`hands_scale` and `hands_min_distance`, zee's and fc-weapons'). Its weapon is drawn
## metres away and several times its size: a life-size arm reaching it draws a doll's hand at the end of a huge sleeve, and life size told while the arms are drawn at
## [constant GSPlayerViewArms.HELD_SCALE] leaves the forearms short of the hands at the screen's edge. Leaves a size or distance a game already set.
static func fit_view_model(model: Node, arms_scale: float = GSPlayerViewArms.HELD_SCALE) -> void:
	GSSimViewArms.held_fit(model, arms_scale)


## How many times further off than [param anchor] the weapon is drawn, for [member GSPlayerViewArms.draw_depth]: a zee view model's hands frame is
## its drawn gun (the sibling "Animated") shrunk about the eye, so arms on it drew over all of the gun and hid a pistol. 1 for any other anchor.
static func drawn_depth(anchor: Node3D) -> float:
	return GSSimViewArms.held_depth(anchor)


## Follows the camera and draws the arms on the last grip while [param wanted] (and the view model is drawn).
## [param speed] is the body's ground speed, for the arms' sway.
func present(wanted: bool, speed: float, delta: float) -> void:
	GSSimViewArms.held_present(self, wanted, speed, delta)
