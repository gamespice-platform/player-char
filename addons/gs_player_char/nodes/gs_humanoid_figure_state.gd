extends "gs_humanoid_figure_tuning.gd"

## [GSHumanoidFigure]'s constants and state, split out to keep each file small.

const CHANNEL := "player.humanoid"

## How long an overlay blends in and out, in seconds.
const BLEND_IN := 0.08
const BLEND_OUT := 0.14

## Most any upper-body bone may turn between two drawn frames 1/15 s apart in a swing, in degrees: under the filmstrip's
## bone_pop gate (90, GSClipMetrics), so a one-shot overlay's bone is held to it instead of popping.
const SWING_POP_DEG := 84.0
const SWING_POP_SPAN := 1.0 / 15.0

## A held pose or an emote eases in slower than a swing.
const ACTION_BLEND_IN := 0.25
const ACTION_BLEND_OUT := 0.3

## How far a swimmer is laid forward about the hips, in radians: the swim clip is drawn upright.
const SWIM_LEAN := 1.4

## Seconds to fall into and rise out of a slide.
const SLIDE_BLEND := 0.2

## Seconds the drawn crouch amount takes to go from standing to crouched or back ([member crouch_amount]), and the blend into or out of a crouched clip.
const CROUCH_BLEND := 0.25

## The share of the class's [member GSHumanoidCarry.crouch_lift] the sprint clip takes: it leans the chest forward
## too, and a long gun at the ready followed it to 12 degrees down (FC's run at 5.7 m/s plays it without the sprint stance).
const SPRINT_FOLD := 0.4
## The slide clip leans the chest back: a fold the other way, so the lift lowers a long gun the 9 degrees the chest
## raised it (at none the Rail Rifle still rode 0.2 m over the shoulder, muzzle up, through every slide).
const SLIDE_FOLD := -0.2

## How far back a propped, downed body leans about the hips, in radians.
const PROP_LEAN := 1.2

## The clip a downed pose plays; a game with better clips assigns its own names.
var downed_clips: Dictionary = {&"propped": &"", &"crawl": GSHumanoidClips.CRAWL}:
	set(value):
		downed_clips = value
		_mind_flags = true

## Whether the person is sprinting (from [method set_motion]); the carry eases into it over [constant SPRINT_SECONDS].
var sprinting: bool = false:
	set(value):
		if value != sprinting:
			sprinting = value
			_mind_flags = true

## What the hand holds, which decides the arms: nothing, a gun (gun clips and overlay) or a melee weapon.
enum Hold { NONE, GUN, MELEE }

## The body whose file carries the clip set; the others play it through [method GSHumanoidClips.retarget].
const CLIP_BODY := GSHumanoidAssets.CLIP_BODY
## How far past the clip's pose a flinch turns the upper body (1 is the clip as authored, 0 no flinch clip). The clip
## is only about 5 degrees at 1, which nobody sees across a room.
var flinch_gain := 2.0
var _overlay_gain := 1.0

## "head_top", "crest" and "hat" are all the crown mount, from the head bone ([constant HEAD_BONE]).
const HEAD_MOUNTS: Array[StringName] = [&"head_top", &"crest", &"hat"]

## How far up and down the upper body follows the view, in radians.
const AIM_LIMIT := 1.15

## Seconds to ease the sprint carry in or out.
const SPRINT_SECONDS := 0.2
## Seconds to ease a held gun into the climb carry on a ladder and back out ([member climb_carry]).
const CLIMB_CARRY_SECONDS := 0.3
## Seconds between the wall casts of [method GSHumanoidFigure._gun_at_wall], and the heights (metres on a 1.8 m figure) they leave from.
const WALL_PROBE_SECONDS := 0.12
const WALL_PROBE_HEIGHTS: Array[float] = [1.25, 0.85]
## Yaws (radians, left then right) of the extra chest casts that cover the muzzle riding off the facing.
const WALL_PROBE_SIDE_YAWS: Array[float] = [0.45, -0.45]

## The support arm's bones, and where its elbow points (figure space: left, down, a little back).
const SUPPORT_BONES: Array[String] = ["UpperArm.L", "LowerArm.L", "Middle1.L"]
const SUPPORT_POLE := Vector3(-0.5, -1.0, 0.4)
## Where on the support hand the fore-end sits, as a share of the way from the wrist to the middle knuckle
## ([method GSHumanoidFigureClips._wrap_support]).
const PALM_SEAT := 0.7
## A carry style whose own support point is this near the gun hand (metres) holds a cup grip under it (a sidearm's two
## hands), not a guess at a long gun's fore-end: the hand closes round it with no foregrip handed over. Left open, the
## support hand floated splayed in front of the chest beside the revolver (FC judge, B5a round 2, revolver D3).
const CUP_REACH := 0.15
## The most the support arm lengthens to reach a foregrip (see [method GSHumanoidFigureClips._reach_support]).
const REACH_STRETCH := 1.25

## The look drawn, the height it was built to, and whether the art loaded (or a capsule stands in).
var look: GSHumanoidLook = null
var height: float = 1.8:
	set(value):
		if value != height:
			height = value
			_mind_tune = true
			_lower_tune = true

## How much wider (left to right, and front to back by a third of that, see GSHumanoidFigure.DEPTH_GIRTH) than tall the body is drawn, 1 = the model's own build. Height is fixed by
## [member height], so a game whose hull is wide for its height (Fatal Contact: 0.61 m across on a 1.37 m person) widens the
## person to fill it rather than leaving a thin figure in a fat capsule. Set before [method build].
var girth: float = 1.0

