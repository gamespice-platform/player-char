extends "gs_player_view_arms_reach.gd"

## The free arm and the weapon swap half of [GSPlayerViewArms]: whether a weapon is held, the free left arm folding away
## over [member swap_ease], and the state the native tick eases the arm bones across a cut with.


func _holding() -> bool:
	return _grip != null and not _downed


func _left_hidden() -> bool:
	return _holding() and not show_idle_left_arm and not _grip.is_two_hand() and not _runs_left()


func _runs_left() -> bool:
	return is_finite(run) and run > 0.0 and _grip != null and not _grip.is_two_hand() and not show_idle_left_arm


var _left_sent := Vector4(NAN, 0.0, 0.0, 0.0)
## How far the free left arm has folded away, 0 to 1, eased over [member swap_ease].
var _fold := 0.0

## The arm bones a cut eases (the native tick finds them) and the skeleton they are of.
var _swap_skeleton: Skeleton3D
var _swap_bones := PackedInt32Array()
## The process frame that drew the bones last.
var _swap_frame := -1
## Seconds left of the ease; a new grip since the last tick; whether the free arm was folded and a weapon held then.
var _swap_left := 0.0
var _swap_cut := false
var _swap_hid := false
var _swap_held := false


## Each wrist's distance from the eye as the last tick drew it ([firing, support]).
var _swap_near := PackedFloat32Array([INF, INF])
## Each wrist's distance from the eye as drawn when the swap cut ([firing, support]): the near end of the ease.
var _swap_start := PackedFloat32Array([INF, INF])


## The bones under the arms held at their clip's mean pose while a weapon is held (the native tick).
const HELD_TRUNK: Array[String] = ["Root", "Body", "Hips", "Abdomen", "Torso", "Shoulder.L", "Shoulder.R"]
## How many points of the clip its mean is taken over.
const TRUNK_SAMPLES := 16
var _trunk_skeleton: Skeleton3D
var _trunk_clip: StringName = &""
var _trunk_bones := PackedInt32Array()
## Each held bone's mean rotation and position; a zero rotation or an INF position where the clip keys none.
var _trunk_mean: Array[Quaternion] = []
var _trunk_place := PackedVector3Array()
## How far the trunk is held, 0 to 1, eased over [member swap_ease].
var _trunk_hold := 0.0


## Takes the trunk's mean pose from the clip [param figure] plays and hands it to the native arms, once per clip.
# hot-script: hook once per clip, asked by the native tick
func _trunk_bind(skeleton: Skeleton3D, figure: GSHumanoidFigure) -> void:
	GSSimViewArms.bind_trunk(self, skeleton, figure)


## The clip [param figure] plays, or null.
func _clip_of(figure: GSHumanoidFigure) -> Animation:
	var player := figure.body_node().find_child("AnimationPlayer", true, false) as AnimationPlayer
	return player.get_animation(figure.clip) if player != null and player.has_animation(figure.clip) else null
