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


## The camera the shoulder's stretch is kept out of view of: whether there is one, its inverse, the lens and the tangent of half its fov.
func _eye_frame() -> void:
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	_eye_on = camera != null
	if _eye_on:
		_eye_inverse = camera.global_transform.affine_inverse()
		_eye_lens = lens()
		_eye_edge = tan(deg_to_rad(camera.fov) * 0.5)