## How much a held weapon is scaled up: the people have chibi hands and a real pistol is lost in a fist.
## Set before the first weapon is held.
var held_scale: float = 1.7
var from_art: bool = false

## The locomotion state and the clip playing, for a suite and [method describe].
var state: StringName = GSPlayerAnimState.IDLE
var clip: StringName = &"":
	set(value):
		if value != clip:
			clip = value
			_mind_flags = true

## What the hand holds; see [enum Hold].
var hold: int = Hold.NONE:
	set(value):
		if value != hold:
			hold = value
			_mind_flags = true

## Down: crawling on the floor, whatever the legs would otherwise do.
var downed: bool = false:
	set(value):
		if value != downed:
			downed = value
			_mind_flags = true

## While [member downed]: true lies propped on the back, weapon out; false crawls (`propped` key, [GSDownedRules]).
var propped: bool = false:
	set(value):
		if value != propped:
			propped = value
			_mind_flags = true

## The overlay playing on the upper body, or empty.
var overlay: StringName = &"":
	set(value):
		if value != overlay:
			overlay = value
			_mind_flags = true

## The avatar action (emote, pose or gesture id) playing, or empty. See [method play_action].
var action: StringName = &"":
	set(value):
		if value != action:
			action = value
			_mind_flags = true

## Where the player looks, up (+) or down (-), in radians; the upper body follows ([method aim]).
var aim_pitch: float = 0.0

## Sitting ([constant GSHumanoidClips.SIT]): set by `seated` in [method set_motion].
var seated: bool = false:
	set(value):
		if value != seated:
			seated = value
			_mind_flags = true

## Seated with the hands on a wheel ([constant GSHumanoidClips.DRIVE]): set by `driving` in [method set_motion]. Needs `seated` too; a figure without the clip just sits.
var driving: bool = false:
	set(value):
		if value != driving:
			driving = value
			_mind_flags = true

## Measures its own movement every frame and animates from that, for a body something else
## carries where no code knows its speed. Off for a player ([method pose]).
var auto_animate: bool = false:
	set(value):
		auto_animate = value
		if _tick_slot >= 0:
			_tick_native.set_always(_tick_slot, value)
		_auto_last = Vector3.INF
		_auto_seen = Vector3.INF
		_auto_pending = 0.0

## Idles, walks and runs as a zombie does: the library's shuffling walk ([constant GSHumanoidClips.ZOMBIE_WALK]), its idle, and the real sprint for a run. Every other state is the person's own. A figure without the real clips ignores it.
var zombie_gait: bool = false:
	set(value):
		if value != zombie_gait:
			zombie_gait = value
			_mind_flags = true

## Seconds over which [member auto_animate]'s measured speed is averaged. The measure already spans the frames between a stepped body's moves (physics ticks, snapshots); this smooths what is left. 0 keeps the raw measure.
var auto_smooth_time: float = 0.0

## The clips whose rate follows the planted foot ([method _matched_rate]), and the fastest they play.
const STRIDE_CLIPS: Array[StringName] = [GSHumanoidClips.WALK, GSHumanoidClips.WALK_GUN, GSHumanoidClips.RUN,
	GSHumanoidClips.RUN_GUN, GSHumanoidClips.CROUCH_WALK, GSHumanoidClips.SPRINT,
	&"left_walk", &"left_walk_gun", &"left_run", &"left_run_gun", &"left_crouch_walk", &"left_sprint",
	&"right_walk", &"right_walk_gun", &"right_run", &"right_run_gun", &"right_crouch_walk", &"right_sprint"]
const STRIDE_MAX_RATE := 2.0
## Most the matched rate runs ahead of the clip's mean pace at the ground speed (a multiple of it); 0 (the default) leaves only [member stride_max_rate]. Lower trades a
## little foot slide where the clip stands a foot still for a swing that does not snap through in a frame or two.
var stride_rate_span: float = 0.0:
	set(value):
		if _rate_ok("stride_rate_span", value):
			stride_rate_span = value
## Most the matched rate plays a stride clip at, a multiple of its own pace; 0 no limit. Starts at [constant STRIDE_MAX_RATE].
var stride_max_rate: float = STRIDE_MAX_RATE:
	set(value):
		if _rate_ok("stride_max_rate", value):
			stride_max_rate = value
## Fastest a leg bone (upper, lower, feet) turns on screen, degrees a second; 0 draws every pose as posed (arms too). Off-pace clips, clip cuts or a foot let go by the floor IK otherwise swing a knee 100 degrees in a frame or two.
## 700 (under 12 degrees a 60 fps frame) holds a knee under the pop threshold. Its cost: the limit drags a fast runner's planted foot (much less at 1300), so a game with fast people and no knee pops sets 1300 on its rig
## before [method build] (the default stays 700 for Fatal Contact's pop-prone people). The arms keep [member arm_turn_rate]. A reshaped run ([GSHumanoidRunStride]) raises it for the legs with its speed. Drawing only ([GSHumanoidTurnLimit]).
var limb_turn_rate: float = 700.0:
	set(value):
		if _rate_ok("limb_turn_rate", value):
			limb_turn_rate = value
## Fastest the arms (upper and lower) turn outside a strike, degrees a second; 0 takes [member limb_turn_rate]. Kept at the old 1300:
## an arm swing and a weapon raise are quicker than a knee and read as late at the legs' rate. Nothing while [member limb_turn_rate] is 0.
var arm_turn_rate: float = 1300.0:
	set(value):
		if _rate_ok("arm_turn_rate", value, "0: as the legs"):
			arm_turn_rate = value
