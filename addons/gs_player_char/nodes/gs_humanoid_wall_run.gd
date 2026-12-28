extends RefCounted
## A wall run as others see it: how far on the wall the figure is, eased so entry and exit are drawn as a change, not a flip; the upper body bent toward the wall and the wall-side hand reaching to it.
## gs-sim eases and draws it with the figure. Mirrored by wall side. Drawn only: nothing a game simulates reads these bones. The feet are `GSSimLegs.on_wall`, at [member weight].

## Seconds to go fully on or off the wall. 0 flips at once.
var ease_seconds := 0.3
## Degrees the chest bends toward the wall at full weight.
var lean_deg := 22.0
## How far out the wall-side hand reaches for the wall, in arm lengths; it stops on the wall. 0 leaves the arm to the clip.
var reach := 0.9
## The drawn share on the wall, 0 to 1, as the last frame drew it.
var weight := 0.0
## The last wall run against (a world plane facing the runner), kept while easing off it.
var wall := Plane()
## 1 with the wall on the figure's right, -1 on its left, 0 before any wall.
var side := 0.0
var _raw := 0.0


## What a test reads: the eased weight, the side and the wall's normal.
func describe() -> Dictionary:
	return {"weight": weight, "side": side, "normal": wall.normal}
