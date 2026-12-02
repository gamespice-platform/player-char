class_name GSPlayerFigure
extends Node3D

## Somebody ELSE, drawn: one of the family's people ([GSHumanoidFigure], the child [member person]) scaled to the
## player's hull, the side's colour on the top, turned where they look. Client side only; a server never builds one.
## The default every game's other players are drawn with: a game sets [member team_tint] (and [member held_scale],
## [member channel]) and extends it only for what it really adds (a weapon in the hand, blood, a hat).
##
## [b]Top level, placed by its caller every frame[/b] ([method pose]): the player node moves once a tick on a simulated
## player, and a body hung off it would step while the camera is blended. A game whose figure is carried by its player
## node instead turns [member top_level] off and [member auto_animate] on, and the person measures its own speed.
##
## The distance and off-screen animation throttle, the shadow, draw and LOD ranges are the person's own
## ([method GSHumanoidFigure.animate], `GSHumanoidFrames`, `GSHumanoidAssets`); nothing here repeats them. API level 53; the prewarm ([method warm_paths]) 63.

const CHANNEL := "gs.figure"

## The side's share of the top when a game sets none.
const STOCK_TEAM_TINT := 0.62

## The blocky kit's atlas letters a player can be, in the avatar documents' order.
const LETTERS: PackedStringArray = ["a", "b", "c", "e", "f", "k"]

## The atlas each person is named by, in [constant LETTERS] order. Only the letter is read
## ([method GSHumanoidLook.from_letter]): the people are coloured, not textured, so a path is a name and never loaded.
static var ATLASES: Array[String] = _atlases()

## How much of the side's colour goes on the top (0..1).
var team_tint: float = STOCK_TEAM_TINT

## The weapon mount's scale on the person; 0 keeps [member GSHumanoidFigure.held_scale]'s default.
var held_scale: float = 0.0

## Whether the person measures its own speed from how it moves ([member GSHumanoidFigure.auto_animate]), for a figure
## that is carried rather than posed. Read at [method build].
var auto_animate: bool = false

## The log channel a capsule stand-in is warned on.
var channel: String = CHANNEL

## Which atlas this figure wears, and the side colour on it. Read by the suites.
var atlas: String = ""
var team_colour: Color = Color.WHITE

## Whether the people's art loaded, or a capsule stands in.
var from_art: bool = false

## The clip playing, for the suites and [method describe]: the person's own, so a figure posed through a
## [GSHumanoidFigureBatch] reads it after the batch's [method GSHumanoidFigureBatch.flush].
## Empty until the built person is first posed.
var clip: StringName:
	get:
		return person.clip if person != null and _posed else &""

var _posed := false

## The person, under this node. A new one on every [method build]: whatever hung off the old one's hand goes with it.
var person: GSHumanoidFigure = null


func _init() -> void:
	top_level = true


static func _atlases() -> Array[String]:
	var out: Array[String] = []
	for letter in LETTERS:
		out.append("res://assets/kenney/characters/Textures/texture-%s.png" % letter)
	return out


## The look [param atlas_path]'s letter names (a stock look for one it does not), with [param colour] on the top
## [param tint] of the way; white leaves the top alone.
static func side_look(atlas_path: String, colour: Color, tint: float = STOCK_TEAM_TINT) -> GSHumanoidLook:
	var look := GSHumanoidLook.from_letter(atlas_path)
	if look == null:
		look = GSHumanoidLook.stock(hash(atlas_path))
	if colour != Color.WHITE:
		look = look.with_side(colour, tint)
	return look


## The models the first figure wearing each of [param atlases] loads on the frame it is built (its body's and the clip
## body's), for a loading-screen prewarm to load on the loader threads (`GSGameScenePrewarm.start`). The first person in
## buses-from-hell held a frame 500 ms on staging02 (model load, clip set, material compile; perf-first-spawn-1).
static func warm_paths(atlases: Array[String]) -> PackedStringArray:
	var out := PackedStringArray([GSHumanoidAssets.body_path(GSHumanoidAssets.CLIP_BODY)])
	for body in _warm_bodies(atlases):
		var path := GSHumanoidAssets.body_path(body)
		if not out.has(path):
			out.append(path)
	return out


