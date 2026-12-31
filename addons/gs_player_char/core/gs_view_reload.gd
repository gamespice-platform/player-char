class_name GSViewReload
extends RefCounted

## A first-person magazine change drawn from the weapon's own points, no per-weapon animation: the support hand pulls the magazine out of the well and away, brings a fresh one up, and goes back.
## The host owns the progress (0 to 1, from its reload timer) and calls [method apply] each frame. Points are in the [GSViewGrip]'s anchor space;
## a one-hand weapon's free hand comes up for the reload and goes again after it.

## Where the magazine's top seats in the well (the weapon's mag well marker or measure).
var well: Vector3 = Vector3.ZERO
## The way the magazine slides out of the well, the weapon's down for most.
var out_dir: Vector3 = Vector3.DOWN
## The magazine's length along [member out_dir]: it is free of the well once pulled this far.
var length: float = 0.15
## Where a magazine goes out of view, from the well: down, toward the support side and back toward the body.
var away: Vector3 = Vector3(-0.12, -0.3, 0.12)
## The magazine prop, in the anchor's space (its child), drawn seated before the reload; [method apply] moves it and
## [method finish] seats it again. Optional.
var prop: Node3D = null
## Progress marks: the hand is on the magazine, it is out of the well, it is away (the swap), the fresh one is under
## the well, it is seated, the hand is back.
var marks := PackedFloat32Array([0.14, 0.3, 0.44, 0.6, 0.76, 1.0])
## How far below the well (in magazine lengths, along [member out_dir]) the fresh magazine lines up before it goes in, and
## the share of the swap-to-under-the-well stretch it reaches that point by. Straight from [member away] to the well, the
## fresh magazine cut across the gun and popped in, so the judge never saw one at the well (zz_m4 r11 to r17).
var line_up: float = 1.8
var line_up_at: float = 0.6

## After [method sample]: where the support hand holds, the magazine's offset from its seated place, whether it is the
## fresh one, and whether the hand clasps it (the [constant GSViewHandPoses.MAGAZINE] pose).
var hand := Vector3.ZERO
var offset := Vector3.ZERO
var fresh := false
var holding := false

var _home := Vector3.INF
var _home_for: GSViewGrip = null
var _rest := Transform3D.IDENTITY
var _rest_for: Node3D = null


## A reload for a magazine seated at [param p_well], [param p_length] long, drawn by [param p_prop] when given.
static func for_magazine(p_well: Vector3, p_length: float, p_prop: Node3D = null) -> GSViewReload:
	var r := GSViewReload.new()
	r.well = p_well
	r.length = p_length
	r.prop = p_prop
	return r


## Fills [member hand], [member offset], [member fresh] and [member holding] at progress [param t], the support hand
## starting from and returning to [param home] (INF: from [member away], for a one-hand weapon).
func sample(t: float, home: Vector3) -> void:
	GSSimViewReload.script_sample(self, t, home)


## Draws progress [param t] on [param grip] (its support point and pose) and the prop; 0 or 1 is [method finish].
func apply(grip: GSViewGrip, t: float) -> void:
	GSSimViewReload.script_apply(self, grip, t)


## Ends the reload: [param grip]'s own support point and pose back, the prop seated. Safe to call when none runs.
func finish(grip: GSViewGrip) -> void:
	GSSimViewReload.script_finish(self, grip)


func is_running() -> bool:
	return _home_for != null
