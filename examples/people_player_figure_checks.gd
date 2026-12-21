extends RefCounted

## [GSPlayerFigure]: the default other player. Top level, the kit's six atlases, the side's tint on the top, posed
## by its caller (the clip from the speed), a new person on every build, and the extension hooks.

const Motion := preload("people_native_motion.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("the default other player (GSPlayerFigure)")
	suite._check(GSPlayerFigure.ATLASES.size() == 6 and GSPlayerFigure.ATLASES[3].ends_with("texture-e.png"),
		"six kit atlases, in letter order (%d)" % GSPlayerFigure.ATLASES.size())
	var plain := GSHumanoidLook.from_letter(GSPlayerFigure.ATLASES[0])
	var red := GSPlayerFigure.side_look(GSPlayerFigure.ATLASES[0], Color.RED)
	suite._check(red.top != plain.top and red.body == plain.body, "the side colour goes on the top, the body stays the letter's")
	suite._check(GSPlayerFigure.side_look(GSPlayerFigure.ATLASES[0], Color.WHITE).top == plain.top, "white leaves the top alone")
	suite._check(GSPlayerFigure.side_look("res://nowhere/texture-z.png", Color.WHITE) != null, "an unknown atlas still gets a look")

	var two: Array[String] = [GSPlayerFigure.ATLASES[0], GSPlayerFigure.ATLASES[0], GSPlayerFigure.ATLASES[1]]
	var warm_paths := GSPlayerFigure.warm_paths(two)
	suite._check(warm_paths.size() >= 2 and warm_paths[0] == GSHumanoidAssets.body_path(GSHumanoidAssets.CLIP_BODY)
		and warm_paths.has(GSHumanoidAssets.body_path(GSHumanoidLook.from_letter(two[1]).body)),
		"the prewarm loads the clip body and each atlas's body, once (%s)" % [warm_paths])
	var warm_items := GSPlayerFigure.warm_items(two)
	suite._check(warm_items.size() == 2 and warm_items[0] == GSHumanoidAssets.material_for(GSPlayerFigure.side_look(two[0], Color.WHITE)),
		"the prewarm draws each look's shared material once (%d)" % warm_items.size())
	var f := GSPlayerFigure.new()
	suite.add_child(f)
	suite._check(f.top_level and f.describe()["art"] == false, "top level, nothing drawn before build")
	f.build(1.8, GSPlayerFigure.ATLASES[1], Color.BLUE)
	var first := f.person
	suite._check(first != null and first.get_parent() == f and f.body_node() == first, "build hangs a person under it")
	suite._check(f.atlas.ends_with("texture-b.png") and f.team_colour == Color.BLUE, "it keeps the atlas and side colour")
	suite._check(f.attachment(&"right_hand") != null, "the person's hand mount is reachable")
	for i in 20:
		f.pose(Vector3(1.0 + 0.1 * i, 0.0, 2.0), 0.5, 4.0)
		await suite.get_tree().process_frame
	suite._check(f.clip != &"" and String(f.clip) == f.describe()["clip"], "pose moves the clip from the speed (%s)" % f.clip)
	suite._check(is_equal_approx(f.rotation.y, 0.5) and f.global_position.distance_to(Vector3(2.9, 0, 2)) < 0.01,
		"pose places and turns it")
	await _check_batched()
	var keys := f.describe().keys()
	suite._check(keys.has("art") and keys.has("atlas") and keys.has("visible") and keys.has("clip") and keys.has("at"),
		"describe has art, atlas, visible, clip and at")

	f.held_scale = 2.4
	f.auto_animate = true
	f.build(1.8, GSPlayerFigure.ATLASES[2])
	suite._check(f.person != first and (not is_instance_valid(first) or first.is_queued_for_deletion()),
		"a rebuild replaces the person")
	suite._check(is_equal_approx(f.person.held_scale, 2.4) and f.person.auto_animate and f.clip == &"",
		"held_scale and auto_animate reach the new person, the clip starts over")
	f.queue_free()


## Two figures built alike, one posed alone and one queued on a [GSHumanoidFigureBatch] and flushed, pose alike frame by frame.
func _check_batched() -> void:
	var alone := GSPlayerFigure.new()
	var queued := GSPlayerFigure.new()
	suite.add_child(alone)
	suite.add_child(queued)
	alone.build(1.8, GSPlayerFigure.ATLASES[0], Color.RED)
	queued.build(1.8, GSPlayerFigure.ATLASES[0], Color.RED)
	var batch := GSHumanoidFigureBatch.new()
	var worst := 0.0
	var clips_match := true
	var flushed := 0
	for i in 30:
		var at := Vector3(0.1 * i, 0.0, 3.0)
		var speed := 1.5 if i < 15 else 5.0
		alone.pose(at, 0.3, speed)
		queued.pose(at, 0.3, speed, batch)
		if i == 0:
			suite._check(batch.queued() == 1, "pose with a batch queues the person instead of animating it")
		flushed += batch.flush()
		worst = maxf(worst, Motion.gap(alone.person.skeleton(), queued.person.skeleton()))
		clips_match = clips_match and alone.clip == queued.clip
		await suite.get_tree().process_frame
	suite._check(flushed == 30 and batch.queued() == 0 and worst == 0.0 and clips_match and queued.clip != &"",
		"a figure posed through a batch and flushed poses like one posed alone (%d flushed, worst bone gap %s, clip %s, native batch %s)"
		% [flushed, String.num_scientific(worst), queued.clip, GSHumanoidNativeLegs.batches()])
	await _check_listed_twice(alone.person, queued.person)
	alone.queue_free()
	queued.queue_free()


## A caller whose budget carries a figure over lists it again: the call poses it once, over the summed time.
func _check_listed_twice(alone: GSHumanoidFigure, queued: GSHumanoidFigure) -> void:
	var batch := GSHumanoidFigureBatch.new()
	var figures: Array[GSHumanoidFigure] = [queued, queued]
	var speeds := PackedFloat64Array([4.0, 4.0])
	var deltas := PackedFloat64Array([1.0 / 60.0, 1.0 / 60.0])
	var worst := 0.0
	for i in 30:
		alone.animate(4.0, 2.0 / 60.0)
		batch.animate_all(figures, speeds, deltas)
		worst = maxf(worst, Motion.gap(alone.skeleton(), queued.skeleton()))
		await suite.get_tree().process_frame
	suite._check(worst == 0.0, "a figure listed twice in one call is posed once over both times (worst bone gap %s)"
		% String.num_scientific(worst))
