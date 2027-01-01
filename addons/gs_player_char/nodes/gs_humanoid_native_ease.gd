class_name GSHumanoidNativeEase
extends RefCounted

## [GSHumanoidCarryPose]'s finger and gun-arm ease in GameSpice Sim: one `GSSimFingerEase` per carry owns the rotations
## last drawn, the time left and the loop over the bones. Without the class nothing eases.

const EASE_CLASS := &"GSSimFingerEase"


## A carry's native ease for the bones [param names] (the one at [param upper] brings its parent), or null without the class.
# hot-script: rules runs once at load or setup: shared native object made or fetched once. Per-tick work here: WRITE IT IN RUST.
static func make(names: Array[String], upper: int) -> RefCounted:
	if not ClassDB.class_exists(EASE_CLASS):
		return null
	var ease: RefCounted = ClassDB.instantiate(EASE_CLASS)
	ease.call(&"set_names", PackedStringArray(names), upper)
	return ease
