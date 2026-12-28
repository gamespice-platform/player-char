class_name GSHumanoidCrawl
extends RefCounted

## A crawling body's feet: planted until the leg runs out of reach, then swung forward one at a time. GameSpice Sim steps
## them with the figure's lower body (gs-sim's crawl.rs); this only holds where they stand.

var at: Array[Vector3] = []
var swing: Array[float] = []
var weight: float = 0.0
