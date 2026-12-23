## An uploaded humanoid model worn over a [GSHumanoidFigure] by [method GSHumanoidFigure.wear_model], whatever its own rig:
## it hangs under the figure's skeleton, scaled to the figure's height, and takes that skeleton's pose each step.
## The figure keeps its own skeleton, so clips, aim, hand mounts and hit zones are unchanged; only its mesh is hidden.
class_name GSHumanoidWorn
extends Node3D

const Actions := preload("../core/gs_humanoid_actions.gd")
const Upload := preload("../core/gs_humanoid_upload.gd")
## Set on the figure's own mesh while a worn model hides it: a corpse still copies that mesh.
const COVERED := &"gs_worn_over"
## A bone of the figure scaled under this is shot off or shrunk away; the model's follows.
const GONE := 0.01
## [method follow] in GameSpice Sim, and the methods a subclass may override that it does not call.
const NATIVE_CLASS := &"GSSimWornPose"
const HOOKS: PackedStringArray = ["follow", "_ground", "_under_hips"]

## Pose natively when the library is loaded. Read when a model is first posed: one already posed keeps its side.
static var native := true

## The model's own nodes.
var scene: Node3D = null
## Follow the parent skeleton every frame (a corpse's, which no figure steps).
var live := false

var _rig: Upload = null
var _kit_tall: float = 0.0
## Scene to kit frame.
var _facing := Basis.IDENTITY
var _size: float = 1.0
## Per used entry, parents first: its rest, its parent's place in this list, the kit bone that turns it (-1 none), and
## its turn undone at rest.
var _rest: Array[Transform3D] = []
var _parent := PackedInt32Array()
var _kit := PackedInt32Array()
var _undo: Array[Basis] = []
var _now: Array[Transform3D] = []
## What each used entry is: a node, or a bone of a skeleton.
var _nodes: Array[Node3D] = []
var _bone := PackedInt32Array()
var _hips := -1
var _hips_off := Vector3.ZERO
var _centre := Vector3.ZERO
## The kit bones read each step, parents first, and where each one's parent is in this list.
var _read := PackedInt32Array()
var _read_parent := PackedInt32Array()
var _pose: Array[Transform3D] = []
var _off := PackedByteArray()
## The kit's thighs and feet in [member _read], its hip centre and lowest ankle at rest.
var _thighs := PackedInt32Array()
var _kit_feet := PackedInt32Array()
var _kit_centre := Vector3.ZERO
var _kit_ankle: float = 0.0
## The model's soles: a used entry each and the point on it, and the lowest one's height at rest.
var _soles := PackedInt32Array()
var _sole_at: Array[Vector3] = []
var _sole_rest: float = 0.0
## This fit in GameSpice Sim, or null for the script; asked at the first step.
var _native: RefCounted = null
var _asked := false


## [param p_scene] (kept, and freed with the result) fitted to [param skeleton], a body [param kit_tall] skeleton units
## tall. Fails, freeing nothing, on a model with no mesh or fewer than [constant GSHumanoidActions.MIN_UPLOAD_BONES] humanoid bones.
static func make(p_scene: Node3D, skeleton: Skeleton3D, kit_tall: float) -> GSResult:
	if p_scene == null or skeleton == null or kit_tall <= 0.0:
		return GSResult.fail(GSError.CODE_STATE, "no model or no skeleton")
	var me := GSHumanoidWorn.new()
	var wrong := me._fit(p_scene, skeleton, kit_tall)
	if wrong != "":
		me.free()
		return GSResult.fail(GSError.CODE_INVALID, wrong)
	for player: Node in p_scene.find_children("*", "AnimationPlayer", true, false):
		player.get_parent().remove_child(player)
		player.free()
	me.name = "WornModel"
	me.scene = p_scene
	me.add_child(p_scene)
	return GSResult.success(me)


## The worn model under [param skeleton], or null.
static func on(skeleton: Node) -> GSHumanoidWorn:
	if skeleton != null:
		for child: Node in skeleton.get_children():
			if child is GSHumanoidWorn and not child.is_queued_for_deletion():
				return child as GSHumanoidWorn
	return null


## A corpse wears what [param source] wore: a copy under [param skeleton] that follows it by itself, over
## [param covers], the corpse's own meshes, which it hides. False when nothing was worn.
static func pass_on(source: Skeleton3D, skeleton: Skeleton3D, covers: Array[MeshInstance3D] = []) -> bool:
	var worn := on(source)
	if worn == null:
		return false
	worn._stand()
	var made := make(worn.scene.duplicate() as Node3D, skeleton, worn._kit_tall)
	worn.follow(source)
	if not made.ok:
		return false
	var twin := made.value as GSHumanoidWorn
	twin.live = true
	skeleton.add_child(twin)
	twin.follow(skeleton)
	for mesh in covers:
		mesh.visible = false
	return true


