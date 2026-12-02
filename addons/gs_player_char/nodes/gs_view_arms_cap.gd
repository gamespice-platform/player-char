extends RefCounted

## Closes the first-person sleeve where the shoulder is cut away, split out of the arms mesh build. By path: no global name for a helper.
##
## The kit's sleeves are open tubes and the shoulder cap shares its weights with the torso, so it is dropped (it stretched into torn flaps
## when the arm reaches out to a grip). Dropping it leaves the sleeve's end open, and the support arm of a two-handed gun swings that end
## into view as a hollow ring. This removes the triangles in the cut region and fans a cap across each rim that is left, skinned and
## coloured as the rim, so the sleeve ends in a solid face.

## The cut region in rest space, as [constant GSViewArmsMaterial] discards it: |x| below CUT_X and y above CUT_Y.
const CUT_X := 0.30
const CUT_Y := 0.78
## The kit's right upper arm, shoulder to elbow at rest along x, and where its shoulder starts: [method cut_for] scales the region
## from these onto a registered body, whose arms are shorter and higher (the kit's region took a team body's whole upper arm).
const KIT_UPPER_ARM := 0.233
const KIT_SHOULDER := Vector2(0.185, 0.883)


## The cut region for a body whose right upper arm starts at [param shoulder] and whose elbow is at [param elbow] (rest positions):
## the kit's region, moved and scaled by the upper arm's length. The kit's own bones give [constant CUT_X], [constant CUT_Y].
static func cut_for(shoulder: Vector3, elbow: Vector3) -> Vector2:
	var length := absf(elbow.x - shoulder.x)
	if length < 0.05:
		return Vector2(CUT_X, CUT_Y)
	var s := length / KIT_UPPER_ARM
	# The kit's own arm (within a few millimetres) keeps the shader's exact region, so the two never disagree on it.
	if absf(s - 1.0) < 0.02 and absf(absf(shoulder.x) - KIT_SHOULDER.x) < 0.005:
		return Vector2(CUT_X, CUT_Y)
	return Vector2(absf(shoulder.x) + (CUT_X - KIT_SHOULDER.x) * s, shoulder.y - (KIT_SHOULDER.y - CUT_Y) * s)


## [param arrays] (an indexed surface's, with the rest positions in CUSTOM0) less the triangles touching the cut region, plus a cap on
## each rim that leaves open. Returns [param arrays] as is when nothing is cut. [param cut] is the region's |x| and y bounds
## ([method cut_for] for a body other than the kit's).
static func cut_and_cap(arrays: Array, cut: Vector2 = Vector2(CUT_X, CUT_Y)) -> Array:
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var rest = arrays[Mesh.ARRAY_CUSTOM0]
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n := verts.size()
	if index.size() < 3 or n == 0 or not rest is PackedFloat32Array or rest.size() < n * 4:
		return arrays

	var inside := PackedByteArray()
	inside.resize(n)
	for v in n:
		# Hand vertices (w >= 1.5) are never cut, as in the shader.
		if rest[v * 4 + 3] < 1.5 and absf(rest[v * 4]) < cut.x and rest[v * 4 + 1] > cut.y:
			inside[v] = 1

	var kept := PackedInt32Array()
	# Directed edges of the kept triangles that border a removed one, and the removed side's points.
	var rim := {}
	var kept_edges := {}
	var removed_edges := {}
	var removed_sum := Vector3.ZERO
	var removed_count := 0
	for t in range(0, index.size() - 2, 3):
		var a := index[t]
		var b := index[t + 1]
		var c := index[t + 2]
		if inside[a] == 1 or inside[b] == 1 or inside[c] == 1:
			for pair in [[a, b], [b, c], [c, a]]:
				removed_edges[_key(pair[0], pair[1])] = true
			for k in [a, b, c]:
				if inside[k] == 1:
					removed_sum += verts[k]
					removed_count += 1
			continue
		kept.append_array(index.slice(t, t + 3))
		for pair in [[a, b], [b, c], [c, a]]:
			var key := _key(pair[0], pair[1])
			kept_edges[key] = kept_edges.get(key, 0) + 1
			rim[key] = Vector2i(pair[0], pair[1])
	if removed_count == 0:
		return arrays

	# A rim edge is a kept edge on one triangle only that a removed triangle also has. Welded copies of a vertex (a UV seam) make the
	# rim match by position, not index.
	var by_point := {}
	for key in removed_edges:
		by_point[_point_key(verts[key.x], verts[key.y])] = true
	var open_edges: Array[Vector2i] = []
	for key in kept_edges:
		if kept_edges[key] == 1 and (removed_edges.has(key) or by_point.has(_point_key(verts[key.x], verts[key.y]))):
			open_edges.append(rim[key])

	var out := arrays.duplicate()
	if open_edges.is_empty():
		out[Mesh.ARRAY_INDEX] = kept
		return out
	var toward := removed_sum / removed_count
	return _cap(out, kept, open_edges, toward)