## Fastest the arms turn while a strike plays ([constant STRIKE_CLIPS] as an overlay, or a throw's release), degrees a second; 0 draws them as posed.
## A real knife slash turns the forearm about 1700 degrees a second, so [member limb_turn_rate] would draw every strike slower than a real one;
## 1900 lets it through and still holds a cut into a strike under the 130 degrees in 1/15 s a strike's pop is judged by. Drawing only.
var strike_turn_rate: float = 1900.0:
	set(value):
		if _rate_ok("strike_turn_rate", value, "0: as posed"):
			strike_turn_rate = value
## Solve each arm of the gun carry and support hand from its held-gun pose, so the upper arm's roll holds through a clip change;
## false solves from the clip's pose. Native pose solve only, read by [method GSHumanoidFigure.build].
var hold_arm_roll := true
## Seconds a limb takes to reach its turn rate from rest ([member GSHumanoidTurnLimit.ease]): a bone cut to the rate in one frame is itself a corner, read as a pop where a run's knee reverses at the cap.
## A thirtieth of a second lets a turn speed up by half the cap a 60 fps frame (under the 6 degrees a snap is judged from), so a clip cut starts the limb over two frames;
## slowing down is free, so it never swings past. 0 is the hard cap. Drawing only.
var limb_turn_ease: float = LIMB_TURN_EASE:
	set(value):
		if _rate_ok("limb_turn_ease", value, "0: a hard cap"):
			limb_turn_ease = value
			_turn_limit.ease = value
			_stride_limit.ease = value
const LIMB_TURN_EASE := 1.0 / 30.0
## The overlays that are strikes: their arms turn at [member strike_turn_rate].
const STRIKE_CLIPS: Array[StringName] = [GSHumanoidClips.SLASH, GSHumanoidClips.STAB, GSHumanoidClips.PUNCH]


## Ground speed (metres a second) at or above which a landing plays the walk or run straight away, not the land clip
## ([member GSPlayerAnimState.land_stride_speed]): the land clip stands still, and on a body that lands moving its planted
## feet skated along the floor (prop-hunt's hop at 2.9 m/s, 1.45 m/s). 0 always plays the land clip.
var land_stride_speed: float = LAND_STRIDE_SPEED:
	set(value):
		if _rate_ok("land_stride_speed", value, "0: always land"):
			land_stride_speed = value
			_mind_tune = true
const LAND_STRIDE_SPEED := 1.0
## A stride's foot within this of its rest height (metres) and moving slower than [constant FOOT_HOLD_SETTLE] m/s in the world as the clip draws it is planted;
## a lifted foot eases back onto the clip's over [constant FOOT_HOLD_RELEASE] seconds.
const FOOT_HOLD_HEIGHT := 0.04
const FOOT_HOLD_SETTLE := 1.0
const FOOT_HOLD_RELEASE := 0.12


## The states whose clip is a stride (its rate is matched to the ground), no floor lift, off the floor.
const STRIDE_STATES: Array[StringName] = [GSPlayerAnimState.WALK, GSPlayerAnimState.RUN, GSPlayerAnimState.CROUCH_WALK]
## How fast [member run_flight_floor_m] lowers and raises the body, m/s at 1.8 m.
const RUN_FLIGHT_DROP_MPS := 3.0
## The most [member run_flight_floor_m] lowers a running body, metres at 1.8 m: a little off the glide, never a squat.
const RUN_FLIGHT_DROP_MAX_M := 0.04
const NO_LIFT_STATES: Array[StringName] = [GSPlayerAnimState.SWIM, GSPlayerAnimState.CLIMB, GSPlayerAnimState.DEAD]
const OFF_FLOOR_STATES: Array[StringName] = [GSPlayerAnimState.SWIM, GSPlayerAnimState.CLIMB, GSPlayerAnimState.DEAD,
	GSPlayerAnimState.JUMP, GSPlayerAnimState.FALL]

## The zombie walk's and the sprint's own ground speeds (m/s), for the rate at other speeds.
## The kit WALK and CRAWL clips' own ground speeds (m/s, from tools/crawl_stride): the rate is speed / natural, so the planted foot keeps pace with the body.
const WALK_NATURAL := 1.53
const CRAWL_NATURAL := 0.38
const ZOMBIE_WALK_NATURAL := 1.3
const ZOMBIE_SPRINT_NATURAL := 6.0

## Ground speed from which a runner plays the sprint clip when the game sends no `sprinting` key (0 picks 1.6 times the run speed), and how far below it the run clip returns.
var sprint_speed: float = 0.0:
	set(value):
		if value != sprint_speed:
			sprint_speed = value
			_mind_tune = true
const SPRINT_EXIT := 0.8

## Fastest a 1.8 m runner plays the run clip (scaled by height / 1.8 for other bodies); faster plays the grounded sprint clip, since the run clip's flight hovers.
## 0 lifts the cap. A game whose plain run is a little faster raises it, or its every run plays the sprint's deep lean.
var run_clip_max_speed: float = 5.5:
	set(value):
		if value != run_clip_max_speed:
			run_clip_max_speed = value
			_mind_tune = true
var _sprint_clip: bool = false

