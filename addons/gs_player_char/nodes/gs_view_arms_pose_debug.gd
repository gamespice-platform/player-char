class_name GSViewArmsPoseDebug
extends MeshInstance3D
## Draws what the held arms solve for, over everything: each grip socket (yellow), the hand target the IK aims at
## (cyan), a line from target to the hand that reached for it (red when off by more than [member tolerance]), and
## each arm bone's axes (x red, y green, z blue). Added by [member GSPlayerViewArms.debug_pose].

const ARM_BONES: Array[String] = ["UpperArm.R", "LowerArm.R", "Middle1.R", "UpperArm.L", "LowerArm.L", "Middle1.L"]

## Metres a hand may sit from its target before its line turns red.
var tolerance: float = 0.03
## Length of the drawn bone axes and socket crosses, metres.
var size: float = 0.03

var _mesh := ImmediateMesh.new()


func _init() -> void:
	name = "PoseDebug"
	mesh = _mesh
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.no_depth_test = true
	material.render_priority = 127
	material_override = material


## Redraws for this frame. [param pairs] holds [socket, target, hand bone] per hand, in world space.
func draw(skeleton: Skeleton3D, pairs: Array) -> void:
	GSSimViewArms.debug_pose(self, skeleton, pairs)
