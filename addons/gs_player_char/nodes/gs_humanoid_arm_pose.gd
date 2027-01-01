extends RefCounted

## The arms of a [GSHumanoidFigure] holding a blade or nothing, written over the clip: a knife throw's windup
## (the arm cocked back by the meter) and release, and a sprint's pumping arms. gs-sim eases and draws them with the figure. Drawn only; distances are in
## arm lengths so every body size and clip set gets the same pose.

## The share of the windup shown at a meter of 0: the arm has started back the moment the button is held.
const COCK_START := 0.25

## The throw meter as the game reports it, 0 to 1 while winding up, below 0 when not.
var charge := -1.0

## Shown: how far the windup is drawn (0 to 1) and the meter it is drawn at; the release's fraction (1 or more is
## none playing) and the windup it started from; the sprint arms' blend and their phase, 0 to 1 a stride.
var wind := 0.0
var cocked := 0.0
var release_at := 1.0
var release_from := 0.0
## A native stroke draws the throw and the windup's arm is its to take over: neither is written here.
var struck := false
var run := 0.0
var run_phase := 0.0

## A blade in hand closes both hands (the stock clips hang them open, which read as an empty splayed hand from behind,
## the FC knife judge's D6): the share closed, eased toward [member fist_to] over [constant FIST_SECONDS].
const FIST_SECONDS := 0.15
var fist := 0.0
var fist_to := 0.0
## How far the left hand closes at least, of a whole fist: a hand with nothing in it hangs half curled. 0 leaves it to [member fist].
var free_hand := 0.0

## Opt-in: what a closed fist holds (a blade, a grenade) is brought up in front of the body, the free hand with it,
## where the stock clips leave both arms hanging out at the sides.
var ready_pose := false
## The blend into that pose, 0 to 1.
var ready := 0.0
## The raised arms give way while the figure plays a strike overlay: drawn over the clip they would pin the hand and the blade it swings.
var gives_way := false
## How far they have given way, 0 to 1.
var strike := 0.0

var _hold_left := 0.0
## The finger segments of both hands and their closed pose, read once per skeleton from the carry's grip clip.
var _fist_bones := PackedInt32Array()
var _fist_pose: Array[Quaternion] = []
var _fist_skeleton := 0


## Starts the release from wherever the windup is drawn.
func release() -> void:
	release_from = wind * _cock_share()
	release_at = 0.0
	wind = 0.0
	_hold_left = 0.0


func describe() -> Dictionary:
	return {
		"charge": snappedf(charge, 0.01),
		"wind": snappedf(wind, 0.01),
		"cocked": snappedf(cocked, 0.01),
		"release": snappedf(release_at, 0.01),
		"run": snappedf(run, 0.01),
		"fist": snappedf(fist, 0.01),
	}


# hot-script: rules runs when a figure or look is built or changes. Per-tick work here: WRITE IT IN RUST.
func _measure_fist(skeleton: Skeleton3D, model: Node, anim: AnimationPlayer) -> void:
	_fist_bones.clear()
	_fist_pose.clear()
	var library := anim.get_animation_library(&"")
	if library == null or not library.has_animation(GSHumanoidCarryPose.GRIP_CLIP):
		return
	var clip := library.get_animation(GSHumanoidCarryPose.GRIP_CLIP)
	var prefix := String(model.get_path_to(skeleton))
	for arm_name in GSHumanoidCarryPose.GRIP_ARMS:
		var arm := skeleton.find_bone(arm_name)
		if arm < 0:
			continue
		var todo: Array[int] = []
		for root in skeleton.get_bone_children(arm):
			todo.append_array(Array(skeleton.get_bone_children(root)))
		while not todo.is_empty():
			var bone: int = todo.pop_back()
			todo.append_array(Array(skeleton.get_bone_children(bone)))
			var track := clip.find_track(NodePath("%s:%s" % [prefix, skeleton.get_bone_name(bone)]), Animation.TYPE_ROTATION_3D)
			if track >= 0:
				_fist_bones.append(bone)
				_fist_pose.append(clip.rotation_track_interpolate(track, 0.0))


func _cock_share() -> float:
	var f := clampf(cocked, 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	return lerpf(COCK_START, 1.0, f)
