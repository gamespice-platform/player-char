extends "gs_player_ragdoll_native.gd"

## [GSPlayerRagdoll]'s drawing between physics steps. The parts move once a physics tick (66 Hz in
## Fatal Contact), so on a faster screen a body drawn only then moves in visible steps. Every frame
## draws the bones and meshes between the last two steps instead; the parts themselves are untouched.

## False draws a body only where its last physics step left it (the baseline a suite compares with).
static var smooth := true
## False holds a body still for a step when it dies and when a face plant goes limp (the baseline a suite
## compares with): there was no step to draw within yet.
static var seeded := true
## A body is drawn this many steps ahead of its interpolation as it dies, so it leaves the pose it was
## killed in at once, and loses the lead over LEAD_STEPS steps.
const LEAD := 1.0
const LEAD_STEPS := 8.0

# The native poser holding every part's place before the last step and after it; null while no step is kept.
var _keeper: Object = null
var _frame_cost: Script = GSFrameCost
# Whether that poser has the rigid meshes too.
var _keeper_copies := false
# Physics steps noted since the body died; the lead runs out over them.
var _steps_noted := 0


## [param fraction] with the lead added: [constant LEAD] steps at death, none after LEAD_STEPS.
# hot-script: one sum a body a frame, handed to the library's pose_between; a call for it would cost more
## Notes where a physics step left the parts; the first note after a change of parts has no step before it.
# hot-script: hook the first step of a set of parts and a body come to rest; GSSimRagdollStep notes every other step
func _note_step() -> void:
	GSSimRagdollBodies.note_step(self)


## Gives new parts a last step to be drawn within: [param carried] by the one piece they were, or where their own
## speed had them one and two steps ago. Unseeded, both ends are where they are.
# hot-script: hook runs once, when a body starts falling or a face plant goes limp
## Where [param part] was [param seconds] ago at the speed it has now.
# hot-script: runs once a part, when a body starts falling
## Gives [member _keeper] the rigid meshes and where each hangs on its part.
# hot-script: runs once, when a body starts falling
# hot-script: runs once, when a body stops falling
func _forget_steps() -> void:
	if _keeper != null:
		_keeper.forget_between()
		_keeper = null
		_keeper_copies = false


func _drop_poser() -> void:
	super()
	_forget_steps()
