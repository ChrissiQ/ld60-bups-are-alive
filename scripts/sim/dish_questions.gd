class_name DishQuestions
extends RefCounted
## What the screen asks the simulation about one dish (WorldClient.ask). Places are dish-local.

var fractions: Dictionary = {}  ## name -> [gene, threshold], up to GpuLayout.FRACTIONS: the share of bups whose gene is at least the threshold, answered in DishState.fractions under the same name
var tracked: Array = []  ## bup ids, up to GpuLayout.TRACKED: their records and the steering at each
var pinned: Array = []  ## the bup ids whose places the newest picture must have
var probes: Array = []  ## [x, y, speed, sense range] points: the way up the gradient there, the chance of steering up it, the concentration, the gradient's size
var husks: Array = []  ## [x, y, reach] places, up to GpuLayout.HUSK_QUERIES: the nearest live husk within reach of each


## The same questions, sharing nothing with these.
func copy() -> DishQuestions:
	var out := DishQuestions.new()
	out.fractions = fractions.duplicate(true)
	out.tracked = tracked.duplicate(true)
	out.pinned = pinned.duplicate(true)
	out.probes = probes.duplicate(true)
	out.husks = husks.duplicate(true)
	return out


## Whether `other` asks the same (two objects compared with == never do).
func same_as(other: DishQuestions) -> bool:
	return fractions == other.fractions and tracked == other.tracked and pinned == other.pinned and probes == other.probes and husks == other.husks