func _process(_delta: float) -> void:
	if live:
		follow(get_parent() as Skeleton3D)
	else:
		set_process(false)


## Takes the pose of [param skeleton] (the one it was made for, or a copy).
func follow(skeleton: Skeleton3D) -> void:
	if skeleton == null:
		return
	if not _asked:
		_asked = true
		_native = _to_native()
	if _native != null and _native.call(&"follow", skeleton):  # perf-lint: allow dynamic_call GameSpice Sim is optional, so its class is not typed
		return
	for i in _read.size():
		var bone := _read[i]
		var local := skeleton.get_bone_pose(bone)
		var up := _read_parent[i]
		var gone := absf(local.basis.x.x) + absf(local.basis.x.y) + absf(local.basis.x.z) < GONE
		_off[i] = 1 if gone or (up >= 0 and _off[up] == 1) else 0
		if gone:
			local.basis = skeleton.get_bone_rest(bone).basis
		_pose[i] = local if up < 0 else _pose[up] * local
	var centre := (_pose[_thighs[0]].origin + _pose[_thighs[1]].origin) * 0.5
	var back := _facing.transposed()
	var shift := back * (centre - _kit_centre) / _size
	for i in _rest.size():
		var up := _parent[i]
		var at := _rest[i] if up < 0 else _now[up] * _rest[i]
		var kit := _kit[i]
		if kit >= 0:
			at.basis = back * _pose[kit].basis.orthonormalized() * _undo[i]
			if i == _hips:
				at.origin = _centre + shift + at.basis * _hips_off
		_now[i] = at
	_ground()
	for i in _rest.size():
		if _kit[i] < 0:
			continue
		var up := _parent[i]
		var local := _now[i] if up < 0 else _now[up].affine_inverse() * _now[i]
		if _off[_kit[i]] == 1:
			local.basis = local.basis.scaled(Vector3.ONE * 0.001)
		if _bone[i] < 0:
			_nodes[i].transform = local
		else:
			(_nodes[i] as Skeleton3D).set_bone_pose(_bone[i], local)


## The fit handed to GameSpice Sim, or null when the script poses this model.
func _to_native() -> RefCounted:
	if not native or not ClassDB.class_exists(NATIVE_CLASS) or GSNativeHooks.overridden(self, GSHumanoidWorn, HOOKS, "worn model"):
		return null
	var ids := PackedInt64Array()
	for node in _nodes:
		ids.append(node.get_instance_id())
	var twin: RefCounted = ClassDB.instantiate(NATIVE_CLASS)
	twin.call(&"kit", _read, _read_parent, _thighs, _kit_feet, _kit_centre, _kit_ankle)
	var fits: bool = twin.call(&"model", ids, _bone, _rest, _parent, _kit, _undo, _facing, _size, _hips,
			PackedVector3Array([_hips_off, _centre]), _soles, PackedVector3Array(_sole_at), _sole_rest)
	return twin if fits else null


## Legs of another length than the kit's stand on the same floor: the hips move so the lower sole is where the kit's is.
func _ground() -> void:
	if _hips < 0 or _soles.is_empty() or _kit_feet.is_empty():
		return
	var kit := INF
	for i in _kit_feet:
		kit = minf(kit, _pose[i].origin.y)
	var own := INF
	for i in _soles.size():
		own = minf(own, (_facing * (_now[_soles[i]] * _sole_at[i])).y)
	var move := _facing.transposed() * Vector3(0.0, _sole_rest + (kit - _kit_ankle) / _size - own, 0.0)
	for i in range(_hips, _now.size()):
		if i == _hips or _under_hips(i):
			_now[i].origin += move


func _under_hips(i: int) -> bool:
	while i > _hips:
		i = _parent[i]
	return i == _hips


## The model's own nodes, handed back as the file has them; the caller owns them.
func take_scene() -> Node3D:
	_stand()
	var out := scene
	scene = null
	remove_child(out)
	return out


## Every node back where the file has it.
func _stand() -> void:
	for i in _rest.size():
		if _bone[i] < 0:
			_nodes[i].transform = _rest[i]


