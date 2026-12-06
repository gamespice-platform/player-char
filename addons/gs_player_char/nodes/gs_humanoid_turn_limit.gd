class_name GSHumanoidTurnLimit
extends RefCounted

## Caps how fast a figure's limbs turn on screen, after everything that poses them (the clip, a blend, the overlays,
## the floor IK). A stride clip played well past its own pace, a cut between clips or a foot let go by the floor IK can
## swing a knee or an arm through 100 degrees in a frame or two; drawn, that is a pop. Each limb bone turns at most
## [code]rate * dt[/code] from where it was last drawn, and with [member ease] reaches that rate over about [member ease]
## seconds rather than in one frame (a turn cut to the cap in one frame is itself a corner, read as a pop); it slows down
## as fast as the pose does, so it never swings past where the pose stopped.
## Drawing only: nothing a game simulates reads these bones.

const BONES: Array[String] = ["UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R",
	"UpperArm.L", "LowerArm.L", "UpperArm.R", "LowerArm.R"]
## The bones of [constant BONES] that [method step]'s [code]arm_rate[/code] governs.
const ARM_BONES: Array[String] = ["UpperArm.L", "LowerArm.L", "UpperArm.R", "LowerArm.R"]
## The leg bones of [constant BONES].
const LEG_BONES: Array[String] = ["UpperLeg.L", "LowerLeg.L", "Foot.L", "UpperLeg.R", "LowerLeg.R", "Foot.R"]

## The bones this limit turns: [constant BONES] unless [method _init] was given others.
var names: Array[String] = BONES
## Seconds a bone takes to reach the rate cap from rest: each bone turns no further than [code]cap * dt / ease[/code]
## from where its last turn carries it, or from any point short of that (slowing down is free). A turn under the cap and that acceleration is drawn as posed. 0 is a hard
## cap; so is every turn limit while a GameSpice Sim build without [code]set_ease[/code] is loaded
## ([method GSHumanoidNativeLegs.eases]), so the script and native paths draw alike.
var ease: float = 0.0:
	set(value):
		ease = maxf(value, 0.0) if GSHumanoidNativeLegs.eases() else 0.0
		if _n != null and ease > 0.0:
			_n.call(&"set_ease", ease)  # perf-lint: allow dynamic_call the native turn limit is reached by name only

## The leg bones (those [constant ARM_BONES] does not name) are drawn as posed while true: the floor IK is stepping a
## foot off its hold, and a leg held back from it drags the planted foot. Their drawn rotations are still recorded.
## Always false while a GameSpice Sim build without [code]set_free_legs[/code] is loaded
## ([method GSHumanoidNativeLegs.frees_legs]), so the script and native paths draw alike.
var free_legs: bool = false:
	set(value):
		free_legs = value and GSHumanoidNativeLegs.frees_legs()
		if _n != null and GSHumanoidNativeLegs.frees_legs():
			_n.call(&"set_free_legs", value)  # perf-lint: allow dynamic_call the native turn limit is reached by name only

var _of: int = 0
var _count: int = 0
var _bones: PackedInt32Array = PackedInt32Array()
## Per bone in [member _bones], 1 when it is an arm bone ([constant ARM_BONES]).
var _arm: PackedByteArray = PackedByteArray()
## Per bone in [member _bones], the rotation last drawn; empty until a step has drawn one.
var _drawn: Array[Quaternion] = []
## Per bone in [member _bones], the rotation drawn the step before [member _drawn]; [member _was_dt] that step's dt.
var _was: Array[Quaternion] = []
var _was_dt: float = 0.0
## Bone to the rotation the pose had before [method step] turned it back, for [method restore].
var _saved: Dictionary = {}
## The same work in GameSpice Sim ([GSHumanoidNativeLegs]), or null for this script's.
var _n: RefCounted = null


## [param bones] are the bones to turn (names in [constant BONES]); [param ease_seconds] is [member ease].
func _init(bones: Array[String] = BONES, ease_seconds: float = 0.0) -> void:
	names = bones
	_n = GSHumanoidNativeLegs.turn_limit(bones, ARM_BONES)
	ease = ease_seconds


