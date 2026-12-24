extends Node3D

## [GSPlayerViewArms]'s constants, settings and state, split out to keep each file small.

## Bones shrunk to nothing; the arms hang off the chest, so they stay.
const HIDDEN_BONES: Array[String] = ["Head", "Neck", "UpperLeg.L", "UpperLeg.R"]
## The pack is part of the one skinned mesh, bound to the hips: its vertices are the hip-bound ones this far behind the body.
const PACK_BONE := "Hips"
## Bones whose own triangles are the trunk, dropped from the first-person mesh (the arms hang from the shoulders).
const TRUNK_BONES: Array[StringName] = [&"Torso", &"Abdomen", &"Hips"]
const PACK_BEHIND := -0.3
## The finger roots, all at the wrist: scaling them shrinks the hand about the wrist, so the forearm and the reach are untouched.
const FINGER_ROOTS: Array[String] = ["Pinky1", "Middle1", "Index1", "Thumb1"]
## The support arm, dropped from the mesh drawn while a weapon is held one-handed (a second copy of the mesh, swapped in:
## shrinking the bones instead pulled the sleeve into a flap at the screen's edge).
const LEFT_ARM_BONES: Array[String] = ["Shoulder.L"]
## A vertex carrying more than this weight on a dropped bone takes its triangles with it.
const TOUCH_WEIGHT := 0.01

## Extension point: `func(look: GSHumanoidLook, height: float) -> Node3D`. The node it returns is parented here and
## drawn as is, in place of the person; if it has `set_motion` and `animate` (a [GSHumanoidFigure]) they are driven.
## Fraction of the arm the lean aims to need, so the slide to reach never trims a hand the lean just brought in.
const LEAN_SLACK := 0.97
## How fast the drawn forearm scale follows a new [member forearm_scale], per second.
const FORE_RATE := 2.0
## How fast the drawn lean shrinks to the lean a grip needs, metres per second: a swap from a two-hand grip (the support
## hand far out) to a one-hand one moved the shoulder 0.27 m in one frame and the elbow with it, the hand still. A lean
## that has to grow is taken at once (a hand short of its grip is worse than a step).
const LEAN_RATE := 1.2
## Elbow turns tried about the shoulder-to-hand line (degrees) to take an arm out of the weapon's box, and how much
## of the forearm next to the hand may stay inside it (the hand is on the gun).
## The scan itself is [GSViewArmsClear], native when GameSpice Sim's "arms" module is loaded.
const CLEAR_ANGLES: Array[float] = GSViewArmsClear.ANGLES
const CLEAR_HAND_FREE := GSViewArmsClear.HAND_FREE

var arms_factory: Callable = Callable()
## Extension point: `func(bone: StringName, rest_position: Vector3) -> bool`, true for a vertex that is carried gear
## (a backpack) and must not show; triangles touching one are dropped. The default is the stock kit's pack.
var hide_vertex_fn: Callable = Callable()
## Where the camera sits relative to the crawling figure's head bone, in the figure's own frame (the clip lies the
## person along Z; the eye is measured from the posed head, not assumed, so a game's own figure fits too).
var eye_from_head: Vector3 = Vector3(0.0, 0.3, -0.4)
## The look drawn: [member own_look], or the server's [method set_look_override] while one is set.
var look: GSHumanoidLook = null
## The look [method build] was given: the player's own avatar, so each player's arms are their own.
var own_look: GSHumanoidLook = null
## The arms' close-up material ([GSViewArmsMaterial]: skin and cloth detail). Off: the crowd's flat palette.
var detailed: bool = true
## Vertical field of view the arms draw at in first person (the `viewmodel_fov` lens, [GSViewLens]); 0 is the camera's
## own. Needs [member detailed]. Only for arms whose held model is not lensed itself: a lensed weapon is scaled twice.
var hands_fov: float = 0.0:
	set(value):
		if not is_finite(value) or value < 0.0 or value >= 179.0:
			push_error("GSPlayerViewArms.hands_fov must be 0 (off) or under 179 degrees, got %s" % value)
			return
		hands_fov = value