## Ground speed above which the figure runs, and below which a runner walks again ([member GSPlayerAnimState.run_speed], [member GSPlayerAnimState.run_exit_speed]). A game whose walking pace is near the default 4.0 raises them so a walk does not play the hunched run clip.
## Eases [member crouch_amount] toward the motion's crouch and [member _fold] toward the clip's fold by [param delta]
## seconds ([constant CROUCH_BLEND] for the whole way; INF sets both at once).
func _ease_stance(delta: float) -> void:
	var sliding := bool(_motion.get("sliding", false))
	var crouch_to := clampf(float(_motion["crouch"]), 0.0, 1.0) if _motion.has("crouch") else (1.0 if sliding or bool(_motion.get("crouched", false)) else 0.0)
	crouch_amount = move_toward(crouch_amount, crouch_to, delta / CROUCH_BLEND)
	var fold_to := SLIDE_FOLD if sliding else maxf(crouch_to, SPRINT_FOLD if GSHumanoidSideStep.base(clip) == GSHumanoidClips.SPRINT else 0.0)
	_fold = move_toward(_fold, fold_to, delta / CROUCH_BLEND)


func set_run_speeds(run_speed: float, run_exit_speed: float) -> void:
	_machine.run_speed = run_speed
	_machine.run_exit_speed = run_exit_speed
	_mind_tune = true


## Frames per advance of the clip: 1, 2 or 4 by distance from the camera, twice that out of view.
var anim_step: int = 1:
	get:
		return anim_step if _step_slot < 0 else int(_step_native.read(_step_slot, GSHumanoidNativeSteps.Field.STEP))
	set(value):
		if _step_slot < 0:
			anim_step = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.STEP, float(value))

## The head (and neck) shrunk to nothing after the clip, for your own body in first person.
var hide_head: bool = false:
	set(value):
		hide_head = value
		_own.hide_head = value
		_own.apply(_skeleton, _mesh)

## Seen by its own player from inside the head ([GSHumanoidOwnView]: THIRD, LEGS or BODY).
var first_person: int = GSHumanoidOwnView.THIRD:
	set(value):
		first_person = value
		_own.mode = value
		_own.apply(_skeleton, _mesh)

## False hides your own legs and body in first person (the `cl_legs` setting, see [GSOwnBodySetting]); the shadow stays.
var own_body_shown: bool = true:
	set(value):
		own_body_shown = value
		_own.shown = value
		_own.apply(_skeleton, _mesh)

## Visual layers your own shadow is drawn on in first person ([member GSHumanoidOwnView.shadow_layers]); 0 the mesh's.
var own_shadow_layers: int:
	get:
		return _own.shadow_layers
	set(value):
		_own.shadow_layers = maxi(value, 0)
		_own.apply(_skeleton, _mesh)

## Metres your own body trails behind the eye looking straight down in first person ([member GSHumanoidOwnView.look_down_back]); 0 when the game places the body itself.
var own_look_down_back: float:
	get:
		return _own.look_down_back
	set(value):
		_own.look_down_back = maxf(value, 0.0)

var _model: Node3D = null
var _skeleton: Skeleton3D = null
var _mesh: MeshInstance3D = null
# A registered body's meshes by detail, drawn one at a time in _mesh ([member GSHumanoidAssets.lod_distances]).
var _details: Array[Mesh] = []
var _detail: int = 0:
	get:
		return _detail if _step_slot < 0 else int(_step_native.read(_step_slot, GSHumanoidNativeSteps.Field.DETAIL))
	set(value):
		if _step_slot < 0:
			_detail = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.DETAIL, float(value))
var _anim: AnimationPlayer = null
# The clips played in GameSpice Sim ([GSHumanoidNativeClips]); null plays them on [member _anim].
var _clips: RefCounted = null
# The clip rate last set ([method _set_clip_rate]) and the mixer and native clips it was set on.
var _rate_set: float = NAN
var _rate_clips: RefCounted = null
var _rate_anim: AnimationPlayer = null
## Whether [member _clips] leaves the fingers alone ([method _set_clip_detail]).
var _clips_far := false
var _hand: Node3D = null

## How far a held weapon should add its own sprint carry, 0 to 1: set by `sprinting` in [method set_motion], eased
## over [constant SPRINT_SECONDS]. A held weapon ([code]ZeeWorldModel[/code]) reads it to swing to the side. While
## the figure draws the carry itself ([member carry]) the sprint is in the arms and this falls to 0.
var sprint_blend: float:
	get:
		return _sprint * (1.0 - carry.weight)
var _sprint: float = 0.0
## [member sprint_blend] left zero or came back to it: a held weapon at rest wakes on it instead of reading the blend
## every frame.
signal sprint_shown_changed(shown: bool)
var _sprint_shown := false


func _tell_sprint() -> void:
	var shown := sprint_blend > 0.0
	if shown != _sprint_shown:
		_sprint_shown = shown
		sprint_shown_changed.emit(shown)


## The sprint blend as it is, 0 to 1, whether the figure draws the carry or not (unlike [member sprint_blend], which falls to 0 under the carry): for a held model that folds a part while its carrier sprints.
var sprint_raw: float:
	get:
		return _sprint
## How far a held gun is in its climb carry, 0 to 1, eased over [constant CLIMB_CARRY_SECONDS]: on a ladder the gun rides at
## the high port (the class's sprint stance) with the view's pitch faded out, so the climb clip's raised arms never aim it
## at the sky (FC footage 4Rrf: a bot on a ladder held its shotgun straight up).
var climb_carry: float:
	get:
		return _climb