## Turns each limb bone of [param skeleton] no further than [param rate] (radians a second) times [param dt] from its
## last drawn rotation. [param rate] 0 or less draws the pose as it is (and forgets the last one). [param arm_rate] is the arms'
## own rate in radians a second (a melee strike turns a forearm about 1700 degrees a second, faster than any stride needs):
## below 0 the arms take [param rate], 0 draws them as posed.
func step(skeleton: Skeleton3D, rate: float, dt: float, arm_rate: float = -1.0) -> void:
	if _n != null:
		_n.call(&"step", skeleton, rate, dt, arm_rate)
		return
	if skeleton == null or rate <= 0.0:
		_forget()
		return
	if _of != skeleton.get_instance_id() or _count != skeleton.get_bone_count():
		_of = skeleton.get_instance_id()
		_count = skeleton.get_bone_count()
		_bones.clear()
		_arm.clear()
		for name in names:
			var bone := skeleton.find_bone(name)
			if bone >= 0:
				_bones.append(bone)
				_arm.append(1 if name in ARM_BONES else 0)
		_forget()
	var first := _drawn.size() != _bones.size()
	if first:
		_drawn.resize(_bones.size())
	var step_dt := maxf(dt, 0.0)
	var most := rate * step_dt
	var arm_most := most if arm_rate < 0.0 else arm_rate * step_dt
	var eases := not first and ease > 0.0
	# Without a last turn (the step after the first) a bone eases from rest.
	var moving := eases and _was_dt > 0.0 and _was.size() == _bones.size()
	var ahead := 1.0 + step_dt / _was_dt if moving else 0.0
	if not first and _was.size() != _bones.size():
		_was.resize(_bones.size())
	for n in _bones.size():
		var bone := _bones[n]
		var now := skeleton.get_bone_pose_rotation(bone)
		var want := now
		if not first:
			var last := _drawn[n]
			var cap := arm_most if _arm[n] == 1 else (0.0 if free_legs else most)
			var held := false
			if cap > 0.0:
				var angle := last.angle_to(now)
				if angle > cap:
					want = last.slerp(now, cap / angle)
					held = true
				if eases:
					# Slowing down is free: the turn is measured from the nearest point between stopping where it is drawn
					# ([code]last[/code]) and carrying on at its last speed, so only speeding up or bending the turn is held to
					# the pull. Measured from the carried point alone, a limb could not stop any faster than it starts and
					# swung past where the clip stopped it.
					var carried := _was[n].slerp(last, ahead).normalized() if moving else last
					# The nearest point is projected along the chord (component differences, same hemisphere): an
					# angle_to of a few hundredths of a radian is too coarse in single precision to project with.
					var anchor := carried
					var run := carried - last if last.dot(carried) >= 0.0 else -carried - last
					var to_want := want - last if last.dot(want) >= 0.0 else -want - last
					var run_sq := run.dot(run)
					if run_sq > 0.0:
						anchor = last.slerp(carried, clampf(to_want.dot(run) / run_sq, 0.0, 1.0)).normalized()
					var off := anchor.angle_to(want)
					var pull := cap * step_dt / ease
					if off > pull:
						want = anchor.slerp(want, pull / off)
						held = true
			if held:
				_saved[bone] = now
				skeleton.set_bone_pose_rotation(bone, want)
			_was[n] = last
		_drawn[n] = want
	_was_dt = 0.0 if first else step_dt


func _forget() -> void:
	_drawn.clear()
	_was.clear()


## Takes the bones' rotations as they are now as the drawn ones, after something posed them since [method step] (the
## floor lift that follows a held-back step), so the next step turns from what was drawn. Nothing before a step.
func drawn_as(skeleton: Skeleton3D) -> void:
	if not GSHumanoidNativeLegs.draws_as():
		return
	if _n != null:
		_n.call(&"drawn_as", skeleton)  # perf-lint: allow dynamic_call the native turn limit is reached by name only
		return
	if skeleton == null or _drawn.size() != _bones.size():
		return
	for n in _bones.size():
		_drawn[n] = skeleton.get_bone_pose_rotation(_bones[n])


## Puts back what [method step] turned, before the clip is advanced: a bone no track keys would keep it.
func restore(skeleton: Skeleton3D) -> void:
	if _n != null:
		_n.call(&"restore", skeleton)
		return
	if skeleton != null:
		for bone: int in _saved:
			skeleton.set_bone_pose_rotation(bone, _saved[bone])
	_saved.clear()


## Whether the last [method step] held a bone back (until [method restore]).
func turned() -> bool:
	if _n != null:
		return _n.call(&"turned")
	return not _saved.is_empty()


## Forgets the last drawn pose: the next [method step] draws the pose as it is (a figure rebuilt, respawned or put back in view).
func clear() -> void:
	if _n != null:
		_n.call(&"clear")
		return
	_forget()
	_saved.clear()
