class_name GSHumanoidNativeLegs
extends RefCounted

## [GSHumanoidLegs]' and [GSHumanoidTurnLimit]'s bone work in GameSpice Sim: `GSSimLegs` turns root and hips, lifts ankles, holds and steps feet, sets them on a climbed wall; `GSSimTurnLimit` caps limb turn; `GSSimFigurePose` bends the aim
## and puts the support hand on the foregrip, writing the same rotations as the scripts. The scripts keep their fields and decisions and pass what is needed as arguments. Without the extension or with [member native] off,
## the scripts pose the bones: the fallback the web build always runs. Reached through [ClassDB] by name, so nothing needs the extension.

const LEGS_CLASS := &"GSSimLegs"
const TURN_CLASS := &"GSSimTurnLimit"
const POSE_CLASS := &"GSSimFigurePose"
const BATCH_CLASS := &"GSSimFigureBatch"

## Pose the legs and cap the turn in GameSpice Sim when it is loaded (the same pose as the scripts);
## off keeps the scripts. Read when a [GSHumanoidLegs] or [GSHumanoidTurnLimit] is made.
static var native := true
## With [member native], hand a figure's back-to-back bone steps to GameSpice Sim as one call each
## (`restore_with`, `on_wall_with`, `upper`, `lower`: the same pose); off makes one call per step, the fallback.
static var fused := true
## With [member fused], [GSHumanoidFigureBatch] makes each of those calls once a frame for all its figures
## (`GSSimFigureBatch`: the same pose); off steps the figures one by one, the fallback.
static var batched := true
## The methods a [GSHumanoidLegs] subclass may override that a native mind does not call.
const TURN_HOOKS: PackedStringArray = ["update"]
## Those the native bone work does not call: overriding one poses that figure's legs in script.
const HOOKS: PackedStringArray = ["restore", "holds", "fused_twist", "apply", "on_wall", "on_wall_then_step", "on_floor",
	"hold_feet", "step_off", "resettle", "arm", "let_go", "feet_on_legs", "lowest_ankle", "_pin"]
static var _known := -1
static var _carries := -1
static var _restores := -1
static var _fuses := -1
static var _chains := -1
static var _lowers := -1
static var _batches := -1
static var _draws_as := -1
static var _frees_legs: int = -1
static var _frees_air_legs: int = -1
static var _frees_air_stride: int = -1
static var _eases := -1
static var _follows: int = -1


## Whether the gs_sim extension provides all three classes (an older library without the pose class
## runs the scripts throughout); asked once.
static func available() -> bool:
	if _known < 0:
		var all := ClassDB.class_exists(LEGS_CLASS) and ClassDB.class_exists(TURN_CLASS) and ClassDB.class_exists(POSE_CLASS)
		_known = 1 if all else 0
	return _known == 1


## Whether a figure's turn limit takes the legs lifted after a held-back step as drawn
## ([method GSHumanoidTurnLimit.drawn_as]): true without the extension, or when its `GSSimTurnLimit` has `drawn_as`. An
## older library without it skips that on both paths, so the script and native poses still match.
static func draws_as() -> bool:
	if _draws_as < 0:
		_draws_as = 1 if not available() or ClassDB.class_has_method(TURN_CLASS, &"drawn_as") else 0
	return _draws_as == 1


## Whether a turn limit may ease into its cap ([member GSHumanoidTurnLimit.ease]): no library, or one whose
## [code]GSSimTurnLimit[/code] has [code]set_ease[/code] (older builds keep the hard cap).
static func eases() -> bool:
	if _eases < 0:
		_eases = 1 if not available() or ClassDB.class_has_method(TURN_CLASS, &"set_ease") else 0
	return _eases == 1


## Whether a turn limit may draw its legs as posed ([member GSHumanoidTurnLimit.free_legs]): no library, or one whose
## [code]GSSimTurnLimit[/code] has [code]set_free_legs[/code].
static func frees_legs() -> bool:
	if _frees_legs < 0:
		_frees_legs = 1 if not available() or ClassDB.class_has_method(TURN_CLASS, &"set_free_legs") else 0
	return _frees_legs == 1


## Whether the fused lower ([method lowers]) draws the legs of a body off the floor as posed when told so: the loaded
## `GSSimLegs` has `frees_air_legs`. An older library ignores it, so the figure turns the whole limit off in the air instead.
static func frees_air_legs() -> bool:
	if _frees_air_legs < 0:
		_frees_air_legs = 1 if available() and ClassDB.class_has_method(LEGS_CLASS, &"frees_air_legs") else 0
	return _frees_air_legs == 1