func _fit(p_scene: Node3D, skeleton: Skeleton3D, kit_tall: float) -> String:
	_kit_tall = kit_tall
	_rig = Upload.new()
	_rig.read_rig(p_scene)
	var bones := _rig._bones
	# A leg in one piece is named "leg", which reads as the shin; a trunk in one piece as nothing.
	for side: String in ["Left", "Right"]:
		if bones.has(side + "LowerLeg") and not bones.has(side + "UpperLeg"):
			bones[side + "UpperLeg"] = bones[side + "LowerLeg"]
			bones.erase(side + "LowerLeg")
		if bones.has(side + "LowerArm") and not bones.has(side + "UpperArm"):
			bones[side + "UpperArm"] = bones[side + "LowerArm"]
			bones.erase(side + "LowerArm")
	if not bones.has("Spine") and not bones.has("Chest"):
		for i in _rig._names.size():
			if _rig._names[i].to_lower() in ["torso", "body", "trunk"] and _rig._entry_nodes[i] != p_scene:
				bones["Chest"] = i
				break
	var named := 0
	for bone: String in bones:
		named += 1 if Actions.KIT_BONES.has(bone) else 0
	if named < Actions.MIN_UPLOAD_BONES:
		return "the model has too few humanoid bones (%d)" % named
	if not bones.has("Hips") and bones.has("LeftUpperLeg") and _rig._parents[bones["LeftUpperLeg"]] >= 0:
		bones["Hips"] = _rig._parents[bones["LeftUpperLeg"]]
	_rig.mark_used()

	var rest := _rig._places(null, 0.0)
	_facing = _rig._facing(rest)
	var box := _bounds(p_scene, rest)
	if box.size.y <= 1e-6:
		return "the model has no mesh"
	_size = kit_tall / box.size.y
	transform = Transform3D(_facing.scaled(Vector3.ONE * _size), Vector3(0.0, -box.position.y * _size, 0.0))
	return _join(skeleton, rest, box.position.y)


## The kit bone that turns each model bone, and what is read and written each step.
func _join(skeleton: Skeleton3D, rest: Array[Transform3D], floor_y: float) -> String:
	var bones := _rig._bones
	var drives := {}
	for bone: String in Actions.KIT_BONES:
		var from := bone
		if bone == "Chest" and bones.has("UpperChest"):
			from = "UpperChest"
		elif bone == "Chest" and not bones.has("Chest") and bones.has("Spine"):
			from = "Spine"  # one spine bone carries the arms: it takes the chest's turn
		var to := skeleton.find_bone("Body" if bone == "Hips" else String(Actions.KIT_BONES[bone]))
		if to >= 0 and bones.has(from):
			drives[bones[from]] = [to, bone]
	for side: String in ["Left", "Right"]:
		var foot := skeleton.find_bone("Foot." + side[0])
		if foot >= 0 and bones.has(side + "Foot"):
			drives[bones[side + "Foot"]] = [foot, side + "Foot"]

	var ends := [skeleton.find_bone("UpperLeg.L"), skeleton.find_bone("UpperLeg.R"), skeleton.find_bone("Foot.L"), skeleton.find_bone("Foot.R")]
	if ends[0] < 0 or ends[1] < 0:
		return "the figure's skeleton has no legs"
	var want := ends.filter(func(b: int) -> bool: return b >= 0)
	for entry: int in drives:
		want.append(drives[entry][0])
	var at := {}
	for bone: int in want:
		_need(skeleton, bone, at)
	_pose.resize(_read.size())
	_off.resize(_read.size())
	for i in _read.size():
		_pose[i] = skeleton.get_bone_rest(_read[i]) if _read_parent[i] < 0 else _pose[_read_parent[i]] * skeleton.get_bone_rest(_read[i])
	_thighs = PackedInt32Array([at[ends[0]], at[ends[1]]])
	_kit_centre = (_pose[_thighs[0]].origin + _pose[_thighs[1]].origin) * 0.5
	_kit_ankle = INF
	for foot: int in [ends[2], ends[3]]:
		if foot >= 0:
			_kit_feet.append(at[foot])
			_kit_ankle = minf(_kit_ankle, _pose[at[foot]].origin.y)

	var place := {}
	_centre = _rig._hip_centre(rest)
	for entry in _rig._used:
		var i := _rest.size()
		place[entry] = i
		_rest.append(_rig._rests[entry])
		_parent.append(place.get(_rig._parents[entry], -1))
		_nodes.append(_rig._entry_nodes[entry])
		_bone.append(_rig._entry_bones[entry])
		_now.append(rest[entry])
		if not drives.has(entry):
			_kit.append(-1)
			_undo.append(Basis.IDENTITY)
			continue
		var to: int = at[drives[entry][0]]
		_kit.append(to)
		_undo.append((_stood(String(drives[entry][1]), skeleton, at, rest) * _pose[to].basis.orthonormalized()).transposed() * _facing * rest[entry].basis)
		if bones.get("Hips", -1) == entry:
			_hips = i
			_hips_off = rest[entry].basis.inverse() * (rest[entry].origin - _centre)
	_sole_rest = INF
	for side: String in ["Left", "Right"]:
		for part: String in ["Foot", "LowerLeg", "UpperLeg"]:
			if bones.has(side + part):
				var entry: int = bones[side + part]
				var sole := _facing * rest[entry].origin
				if part != "Foot":
					sole.y = floor_y
				_soles.append(place[entry])
				_sole_at.append(rest[entry].affine_inverse() * (_facing.transposed() * sole))
				_sole_rest = minf(_sole_rest, sole.y)
				break
	return ""


