extends RefCounted
## A wall run as others see it: how far on the wall the figure is, eased so entry and exit are drawn as a change, not a flip; the upper body bent toward the wall and the wall-side hand reaching to it.
## gs-sim eases and draws it with the figure. Mirrored by wall side. Drawn only: nothing a game simulates reads these bones. The feet are `GSSimLegs.on_wall`, at [member weight].

## Seconds to go fully on or off the wall. 0 flips at once.
var ease_seconds := 0.3
## Degrees the chest bends toward the wall at full weight, off the wall's own upright however the body is rolled. 0 is off.
var lean_deg := 22.0
## How far off the wall the hips are drawn, in leg lengths, so the legs reach it bent. 0 leaves the hips to the clip. Needs [code]GSSimWallRun[/code].
var hips := 0.66
## Degrees the soles are rolled toward the wall at full weight. 0 leaves them to the clip. Needs [code]GSSimWallRun[/code].
var sole_deg := 50.0
## How far out the wall-side hand reaches for the wall, in arm lengths; it stops on the wall. 0 leaves the arm to the clip.
var reach := 0.9
## How far off the wall the hips and thighs are carried to, in leg lengths; 0 leaves it.
var hips := 0.66
## Degrees each sole turns to the wall; 0 leaves the feet to the clip.
var sole_deg := 50.0
## Whether bones are written that the next frame has to give back, and whether the gun is moved with them. gs-sim writes both.
var posed := false
var rides_grip := false
var _native: RefCounted  # the GSSimWallRun that holds what was written; made by gs-sim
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