var _climb: float = 0.0
## The gun as others see it carried: [method GSHumanoidCarryPose.set_class], [method GSHumanoidCarryPose.fired],
## and its raised / reloading / switching flags. A rifle unless set; drawn only, never the hit zones.
var carry := GSHumanoidCarryPose.new()
## A knife throw's windup and release and a sprint's pumping arms, for a blade or empty hands: [method set_throw_charge],
## [method throw_release]. Drawn only.
var arms := preload("gs_humanoid_arm_pose.gd").new()
## A wall run's eased weight (feet, lean and the wall-side hand eased on and off the wall over its `ease_seconds`), its chest lean and hand reach. Drawn only.
var wall_run := preload("gs_humanoid_wall_run.gd").new()
## A dash, launch or wall jump's pose over the clip ([method GSHumanoidFigure.play_move]). Drawn only.
var move_pose := preload("gs_humanoid_move_pose.gd").new()
## The upper body's secondary motion (breath, weight shift, lean, turn lag, landing and crouch fold, stance twist, head
## following the aim, hit shrug); [member GSHumanoidSecondary.amount] 0 turns it off. Drawn only.
var secondary := GSHumanoidSecondary.new()
var _overlay_weight := 0.0
## The drawn crouch, 0 standing to 1 crouched or sliding: the game's `crouch` key (or its `crouched` / `sliding` flag) moved toward over [constant CROUCH_BLEND], so a stance that arrives as a flip is drawn as a change. Render side only.
var crouch_amount := 0.0
## How far the clip folds the chest forward, eased like [member crouch_amount]: the crouch, [constant SPRINT_FOLD] in the
## sprint clip, [constant SLIDE_FOLD] in a slide (the slide clip leans back, and the crouch lift on top threw a long gun overhead).
## [method _carry_pitch] lifts the muzzle by it. Render side only.
var _fold := 0.0

## Physics layers the drawn body is stood on (0 = off; the default is the shooter layout's `world`). A body whose origin is drawn under the floor beneath it, as one interpolated between ticks is across a step's riser or a
## slope's crest, is raised onto it by up to [member floor_reach] metres ([method GSHumanoidLegs.floor_lift]). Drawing only: the origin, the hull and the hit zones are not moved.
var floor_mask: int = 1:
	set(value):
		if value != floor_mask:
			floor_mask = value
			_mind_tune = true
## How far ahead of the chest (metres on a 1.8 m figure; 0 = off) a wall puts the gun at the high port, so its barrel and the hands do not go into a wall, pillar or crate the body stands against. Cast on [member floor_mask].
var wall_reach: float = 1.0:
	set(value):
		if value != wall_reach:
			wall_reach = value
			_mind_tune = true
var _wall_wait := 0.0
var _wall_hit := false
var _wall_query := PhysicsRayQueryParameters3D.new()
var _wall_space: PhysicsDirectSpaceState3D = null
## A figure drawn at the eye ([GSPlayerViewArms]): stepped every frame as near and in view while it is shown, with no camera
## distance or view test, and its shadow, draw range and level of detail left as its owner set them.
var at_eye: bool = false:
	set(value):
		at_eye = value
		if _step_slot >= 0:
			_step_native.set_at_eye(_step_slot, value)
var floor_reach: float = 0.45
## How far the body is drawn above its origin now to stand on the floor under it, metres.
var floor_lift: float = 0.0
## A running body's lower foot is drawn at most this far above the floor (metres at 1.8 m) through the clip's flight phase; 0 leaves the clip's flight as it is.
var run_flight_floor_m: float = 0.08:
	set(value):
		run_flight_floor_m = value
		_lower_tune = true
## How far the body is drawn lowered now for [member run_flight_floor_m], metres.
var _flight_drop: float = 0.0
## The lower ankle's height over the floor as the clip drew it this step, before the drop; INF when not lowering.
var _flight_gap: float = INF
## [member _lift_at] itself, which `GSSimFigureSteps.crowd` reads and writes without its setter: it tells the lists itself.
var _lift_was := Vector3.INF
## Where the floor was last looked for; the ticker's native list is told on change.
var _lift_at: Vector3:
	get:
		return _lift_was
	set(value):
		if _tick_slot >= 0 and value != _lift_was:
			_tick_native.settle(_tick_slot, value)
		if _step_slot >= 0 and value != _lift_was:
			_step_native.settle(_step_slot, value)
		_lift_was = value
## This figure's slot in the ticker's native list (`GSSimFigureTicks`), which holds a copy of [member _lift_at]; -1 off it.
var _tick_slot := -1
var _tick_native: RefCounted = null
## What the ticker's list answers without calling ([method _tick_follow]).
const TICK_HOOKS: PackedStringArray = ["_tick", "_central_step", "_lifts_between_steps"]
## This figure's slot in the batch's native list ([GSHumanoidNativeSteps]), which then holds its step counters: the
## fields with a getter on it read and write them there. -1 until its first batch.
var _step_slot := -1
var _step_native: RefCounted = null
## Whether the native list poses this figure's restore and lower by its slot ([method _step_bind]).
var _step_bound := false
## Whether the last [method _lower_native] left its row in [member _lower_args] for the batch's one call.
var _lower_queued := false
## Whether the native list may decide this figure's floor plan too, and whether this step's lower leaves it to it.
var _step_plans := false
var _lower_planned := false
## Whether that planned row is the short one ([method GSHumanoidFigureClips._told_row]).
var _lower_short := false
## Whether the body stood on a floor last drawn step, and whether the feet are following through a landing ([member foot_land_plant]).
var _on_floor_before := true
var _landing := false
## What the feet's hold did in the last [method GSHumanoidFigure._apply_floor] (1 held, 2 stepped off, 3 let go, 0 nothing).
var _floor_did: int = 0
## The camera distance and whether it may be in view at the last clip step, for [member lift_range].
var _step_distance: float = 0.0:
	get:
		return _step_distance if _step_slot < 0 else _step_native.read(_step_slot, GSHumanoidNativeSteps.Field.DISTANCE)
	set(value):
		if _step_slot < 0:
			_step_distance = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.DISTANCE, value)
