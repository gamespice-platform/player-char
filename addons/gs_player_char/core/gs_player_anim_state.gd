class_name GSPlayerAnimState
extends GSAnimationLocomotion

## Which locomotion state a character is in, as a pure function of how it is moving.
##
## [GSAnimationLocomotion] under the name games and this addon's [GSPlayerAnimDriver] use, with one addition: the air
## state is held over the touch between two hops (feet on the floor for a moment, still moving), so a bunny hop does not
## show the run clip once a hop. GameSpice Sim's figure mind holds it the same way.


func _init() -> void:
	super()
	if _mind != null:
		_mind.hops = true


func _to_string() -> String:
	return "GSPlayerAnimState(%s)" % describe()
