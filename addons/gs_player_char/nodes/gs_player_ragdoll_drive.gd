extends "gs_player_ragdoll_joints.gd"

## [GSPlayerRagdoll]'s death clip: for the first moments of a fall every joint is turned toward the pose an authored
## clip has then, and the hold fades out, so the body reacts before it goes limp. Only the joints' relative turn is
## driven: where the body goes and which way it falls stay the physics engine's.

## False leaves a body limp from the first step (the baseline a suite compares with).
static var clip_drive := true

## Seconds between the clip poses read when the body is built; the drive eases between them.
const DRIVE_STEP := 1.0 / 15.0

var _clip: Animation = null
var _driven: Array[Driven] = []
var _driven_to: Object = null
var _drives_native := false
var _drive_left: float = 1.0
