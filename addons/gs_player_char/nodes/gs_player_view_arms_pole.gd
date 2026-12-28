extends "gs_player_view_arms_mesh.gd"

## The elbow state the reach of [GSPlayerViewArms] keeps between ticks, and the camera it measures against. The elbow itself (kept off the
## shoulder-to-hand line, slewed smoothly, turned clear of the weapon) is worked out in GameSpice Sim.

## Keep the elbow turn it had when the next step would take a clear arm into the weapon (an unwind after a reload). Off only to measure what it prevents.
var hold_clear_turn := true

var _last_pole_right := Vector3.ZERO
var _last_pole_left := Vector3.ZERO
## The signed swing (radians a frame about the shoulder-to-hand line) each elbow made last frame.
var _pole_speed_right := 0.0
var _pole_speed_left := 0.0
