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
func _skeleton_up() -> Vector3:
	return (_to_figure().basis.inverse() * Vector3.UP).normalized()


# hot-script: a few compares and one sign flip on a row GSSimPoseBlend already made
## [param row] with its bone count negated when a gun was held but its hold was not solved: the body was off every camera or far, or
## is the player's own, with no gun model to reach for. [method _apply_record] solves the hold when it draws the row.
func _mark_unheld(row: PackedFloat32Array) -> PackedFloat32Array:
	if hold != Hold.GUN or row.is_empty() or downed or clip == GSHumanoidClips.DEATH:
		return row
	if first_person != GSHumanoidOwnView.THIRD or not (_st_seen and _st_far <= minf(ANIM_FAR, SUPPORT_RANGE)):
		row[0] = -row[0]
	return row


# hot-script: kill replay only; the blend it wraps runs in GSSimPoseBlend
## Draws the blend of two rows, then the gun's hold when either was marked by [method _mark_unheld]. Every bone was just written,
## so the solve starts from the row and does not add up.
func _apply_record(a: PackedFloat32Array, b: PackedFloat32Array, alpha: float) -> bool:
	# Turned positive in place for the blend and back after, so a replayed frame builds no array.
	var a_unheld := not a.is_empty() and a[0] < 0.0
	if a_unheld:
		a[0] = -a[0]
	var b_unheld := not b.is_empty() and b[0] < 0.0
	if b_unheld:
		b[0] = -b[0]
	var drawn := GSHumanoidPoseRecord.apply(_skeleton, _model, a, b, alpha)
	if a_unheld:
		a[0] = -a[0]
	if b_unheld:
		b[0] = -b[0]
	if drawn and (a_unheld or b_unheld) and clip != GSHumanoidClips.DEATH:
		_solve_unheld()
	return drawn


# hot-script: kill replay only, for rows recorded unsolved; calls the figure's own carry and support solves
## Both hands on the gun at full weight, whatever the live body does by now: it may have died or let go since the row was
## recorded, and its eased-out weights would leave one arm hanging. The live state is put back after.
func _solve_unheld() -> void:
	var was_support := _support_weight
	var was_carry := carry.weight
	var was_regrip := _regrip_blend
	var was_downed := downed
	_support_weight = 1.0
	carry.weight = 1.0
	_regrip_blend = 1.0
	downed = false
	# The player's own first-person body stands collapsed between steps: nothing to solve on.
	_own.unshrink(_skeleton)
	GSSimFigureSteps.figure_carry(self)
	_apply_support()
	_own.reshrink(_skeleton)
	_support_weight = was_support
	carry.weight = was_carry
	_regrip_blend = was_regrip
	downed = was_downed
