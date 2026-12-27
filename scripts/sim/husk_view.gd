class_name HuskView
extends RefCounted
## The live husks of the main view's dish, as last read.

var dish := -1  ## its handle (-1: none read yet)
var version := 0  ## counts the reads: a list with the version last drawn need not be drawn again
var transforms := PackedFloat32Array()  ## 8 floats a husk, as a 2D MultiMesh takes them (SimCore.run's husk_list)