var _step_seen: bool = true:
	get:
		return _step_seen if _step_slot < 0 else _step_native.read(_step_slot, GSHumanoidNativeSteps.Field.SEEN) != 0.0
	set(value):
		if _step_slot < 0:
			_step_seen = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.SEEN, float(value))
var _lift_allowed := false
var _lift_mask := -1
var _lift_reach := -1.0

## Where the support hand goes, in world space, with a two-handed gun; INF for none ([method set_support_grip]).
var support_point := Vector3.INF
## [member support_point] in skeleton space when it was handed over, so the hand follows the body moving after it.
var _support_local := Vector3.INF
## The node on the held gun the support hand closes on (the weapon model's fore-end), read at the arm IK from the gun
## hand's pose this frame; wins over [member support_point] while a two-handed grip is handed over and no reload moves
## the hand. Null for none ([method set_support_node]).
var support_node: Node3D = null
## Where on [member support_node] the hand closes, in its own space.
var support_node_offset := Vector3.ZERO
var _support_weight: float = 0.0
## The support hand closed round the fore-end after the IK ([method _wrap_support]), and the weight it is drawn at this tick.
var _wrap := preload("gs_humanoid_support_wrap.gd").new()
var _wrap_w := 0.0
## Whether the support arm is stretched now, so it is put back to rest when the grip lets go.
var _reached := false
var _reach_links := {}
var _reach_rest := {}
## The reach and wrap in GameSpice Sim ([GSHumanoidNativeSupport]), null for the script, and this tick's row for it.
var _hold_n: RefCounted = GSHumanoidNativeSupport.hand(self)
var _hold_values := PackedFloat64Array()
## Whether the sprint, support and crouch blends have taken their first targets outright (a figure's first stepped frame).
var _blends_seeded := false
var _support_seeded := false
## False after [method resume] until the next clip change, which is then cut to rather than crossfaded from the frozen one.
var _clip_seeded := true
## True from [method resume] to the end of the next drawn frame: the handed foregrip is stale ([method _handed]).
var _grip_stale: bool = false:
	get:
		return _grip_stale if _step_slot < 0 else _step_native.read(_step_slot, GSHumanoidNativeSteps.Field.GRIP_STALE) != 0.0
	set(value):
		if _step_slot < 0:
			_grip_stale = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.GRIP_STALE, float(value))
## Drawn frames since [method set_support_grip] last handed a foregrip over. A held weapon hands it over every frame; a stale one (the point left behind, the hand held off the gun
## in skeleton space) is let go after [constant GRIP_FRESH_STEPS], and the carry's own grip from this frame's gun hand is held.
var _grip_age: int = 0:
	get:
		return _grip_age if _step_slot < 0 else int(_step_native.read(_step_slot, GSHumanoidNativeSteps.Field.GRIP_AGE))
	set(value):
		if _step_slot < 0:
			_grip_age = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.GRIP_AGE, float(value))
const GRIP_FRESH_STEPS := 3
## How far [method _regrip] puts the support arm back on the grip this call: 1 but in a wall run, which eases it in.
var _regrip_blend := 1.0
var _support_cache: Dictionary = {}
## The bones from the root to the support arm's parent, per upper-arm bone, for [method GSHumanoidIk.chain_pose].
var _support_chains: Dictionary = {}
## Per clip: [member _support_cache]'s bones packed for `GSSimFigurePose.upper`.
var _support_packed: Dictionary[StringName, PackedInt32Array] = {}
## Per Animation (a clip can be replaced under its name): the upper-body bones it rotates as [index, track] pairs, flat.
var _overlay_tracks: Dictionary = {}
## Per Animation: its upper-body rotations at time 0, in [member _overlay_tracks]' order. The held-gun arms read a gun clip's
## first frame on every drawn frame; sampled once, they are read back instead.
var _overlay_first: Dictionary[Animation, Array] = {}
## Last frame's one-shot overlay rotations, per overlay bone slot (see [method GSHumanoidFigure._set_overlay_bone]).
var _overlay_last: Array[Quaternion] = []
## The overlay's bone loop in GameSpice Sim, null for the script, and whether it wrote since it last rested.
var _overlay_n: RefCounted = GSHumanoidNativeSupport.overlay()
var _overlay_wrote := false
## The held-gun arms' clip, looked up once per build (cleared with the clips).
var _idle_gun: Animation = null
## Per Animation: [GSHumanoidAim.plan] without and with the arm.
var _aim_plans: Dictionary = {}
## `GSSimFigurePose` for the aim and support hand (null on the script path); with it, [member _aim_plans]
## holds the plans flat in a PackedFloat64Array.
var _pose_n: RefCounted = GSHumanoidNativeLegs.pose()
## The same object when it also draws the carry, else null for [GSHumanoidCarryPose]'s script.
var _carry_n: RefCounted = _pose_n if _pose_n != null and GSHumanoidNativeLegs.carries() else null
var _crown: Node3D = null
var _machine := GSPlayerAnimState.new()
## [method GSHumanoidFigure._step_state] and the clip choice in GameSpice Sim ([GSHumanoidNativeMind]), null for the script,
## and whether a setting it reads (numbers, switches) changed since it was told.
var _mind: RefCounted = GSHumanoidNativeMind.make(self)
var _mind_tune := true
var _mind_flags := true
var _motion: Dictionary = {}
## The auto-animate copy of [member _motion]: refilled when [method set_motion] hands in a new one.
var _auto_motion: Dictionary = {}  # perf-lint: allow untyped_array same mixed-key shape as _motion, reused each frame
var _speed: float = 0.0
var _overlay_time: float = 0.0
var _overlay_rate: float = 1.0
var _overlay_loop: bool = false:
	set(value):
		if value != _overlay_loop:
			_overlay_loop = value
			_mind_flags = true