## The turn that stands the kit's limb [param bone] the way the model's rests; no turn for the rest of the body.
func _stood(bone: String, skeleton: Skeleton3D, at: Dictionary, rest: Array[Transform3D]) -> Basis:
	var part := bone.trim_prefix("Left").trim_prefix("Right")
	if not Upload.LIMB_END.has(part):
		return Basis.IDENTITY
	var side := ".L" if bone.begins_with("Left") else ".R"
	var from := skeleton.find_bone(String(Actions.KIT_BONES[bone]))
	var end := skeleton.find_bone(String(Upload.KIT_LIMB_END[part]) + side)
	var want := _rig._limb_dir(bone, rest, _facing)
	if want == Vector3.ZERO:
		want = _reach_of(bone, rest)
	if end < 0 or want == Vector3.ZERO:
		return Basis.IDENTITY
	var now := (skeleton.get_bone_global_rest(end).origin - _pose[at[from]].origin).normalized()
	return Basis(Quaternion(now, want)) if now.dot(want) > -0.9999 else Basis(Vector3.BACK, PI)


## Which way an arm in one piece points: to the middle of its own mesh.
func _reach_of(bone: String, rest: Array[Transform3D]) -> Vector3:
	var entry: int = _rig._bones[bone]
	if _rig._entry_bones[entry] >= 0:
		return Vector3.ZERO
	var node := _rig._entry_nodes[entry]
	var mesh := node as MeshInstance3D
	var place := Transform3D.IDENTITY
	if mesh == null:
		for child: Node in node.get_children():
			if child is MeshInstance3D:
				mesh = child as MeshInstance3D
				place = mesh.transform
				break
	if mesh == null or mesh.mesh == null:
		return Vector3.ZERO
	return (_facing * (rest[entry].basis * (place * mesh.mesh.get_aabb().get_center()))).normalized()


func _need(skeleton: Skeleton3D, bone: int, at: Dictionary) -> int:
	if bone < 0:
		return -1
	if not at.has(bone):
		var up := _need(skeleton, skeleton.get_bone_parent(bone), at)
		at[bone] = _read.size()
		_read.append(bone)
		_read_parent.append(up)
	return at[bone]


## The meshes' box in the kit's frame, at rest.
func _bounds(p_scene: Node3D, _rest_places: Array[Transform3D]) -> AABB:
	var out := AABB()
	var first := true
	var meshes := p_scene.find_children("*", "MeshInstance3D", true, false)
	if p_scene is MeshInstance3D:
		meshes.append(p_scene)
	for mesh: MeshInstance3D in meshes:
		if mesh.mesh == null:
			continue
		var place := GSHumanoidFrames.to_model(mesh, null)
		var bones := mesh.get_node_or_null(mesh.skeleton) as Skeleton3D if mesh.skin != null and not mesh.skeleton.is_empty() else null
		if bones != null and mesh.skin.get_bind_count() > 0:
			# A skinned mesh is drawn where its binds put it, not where its node is.
			var name := mesh.skin.get_bind_name(0)
			var bone := bones.find_bone(name) if name != &"" else mesh.skin.get_bind_bone(0)
			if bone >= 0:
				place = GSHumanoidFrames.to_model(bones, null) * bones.get_bone_global_rest(bone) * mesh.skin.get_bind_pose(0)
		var box := Transform3D(_facing, Vector3.ZERO) * place * mesh.mesh.get_aabb()
		out = box if first else out.merge(box)
		first = false
	return out