## The lens scale at which the arms draw life size: [method GSViewLens.lens_scale] of the game's default camera and
## default [member hands_fov]. The arms draw at lens_scale(camera, hands_fov) over it, so the defaults change nothing.
var lens_neutral: float = 1.0:
	set(value):
		if not is_finite(value) or value <= 0.0:
			push_error("GSPlayerViewArms.lens_neutral must be above 0, got %s" % value)
			return
		lens_neutral = value
## Turn the elbows so the arms do not pass through the weapon ([member GSViewGrip.bounds]); its radius in metres.
var keep_arms_clear: bool = true
var arm_radius: float = 0.03
## How deep each arm (firing, support) sat inside the weapon's box after the last solve, metres; 0 is clear.
var arm_depth_right: float = 0.0
var arm_depth_left: float = 0.0
## Run the elbow clearance scan in GameSpice Sim's native [code]GSSimViewArms[/code] when it is loaded (bit-identical to
## [GSViewArmsClear]); false keeps the script (the A/B baseline). Read once, on the first scan.
var native_clear: bool = true
## Run the lean, the stretch, each arm's reach, the held trunk and the swap ease in GameSpice Sim's native [code]GSSimViewArms[/code] when it is
## loaded (bit-identical to the script); false keeps the script, and so does a subclass that overrides one of [code]HOOKS[/code]. Read once, on the first held tick.
var native_reach: bool = true
var height: float = 1.8
var shown: bool = false
## Where the camera sits from the head bone when holding a weapon (upright figure, forward is -Z). A little behind it:
## further forward a near grip (a pump gun's) folds the elbow up beside the eye and the forearm fans across the view.
var held_eye_from_head: Vector3 = Vector3(0.0, 0.18, 0.06)
## Elbow directions in the arms' frame (right arm; the left is mirrored): out, down, a little back.
## Where the idle hand rests, from the arms node, out of the view, when the weapon is held with one hand.
const LEFT_REST := Vector3(-0.25, 0.9, 0.1)
var elbow_pole: Vector3 = Vector3(1.0, -1.2, 0.5)
## The support (left) elbow's direction in the same frame, as the left arm sees it; zero mirrors [member elbow_pole].
## Mirrored, the support elbow went out to the left and its forearm and sleeve crossed the view toward a handguard.
var support_elbow_pole: Vector3 = Vector3.ZERO
## The support forearm's girth on a two-hand grip, its length kept: it runs from the view's corner to the fore-end, near
## the eye, and at full girth its sleeve filled a quarter of the view (the sniper's). 1 draws it as built.
var support_forearm_girth: float = 1.0
## The held arms' size and how much wider apart the shoulders sit: slimmer arms leave the weapon visible.
const HELD_SCALE := 0.75
var held_scale: float = HELD_SCALE
var held_spread: float = 1.25
## Draw the support forearm and hand as the firing ones mirrored, so one-sided forearm gear never crosses the view. Off by default: on the stock bodies the mirrored forearm's seam draws as jagged shreds along the sleeve.
var mirror_support_forearm: bool = false
## The forearms' girth at the wrist against the elbow's (built into the mesh, once per body mesh; read by [method build]):
## the kit's forearm is a straight tube, and with the sleeve to the glove it read as a flat pipe ending in a mitten (judged
## zz_m4). 1 draws it as built.
var forearm_taper: float = 1.0
## The arms' girth against the kit's (upper arm and forearm, length kept; built into the mesh once per body mesh; read by [method build]): a game that draws the held arms small and stretches them to a weapon at arm's length
## sees thin poles from the bottom edge at 1. 1 draws them as built.
var arm_girth: float = 1.0
## Fit the sleeves to the real hands (with [member real_hands]; built into the mesh, read by [method build]): the kit's forearm is about three times a life wrist's girth,
## so a life-size glove reads as a dark stub on the end of a pipe. [member forearm_taper] and [member arm_girth] then scale the fitted arm.
var sleeve_fit: bool = true
## How many times the arms' triangles are split and rounded (each level is four times the triangles, built once per
## body mesh): the kit's octagonal sleeves read as a staircase that close to the eye (FC judge D4). 0 draws them as built.
var sleeve_smooth_levels: int = 1
## Show the idle left arm in a one-hand grip. Off: it has no hand in view, only its sleeve at the screen edge.
var show_idle_left_arm: bool = false
## A sprint with one hand on the weapon (0 to 1, the host sets it each frame): the free arm pumps into view as a
## fist at [member run_left] (from this node), swinging by [member run_left_pump] against the stride, [member run_phase] (0 to 1).
var run: float = 0.0
var run_phase: float = 0.0
var run_left: Vector3 = Vector3(-0.2, -0.3, -0.32)
var run_left_pump: Vector3 = Vector3(0.0, 0.07, -0.1)
## How far below the view the pumping fist starts as [member run] eases in, so it rises into view, not pops.
const RUN_LEFT_DROP := Vector3(0.0, -0.3, 0.1)
## The hand's size with a weapon (1 is the kit's own mitts).
var hand_scale: float = 0.5
## The forearm's size with a weapon (1 is the kit's own); the hand keeps [member hand_scale]. A short grip close to the eye wants a slimmer, shorter forearm.
var forearm_scale: float = 1.0
## Where the wrist sits from the grip point, in the arms' frame (x out to the hand's side, y up, -z forward): just off
## the gun's centreline, so the hand wraps the grip's side instead of covering the sights or hanging below the grip.
var palm_offset: Vector3 = Vector3(0.015, -0.01, 0.02)
## How far the shoulders may lean toward a firing-hand target out of the arm's reach, metres; past it the hand stays short.
var max_lean: float = 0.4
## How far in front of the eye (metres, along the view) a lean may carry the shoulders. Past it the upper arms are seen from the front and the shoulder's open end, where the hidden trunk was,
## reads as a torn sleeve stump. What the lean may not cover, the support hand slides and the arm stretches. Below 0: no limit.
var lean_shoulder_ahead: float = 0.0
## Draw [GSViewHand]s, five jointed fingers closed on the weapon with a [GSViewHandPoses] grip, in place of the
## kit's mitts while a weapon is held (false: the mitts and [member palm_offset], as before). Read by [method build].
var real_hands: bool = true
## Draw the stock body's bare forearms as the shirt's sleeve, down to the glove (cloth weave in [member sleeve_colour]).
## A soldier's arms in first person: the kit's short sleeve leaves a flat bare forearm across the view. A registered body's painted
## arm skin is drawn as the sleeve too (gs_view_arms_team_material.gd). Read by [method build].
var long_sleeves: bool = false
## The long sleeves' colour (the look's top on the arms, cuffs and trim); alpha 0 keeps the look's own top. Dark by default:
## a stock look's top is a random bright colour, and it drew a bright tube across the view (judged zz_m4). Read by [method build].
var sleeve_colour: Color = Color("2b2f2a")
## The gloves' colour, real hands included; alpha 0 keeps [method GSViewArmsMaterial.glove_colour] of the look. Coyote tan by
## default, so it stands off the weapon: the dark olive glove vanished into a black rifle (judged zz_m4). Read by [method build].
var glove_colour: Color = Color(0.62, 0.52, 0.36)
## The look the arms are drawn in: [member look] with [member sleeve_colour] as its top while [member long_sleeves] is on.
var drawn_look: GSHumanoidLook = null
## The grips the real hands close into, by [member GSViewGrip.kind] ([method GSViewHandPoses.table]; edit or add kinds).
var hand_poses: Dictionary = GSViewHandPoses.table()
## The real hands' size against life size on the held arms (it follows [member held_scale] and [member hand_scale]
## over the kit's 0.5, so a game's per-weapon hand size still applies).
var hand_size: float = 1.0
## How far a knife hand has gone from its fist toward the throw's pinch ([constant GSViewHandPoses.KNIFE_THROW]),
## 0 to 1; the host sets it each frame from the throw's wind-back.
var throw_grip: float = 0.0
## How far the support hand has gone from its fore-end grip toward the throw's pinch, 0 to 1: a bolt handle is
## taken between finger and thumb. The host sets it each frame from the cycle.
var cycle_grip: float = 0.0
## How far the FIRING hand is out working a turn-bolt's handle, 0 to 1; it is drawn smaller as the support hand is, so it stays a hand on the knob.
var bolt_grip: float = 0.0
## How fast the fingers close into a new grip, per second; 0 closes them at once.
var finger_rate: float = 14.0
## Seconds the arms ease from their last pose after a cut: a new grip (weapon swap) or the free arm folding away or back. The next weapon's solve is a different arm, and drawn at once the elbow jumps in one frame.
## 0 (the default) cuts at once, as a grip that must be on its weapon the next frame needs; a game whose swap animation draws the arms through the change sets about 0.15.
var swap_ease: float = 0.0
## Move the shoulder joint out toward a hand target the lean left out of the arm's reach (a long forend), so the hand
## lands on it instead of short; false leaves the hand short (the old slide toward the firing hand still applies).
var extend_reach: bool = true
## The most [member extend_reach] moves a shoulder, in the figure's own metres, for the kit's arm; 0 is no limit. A shorter
## arm (a registered body's) gets it scaled up by the kit's upper arm over its own: the grips sit where the kit's hands reach.
var reach_extend_max: float = 0.3
## The most [member extend_reach] lengthens a forearm whose finger roots are shrunk away (the real hands), as a factor of
## its length; the rest goes on the upper arm. Those roots draw the wrist's skin to one point, which a long forearm pulls
## apart (a marksman rifle's support wrist, at twice its length, was torn); 0 is no limit.
var reach_forearm_max: float = 1.3
## Metres between the hand and its target after the last solve (firing hand, support hand); 0 when that hand is unused.
var hand_gap_right: float = 0.0
var hand_gap_left: float = 0.0
## The nearest a wrist target may come to the eye, metres along the view's forward: a hand the gun brings closer (a
## reload pulled to the chest, a gun pushed back by a wall) slides out along the forward to it, so its fingers stay past
## the camera's near plane. 0 is off (the old seat); a negative or non-finite value is refused with an error.
var hand_min_depth: float = 0.0:
	set(value):
		if value < 0.0 or not is_finite(value):
			push_error("GSPlayerViewArms.hand_min_depth must be 0 or more, got %s" % value)
			return
		hand_min_depth = value
