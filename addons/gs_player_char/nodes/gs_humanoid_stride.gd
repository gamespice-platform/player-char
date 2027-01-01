class_name GSHumanoidStride
extends RefCounted

## Reads a stride clip's tracks: how far the lower foot travels back through it, and which moment
## of a clip puts the feet where they are now. Pure functions of a skeleton and an animation.

const SAMPLES := 48
## How far above the clip's lowest foot the lower foot is in flight (a run's both-feet-up stretch).
const AIRBORNE_M := 0.06


## Metres over the ground at each of [constant SAMPLES] steps through [param animation]: the lower
## foot's backward travel in the figure's frame. Floored at a third of the mean (and in flight at a
## stance step) so the clip does not race through a moment the foot stands still.
# hot-script: rules runs at load, on an event or for tools. Per-tick work here: WRITE IT IN RUST.
static func table_for(animation: Animation, skeleton: Skeleton3D, model: Node3D, to_figure: Transform3D) -> PackedFloat32Array:
	var table := PackedFloat32Array()
	var feet := PackedInt32Array([skeleton.find_bone("Foot.L"), skeleton.find_bone("Foot.R")])
	if animation == null or feet.has(-1) or animation.length <= 0.0:
		return table
	# A reshaped run says how far its cycle goes: one pace, on the ground and over it, so the clip plays evenly.
	if animation.has_meta(GSHumanoidRunStride.PACE):
		var cycle := float(animation.get_meta(GSHumanoidRunStride.PACE)) * to_figure.basis.get_scale().z
		for i in SAMPLES + 1:
			table.append(cycle * i / SAMPLES)
		return table
	var origins := GSSimFigureSteps.foot_origins(animation, skeleton, String(model.get_path_to(skeleton)), feet, SAMPLES)
	var points: Array = []
	for i in SAMPLES + 1:
		points.append([to_figure * origins[i * 2], to_figure * origins[i * 2 + 1]])
	var steps := PackedFloat32Array()
	var airborne: Array[bool] = []
	var total := 0.0
	var floor_y := INF
	for p: Array in points:
		floor_y = minf(floor_y, minf(p[0].y, p[1].y))
	var stance := 0.0
	var stance_steps := 0
	for i in range(1, points.size()):
		var k := 0 if points[i][0].y + points[i - 1][0].y < points[i][1].y + points[i - 1][1].y else 1
		var back: float = maxf(0.0, points[i][k].z - points[i - 1][k].z)
		steps.append(back)
		total += back
		airborne.append(minf(points[i][k].y, points[i - 1][k].y) > floor_y + AIRBORNE_M)
		if not airborne[-1] and back > 0.0:
			stance += back
			stance_steps += 1
	var least := total / SAMPLES / 3.0
	# Both feet up: the body flies on at the pace the clip's stance sets, so a run's flight is not raced through.
	var flight := stance / stance_steps if stance_steps > 0 else least
	table.append(0.0)
	for i in steps.size():
		table.append(table[-1] + (maxf(steps[i], flight) if airborne[i] else maxf(steps[i], least)))
	return table
