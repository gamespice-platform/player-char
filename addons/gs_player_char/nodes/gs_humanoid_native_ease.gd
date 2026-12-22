class_name GSHumanoidNativeEase
extends RefCounted

## [GSHumanoidCarryPose]'s finger and gun-arm ease in GameSpice Sim: one `GSSimFingerEase` per carry owns the rotations
## last drawn, the time left and the loop over the bones. Without the class or with [member native] off the carry eases
## in script.

const EASE_CLASS := &"GSSimFingerEase"

## Ease natively. Read when a carry first measures a skeleton: a figure already drawn keeps the side it started on.
static var native := true


## A carry's native ease for the bones [param names] (the one at [param upper] brings its parent), or null for the script.
static func make(names: Array[String], upper: int) -> RefCounted:
	if not native or not ClassDB.class_exists(EASE_CLASS):
		return null
	var ease: RefCounted = ClassDB.instantiate(EASE_CLASS)
	ease.call(&"set_names", PackedStringArray(names), upper)
	return ease
