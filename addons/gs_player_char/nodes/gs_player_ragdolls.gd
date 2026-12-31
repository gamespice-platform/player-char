class_name GSPlayerRagdolls
extends Node3D

## Where a game's dead bodies lie: builds each from a death, keeps no more than the cap, passes their sounds on.
## One per world, placed by the game (no autoload). The cap is the lower of the server's and [member local_cap];
## the oldest body fades quickly. Use: `spawn(victim_figure, GSPlayerDeath.from_dict(info), victim_velocity)`.

const CHANNEL := "player.ragdoll"

## A body was built.
signal spawned(ragdoll: GSPlayerRagdoll)

var rules: GSPlayerRagdollRules = GSPlayerRagdollRules.new()

## The reactions a death's id is looked up in. The stock set unless a game adds its own; the
## weights here do not matter on a client (the server picked), only the poses and sounds.
var reactions: GSPlayerDeathReactions = GSPlayerDeathReactions.stock()

## This machine's own limit: -1 for [method default_local_cap], 0 = unlimited, else a body count.
var local_cap: int = -1

## Called as [code]sound_fn.call(id, position, volume)[/code] for each body's sound; GameSpice Audio's
## [code]GSAudioManager.play_at[/code] fits. Unset, sounds go only to the [signal sound] signal.
var sound_fn: Callable = Callable()

## Every body's sound, for a game that would rather listen than hand over a callable.
signal sound(id: StringName, position: Vector3, volume: float)

## How long an evicted body takes to fade.
const EVICT_FADE := 0.3

var _live: Array[GSPlayerRagdoll] = []
var _props: Array[RigidBody3D] = []
# The native tick of every body here (GSSimRagdollYard), made with the first; null with an older library.
var _yard: Node = null
var _body_native := GSSimRagdollBodies.new()


## Four on a machine that simulates physics on its only thread or is a phone; 0 (unlimited,
## the server's [member GSPlayerRagdollRules.max_count] decides) otherwise.
static func default_local_cap() -> int:
	if not GSPlatform.has_threads() or GSPlatform.is_mobile():
		return 4
	return 0


## The cap in force: the rules' and this machine's, the lower, where 0 on either side is no
## limit from that side. 0 = unlimited.
func cap() -> int:
	return cap_of(rules.max_count if rules != null else 8, local_cap)


## [param server_max] ([member GSPlayerRagdollRules.max_count]) and [param machine]
## ([member local_cap]: -1 for [method default_local_cap]) combined: the lower, 0 on either side
## meaning no limit from it. 0 = unlimited. For a game keeping its own bodies (a 2D fall).
static func cap_of(server_max: int, machine: int) -> int:
	var mine := machine if machine >= 0 else default_local_cap()
	if mine <= 0:
		return maxi(server_max, 0)
	if server_max <= 0:
		return mine
	return mini(server_max, mine)


## Builds a body for [param figure] dying as [param death] says. Returns it, or null when the
## style hides bodies or there was nothing to copy (and then the figure is hidden all the same
## when the style is HIDE).
func spawn(figure: Node3D, death: GSPlayerDeath, velocity: Vector3 = Vector3.ZERO) -> GSPlayerRagdoll:
	return _body_native.spawn(self, figure, death, velocity)


## Drops a copy of [param model] (a weapon's world model) as a physics prop that fades after
## [member GSPlayerRagdollRules.weapon_lifetime]. Null when off or the model has no mesh.
## Presentation only: nothing collides with it.
func drop_prop(model: Node3D, velocity: Vector3 = Vector3.ZERO) -> RigidBody3D:
	return _body_native.drop_prop(self, model, velocity)


## Applies a shot's impulse to the lying part nearest [param point] (within [param radius]); false
## unless [member GSPlayerRagdollRules.shootable]. With [param from], a part behind world
## geometry is skipped: the impact point sits on the wall a body lies against.
func shoot(point: Vector3, direction: Vector3, impulse: float = 4.0, radius: float = 0.6, from: Vector3 = Vector3.INF) -> bool:
	return _body_native.shoot(self, point, direction, impulse, radius, from)


## Bodies not yet fading, oldest first.
func _standing() -> Array[GSPlayerRagdoll]:
	var out: Array[GSPlayerRagdoll] = []
	for body in _live:
		if is_instance_valid(body) and not body.expiring:
			out.append(body)
	return out


func _reap() -> void:
	GSSimRagdollBodies.reap(self)


## Bodies lying about now, fading ones included.
func live() -> Array[GSPlayerRagdoll]:
	_reap()
	return _live.duplicate()


## Bodies not fading: the number the cap holds to.
func standing_count() -> int:
	_reap()
	return _standing().size()


## Builds one throwaway body off a stock skinned figure, far below the world, and frees it [param frames] frames later, so the first real death does not pay for first-use work (the physics bodies and joints, the script and shape setup: a 32 ms hitch in a web build). Call it under a loading cover; it neither emits [signal spawned] nor plays a sound, and no body is left in the yard.
func prewarm(frames: int = 2) -> void:
	if rules == null or not is_inside_tree() or rules.effective_style() == GSPlayerRagdollRules.Style.HIDE:
		return
	var figure := Node3D.new()
	figure.name = "RagdollPrewarm"
	add_child(figure)
	figure.global_position = Vector3(0.0, -4000.0, 0.0)
	# A real skinned figure, as a death builds: the skeleton copy, the jointed bones and the native pose are first-use work a box figure never reaches. One frame between the figure and the body keeps each step short.
	var person := GSHumanoidFigure.new()
	figure.add_child(person)
	person.build(GSHumanoidLook.stock(1), 1.8)
	if is_inside_tree():
		await get_tree().process_frame
	if not is_instance_valid(figure) or not figure.is_inside_tree():
		return
	var made := GSPlayerRagdoll.build(figure, self, rules, null, null)
	if is_inside_tree():
		for i in frames:
			await get_tree().physics_frame
	if is_instance_valid(made):
		made.queue_free()
	if is_instance_valid(figure):
		figure.queue_free()


## Removes every body at once: a map change, a round reset.
func clear() -> void:
	for body in _live:
		if is_instance_valid(body):
			body.queue_free()
	_live.clear()
	for prop in _props:
		if is_instance_valid(prop):
			prop.queue_free()
	_props.clear()


func describe() -> Dictionary:
	return {
		"bodies": live().size(),
		"standing": standing_count(),
		"cap": cap(),
		"rules": rules.describe() if rules != null else {},
	}
