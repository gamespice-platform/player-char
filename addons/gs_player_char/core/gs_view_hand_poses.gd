class_name GSViewHandPoses
extends RefCounted

## How each hand holds each kind of weapon in first person: the grips [GSPlayerViewArms] closes its [GSViewHand]s
## into. A kind ([member GSViewGrip.kind]) has a `firing` hand (the right) and, for a two-hand weapon, a `support`
## one (the left).
##
## A hand is a Dictionary:
## - `fingers`, `palm`: where the fingers point and the palm faces, in the weapon's frame as Vector3(right, up,
##   forward); the thumb follows from the two and the hand's side;
## - `centre`: the point of the hand, in its own frame (metres at life size: +Y to the fingers, +Z out of the palm,
##   x toward the thumb on a right hand), that sits on the grip point; the wrist is placed from it;
## - `thumb`, `index`, `middle`, `ring`, `pinky`: each finger's three joint curls toward the palm (degrees);
## - `spread`: how far the fingers fan out (degrees);
## - `size`: the hand's size against the arms' (optional, 1): a knife's fist is drawn smaller so its short handle fills it.
##
## A game edits [member GSPlayerViewArms.hand_poses] (a fresh [method table]) to adjust one, or adds kinds.

const RIFLE: StringName = &"rifle"
const PISTOL: StringName = &"pistol"
const SHOTGUN: StringName = &"shotgun"
const LAUNCHER: StringName = &"launcher"
const SNIPER: StringName = &"sniper"
const GRENADE: StringName = &"grenade"
const KNIFE: StringName = &"knife"
const FISTS: StringName = &"fists"
## What a knife hand blends to as a throw winds up ([member GSPlayerViewArms.throw_grip]): the blade pinched between
## the thumb and the first two fingers, the others tucked.
const KNIFE_THROW: StringName = &"knife_throw"
## The firing hand hooked on a turn-bolt's knob: the digits half curled and fanned so each reads from behind (a closed pinch drew as a mitten).
const BOLT_KNOB: StringName = &"bolt_knob"
## Melee and missile kinds, each on a weapon whose forward runs along its handle toward the head or blade (or, for
## a bow, up its handle, and for a crossbow, down its stock to the muzzle) and whose up is the side away from the
## blade's edge (toward the holder):
## a one-hand sword, dagger or mace: a fist round the handle, thumb toward the blade.
const SWORD: StringName = &"sword"
## A two-hand haft (axe, spear, longsword, a mace held in both): the right fist on it and the left fist below it.
const HAFT: StringName = &"haft"
## A shield on the left arm: the left fist on its handle; the right hand a relaxed fist at the grip point (a game
## moves it each frame to wherever the free hand rests).
const SHIELD: StringName = &"shield"
## A bow held in the left fist; the right hand's first three fingers hook the string (the grip point, moved each
## frame as the string is drawn).
const BOW: StringName = &"bow"
## A crossbow: the right hand on its grip, the index on the trigger, the left under the stock ahead of it.
const CROSSBOW: StringName = &"crossbow"
## A magazine in the support hand during a reload (support only, named by [member GSViewGrip.support_kind]).
const MAGAZINE: StringName = &"magazine"
## The fingers a hand pose curls, in [GSViewHand]'s order.
const FINGERS: Array[StringName] = [&"thumb", &"index", &"middle", &"ring", &"pinky"]


## [param pose] copied at hand [param size] (the sniper's rear hand sits nearest the eye and read 2.5x the support hand).
static func _sized(pose: Dictionary, size: float) -> Dictionary:  # perf-lint: allow untyped_array a hand pose row
	var out := pose.duplicate()  # perf-lint: allow alloc once per hand pose built, not per frame
	out[&"size"] = size
	return out


## The sniper's rear hand: the stock-wrist pose at 0.8 size with the fingers turned down round the wrist's underside and the index
## laid forward on the trigger (palm down on top of the stock read as a block, FC judge).
static func _sniper_wrist(wrist: Dictionary) -> Dictionary:  # perf-lint: allow untyped_array a hand pose row
	var out := _sized(wrist, 0.8)
	out[&"fingers"] = Vector3(0.0, -0.9, 0.45)
	out[&"index"] = Vector3(16.0, 26.0, 14.0)
	return out


