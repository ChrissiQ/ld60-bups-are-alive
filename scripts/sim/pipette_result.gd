class_name PipetteResult
extends RefCounted
## What a pipette did, as its reply says it (WorldClient.pipette).

var dish := -1  ## the new dish's handle
var number := 0  ## its world number (Dish.number)
var moved := 0  ## the bups moved into it
var left := 0  ## the bups the source dish has after the move
var ids := PackedInt64Array()  ## and which they were
var lineage := 0  ## the ticket of the family tree's retarget (WorldClient.moved)
var pass_ms := 0.0  ## the ms the simulation's thread took to move them
