extends RefCounted

## [member GSHumanoidFigure.central_tick]: one ticker node runs every figure's frame. A carried figure animates the
## same as on its own `_process`, a figure stopped before its first frame stays off the ticker, `set_ticking(false)`
## stops a central one, and turning the switch off hands each figure its own `_process` back.

var suite: Node


func _init(host: Node) -> void:
	suite = host


const FigureTicks := preload("res://addons/gs_player_char/nodes/gs_humanoid_figure_ticks.gd")


func run() -> void:
	if not ClassDB.class_exists(FigureTicks.NATIVE_CLASS):
		suite._line("  no GSSimFigureTicks: a figure keeps its own _process")
		return
	await _run_ticker()
	await _run_lift()


## A central figure that stands still is not called, and one that is moved over a step is raised
## onto it, moved off it lowered, and, rebuilt where it stands, raised again.
func _run_lift() -> void:
	suite._section("a central figure follows the floor between steps")
	var was := GSHumanoidFigure.central_tick
	GSHumanoidFigure.central_tick = true
	var step := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.0, 0.4, 2.0)
	shape.shape = box
	step.add_child(shape)
	suite.add_child(step)
	step.global_position = Vector3(500.0, 0.0, 0.0)
	var f := _figure(6)
	f.global_position = Vector3(510.0, 0.0, 0.0)
	await suite.get_tree().physics_frame
	await suite.get_tree().physics_frame
	for i in 3:
		await suite.get_tree().process_frame
	var called := f._ticked_frame
	for i in 3:
		await suite.get_tree().process_frame
	suite._check(f.is_central() and f._ticked_frame == called, "standing still, the figure is not called")
	f.global_position = Vector3(500.0, 0.0, 0.0)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(absf(f.floor_lift - 0.2) < 0.001, "moved onto a 0.2 m step it is raised (%.3f)" % f.floor_lift)
	f.floor_lift = 0.0
	f.build(GSHumanoidLook.stock(7), 1.8)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(absf(f.floor_lift - 0.2) < 0.001, "rebuilt where it stands it is raised again (%.3f)" % f.floor_lift)
	f.global_position = Vector3(510.0, 0.0, 0.0)
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(f.floor_lift == 0.0, "moved off the step it stands down (%.3f)" % f.floor_lift)
	await _run_far(f)
	await _run_own_floor()
	var ticks: Node = GSHumanoidFigure.figure_ticks()
	f.free()
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(ticks.count() == 0, "a freed figure leaves the list (%d left)" % ticks.count())
	step.free()
	GSHumanoidFigure.central_tick = was


## A figure whose own script decides when it looks for its floor.
class OwnFloor extends GSHumanoidFigure:
	var asked := 0

	func _lifts_between_steps() -> bool:
		asked += 1
		return true


## A subclass's `_lifts_between_steps` is asked however far its figure is, with the list following the batch's too.
func _run_own_floor() -> void:
	var was := GSHumanoidFigure.lift_range
	var f := OwnFloor.new()
	suite.add_child(f)
	f.build(GSHumanoidLook.stock(8), 1.8)
	f.global_position = Vector3(520.0, 0.0, 0.0)
	await suite.get_tree().process_frame
	GSHumanoidFigureBatch.animate_all([f], PackedFloat64Array([0.0]), PackedFloat64Array([0.016]))
	f._step_seen = false
	f._step_distance = 100.0
	GSHumanoidFigure.lift_range = 22.0
	await suite.get_tree().process_frame
	var before := f.asked
	f.global_position.x += 0.25
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(f.asked > before and f._lift_at == f.global_position,
		"a subclass's own _lifts_between_steps still decides")
	GSHumanoidFigure.lift_range = was
	f.free()


## A batched figure past `lift_range` that moves is not called with a list that follows the batch's, and is again, and
## lifted, once the range takes it in or it runs every frame.
func _run_far(f: GSHumanoidFigure) -> void:
	var was := GSHumanoidFigure.lift_range
	GSHumanoidFigureBatch.animate_all([f], PackedFloat64Array([0.0]), PackedFloat64Array([0.016]))
	f._step_seen = false
	f._step_distance = 100.0
	GSHumanoidFigure.lift_range = 22.0
	await suite.get_tree().process_frame
	var called := f._ticked_frame
	for i in 3:
		f.global_position.x += 0.25
		await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(f._ticked_frame == called, "moved while far and unseen, the figure is not called")
	suite._check(f._lift_at != f.global_position, "and has not looked for its floor")
	GSHumanoidFigure.lift_range = 0.0
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(f._ticked_frame != called and f._lift_at == f.global_position, "with no range it looks for its floor again")
	GSHumanoidFigure.lift_range = was


func _run_ticker() -> void:
	suite._section("one ticker node runs every figure's frame (central_tick)")
	var was := GSHumanoidFigure.central_tick
	GSHumanoidFigure.central_tick = true
	var walker := _figure(4)
	walker.auto_animate = true
	var still := _figure(5)
	# Before its first frame: a posed-once portrait.
	still.set_process(false)
	var carried := 0.0
	while carried < 0.5:
		var dt := suite.get_process_delta_time()
		walker.position.x += 3.0 * dt
		carried += dt
		await suite.get_tree().process_frame
	var ticks: Node = GSHumanoidFigure.figure_ticks()
	suite._check(walker.is_central() and not walker.is_processing() and ticks != null and ticks.count() == 1,
		"a figure hands its frame to the ticker and stops its own _process (%d on the list)" % (ticks.count() if ticks != null else -1))
	suite._check(walker.clip in [GSHumanoidClips.WALK, GSHumanoidClips.RUN, GSHumanoidClips.SPRINT],
		"from the ticker, a carried figure still animates from how far it moved (%s)" % walker.clip)
	suite._check(not still.is_central() and not still.is_processing(), "a figure stopped before its first frame stays off the ticker")

	walker.set_ticking(false)
	var frame := walker._frame
	for i in 3:
		walker.position.x += 0.2
		await suite.get_tree().process_frame
	suite._check(walker._frame == frame and not walker.is_ticking(), "set_ticking(false) stops a central figure's frame")

	walker.set_ticking(true)
	GSHumanoidFigure.central_tick = false
	await suite.get_tree().process_frame
	await suite.get_tree().process_frame
	suite._check(not walker.is_central() and walker.is_processing() and ticks.count() == 0,
		"switched off, the figure gets its own _process back and leaves the list")
	GSHumanoidFigure.central_tick = was
	walker.free()
	still.free()
	await suite.get_tree().process_frame


func _figure(seed: int) -> GSHumanoidFigure:
	var f := GSHumanoidFigure.new()
	suite.add_child(f)
	f.build(GSHumanoidLook.stock(seed), 1.8)
	return f