## The stock grips, a fresh copy each call.
static func table() -> Dictionary:
	# The firing hand on a pistol grip raked back about 20 degrees, the index finger along the trigger guard; the other
	# three wrap a 45 x 30 mm grip skin to skin (closed further, their tips went through it). The thumb closes over the
	# grip's left side and the pinky round its heel, and the fingers sit a little apart so each reads on its own: with the
	# thumb at 18 degrees and the pinky at 50 the hand read as an open, flat glove beside the grip (FC judge, SMG and
	# rifle round 4, #22266: "open/flat gloves, firing fingers").
	var trigger := {&"fingers": Vector3(0.0, -0.34, 0.94), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.066, 0.026),
		&"thumb": Vector3(34.0, 40.0, 22.0), &"index": Vector3(22.0, 48.0, 18.0), &"middle": Vector3(78.0, 84.0, 24.0),
		&"ring": Vector3(70.0, 84.0, 36.0), &"pinky": Vector3(58.0, 68.0, 50.0), &"spread": 4.0}
	# A stock's wrist runs near level, so the fingers point down and forward across it (the knuckles on a diagonal)
	# and close round its underside, the thumb over its top, the index finger forward to the trigger. With the
	# pistol grip's forward fingers they stood straight out past its far side (FC judge: open palm).
	var wrist := {&"fingers": Vector3(0.0, -0.7, 0.7), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.07, 0.024),
		&"thumb": Vector3(28.0, 32.0, 18.0), &"index": Vector3(34.0, 52.0, 22.0), &"middle": Vector3(78.0, 96.0, 56.0),
		&"ring": Vector3(88.0, 100.0, 62.0), &"pinky": Vector3(94.0, 104.0, 66.0), &"spread": 5.0}
	var out := {}
	out[RIFLE] = {
		&"firing": trigger.duplicate(),
		# The handguard cupped from its left side and under, palm in and up, the fingers forward and closing over its top.
		# Palm up under it, the fingers closed round its far side out of sight and the eye saw a fingerless nub (FC judge D2).
		&"support": {&"fingers": Vector3(-0.1, 0.45, 0.85), &"palm": Vector3(0.8, 0.6, 0.0), &"centre": Vector3(0.0, 0.066, 0.022),
			&"thumb": Vector3(20.0, 24.0, 14.0), &"index": Vector3(54.0, 70.0, 42.0), &"middle": Vector3(60.0, 80.0, 48.0),
			&"ring": Vector3(68.0, 88.0, 54.0), &"pinky": Vector3(76.0, 94.0, 58.0), &"spread": 11.0},
	}
	out[SNIPER] = {
		# The stock-wrist pose: a bolt sniper has no pistol grip, and the trigger pose's fingers, pointing forward to close round
		# an upright grip, lay straight along the stock's side and read as an open hand beside it (FC judge 2026-12-07, D1).
		&"firing": _sniper_wrist(wrist),
		# The long handguard held from its left side, palm in and a little under it, the fingers forward and up, closing
		# over its top; a palm-up hand under it showed its whole palm and sleeve over the gun.
		&"support": {&"fingers": Vector3(-0.2, 0.4, 0.9), &"palm": Vector3(0.85, 0.5, 0.0), &"centre": Vector3(0.0, 0.065, 0.022),
			&"thumb": Vector3(14.0, 20.0, 12.0), &"index": Vector3(70.0, 88.0, 58.0), &"middle": Vector3(80.0, 96.0, 62.0),
			&"ring": Vector3(88.0, 100.0, 66.0), &"pinky": Vector3(92.0, 104.0, 68.0), &"spread": 7.0},
	}
	_add_shotgun_launcher(out, trigger, wrist)
	var pistol: Dictionary = trigger.duplicate()
	pistol[&"fingers"] = Vector3(0.0, -0.24, 0.97)
	# Fanned and staggered so the four fingers read one by one round the grip, not as one closed paddle (FC judge, revolver).
	pistol[&"spread"] = 7.0
	pistol[&"middle"] = Vector3(70.0, 84.0, 24.0)
	pistol[&"ring"] = Vector3(78.0, 92.0, 38.0)
	pistol[&"pinky"] = Vector3(58.0, 70.0, 60.0)
	out[PISTOL] = {
		&"firing": pistol,
		# Thumbs forward: the support hand wraps the firing fingers from the left, palm in. The fingers run steeply down so
		# the thumb (square to them) lies forward along the frame; at (0.25, -0.75, 0.6) it stood up beside the hammer (FC
		# judge, revolver, 2026-12-16), and a little curl lays its tip on the frame. The eye sees this hand's back: the first
		# joints bend less and the fingers fan wider so each finger's back reads as its own roll over the firing hand; closed
		# 62-72 degrees at the knuckle they folded out of sight behind it and the back read as a fingerless mitt (FC judge,
		# revolver round 5, #22229).
		&"support": {&"fingers": Vector3(0.2, -0.88, 0.43), &"palm": Vector3(1.0, -0.1, 0.25), &"centre": Vector3(0.0, 0.06, 0.03),
			&"thumb": Vector3(10.0, 14.0, 10.0), &"index": Vector3(36.0, 62.0, 40.0), &"middle": Vector3(44.0, 72.0, 46.0),
			&"ring": Vector3(52.0, 80.0, 50.0), &"pinky": Vector3(48.0, 70.0, 48.0), &"spread": 18.0},
	}
	_add_held_items(out)
	# A magazine clasped from the left by its body below the well: palm in, fingers forward and down its far side, thumb on
	# its back edge. Only a support hand: GSViewReload names it while the hand carries a magazine.
	out[MAGAZINE] = {&"support": {&"fingers": Vector3(0.0, -0.3, 0.95), &"palm": Vector3(1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.066, 0.02),
		&"thumb": Vector3(20.0, 24.0, 14.0), &"index": Vector3(68.0, 82.0, 56.0), &"middle": Vector3(72.0, 86.0, 58.0),
		&"ring": Vector3(74.0, 88.0, 58.0), &"pinky": Vector3(76.0, 86.0, 56.0), &"spread": 0.0}}
	_add_melee(out)
	return out


