extends "gs_player_ragdoll_drive.gd"

## [GSPlayerRagdoll] off the ground: a body shot in a jump, or thrown by a launch. Nothing outside it turns it before
## it lands, so what it is given at death is all the motion it has: it goes over as one, loose, limbs trailing.

## False gives the trunk alone its turn and holds the joints to the death clip in the air (the baseline a suite compares with).
static var air_loose := true
## How much harder the limbs of a body that falls or is thrown are to turn than those of one that dies standing. 1 is
## the baseline a suite compares with: a hand that met the floor first was flicked round by 40 degrees in one step.
static var air_weight := 6.0

## Metres under the feet that still count as standing.
const AIR_REACH := 0.5
## How far down a floor is looked for, metres; further than this is as far.
const AIR_DEEP := 20.0
## Radians a body turns, by its own flight time, before it meets the floor: a little past lying down.
const AIR_LIE := 1.9
## The travel, metres a second, that carries a body over its own way whichever way it was shot: tipped against it, the
## feet that met the floor first threw the trunk back up to sit.
const AIR_TRAVEL := 2.0
## Metres the middle of a body launched off the floor sinks further than its feet do, from standing to lying.
const AIR_SINK := 0.7
## The slowest and fastest it turns, radians a second.
const AIR_SLOWEST := 1.5
const AIR_FASTEST := 5.5
## The share of a launch's seeded tumble the whole body takes: the trunk alone was given all of it, and the limbs ate it.
const AIR_TUMBLE := 0.4
## A limb's share of its upper part's turn at first: it trails, and its joint opens in the air. Much less, and the shins
## hang under a body that has gone over, and land first.
const AIR_TRAIL := 0.9
## The fastest a limb swings of its own at first, radians a second, by the seed.
const AIR_SWING := 3.0
## Angular damping until it lands: the settling body's stopped a tumble in half a second.
const AIR_DAMP := 0.15

var _in_flight := false
var _air_drop := 0.0
var _air_plant := false


## Settles whether the body whose feet are at [param feet] falls through the air. Folding knees and a stiff plank both
## need a floor, so those reactions fall limp there.
func _note_flight(feet: Vector3) -> void:
	if not air_loose or rules.effective_style() != GSPlayerRagdollRules.Style.RAGDOLL:
		return
	var thrown := rules.exaggerate and reaction.pose == GSPlayerDeathReaction.Pose.LAUNCH and reaction.launch_up > 0.0
	var space := get_world_3d().direct_space_state  # perf-lint: allow singleton_lookup once per death, never per frame
	var under := GSPlayerRagdollMath.crossing(space, feet + Vector3.UP * 0.4, feet + Vector3.DOWN * AIR_DEEP, rules.collision_mask)
	_air_drop = AIR_DEEP if under.is_empty() else maxf(feet.y - (under.position as Vector3).y, 0.0)
	_in_flight = thrown or _air_drop > AIR_REACH
	_limb_weight = air_weight if _in_flight else 1.0
	_air_plant = _in_flight and reaction.pose == GSPlayerDeathReaction.Pose.FACE_PLANT
	if _in_flight and reaction.pose in [GSPlayerDeathReaction.Pose.CRUMPLE, GSPlayerDeathReaction.Pose.FACE_PLANT]:
		reaction = GSPlayerDeathReactions.stock().find(GSPlayerDeathReactions.LIMP)


## How fast a body leaving at [param rise] metres a second upward turns to lie down as it meets the floor. Killed above
## the floor it has only until its feet are down: a short fall timed by its middle landed on its shins.
func _air_turn(rise: float) -> float:
	var pull := maxf(float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)) * rules.gravity_scale, 0.1)
	var sink := 0.0 if _air_drop > AIR_REACH else AIR_SINK
	var flight := (rise + sqrt(rise * rise + 2.0 * pull * (_air_drop + sink))) / pull
	return clampf(AIR_LIE * _rng.randf_range(0.85, 1.15) / maxf(flight, 0.1), AIR_SLOWEST, AIR_FASTEST)


## The way a body goes over: the way it travels, a face plant on its face, else [param shot].
func _air_way(shot: Vector3, forward: Vector3, travel: Vector3) -> Vector3:
	var flat := Vector3(travel.x, 0.0, travel.z)
	if flat.length() > AIR_TRAVEL:
		return flat.normalized()
	return forward if _air_plant else shot


## Turns the whole body at [param omega], each limb moving with the joint it hangs from but turning slower than the part
## above it and swinging a little of its own. Only the turn: the body's middle goes on at the speed it had.
func _throw_as_one(torso: Part, omega: Vector3) -> void:
	var speeds: Dictionary[Part, Vector3] = {torso: Vector3.ZERO}
	var turns: Dictionary[Part, Vector3] = {torso: omega}
	var drift := Vector3.ZERO
	var mass := (torso.body as RigidBody3D).mass
	for part in _parts:  # an upper part always comes before what hangs from it
		if part == torso:
			continue
		var upper := _part(UPPER_OF[part.role]) if UPPER_OF.has(part.role) else null
		if upper == null or not turns.has(upper):
			upper = torso
		var at := part.pivot if part.pivot != Vector3.INF else part.body.global_transform * part.joint_local.origin
		var swing := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * AIR_SWING
		turns[part] = omega if part.role == Role.HEAD or part.role == Role.HIPS else turns[upper] * AIR_TRAIL + swing
		speeds[part] = speeds[upper] + turns[upper].cross(at - _part_centre(upper)) + turns[part].cross(_part_centre(part) - at)
		var body := part.body as RigidBody3D
		drift += speeds[part] * body.mass
		mass += body.mass
	drift /= mass
	for part: Part in turns:
		var body := part.body as RigidBody3D
		body.angular_damp = AIR_DAMP
		body.angular_velocity += turns[part]
		body.linear_velocity += speeds[part] - drift


## Whether a broken body's bone was shrunk to nothing ([GSPlayerBodyBreak]): the limb is gone, and so is its part.
static func is_shrunk(pose: Transform3D, rest: Transform3D) -> bool:
	return pose.basis.x.length_squared() < rest.basis.x.length_squared() * 0.0001
