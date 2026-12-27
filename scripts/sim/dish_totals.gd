class_name DishTotals
extends RefCounted
## Every running dish of a snapshot together (DishState.aggregate).

var dishes := 0
var count := 0  ## their bups
var stats: Dictionary = {}  ## DishState.STATS_KEYS to means over every bup of every dish (a dish counts by its bups; 0 with no bups); empty before the first snapshot
var extinct: Array[int] = []  ## the handles of the dishes that have died out