## Each look's material ([method GSHumanoidAssets.material_for], shared by every figure in it), to be drawn under the
## cover so its shader compiles there. [param colour] and [param tint] as [method side_look] takes them.
static func warm_items(atlases: Array[String], colour: Color = Color.WHITE, tint: float = STOCK_TEAM_TINT) -> Array[Resource]:
	var out: Array[Resource] = []
	for atlas_path in atlases:
		var material := GSHumanoidAssets.material_for(side_look(atlas_path, colour, tint))
		if not out.has(material):
			out.append(material)
	return out


## Starts the shared clip set and each look's body retarget off the frame ([method GSHumanoidAssets.prepare_libraries]),
## once [method warm_paths] are loaded; the first [method build] then takes them finished.
static func warm_clips(atlases: Array[String]) -> void:
	GSHumanoidAssets.prepare_libraries(_warm_bodies(atlases))


static func _warm_bodies(atlases: Array[String]) -> Array[StringName]:
	var out: Array[StringName] = []
	for atlas_path in atlases:
		var body := side_look(atlas_path, Color.WHITE).body
		if not out.has(body):
			out.append(body)
	return out


## Builds the figure to stand [param height] metres tall, feet at this node's origin, as the person
## [param atlas_path]'s letter is, wearing [param colour] on the top.
func build(height: float, atlas_path: String, colour: Color = Color.WHITE) -> void:
	atlas = atlas_path
	team_colour = colour
	_posed = false
	var look := _look(atlas_path, colour)
	if person != null:
		remove_child(person)
		person.queue_free()
	person = GSHumanoidFigure.new()
	person.name = "Person"
	if held_scale > 0.0:
		person.held_scale = held_scale
	add_child(person)
	person.build(look, height)
	person.auto_animate = auto_animate
	from_art = person.from_art
	if not from_art:
		GSLog.warn(channel, "the person's art did not load; a capsule stands in", {"atlas": atlas.get_file()})
	_built(look)


## The look [method build] dresses the person in. Override for a game's own palette.
func _look(atlas_path: String, colour: Color) -> GSHumanoidLook:
	return side_look(atlas_path, colour, team_tint)


## After [method build] made a new [member person] wearing [param _look_used]: a game hangs its extras on it here.
func _built(_look_used: GSHumanoidLook) -> void:
	pass


## The drawn model, for a death that breaks it apart or falls. Null before [method build].
func body_node() -> Node3D:
	return person


## How the player moves besides its ground speed: `on_floor`, `vertical`, `crouched`, `downed` and the rest
## [method GSHumanoidFigure.set_motion] reads.
func set_motion(motion: Dictionary) -> void:
	if person != null:
		person.set_motion(motion)


## Puts the figure where this frame draws its player, facing [param yaw_radians], moving at [param speed] metres a
## second over the ground. Game time ([method GSHumanoidFigure.frame_delta]): a wall-clock step skates the feet.
## With [param batch] the person is queued on it instead of animated here: a game posing a crowd queues every figure
## and calls [method GSHumanoidFigureBatch.flush] once, which makes each native bone step once for all of them.
func pose(at: Vector3, yaw_radians: float, speed: float, batch: GSHumanoidFigureBatch = null) -> void:
	global_position = at
	rotation = Vector3(0.0, yaw_radians, 0.0)
	if person == null:
		return
	_posed = true
	if batch != null:
		batch.add(person, speed, person.frame_delta())
		return
	person.animate(speed, person.frame_delta())


## Turns the figure to face [param yaw_radians], for a figure that is carried rather than posed.
func face(yaw_radians: float) -> void:
	rotation = Vector3(0.0, yaw_radians, 0.0)


## The node a held thing hangs from, by mount name (`right_hand` and the rest): the person's. Null before [method build].
func attachment(point: StringName) -> Node3D:
	if person == null:
		return null
	return person.attachment(point)


## What the suites read. An extension adds its own keys to this one.
func describe() -> Dictionary:
	return {
		"art": from_art,
		"atlas": atlas.get_file(),
		"visible": visible,
		"clip": String(clip),
		"at": str(global_position.snapped(Vector3.ONE * 0.01)) if is_inside_tree() else "-",
	}