## The shotgun and the launcher: the stock wrist and trigger poses with the thumb and fingers closed further.
static func _add_shotgun_launcher(out: Dictionary, trigger: Dictionary, wrist: Dictionary) -> void:  # perf-lint: allow untyped_array a hand pose row
	# The shotgun's wrist hand with the thumb closed over the top and the index hooked onto the trigger: the stock wrist pose
	# showed the thumb and index standing off the gun, an open glove at the hip (FC judge, shotgun, lane B 2026-12-16).
	var shotgun_firing := wrist.duplicate()  # perf-lint: allow alloc once per hand pose built, not per frame
	shotgun_firing[&"thumb"] = Vector3(40.0, 44.0, 26.0)  # perf-lint: allow alloc a pose table built once
	shotgun_firing[&"index"] = Vector3(46.0, 66.0, 34.0)  # perf-lint: allow alloc a pose table built once
	out[SHOTGUN] = {  # perf-lint: allow alloc a pose table built once
		&"firing": shotgun_firing,
		# Round the pump: the fingers close up its right side.
		&"support": {&"fingers": Vector3(0.95, 0.15, 0.3), &"palm": Vector3(-0.2, 1.0, 0.0), &"centre": Vector3(0.0, 0.07, 0.026),  # perf-lint: allow alloc a pose table built once
			&"thumb": Vector3(8.0, 10.0, 6.0), &"index": Vector3(54.0, 72.0, 44.0), &"middle": Vector3(66.0, 84.0, 52.0),
			&"ring": Vector3(76.0, 92.0, 58.0), &"pinky": Vector3(84.0, 98.0, 62.0), &"spread": 11.0},  # perf-lint: allow alloc a pose table built once
	}
	# The launcher's grip is thicker than a rifle's: the trigger pose's half-closed ring and pinky stood off it as an open
	# glove, so the three lower fingers close further and the thumb wraps (FC judge, launcher, lane B 2026-12-16).
	var launcher_firing := trigger.duplicate()  # perf-lint: allow alloc once per hand pose built, not per frame
	launcher_firing[&"thumb"] = Vector3(42.0, 46.0, 26.0)  # perf-lint: allow alloc a pose table built once
	launcher_firing[&"middle"] = Vector3(84.0, 90.0, 30.0)  # perf-lint: allow alloc a pose table built once
	launcher_firing[&"ring"] = Vector3(82.0, 92.0, 42.0)  # perf-lint: allow alloc a pose table built once
	launcher_firing[&"pinky"] = Vector3(74.0, 84.0, 56.0)  # perf-lint: allow alloc a pose table built once
	out[LAUNCHER] = {  # perf-lint: allow alloc a pose table built once
		&"firing": launcher_firing,
		# A vertical fore grip, palm in from the left, thumb up. The fingers fan and stagger so each reads on its own: at a
		# 6 degree spread with even curls they drew as one paddle (FC judge, launcher, lane B 2026-12-16).
		&"support": {&"fingers": Vector3(0.0, -0.25, 1.0), &"palm": Vector3(1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.066, 0.026),  # perf-lint: allow alloc a pose table built once
			&"thumb": Vector3(22.0, 26.0, 16.0), &"index": Vector3(70.0, 80.0, 30.0), &"middle": Vector3(80.0, 88.0, 28.0),
			&"ring": Vector3(74.0, 88.0, 38.0), &"pinky": Vector3(62.0, 72.0, 54.0), &"spread": 12.0},  # perf-lint: allow alloc a pose table built once
	}


