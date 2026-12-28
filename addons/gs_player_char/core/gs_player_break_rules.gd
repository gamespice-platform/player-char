@tool
class_name GSPlayerBreakRules
extends GSConfig

## How a body comes apart when its player dies: not at all, a limb or two, or every piece.
## Presentation only and safe to drop; a [GSConfig] so a server owner sets it per mode and map.
## Seeded from the death (victim and tick), so everybody sees the same arm come off the same way.

enum Mode {
	## Nothing comes apart. The game's own death presentation is all there is.
	NONE,
	## [member limbs] of the body's limbs come off; the rest stays for the game to keep or hide.
	LIMBS,
	## Every piece flies apart and the body is hidden.
	EXPLODE,
}

@export var mode: Mode = Mode.LIMBS

## How many limbs come off in [constant Mode.LIMBS].
@export_range(1, 8, 1) var limbs: int = 1

## Only a lethal CRITICAL breaks the body; any other death leaves it whole. Off, every death does.
## On by default: a body that comes apart on every death stops meaning anything.
@export var criticals_only: bool = true

## The least weapon power (its [code]params.death_power[/code], 0 to 1, less its falloff) that takes a part off,
## for a game whose server decides the parts with GameSpice Sim's [code]GSSimSever[/code]. A weapon without one never does.
@export_range(0.0, 1.0, 0.05) var min_power: float = 0.6

## The damage at which a blast counts as full power; 0 judges a blast by its weapon's power alone.
@export_range(0.0, 1000.0, 5.0) var blast_damage: float = 100.0

## The share of a shot's pellets that must meet ONE part to carry the weapon's whole power; fewer carry less.
@export_range(0.0, 1.0, 0.05) var pellet_share: float = 0.5

## Outward speed of a piece, in m/s, plus the hit's own push along its direction.
@export_range(0.0, 50.0, 0.5) var force: float = 5.0

## How much of the hit's direction is added, in m/s.
@export_range(0.0, 50.0, 0.5) var push: float = 4.0

## Upward speed added to every piece, in m/s, so they arc rather than skid.
@export_range(0.0, 30.0, 0.5) var lift: float = 3.0

## Tumble, in radians per second, at most.
@export_range(0.0, 60.0, 0.5) var spin: float = 10.0

## Seconds a piece lies there before it starts to fade.
@export_range(0.0, 60.0, 0.5) var lifetime: float = 4.0

## Seconds it takes to shrink away.
@export_range(0.05, 10.0, 0.05) var fade: float = 0.6

## Physics layers the pieces land on. Not players: a piece a player trips on is a piece
## that changes the game, and these must not.
@export_flags_3d_physics var collision_mask: int = 1

## The colour of the flesh that closes a skinned limb where it came off; clear (alpha 0) leaves it hollow.
## Needs GameSpice Sim's native bake; without it, and on a figure with a material override, the cut stays open.
@export var cap_color: Color = Color(0.35, 0.04, 0.03)

## Name fragments that make a mesh a limb, matched case-insensitively against the mesh and
## every ancestor up to the body. The humanoid mounts ([code]Head[/code], [code]LeftHand[/code],
## [code]RightFoot[/code]...) all match; a game with its own spelling adds its own.
@export var limb_names: PackedStringArray = PackedStringArray(["head", "arm", "hand", "leg", "foot"])


## The material of the lid that closes a cut, both sides drawn.
# hot-script: rules how a broken body looks, asked once a lidded piece at a death
static func flesh(colour: Color) -> StandardMaterial3D:
	var made := StandardMaterial3D.new()
	made.albedo_color = colour
	made.roughness = 0.6
	made.cull_mode = BaseMaterial3D.CULL_DISABLED
	return made


func env_prefix() -> String:
	return "GS_BREAK_"


func cli_prefix() -> String:
	return "--break-"


## Whether a death with these properties breaks the body at all.
func breaks(lethal: bool, critical: bool) -> bool:
	if mode == Mode.NONE or not lethal:
		return false
	return critical or not criticals_only


func describe() -> Dictionary:
	return {
		"mode": Mode.keys()[mode],
		"limbs": limbs,
		"criticals_only": criticals_only,
		"min_power": min_power,
		"blast_damage": blast_damage,
		"pellet_share": pellet_share,
		"force": force,
		"lifetime": lifetime,
	}