## The most times larger than a life-size hand at a bent arm's grip ([constant HAND_LIFE_DEPTH] out) a real hand may look: its size over its distance from the eye. A grip near the eye fills the screen with one glove;
## over this the hand is drawn smaller and one error is logged. 0 is off; a negative or non-finite value is refused.
var hand_max_life: float = 2.0:
	set(value):
		if value < 0.0 or not is_finite(value):
			push_error("GSPlayerViewArms.hand_max_life must be 0 or more, got %s" % value)
			return
		hand_max_life = value
## How many times further off than the arms the held weapon is drawn: a game drawing its gun beyond life size, brought to life size about the eye for the arms (a hands frame), sets it,
## and the arms' close-up material ([GSViewArmsMaterial]) writes depth as if grown by it about the eye. Pixels stay put, but the depth test sees the arms where the gun is:
## fingers wrap behind a grip and the gun covers the forearm, not the arm drawing over it. 1 is off; below 1 or non-finite is refused with an error.
var draw_depth: float = 1.0:
	set(value):
		if value < 1.0 or not is_finite(value):
			push_error("GSPlayerViewArms.draw_depth must be 1 or more, got %s" % value)
			return
		draw_depth = value
## Draws the grip sockets, hand targets and arm bone axes over the view ([GSViewArmsPoseDebug]).
var debug_pose: bool = false:
	set(value):
		debug_pose = value
		if not value and _pose_debug != null:
			_pose_debug.queue_free()
			_pose_debug = null