## Fans a cap across each loop of [param open_edges], its face toward [param toward] (the removed side).
static func _cap(arrays: Array, kept: PackedInt32Array, open_edges: Array[Vector2i], toward: Vector3) -> Array:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var append_from := verts.size()
	var added := 0
	var plan: Array = []
	for loop in _loops(verts, open_edges):
		var centre := Vector3.ZERO
		for v in loop:
			centre += verts[v]
		centre /= loop.size()
		var face := toward - centre
		if face.length_squared() < 1e-12:
			continue
		face = face.normalized()
		plan.append([loop, centre, face, append_from + added])
		added += loop.size() + 1
	if plan.is_empty():
		arrays[Mesh.ARRAY_INDEX] = kept
		return arrays
	_append_vertices(arrays, plan, append_from, added)
	arrays[Mesh.ARRAY_INDEX] = _fans(kept, plan, arrays[Mesh.ARRAY_VERTEX])
	return arrays


## The closed loops of [param open_edges] as vertex index lists, chained by position so a seam's twin vertices join one loop.
static func _loops(verts: PackedVector3Array, open_edges: Array[Vector2i]) -> Array:
	var next := {}
	for e in open_edges:
		var from := _p(verts[e.x])
		if not next.has(from):
			next[from] = []
		next[from].append(e)
	var used := {}
	var loops: Array = []
	for e in open_edges:
		if used.has(e):
			continue
		var loop: Array[int] = []
		var cur := e
		while not used.has(cur):
			used[cur] = true
			loop.append(cur.x)
			var step: Variant = null
			for cand in next.get(_p(verts[cur.y]), []):
				if not used.has(cand):
					step = cand
					break
			if step == null:
				break
			cur = step
		if loop.size() >= 3:
			loops.append(loop)
	return loops


## Grows every array by [param added] vertices: each loop's rim copies then its centre, which takes the first rim vertex's weights, uv and
## colour (a sleeve end is one bone's, one colour).
static func _append_vertices(arrays: Array, plan: Array, append_from: int, added: int) -> void:
	for a in arrays.size():
		var src = arrays[a]
		if a == Mesh.ARRAY_INDEX or not (src is PackedVector3Array or src is PackedFloat32Array or src is PackedVector2Array or src is PackedInt32Array or src is PackedColorArray):
			continue
		var w: int = src.size() / append_from
		var grown = src.duplicate()
		grown.resize(src.size() + added * w)
		var at := append_from
		for item in plan:
			var loop: Array = item[0]
			for slot in loop.size() + 1:
				var from: int = loop[slot] if slot < loop.size() else loop[0]
				for k in w:
					grown[at * w + k] = src[from * w + k]
				if a == Mesh.ARRAY_VERTEX and slot == loop.size():
					grown[at] = item[1]
				elif a == Mesh.ARRAY_NORMAL:
					grown[at] = item[2]
				elif a == Mesh.ARRAY_TANGENT:
					for k in w:
						grown[at * w + k] = 0.0
					grown[at * w] = 1.0
					grown[at * w + 3] = 1.0
				elif a == Mesh.ARRAY_CUSTOM0 and slot == loop.size():
					# The centre's rest position is the rim's own, so the cut test never drops the cap.
					for k in 3:
						grown[at * w + k] = src[loop[0] * w + k]
				at += 1
		arrays[a] = grown


## [param kept] plus a fan per planned loop, wound to agree with the loop's face normal.
static func _fans(kept: PackedInt32Array, plan: Array, grown_verts: PackedVector3Array) -> PackedInt32Array:
	var tris := kept
	for item in plan:
		var loop: Array = item[0]
		var face: Vector3 = item[2]
		var base: int = item[3]
		var centre_at: int = base + loop.size()
		for i in loop.size():
			var pi := base + i
			var pj := base + (i + 1) % loop.size()
			var n := (grown_verts[pi] - grown_verts[centre_at]).cross(grown_verts[pj] - grown_verts[centre_at])
			if n.dot(face) >= 0.0:
				tris.append_array(PackedInt32Array([centre_at, pi, pj]))
			else:
				tris.append_array(PackedInt32Array([centre_at, pj, pi]))
	return tris



static func _key(a: int, b: int) -> Vector2i:
	return Vector2i(mini(a, b), maxi(a, b))


static func _p(v: Vector3) -> Vector3i:
	return Vector3i(roundi(v.x * 10000.0), roundi(v.y * 10000.0), roundi(v.z * 10000.0))


static func _point_key(a: Vector3, b: Vector3) -> Array:
	var pa := _p(a)
	var pb := _p(b)
	return [pa, pb] if (pa.x * 73856093 ^ pa.y * 19349663 ^ pa.z * 83492791) < (pb.x * 73856093 ^ pb.y * 19349663 ^ pb.z * 83492791) else [pb, pa]