var _overlay_stopping: bool = false
var _stop_time: float = 0.0
var _overlay_blend: float = BLEND_IN
var _action_full: StringName = &"":
	set(value):
		if value != _action_full:
			_action_full = value
			_mind_flags = true
## Where a full-body upload starts, in seconds, until it has been put there (-1), and how much of one that plays once is left.
var _action_from := -1.0
var _action_left := INF
var _owed: float = 0.0:
	get:
		return _owed if _step_slot < 0 else _step_native.read(_step_slot, GSHumanoidNativeSteps.Field.OWED)
	set(value):
		if _step_slot < 0:
			_owed = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.OWED, value)
## In the batch's list of figures to pose this call ([method GSHumanoidFigureBatch.animate_all]).
var _due := false
var _crawl := GSHumanoidCrawl.new()
var _frame: int = 0:
	get:
		return _frame if _step_slot < 0 else int(_step_native.read(_step_slot, GSHumanoidNativeSteps.Field.FRAME))
	set(value):
		if _step_slot < 0:
			_frame = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.FRAME, float(value))
## Whether a frame has been drawn yet: until then the skeleton is at its rest pose (a T), so no frame may be skipped.
var _drawn: bool = false:
	get:
		return _drawn if _step_slot < 0 else _step_native.read(_step_slot, GSHumanoidNativeSteps.Field.DRAWN) != 0.0
	set(value):
		if _step_slot < 0:
			_drawn = value
		else:
			_step_native.write(_step_slot, GSHumanoidNativeSteps.Field.DRAWN, float(value))
var _posed_frame: int = -1
var _upper: Dictionary = {}
# Each upper-body bone's rotation-track path from the model, built once per body so the overlay
# lookup in the frame path formats no strings.
var _upper_paths: Dictionary = {}
## Every bone but the root and the legs (name to index): what a stride cut eases, so the hands, fingers and IK targets the
## upper-body bones carry do not snap to the new clip's pose (the legs are the stride match's and the turn limit's).
var _cut_bones: Dictionary[String, int] = {}
var _ease := GSHumanoidBlend.new()
## This step's body is off the floor and its legs drawn as posed ([member air_legs_free]).
var _air_legs := false
## [method _lower_native]'s arguments, and what a planned lower takes after them, kept so a step allocates nothing.
var _told_args := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0])
## The settings behind that row, in `GSSimFigureSteps.limits_body` order.
var _limit_args := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var _plan_args := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var _lower_args := PackedFloat64Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0])
var _turn_limit := GSHumanoidTurnLimit.new(GSHumanoidTurnLimit.BONES, LIMB_TURN_EASE)
## The legs' clip pose held to [member limb_turn_rate] before the foot hold reads it (see [method animate]).
var _stride_limit := GSHumanoidTurnLimit.new(GSHumanoidTurnLimit.LEG_BONES, LIMB_TURN_EASE)
var _swim_pitch: float = 0.0
var _prop_pitch: float = 0.0
var _view_pitch: float = 0.0
var _own_back: float = 0.0
var _own := GSHumanoidOwnView.new()
var _worn: GSHumanoidWorn = null
## The legs' turn and foot hold; a game's subclass goes here. One that overrides `update` also ends the native mind.
var legs := GSHumanoidLegs.new():
	set(value):
		legs = value
		if value != null and GSNativeHooks.overridden(value, GSHumanoidLegs, GSHumanoidNativeLegs.TURN_HOOKS, "figure mind"):
			_mind = null
		_tell_stand()
		_step_bind()
# hot-script: passes a changed setting on; nothing per frame
func _tell_stand() -> void:
	if legs != null:
		legs.set_stand(stand_step_distance, stand_step_angle, stand_step_seconds, stand_step_lift)