var _pose_debug: GSViewArmsPoseDebug = null
## Idle breathing and walk bob, metres: [method sway] is what the host adds to its weapon mount.
var breath_amplitude: float = 0.003
var bob_amplitude: float = 0.012

var _arms: Node3D = null
## The stage [method GSPlayerViewArms.build_step] runs next; [constant _BUILD_DONE] when no build is pending.
var _build_stage := 0
const _BUILD_DONE := 0
const _BUILD_FIGURE := 1
const _BUILD_DRESS := 2
const _BUILD_HANDS := 3
const _BUILD_FINISH := 4
## Before the figure: the shared clip set built off the frame ([method GSHumanoidAssets.prepare_libraries]); the figure
## otherwise builds it whole inside its own stage, 280 ms the first time.
const _BUILD_CLIPS := 5
var _clips_asked := false
var _bones: Array[int] = []
var _fingers: Array[int] = []
## Where this body's palm begins, rest |x| (past the wrist, [constant PALM_AT] of elbow to finger roots); 0 when the rig
## has no forearm and fingers. The palm is weighted to the forearm, so no bone scale folds it: the material leaves it
## undrawn under real hands (`palm_from`), or it stayed a kit fist around them.
var _palm_x: float = 0.0
## How far from the elbow toward the finger roots the palm starts, on a rig whose finger roots sit at the knuckles (a rig
## rooting them all at the wrist, the kit, cuts at the root itself: GSPlayerViewArmsMesh._palm_from).
const PALM_AT := 0.53
## Keeps the arms undrawn from a change of mode until they are fitted and have been posed for [constant FIT_TICKS] ticks
## (a refit seats the head bone where the clip's first frames are still settling, so the arms swing into place). Off by default:
## a host that drives `arms().visible` itself leaves it off.
var hide_until_fitted: bool = false
const FIT_TICKS := 3
var _fitted := false
var _ticks := 0
var _head: int = -1
var _downed := false
var _grip: GSViewGrip = null
var _phase := 0.0
var _sway := Vector3.ZERO
var _base := Vector3.ZERO
var _right: Array[int] = []
var _left: Array[int] = []
var _override: GSHumanoidLook = null
var _detail_on := false
## [method _grip_hands] read once per tick ([member _hands_tick] while one runs).
var _hands_tick := false
var _hands_for: GSViewGrip = null
var _hands_memo: Array = []
## Each hand's frame ([method _hand_frame]) as the wrist targets found it, per hand, for the seating that follows: the pose, forward and up it was framed from, the result and the tick (-1: none).
var _frame_pose: Array[Dictionary] = [{}, {}]
var _frame_fwd := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _frame_up := PackedVector3Array([Vector3.ZERO, Vector3.ZERO])
var _frame_basis: Array[Basis] = [Basis.IDENTITY, Basis.IDENTITY]
var _frame_tick := PackedInt32Array([-1, -1])


