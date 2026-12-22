extends RefCounted

## The people suite's native finger-ease section: two figures run one motion script with weapon-class changes, the gun put
## away and taken out, and a resume, one easing its fingers and gun arm in script and one in GameSpice Sim's
## [code]GSSimFingerEase[/code] ([GSHumanoidNativeEase]). Every bone pose must be the same each frame. With no library it
## says so and passes; [code]GS_SIM_REQUIRE_NATIVE=1[/code] (CI) fails instead.

const Motion := preload("people_native_motion.gd")

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("native finger ease draws the pose the script ease draws")
	var was := GSHumanoidNativeEase.native
	var required := OS.get_environment("GS_SIM_REQUIRE_NATIVE") == "1"
	var world := Node3D.new()
	suite.add_child(world)
	var pair: Array[GSHumanoidFigure] = []
	for native: bool in [false, true]:
		GSHumanoidNativeEase.native = native
		var f := Motion.figure(world)
		f.set_motion(Motion.motion(0))
		f.animate(0.0, 1.0 / 60.0)
		pair.append(f)
	var native := pair[1].carry._ease != null
	var gaps := 0
	var grips := 0
	var eased := 0
	for i in Motion.FRAMES:
		await suite.get_tree().process_frame
		for f in pair:
			_events(f, i)
			f.set_motion(Motion.motion(i))
			f.animate(Motion.speed(i), 1.0 / 60.0)
		eased += int(pair[0].carry.eased)
		gaps += int(Motion.gap(pair[0].skeleton(), pair[1].skeleton()) != 0.0 or pair[0].carry.eased != pair[1].carry.eased)
		grips += int(pair[0].carry.support_grip != pair[1].carry.support_grip)
	GSHumanoidNativeEase.native = was
	suite._check((native and pair[0].carry._ease == null and gaps == 0 and grips == 0 and eased > 0) or (not native and not required),
		"%d frames, %d eased: %d poses and %d support grips differ%s"
		% [Motion.FRAMES, eased, gaps, grips, "" if native else "; native half skipped, no library"])
	world.queue_free()
	await suite.get_tree().process_frame


static func _events(f: GSHumanoidFigure, i: int) -> void:
	match i:
		20:
			f.carry.set_class(&"pistol")
		50, 185:
			f.carry.set_class(&"rifle")
		60:
			f.set_hold(GSHumanoidFigure.Hold.NONE)
		85:
			f.set_hold(GSHumanoidFigure.Hold.GUN)
		130:
			f.carry.resume()
