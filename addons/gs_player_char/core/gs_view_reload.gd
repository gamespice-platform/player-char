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

## Whether [method sample] runs in GameSpice Sim (GSSimViewReload) when it is loaded; the script is the spec and fallback.
static var native := true
const NATIVE_CLASS := &"GSSimViewReload"
## The method the native sample answers for: a subclass with its own keeps the script.
const HOOKS: PackedStringArray = ["_ease"]

static var _shared: Object = null
static var _asked := false
var _scripted := GSNativeHooks.overridden(self, GSViewReload, HOOKS, "view reload")
var _points := PackedVector3Array([Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO])
var _numbers := PackedFloat64Array([0.0, 0.0, 0.0])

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


## The one GSSimViewReload every reload calls (it keeps nothing), or null without the library.
static func _twin() -> Object:
	if not _asked:
		_asked = true
		_shared = ClassDB.instantiate(NATIVE_CLASS) if ClassDB.class_exists(NATIVE_CLASS) else null
	return _shared


## Fills [member hand], [member offset], [member fresh] and [member holding] at progress [param t], the support hand
## starting from and returning to [param home] (INF: from [member away], for a one-hand weapon).
# native-twin: GSSimViewReload.sample
func sample(t: float, home: Vector3) -> void:
	if native and not _scripted and _twin() != null and _sample_natively(t, home):
		return
	var down := out_dir.normalized() if out_dir.is_finite() and out_dir.length() > 0.001 else Vector3.DOWN
	var grab := well + down * (length * 0.55)
	var pulled := down * (length * 1.15)
	var start := home if home.is_finite() else well + away
	t = clampf(t, 0.0, 1.0)
	fresh = t >= marks[2]
	holding = t >= marks[0] * 0.6 and t < marks[4] + (marks[5] - marks[4]) * 0.25
	if t < marks[0]:
		offset = Vector3.ZERO
		hand = start.lerp(grab, _ease(t, 0.0, marks[0]))
		return
	if t < marks[1]:
		offset = pulled * _ease(t, marks[0], marks[1])
	elif t < marks[2]:
		offset = pulled.lerp(away, _ease(t, marks[1], marks[2]))
	elif t < marks[3]:
		var lined := down * (length * maxf(line_up, 1.15))
		var mid := lerpf(marks[2], marks[3], clampf(line_up_at, 0.0, 1.0))
		offset = away.lerp(lined, _ease(t, marks[2], mid)) if t < mid else lined.lerp(pulled, _ease(t, mid, marks[3]))
	elif t < marks[4]:
		offset = pulled * (1.0 - _ease(t, marks[3], marks[4]))
	else:
		offset = Vector3.ZERO
		hand = grab.lerp(start, _ease(t, marks[4], marks[5]))
		return
	hand = grab + offset


func _sample_natively(t: float, home: Vector3) -> bool:
	_points[0] = well
	_points[1] = out_dir
	_points[2] = away
	_points[3] = home
	_numbers[0] = length
	_numbers[1] = line_up
	_numbers[2] = line_up_at
	# perf-lint: allow dynamic_call the optional library has no script type
	var got: PackedVector3Array = _shared.sample(t, _points, _numbers, marks)
	if got.size() != 3:
		return false
	hand = got[0]
	offset = got[1]
	fresh = got[2].x > 0.5
	holding = got[2].y > 0.5
	return true


## Draws progress [param t] on [param grip] (its support point and pose) and the prop; 0 or 1 is [method finish].
func apply(grip: GSViewGrip, t: float) -> void:
	if grip == null:
		return
	if not (t > 0.0 and t < 1.0):
		finish(grip)
		return
	if _home_for != grip:
		finish(_home_for)
		_home_for = grip
		_home = grip.support
	sample(t, _home)
	grip.support = hand
	grip.support_kind = GSViewHandPoses.MAGAZINE if holding else &""
	if prop != null and is_instance_valid(prop):
		if _rest_for != prop:
			_rest_for = prop
			_rest = prop.transform
		prop.transform = Transform3D(_rest.basis, _rest.origin + offset)


## Ends the reload: [param grip]'s own support point and pose back, the prop seated. Safe to call when none runs.
func finish(grip: GSViewGrip) -> void:
	if grip != null and grip == _home_for:
		grip.support = _home
		grip.support_kind = &""
		_home_for = null
	if prop != null and is_instance_valid(prop) and _rest_for == prop:
		prop.transform = _rest
	_rest_for = null
	offset = Vector3.ZERO
	fresh = false
	holding = false


func is_running() -> bool:
	return _home_for != null


static func _ease(t: float, from: float, to: float) -> float:
	return smoothstep(0.0, 1.0, clampf((t - from) / maxf(to - from, 0.0001), 0.0, 1.0))
