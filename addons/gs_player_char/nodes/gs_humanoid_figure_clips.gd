extends "gs_humanoid_figure_support.gd"

## [GSHumanoidFigure]'s clip choice, aim, upper body and swim lean, split out to keep each file small.

## The arms in one native call ([GSHumanoidNativeRig]).
var _rig: RefCounted = GSHumanoidNativeRig.make()

## Whether [param named] is a clip of a body off the floor or just landed.
static func clip_in_air(named: StringName) -> bool:
	return named == GSHumanoidClips.JUMP or named == GSHumanoidClips.FALL or named == GSHumanoidClips.LAND


# hot-script: fills each clip's row once per body; a steady frame is one dictionary read
func _stride_for(clip_id: StringName) -> PackedFloat32Array:
	if not _strides.has(clip_id):
		var animation := _anim.get_animation(clip_id)
		_strides[clip_id] = GSHumanoidStride.table_for(animation, _skeleton, _model, GSHumanoidSideStep.along(clip_id) * _to_figure())
		_leg_turns[clip_id] = GSHumanoidRunStride.leg_turn(animation, _skeleton, _to_figure())
	return _strides[clip_id]


func _start_overlay(which: StringName, rate: float) -> void:
	if _anim == null or not _anim.has_animation(which):
		return
	_overlay_loop = false
	_overlay_stopping = false
	_stop_time = 0.0
	_overlay_blend = BLEND_IN
	action = &""
	overlay = which
	_overlay_time = 0.0
	_overlay_rate = rate
	_overlay_gain = 1.0


## Bends the waist and chest by [member aim_pitch] after the clip and the overlays, so what the arms
## do points up or down with the view; not while down, dead, swimming or climbing, and only on a
## bone the playing clip keys (see [GSHumanoidAim]).
## The playing clip's aim plan, kept per animation, whether or not this frame bends by it.
# hot-script: made once an animation, then one lookup; a steady figure's slot keeps it
func _clip_plan() -> Variant:
	var animation := _anim.get_animation(clip)
	if animation == null:
		return null
	var arm := 1 if hold != Hold.NONE and not _slung() else 0
	var plans: Variant = _aim_plans.get(animation)
	if plans == null:
		plans = [null, null]  # perf-lint: allow alloc once an animation
	if plans[arm] == null:
		plans[arm] = GSHumanoidAim.plan(_skeleton, _model, animation, arm == 1)
		if _pose_n != null:
			plans[arm] = _flat_plan(plans[arm])
		_aim_plans[animation] = plans
	return plans[arm]


## [param plan] (index, parent, share, arm flag per bone) as numbers for `GSSimFigurePose.aim`.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func _flat_plan(plan: Array) -> PackedFloat64Array:
	var out := PackedFloat64Array()
	out.resize(plan.size())
	for k in plan.size():
		var v: Variant = plan[k]
		out[k] = (1.0 if v else 0.0) if v is bool else float(v)
	return out


## Ends the playing action, easing out.
# hot-script: rules an action ends on an event or once when its time runs out
func stop_action() -> void:
	GSSimFigureSteps.figure_stop(self)


## Metres between the ladder rungs the climb pose steps by; 0 leaves the climb to the clip.
var ladder_rung := 0.3
## Metres in front of the figure the rungs are.
var ladder_reach := 0.34
var _traverse: RefCounted
var _traverse_weight := 0.0


## The worn model in this step's pose. Its own player sees the kit's body in first person: that one can lose its head.
func _worn_step() -> void:
	GSSimFigureSteps.figure_worn(self)


## The arm limit holds the support arm back from the gun: a cut between clips turns the solved arm with the clip's own roll (climb's raised arms, 40 degrees in a frame; sprint, crouch, slide, or the first frame after `resume`),
## and held back the hand sits well off the fore-end. So the hand goes back on the grip and the limit turns on from there.
## In a wall run it goes back every frame (the library moves the grip with the gun); without it only as the run eases out.
func _skeleton_up() -> Vector3:  # hot-script: hook the stock up is read in Rust; asked only for a figure that overrides it. Per-tick work here: WRITE IT IN RUST.
	return (_to_figure().basis.inverse() * Vector3.UP).normalized()
