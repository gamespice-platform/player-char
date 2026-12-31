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


## Whether a broken body's bone was shrunk to nothing ([GSPlayerBodyBreak]): the limb is gone, and so is its part.
static func is_shrunk(pose: Transform3D, rest: Transform3D) -> bool:
	return pose.basis.x.length_squared() < rest.basis.x.length_squared() * 0.0001