## The grenade, knives, bolt knob and fists: a hand round a held item.
static func _add_held_items(out: Dictionary) -> void:  # perf-lint: allow untyped_array a hand pose row
	# A ball in the fingers, the hand under and behind it.
	out[GRENADE] = {&"firing": {&"fingers": Vector3(-0.25, 0.55, 0.8), &"palm": Vector3(-0.55, 0.55, -0.35), &"centre": Vector3(0.0, 0.088, 0.036),  # perf-lint: allow alloc a pose table built once
		&"thumb": Vector3(26.0, 26.0, 16.0), &"index": Vector3(40.0, 46.0, 30.0), &"middle": Vector3(42.0, 48.0, 32.0),
		&"ring": Vector3(44.0, 48.0, 32.0), &"pinky": Vector3(46.0, 46.0, 30.0), &"spread": 10.0}}
	# A fist round the handle, which runs along the thumb's line to the blade: fingers down, palm in, thumb forward.
	out[KNIFE] = {&"firing": {&"fingers": Vector3(0.0, -1.0, 0.25), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.07, 0.024),  # perf-lint: allow alloc a pose table built once
		&"thumb": Vector3(26.0, 30.0, 16.0), &"index": Vector3(78.0, 96.0, 56.0), &"middle": Vector3(80.0, 98.0, 58.0),
		&"ring": Vector3(82.0, 98.0, 58.0), &"pinky": Vector3(84.0, 96.0, 56.0), &"spread": 0.0, &"size": 0.8}}
	out[KNIFE_THROW] = {&"firing": {&"fingers": Vector3(0.0, -1.0, 0.25), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.105, 0.018),  # perf-lint: allow alloc a pose table built once
		&"thumb": Vector3(8.0, 18.0, 14.0), &"index": Vector3(30.0, 34.0, 18.0), &"middle": Vector3(36.0, 40.0, 22.0),
		&"ring": Vector3(80.0, 96.0, 56.0), &"pinky": Vector3(84.0, 94.0, 54.0), &"spread": 2.0}}
	out[BOLT_KNOB] = {&"firing": {&"fingers": Vector3(0.0, -1.0, 0.25), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.105, 0.018),  # perf-lint: allow alloc a pose table built once
		&"thumb": Vector3(22.0, 30.0, 18.0), &"index": Vector3(56.0, 76.0, 44.0), &"middle": Vector3(68.0, 86.0, 50.0),
		&"ring": Vector3(74.0, 90.0, 52.0), &"pinky": Vector3(78.0, 92.0, 54.0), &"spread": 14.0, &"size": 0.7}}
	out[FISTS] = {&"firing": {&"fingers": Vector3(0.0, 0.0, 1.0), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.07, 0.02),  # perf-lint: allow alloc a pose table built once
		&"thumb": Vector3(32.0, 40.0, 26.0), &"index": Vector3(86.0, 100.0, 62.0), &"middle": Vector3(88.0, 102.0, 62.0),
		&"ring": Vector3(88.0, 102.0, 62.0), &"pinky": Vector3(88.0, 100.0, 60.0), &"spread": 0.0}}