var _auto_last: Vector3 = Vector3.INF
var _auto_since: float = 0.0
var _auto_seen: Vector3 = Vector3.INF
var _auto_still: float = 0.0
var _auto_pending: float = 0.0
var _auto_velocity: Vector3 = Vector3.ZERO
var _model_basis: Basis = Basis.IDENTITY
var _strides: Dictionary = {}
## Per clip of [member _strides], the leg turn a metre of ground needs ([method GSHumanoidRunStride.leg_turn]).
var _leg_turns: Dictionary[StringName, float] = {}
var _model_origin: Vector3 = Vector3.ZERO
# The skeleton's frame under the model, and each leg's drawn ankle at rest in the figure's frame (the lowest it is drawn).
var _skel_to_model: Transform3D = Transform3D.IDENTITY
## [method _to_figure] held for the rest of one [method animate] (cleared when the model moves).
var _frame_gain := 1.0
var _frame_over := false
var _frame_tf := Transform3D.IDENTITY
var _frame_tf_on := false
var _frame_tf_ok := false
# One step's values handed between [method GSHumanoidFigure.animate]'s stages.
var _st_speed := 0.0
var _st_delta := 0.0
## The clip stage ran already this step (queued by [GSHumanoidFigureBatch]).
var _st_clipped := false
var _st_seen := true
var _st_far := 0.0
var _st_up := Vector3.UP
var _st_facing := Basis.IDENTITY
## The clip and rate wanted this step ([method _clip_for]), written in place.
var _st_wanted: Array = [&"", 1.0]
var _st_held := false
## Whether this tick's fused upper call drew the support arm, so a carry ease after it solves the arm again.
var _st_supported := false
## `GSSimFigurePose.upper`'s values, written in place each tick ([method _apply_upper]).
var _upper_values := PackedFloat64Array([0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
var _st_plan := 0
var _floor_ankles: PackedFloat32Array = PackedFloat32Array()


## Swimming lays the whole body forward, about the hips, and eases back out of it. The swim clip
## is drawn upright ([method GSHumanoidClips._swimming]); this is what makes it horizontal.
func _apply_swim(delta: float) -> void:
	if _model == null:
		return
	# Upright and staying so, which is nearly everyone on nearly every step.
	if _swim_pitch == 0.0 and _prop_pitch == 0.0 and _own_back == 0.0 and not propped \
			and _own.mode == GSHumanoidOwnView.THIRD and state != GSPlayerAnimState.SWIM:
		return
	var wanted := SWIM_LEAN if state == GSPlayerAnimState.SWIM and not downed else 0.0
	var before := _swim_pitch + _prop_pitch + _own_back
	_swim_pitch = move_toward(_swim_pitch, wanted, delta * 3.0)
	_prop_pitch = move_toward(_prop_pitch, -PROP_LEAN if downed and propped else 0.0, delta * 3.0)
	_own_back = _own.back_for(_view_pitch) * height / 1.8
	var total := _swim_pitch + _prop_pitch
	if is_equal_approx(before, total + _own_back) and total == 0.0 and _own_back == 0.0:
		return
	_model.transform = _model_transform()
	_frame_tf_ok = false


## The model under the figure: laid forward or back about the hips, raised onto the floor, set back for its own view.
func _model_transform() -> Transform3D:
	var hips := Vector3(0.0, height * 0.55, 0.0)
	var tilt := Transform3D(Basis(Vector3.RIGHT, -(_swim_pitch + _prop_pitch)), Vector3.ZERO)
	var about := Transform3D(Basis.IDENTITY, hips) * tilt * Transform3D(Basis.IDENTITY, -hips)
	return Transform3D(Basis.IDENTITY, Vector3(0.0, floor_lift - _flight_drop, _own_back)) * about * Transform3D(_model_basis, _model_origin)


## Puts this figure on the native list [param steps] with its counters as they are.
# hot-script: once as the figure joins the batch's native list, not per frame
func _step_join(steps: RefCounted) -> void:
	var counters := PackedFloat64Array([_frame, anim_step, _owed, float(_drawn), _step_distance, float(_step_seen),  # perf-lint: allow alloc once per figure
			_detail, _grip_age, float(_grip_stale)])
	_step_slot = steps.join(self, counters, _lift_at)
	_step_native = steps
	_step_native.set_at_eye(_step_slot, at_eye)
	_step_tell()
	_tick_follow()


## Tells the ticker's list where this figure is on the batch's, so it is not called on a frame it would not look for its
## floor ([method _lifts_between_steps]). Not when its script decides that itself: it is then called whenever it moved.
# hot-script: once as the figure joins a native list, not per frame
func _tick_follow() -> void:
	if _tick_slot >= 0 and _step_slot >= 0 and _tick_native.has_method(&"follow"):  # perf-lint: allow dynamic_call an older library lacks it; once as the figure joins
		if GSHumanoidNativeSupport.overridden(self, TICK_HOOKS, "floor between steps"):
			return
		_tick_native.follow(_tick_slot, _step_native, _step_slot)


## Tells the native list which body this figure draws, after it was built or cleared.
func _step_tell() -> void:
	if _step_slot >= 0:
		_step_native.body(_step_slot, _mesh, _details.size(), _anim != null, height)
		_step_bind()


## Hands the native list the bones it restores and lowers for this figure: again whenever the body, its fit or
## [member legs] changes. A null one (no body, legs posed in script) unbinds, and the figure takes its own calls.
func _step_bind() -> void:
	_step_bound = false
	_step_plans = false
	_lower_tune = true
	if _step_slot < 0 or not GSHumanoidNativeSteps.binds():
		return
	_step_bound = _step_native.bind_body(_step_slot, legs._n if legs != null else null, _turn_limit._n, _stride_limit._n,
			_skeleton, _model, _skel_to_model, _floor_ankles)
	_step_plans = _step_bound and GSHumanoidNativeSteps.stands(self, legs, _step_slot, Transform3D(_model_basis, _model_origin))


## Whether the body follows the floor on a frame its clip does not step: always near and in view; past [member lift_range]
## or out of view it waits for the next step (a few dozen pixels a frame or two above a stair's riser is not seen).
func _lifts_between_steps() -> bool:
	return lift_range <= 0.0 or (_step_seen and _step_distance <= lift_range)
