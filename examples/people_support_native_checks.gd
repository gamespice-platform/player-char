extends RefCounted

## The people suite's native-support section: the figure whose support hand and overlays are drawn in GameSpice Sim is drawn
## as the script's, bone for bone, one at a time and batched. It fails without the native classes: a skipped half would hide
## a missing library. CI has no gs-sim and compares script with script.

const Motion := preload("people_native_motion.gd")
const DELTA := 1.0 / 60.0

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("native support hand and overlays draw what the script draws")
	var there := GSHumanoidNativeSupport.available()
	suite._check(there or OS.has_environment("CI"), "GSSimSupportHand, GSSimFigureOverlay and GSSimFigureBatch.hold are loaded (library %s)" % there)
	if not there and not OS.has_environment("CI"):
		return
	await _pair(false, there)
	await _pair(true, there)


## A script-drawn and a native-drawn figure through the shared motion and [method _events], [param batched] or not.
func _pair(batched: bool, there: bool) -> void:
	var was := GSHumanoidNativeSupport.native
	var world := Node3D.new()
	suite.add_child(world)
	var pair: Array[GSHumanoidFigure] = []
	for native: bool in [false, true]:
		GSHumanoidNativeSupport.native = native
		pair.append(Motion.figure(world))
	GSHumanoidNativeSupport.native = was
	var sides := pair[0]._hold_n == null and pair[0]._overlay_n == null and (pair[1]._hold_n != null) == there and (pair[1]._overlay_n != null) == there
	var gaps := 0
	var grips := 0
	var wrapped := 0
	var overlaid := 0
	for i in Motion.FRAMES * 2:
		await suite.get_tree().process_frame
		var frame := i % Motion.FRAMES
		for f in pair:
			_events(f, i)
			f.set_motion(Motion.motion(frame))
			if not batched:
				f.animate(Motion.speed(frame), DELTA)
		if batched:
			GSHumanoidFigureBatch.animate_all(pair, PackedFloat64Array([Motion.speed(frame), Motion.speed(frame)]), PackedFloat64Array([DELTA, DELTA]))
		gaps += int(Motion.gap(pair[0].skeleton(), pair[1].skeleton()) != 0.0)
		grips += int(pair[0].carry.support_grip != pair[1].carry.support_grip or pair[0].carry.eased != pair[1].carry.eased)
		wrapped += int(pair[1]._wrap_w > 0.0)
		overlaid += int(pair[1]._overlay_wrote)
	suite._check(sides and gaps == 0 and grips == 0 and wrapped > 0 and (overlaid > 0) == there,
		"%s: %d frames, hand closed on %d, overlay on %d: %d poses and %d grips differ"
		% ["batched" if batched else "one at a time", Motion.FRAMES * 2, wrapped, overlaid, gaps, grips])
	world.queue_free()
	await suite.get_tree().process_frame


## A foregrip in reach, past the arm and gone again, a cup grip, a reload, and every kind of overlay, at their frames.
static func _events(f: GSHumanoidFigure, i: int) -> void:
	if i < 60 or (i >= 180 and i < 300):
		var ahead := 0.45 if i < 200 else 0.75
		f.set_support_grip(f.global_transform * Vector3(0.0, 1.35, -ahead))
	elif i == 60 or i == 300:
		f.set_support_grip(Vector3.INF)
	match i:
		40, 215, 226:
			f.swing()
		90, 260:
			f.flinch()
		120:
			f.play_action(&"wave", true)
		170:
			f.stop_action()
		310:
			f.carry.set_class(&"pistol")
		370:
			f.carry.set_class(&"sniper")
		400:
			f.set_hold(GSHumanoidFigure.Hold.NONE)
		420:
			f.set_hold(GSHumanoidFigure.Hold.GUN)
	f.carry.reload = clampf((i - 270) / 20.0, 0.0, 1.0) if i >= 270 and i < 295 else 0.0