## [method GSViewHandPoses.frame] for hand [param slot], read once for the wrist targets and again for the seating in one tick.
# native-twin: GSSimViewArms.aim_hands
func _hand_frame(slot: int, pose: Dictionary, forward: Vector3, up: Vector3) -> Basis: # perf-lint: allow untyped_array a hand pose row
	if _hands_tick and _frame_tick[slot] == _ticks and is_same(_frame_pose[slot], pose) and forward == _frame_fwd[slot] and up == _frame_up[slot]:
		return _frame_basis[slot]
	var framed := GSViewHandPoses.frame(pose, forward, up)
	if _hands_tick:
		_frame_pose[slot] = pose
		_frame_fwd[slot] = forward
		_frame_up[slot] = up
		_frame_basis[slot] = framed
		_frame_tick[slot] = _ticks
	else:
		_frame_tick[slot] = -1
	return framed


## Reused per tick so the arms allocate nothing for their hands: the [firing, support] pair of
## [method _grip_hands_now], the two wrist targets, and the mirrored fist with the pose it was built from.
var _hands_pair: Array[Dictionary] = [{}, {}]
var _wrists: Array[Vector3] = [Vector3.INF, Vector3.INF]
var _mirror_from: Dictionary = {}  # perf-lint: allow untyped_array a hand pose row
var _mirror_out: Dictionary = {}  # perf-lint: allow untyped_array a hand pose row
## Bone indices of the arm scale pass, looked up once per skeleton (find_bone by name is a string search per call).
var _arm_skeleton: Skeleton3D = null
var _arm_left: Array[int] = []
var _arm_upper_r := -1
var _arm_lower_r := -1
## Last values written to the draw-depth instance uniforms, so an unchanged set is not re-sent.
var _depth_sent := Vector4(NAN, 0.0, 0.0, 0.0)
var _lens_sent := 1.0
var _depth_meshes: Array[GeometryInstance3D] = []
var _turn_right := 0.0
var _turn_left := 0.0
## GameSpice Sim's GSSimViewArms, made on the first scan when [member native_clear] and the class exists; reached by name
## (never typed) so this addon loads without the extension. [member _native_tried] keeps it to one probe.
var _native: Object = null
var _native_tried := false
## The GSSimViewArms [method _native_arms] makes on the first held tick; null runs the script. The packed arguments are made once and refilled,
## so a reach makes no arrays of its own. [member _poser] is the same object when the library also leans, stretches, holds the trunk and eases a swap.
var _reacher: Object = null
var _reacher_tried := false
var _poser: Object = null
var _no_bones := PackedInt32Array()
## The same object when it also takes the whole reach in one call; that call's arguments, refilled each tick, whether the last one
## left a bone stretched (it puts them back itself), and the left target it reached.
var _pass: Object = null
var _pass_bones := PackedInt32Array()
var _pass_points := PackedVector3Array()
var _pass_numbers := PackedFloat64Array()
var _pass_moved := false
var _pass_left := Vector3.ZERO
## The same object when it also aims the wrists and seats the hands; those calls' arguments, refilled each tick, and the free left's
## target the last aim gave (INF: the script's).
var _hander: Object = null
var _hand_points := PackedVector3Array()
var _hand_numbers := PackedFloat64Array()
var _seat_points := PackedVector3Array()
var _seat_numbers := PackedFloat64Array()
var _free_left := Vector3.INF
## [member max_lean], [member lean_shoulder_ahead]; and the shoulder's limit (negative: none), the stretch's (0: none), [member reach_forearm_max].
var _lean_limits := PackedFloat64Array([0.0, 0.0])
var _stretch_limits := PackedFloat64Array([0.0, 0.0, 0.0])
## The wrists the native swap ease was given (firing, support); -2 before it was given any.
var _swap_wrists := Vector2i(-2, -2)
var _reach_bones_right := PackedInt32Array()
var _reach_bones_left := PackedInt32Array()
## target, slide end, pole, down, up; and turn, last pole, swing speed: refilled each arm.
var _reach_vecs := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var _reach_state := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0])
## The frame's skeleton transform, its inverse, the weapon's grown box and skeleton-to-anchor transform, set once a reach by [method _reach_native_frame].
var _reach_skel := Transform3D.IDENTITY
var _reach_to_skel := Transform3D.IDENTITY
var _reach_box := AABB()
var _reach_to_anchor := Transform3D.IDENTITY
## The forearm scale drawn, eased toward [member forearm_scale] (or 1 without a weapon) at [constant FORE_RATE].
var _fore := 1.0
## The lean drawn, eased toward the one the grip needs at [constant LEAN_RATE]; [member _delta] is this tick's step.
var _leaned := Vector3.ZERO
var _delta := 1.0 / 60.0
## A hand is over [member hand_max_life] now: logged once on the way over, again only after it is back under.
var _hand_too_big := false
## How many life sizes the largest hand over [member hand_max_life] would have looked this frame (for the error).
var _hand_life := 0.0
var _was_holding := false
## The real hands, firing (right) then support (left); empty with [member real_hands] off or a factory's arms.
var _hands: Array[GSViewHand] = []
## Each arm's shoulder (the upper arm's parent) in skeleton space, walked once a reach by [method _arm_frame]: nothing the
## reach or the hands move sits above the upper arm, so every arm pose that tick continues from it ([method _arm_pose]).
## [member _arm_tick] is the tick it was walked on, -1 outside a reach.
var _arm_tick := -1
var _above_right := -1
var _above_left := -1
var _above_right_pose := Transform3D.IDENTITY
var _above_left_pose := Transform3D.IDENTITY
var _eye_on := false
var _eye_inverse := Transform3D.IDENTITY
var _eye_lens := 1.0
var _eye_edge := 0.0
## Upper-arm bones [method _extend] moved this tick, put back to their rest the next.
var _extended: Array[int] = []
## The kit's upper arm over this figure's, at least 1: what [member reach_extend_max] is scaled by.
var _extend_scale: float = 1.0
## How far along the arm from the shoulder joint its open cut end is, rest metres ([method _cut_region]).
var _cut_past_shoulder: float = 0.115
## How far each shoulder was moved out last tick (firing, support), figure metres.
var reach_extended_right: float = 0.0
var reach_extended_left: float = 0.0
## The figure's mesh with both arms and with the support arm dropped ([constant LEFT_ARM_BONES]).
var _two_arm_mesh: Mesh = null
var _one_arm_mesh: Mesh = null


