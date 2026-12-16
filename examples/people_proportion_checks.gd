extends RefCounted

## Body proportions as ratios to height, so a thin or stick-figure body fails a machine check instead of an
## owner's eye. Bodies are measured from their rest-pose vertices: chest depth (front to back through the
## torso), trunk width at the chest (arms excluded by the |x| window) and hip width. Floors are game-soldier
## anthropometrics: chest depth >= 0.115 h, trunk width >= 0.19 h, hip width >= 0.17 h.
##
## Ratios to height pass a body that is thin only beside its hull: Fatal Contact stands a person 1.37 m tall in a 0.61 m
## wide hull (72 by 32 map units), so a trunk of 0.24 h fills 54% of it and the capsule reads as a thin person in a fat shell.
## The second gate is that fill: trunk width as drawn (with [member GSHumanoidFigure.girth]) over the hull's width. The old
## build (girth 1) must fail it and Fatal Contact's girth must pass, so the number is a gate and not a printout.

const STOCK := ["matt", "lis", "sam", "shaun"]
const MIN_CHEST_DEPTH := 0.115
const MIN_TRUNK_WIDTH := 0.19
const MIN_HIP_WIDTH := 0.17
## Fatal Contact's hull: standing height and radius in metres (72 and 16 map units at 0.01905 m).
const HULL_HEIGHT := 1.3716
const HULL_RADIUS := 0.3048
## The share of the hull's width the trunk must fill (a shooter's player model fills 0.7 to 0.8 of its hull).
const MIN_HULL_FILL := 0.62
## The girth Fatal Contact draws its people at.
const GAME_GIRTH := 1.2
var suite: Node


func _init(host: Node) -> void:
	suite = host


func run() -> void:
	suite._section("body proportions against height (width and depth floors)")
	for id in STOCK:
		_body(StringName(id), GSHumanoidAssets.body_path(StringName(id)))
		_hull(StringName(id), GSHumanoidAssets.body_path(StringName(id)))
	_girth_drawn()


## Measures one body; returns the ratio dictionary (empty when the model is not there).
func measure(path: String) -> Dictionary:
	var packed := GSHumanoidAssets.load_model(path)
	if packed == null:
		return {}
	var root := packed.instantiate()
	var verts := PackedVector3Array()
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var arr := mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			verts.append_array(arr[Mesh.ARRAY_VERTEX])
	root.free()
	if verts.is_empty():
		return {}
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for v in verts:
		lo = lo.min(v)
		hi = hi.max(v)
	var h := hi.y - lo.y
	var cx := 0.5 * (lo.x + hi.x)
	var chest := _extent(verts, lo.y + 0.64 * h, lo.y + 0.72 * h, cx, 0.13 * h)
	var hips := _extent(verts, lo.y + 0.48 * h, lo.y + 0.54 * h, cx, 0.20 * h)
	return {"height": h, "chest_depth": chest.z / h, "trunk_width": chest.x / h, "hip_width": hips.x / h}


## Trunk width over hull width for a body drawn [param height] tall at [param girth] in a hull of [param radius].
static func hull_fill(trunk_width_ratio: float, height: float, girth: float, radius: float) -> float:
	return trunk_width_ratio * height * girth / (2.0 * radius)


func _hull(id: StringName, path: String) -> void:
	var m := measure(path)
	if m.is_empty():
		return
	var old := hull_fill(m["trunk_width"], HULL_HEIGHT, 1.0, HULL_RADIUS)
	var now := hull_fill(m["trunk_width"], HULL_HEIGHT, GAME_GIRTH, HULL_RADIUS)
	print("HULL_FILL ", id, " girth 1: ", old, " girth ", GAME_GIRTH, ": ", now)
	suite._check(old < MIN_HULL_FILL, "%s at its own build fills %.2f of the hull: thin, under %.2f" % [id, old, MIN_HULL_FILL])
	suite._check(now >= MIN_HULL_FILL, "%s at girth %.1f fills %.2f of the hull, at least %.2f" % [id, GAME_GIRTH, now, MIN_HULL_FILL])


## The girth is drawn: the body is that much wider, a third of that deeper, and no taller.
func _girth_drawn() -> void:
	var widths: Array[Vector3] = []
	for g in [1.0, GAME_GIRTH]:
		var f := GSHumanoidFigure.new()
		f.girth = g
		suite.add_child(f)
		f.build(GSHumanoidLook.stock(9), HULL_HEIGHT)
		var basis: Basis = f.get_node("Body").transform.basis
		widths.append(Vector3(basis.x.length(), basis.y.length(), basis.z.length()))
		f.queue_free()
	suite._check(is_equal_approx(widths[1].x / widths[0].x, GAME_GIRTH) and is_equal_approx(widths[1].z / widths[0].z, 1.0 + (GAME_GIRTH - 1.0) * GSHumanoidFigure.DEPTH_GIRTH) and is_equal_approx(widths[1].y, widths[0].y),
		"girth %.1f widens the drawn body by that much, deepens it by DEPTH_GIRTH of it (the stride runs along the depth) and leaves its height (%s)" % [GAME_GIRTH, str(widths)])


func _extent(verts: PackedVector3Array, y0: float, y1: float, cx: float, half: float) -> Vector3:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for v in verts:
		if v.y >= y0 and v.y <= y1 and absf(v.x - cx) <= half:
			lo = lo.min(v)
			hi = hi.max(v)
	return hi - lo if lo.x != INF else Vector3.ZERO


func _body(id: StringName, path: String) -> void:
	var m := measure(path)
	if m.is_empty():
		suite._check(false, "%s: model %s not loadable" % [id, path])
		return
	print("PROPORTION ", id, " ", m)
	suite._check(m["chest_depth"] >= MIN_CHEST_DEPTH, "%s chest depth %.3f h >= %.3f" % [id, m["chest_depth"], MIN_CHEST_DEPTH])
	suite._check(m["trunk_width"] >= MIN_TRUNK_WIDTH, "%s trunk width %.3f h >= %.3f" % [id, m["trunk_width"], MIN_TRUNK_WIDTH])
	suite._check(m["hip_width"] >= MIN_HIP_WIDTH, "%s hip width %.3f h >= %.3f" % [id, m["hip_width"], MIN_HIP_WIDTH])
