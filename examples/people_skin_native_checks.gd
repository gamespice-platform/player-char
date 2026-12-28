extends RefCounted

## The people suite's native skin section: a limb GameSpice Sim bakes out of a figure is the one the script bakes, and the
## game's own rules and materials still decide the pieces with native on. It fails without the native class outside CI.

var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("a native limb bake is the script's")
	var there := GSSkinSurfaces.available()
	suite._check(there or OS.has_environment("CI"), "GSSimSkinMesh is loaded (library %s)" % there)
	var was := GSSkinSurfaces.native
	var figure := _figure()
	var skinned := GSRagdollScan.skinned_meshes(figure)
	var skeleton := figure.skeleton()
	var same := not skinned.is_empty()
	var baked := 0
	for role: int in [GSPlayerRagdoll.Role.HEAD, GSPlayerRagdoll.Role.ARM_L, GSPlayerRagdoll.Role.LEG_R]:
		var bones := GSPlayerBodyBreak.bones_of_role(skeleton, role)
		for mesh in skinned:
			var sides: Array[MeshInstance3D] = []
			for native: bool in [false, true]:
				GSSkinSurfaces.native = native
				GSSkinSurfaces.forget(mesh.mesh)
				sides.append(GSPlayerBodyBreak.bake_bones(mesh, skeleton, bones))
			same = same and _alike(sides[0], sides[1])
			for side in sides:
				if side != null:
					baked += 1
					side.free()
	suite._check(same and baked > 0, "head, arm and leg bake alike in script and native (%d pieces)" % baked)

	GSSkinSurfaces.native = true
	var paint := StandardMaterial3D.new()
	for mesh in skinned:
		mesh.material_override = paint
	var world := Node3D.new()
	suite.add_child(world)
	var rules := GSPlayerBreakRules.new()
	rules.mode = GSPlayerBreakRules.Mode.EXPLODE
	rules.criticals_only = false
	rules.limb_names = PackedStringArray(["head"])
	var broken := GSPlayerBodyBreak.break_apart(figure, world, rules, Vector3.ZERO, Vector3.FORWARD, 5, true, true)
	var painted := broken != null
	if broken != null:
		for mesh in GSPlayerBodyBreak.visible_meshes(broken):
			# The override draws the skin, surface by surface where the piece has a lid of its own.
			var drawn := 0
			for surface in mesh.mesh.get_surface_count():
				if mesh.get_active_material(surface) == paint:
					drawn += 1
			painted = painted and drawn > 0
	suite._check(broken != null and broken.piece_count() > 0 and broken.piece_count() <= skinned.size(),
			"a game's limb_names still pick what comes off with native on")
	suite._check(painted, "and its own material still draws the piece")
	if there:
		suite._check(_lids(broken, rules.cap_color) > 0, "with the cut lidded in flesh, not painted over")
	for mesh in skinned:
		mesh.material_override = null
	var open := GSPlayerBodyBreak.break_apart(figure, world, rules, Vector3.ZERO, Vector3.FORWARD, 5, true, true)
	var lids := _lids(open, rules.cap_color)
	if there:
		suite._check(lids > 0, "without one, the cut is lidded in the rules' cap colour (%d)" % lids)
		var stumps := _stumps(skeleton)
		figure.mend()
		suite._check(stumps > 0 and _stumps(skeleton) == 0, "the body left behind is capped too, until a mend (%d)" % stumps)
	GSSkinSurfaces.native = was
	GSSkinSurfaces.forget()
	world.free()
	figure.free()


func _lids(broken: GSPlayerBodyBreak, cap: Color) -> int:
	var lids := 0
	if broken == null:
		return lids
	for mesh in GSPlayerBodyBreak.visible_meshes(broken):
		for surface in mesh.mesh.get_surface_count():
			var flesh := mesh.get_active_material(surface) as StandardMaterial3D
			if flesh != null and flesh.albedo_color == cap:
				lids += 1
	return lids


func _stumps(skeleton: Skeleton3D) -> int:
	var found := 0
	for child in skeleton.get_children():
		found += 1 if child.has_meta(GSPlayerBodyBreak.STUMP) else 0
	return found


func _figure() -> GSHumanoidFigure:
	var figure := GSHumanoidFigure.new()
	suite.add_child(figure)
	figure.build(GSHumanoidLook.stock(3), 1.8)
	figure.animate(3.0, 0.1)
	return figure


## Whether both are missing, or both are the same piece in the same place, to the bit.
static func _alike(a: MeshInstance3D, b: MeshInstance3D) -> bool:
	if a == null or b == null:
		return a == b
	if a.position != b.position or a.mesh.get_surface_count() != b.mesh.get_surface_count():
		return false
	for surface in a.mesh.get_surface_count():
		if a.mesh.surface_get_arrays(surface) != b.mesh.surface_get_arrays(surface):
			return false
	return true