## The scale the arms' view-space X and Y are drawn at now; 1 with no [member hands_fov], camera or detail material.
func lens() -> float:
	if hands_fov <= 0.0 or not _detail_on or not is_inside_tree():
		return 1.0
	var camera := get_viewport().get_camera_3d()
	return GSViewLens.lens_scale(camera.fov, hands_fov) / lens_neutral if camera != null else 1.0


## The most a shoulder moves out now: [member reach_extend_max] scaled for this figure's arm (0: no limit).
func extend_limit() -> float:
	return reach_extend_max * _extend_scale


## The kit's upper arm (gs_view_arms_cap.gd's KIT_UPPER_ARM) over [param bones]' own at rest, at least 1.
static func _arm_scale(skeleton: Skeleton3D, bones: Array[int]) -> float:
	if bones.size() < 2 or bones[0] < 0 or bones[1] < 0:
		return 1.0
	var upper := skeleton.get_bone_rest(bones[1]).origin.length()
	return maxf(1.0, preload("gs_view_arms_cap.gd").KIT_UPPER_ARM / upper) if upper > 0.05 else 1.0


## A bent arm's grip distance from the eye (metres, life size): a hand there is the life size [member hand_max_life] counts in.
const HAND_LIFE_DEPTH := 0.4


## The largest world size a hand at [param at] may be drawn: [member hand_max_life] life-size hands at
## [constant HAND_LIFE_DEPTH], shrunk with distance (INF when off), not depth: a sprinting fist low beside the eye is out of view.
# native-twin: GSSimViewArms.seat_hands
func _most_hand_size(at: Vector3) -> float:
	if hand_max_life <= 0.0:
		return INF
	var off := maxf((global_transform.affine_inverse() * at).length(), 0.001)
	return hand_max_life * off / HAND_LIFE_DEPTH * global_transform.basis.get_scale().y


## The one hand-size rule (API 88): the real hands' size against life size, the held arms' [member held_scale] by
## [member hand_size] and a game's per-weapon [member hand_scale] over the mitts' 0.5. A game reads it here instead of
## writing the product out again (FC's swap suite had its own copy).
func hand_life_size() -> float:
	return held_scale * hand_size * hand_scale / 0.5