## Whether the fused lower frees the stride limit in the air as well as the turn limit: the loaded `GSSimLegs` has
## `frees_air_stride`. gs-sim 0.2.49 freed only the turn limit, so the figure turns the whole limit off in the air there.
static func frees_air_stride() -> bool:
	if _frees_air_stride < 0:
		_frees_air_stride = 1 if available() and ClassDB.class_has_method(LEGS_CLASS, &"frees_air_stride") else 0
	return _frees_air_stride == 1


## Whether the loaded `GSSimLegs` reads the lowest ankle and pulls the feet onto their legs (`feet_on_legs`), its `lower` too
## when told so; an older library leaves both to the script.
static func follows_feet() -> bool:
	if _follows < 0:
		_follows = 1 if available() and ClassDB.class_has_method(LEGS_CLASS, &"feet_on_legs") else 0
	return _follows == 1


## A `GSSimLegs` for one [GSHumanoidLegs], or null for the script path.
static func legs() -> RefCounted:
	if not native or not available():
		return null
	return ClassDB.instantiate(LEGS_CLASS)


## A `GSSimTurnLimit` over [param names] (those in [param arm_names] at the arm rate), or null for the script path.
static func turn_limit(names: Array[String], arm_names: Array[String]) -> RefCounted:
	if not native or not available():
		return null
	var made: RefCounted = ClassDB.instantiate(TURN_CLASS)
	made.call(&"setup", PackedStringArray(names), PackedStringArray(arm_names))
	return made


## Whether the loaded `GSSimFigurePose` also draws the carry ([GSHumanoidCarryPose]); an older library
## leaves the gun arm to the script. Off with [member native].
static func carries() -> bool:
	if _carries < 0:
		_carries = 1 if available() and ClassDB.class_has_method(POSE_CLASS, &"carry") else 0
	return native and _carries == 1


## A `GSSimFigurePose` for one [GSHumanoidFigure]'s aim and support hand, or null for the script path.
static func pose() -> RefCounted:
	if not native or not available():
		return null
	return ClassDB.instantiate(POSE_CLASS)


## Whether the loaded `GSSimLegs` undoes a figure's turn limit, legs and stride limit in one call
## (`restore_with`); an older library takes the three calls. Off with [member native] or [member fused].
static func restores() -> bool:
	if _restores < 0:
		_restores = 1 if available() and ClassDB.class_has_method(LEGS_CLASS, &"restore_with") else 0
	return native and fused and _restores == 1


## Whether the loaded `GSSimLegs` sets the feet on a wall and steps the stride limit in one call
## (`on_wall_with`); an older library takes the two calls. Off with [member native] or [member fused].
static func fuses() -> bool:
	if _fuses < 0:
		_fuses = 1 if available() and ClassDB.class_has_method(LEGS_CLASS, &"on_wall_with") else 0
	return native and fused and _fuses == 1


## Whether the loaded `GSSimFigurePose` makes a figure's aim, leg turn, carry and support hand in one call
## (`upper`); an older library takes the four. Off with [member native] or [member fused].
static func chains() -> bool:
	if _chains < 0:
		_chains = 1 if available() and ClassDB.class_has_method(POSE_CLASS, &"upper") else 0
	return native and fused and _chains == 1


## Whether, with [member fused], a figure's legs after the upper body (wall, stride limit, floor, feet's hold, turn limit and
## resettle) are one call (`GSSimLegs.lower`); an older library makes them one by one.
static func lowers() -> bool:
	if _lowers < 0:
		_lowers = 1 if available() and ClassDB.class_has_method(LEGS_CLASS, &"lower") else 0
	return native and fused and _lowers == 1


## Whether, with [member fused] and [member batched], [GSHumanoidFigureBatch] makes a frame's restore, upper and lower calls
## once for all its figures (`GSSimFigureBatch`); an older library steps them one by one.
static func batches() -> bool:
	if _batches < 0:
		_batches = 1 if available() and ClassDB.class_exists(BATCH_CLASS) else 0
	return native and fused and batched and _batches == 1


## A `GSSimFigureBatch` for one frame's figures, or null for the figure-by-figure path.
static func batch() -> RefCounted:
	if not batches():
		return null
	return ClassDB.instantiate(BATCH_CLASS)