## The sword, haft, shield, bow and crossbow grips. A left (support) hand is written for the left: its palm +x
## faces right, its thumb follows mirrored.
static func _add_melee(out: Dictionary) -> void:
	# A fist round a handle that runs along the weapon's forward: fingers down and a little forward, palm in.
	var fist := {&"fingers": Vector3(0.0, -1.0, 0.2), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.072, 0.026),
		&"thumb": Vector3(28.0, 32.0, 18.0), &"index": Vector3(78.0, 96.0, 56.0), &"middle": Vector3(80.0, 98.0, 58.0),
		&"ring": Vector3(82.0, 98.0, 58.0), &"pinky": Vector3(84.0, 96.0, 56.0), &"spread": 0.0, &"size": 0.95}
	var left_fist: Dictionary = fist.duplicate()
	left_fist[&"palm"] = Vector3(1.0, 0.0, 0.0)
	out[SWORD] = {&"firing": fist.duplicate()}
	out[HAFT] = {&"firing": fist.duplicate(), &"support": left_fist.duplicate()}
	# The free right hand by the hip, loosely closed: the grip point is the middle of its curled fingers.
	var loose := {&"fingers": Vector3(0.0, -1.0, 0.1), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.07, 0.03),
		&"thumb": Vector3(14.0, 18.0, 10.0), &"index": Vector3(36.0, 44.0, 26.0), &"middle": Vector3(40.0, 48.0, 28.0),
		&"ring": Vector3(44.0, 50.0, 30.0), &"pinky": Vector3(48.0, 50.0, 30.0), &"spread": 4.0}
	out[SHIELD] = {&"firing": loose, &"support": left_fist.duplicate()}
	# The string on the first joints of three fingers, the thumb tucked under, the pinky folded.
	var draw := {&"fingers": Vector3(0.0, 0.2, 1.0), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.088, 0.03),
		&"thumb": Vector3(40.0, 44.0, 26.0), &"index": Vector3(18.0, 64.0, 34.0), &"middle": Vector3(16.0, 70.0, 38.0),
		&"ring": Vector3(18.0, 66.0, 36.0), &"pinky": Vector3(80.0, 94.0, 54.0), &"spread": 0.0}
	out[BOW] = {&"firing": draw, &"support": left_fist.duplicate()}
	# The right hand on the grip behind the trigger; the left under the fore-stock, palm up, fingers round its right.
	out[CROSSBOW] = {
		&"firing": {&"fingers": Vector3(0.0, -0.5, 0.86), &"palm": Vector3(-1.0, 0.0, 0.0), &"centre": Vector3(0.0, 0.066, 0.026),
			&"thumb": Vector3(18.0, 22.0, 12.0), &"index": Vector3(22.0, 48.0, 18.0), &"middle": Vector3(72.0, 92.0, 52.0),
			&"ring": Vector3(76.0, 94.0, 54.0), &"pinky": Vector3(80.0, 92.0, 52.0), &"spread": 0.0},
		&"support": {&"fingers": Vector3(0.8, 0.1, 0.55), &"palm": Vector3(-0.1, 1.0, 0.0), &"centre": Vector3(0.0, 0.07, 0.024),
			&"thumb": Vector3(16.0, 22.0, 12.0), &"index": Vector3(78.0, 94.0, 60.0), &"middle": Vector3(82.0, 98.0, 62.0),
			&"ring": Vector3(84.0, 98.0, 62.0), &"pinky": Vector3(86.0, 96.0, 60.0), &"spread": 1.0},
	}


## [param a] blended toward [param b] by [param t] (0 to 1): curls, centre and directions.
static func blend(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	if not (t > 0.0) or b.is_empty():
		return a
	if t >= 1.0:
		return b
	var out := a.duplicate()
	for key in b:
		if a.has(key) and a[key] is Vector3:
			out[key] = (a[key] as Vector3).lerp(b[key], t)
		elif key == &"size":  # a pose without one is full size
			out[key] = lerpf(float(a.get(key, 1.0)), float(b[key]), t)
		elif a.has(key) and (a[key] is float or a[key] is int):
			out[key] = lerpf(float(a[key]), float(b[key]), t)
	return out


## The hand's frame (orthonormal, before its size) for [param hand] on a weapon whose forward and up are
## [param forward] and [param up] (world): x = y cross z, so a right hand's thumb is +x and a mirrored left one's -x.
static func frame(hand: Dictionary, forward: Vector3, up: Vector3) -> Basis:
	var f := forward.normalized()
	var u := up.normalized() - f * up.normalized().dot(f)
	# An up along the forward (a grenade's art forward is its own up) has no side to close round: what is left of it
	# is noise, which flipped the hand 0.13 m frame to frame. The world's up then, or its back for a forward along it.
	if u.length() < 0.1:
		var ref := Vector3.UP if absf(f.y) < 0.9 else Vector3.BACK
		u = ref - f * ref.dot(f)
	u = u.normalized()
	if not f.is_normalized() or not u.is_normalized():
		return Basis.IDENTITY
	var r := f.cross(u)
	var p: Vector3 = hand.get(&"palm", Vector3(-1.0, 0.0, 0.0))
	var palm := (r * p.x + u * p.y + f * p.z).normalized()
	var g: Vector3 = hand.get(&"fingers", Vector3(0.0, 0.0, 1.0))
	var along := r * g.x + u * g.y + f * g.z
	var fingers := (along - palm * along.dot(palm)).normalized()
	if not fingers.is_normalized():
		fingers = (f - palm * f.dot(palm)).normalized()
	return Basis(fingers.cross(palm), fingers, palm)
