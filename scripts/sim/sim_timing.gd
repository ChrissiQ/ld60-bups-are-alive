class_name SimTiming
extends RefCounted
## The figures of a snapshot's iteration and of the simulation's thread at its end: times, the pool, the memory, the queues.

static var _fields := _field_names()  ## every variable below (kept: a copy is made each iteration)

var iteration_ms := 0.0  ## the iteration's busy time
var steps := 0  ## the steps it ran
var births := 0
var deaths := 0
var step_ms_ema := 0.0
var stretch := 1.0
var step_cost_ms := 0.0
var fixed_ms := 0.0
var duty := 0.0
var sync_ms := 0.0  ## the submit and wait in which the card runs the list
var submit_ms_most := 0.0  ## the longest of those submits and waits
var record_ms := 0.0
var publish_ms := 0.0
var readback_ms := 0.0
var answer_ms := 0.0
var rest_ms := 0.0
var run_ms := 0.0
var owed_s := 0.0
var dropped_s := 0.0
var steps_total := 0
var clock := 0.0
var delta := 0.0  ## the length of a step (s)
var iterations := 0
var passes := 0  ## the passes of no steps
var pass_ms := 0.0  ## their time in all
var device := ""
var refused_iteration := ""  ## why the iterations are being refused (the memory budget); "" while they run
var pool: Dictionary = {}  ## SimArena.report
var pool_in_use: Dictionary = {}  ## SimCore.in_use
var memory_fraction := 0.0  ## the share of the budget the pool holds
var memory_budget_bytes := 0
var memory_need_fraction := 0.0  ## the share of the budget the running dishes need
var machine: Dictionary = {}  ## MemoryWatch.report
var next_growth_bytes := 0
var overflow := 0
var syncs_unfinished := 0
var worker_queue := 0  ## this and those below are written by ResultWorker
var lineage_ms := 0.0  ## the last iteration's events the family tree applied
var lineage_queue := 0
var lineage_queue_bytes := 0
var lineage_behind_s := 0.0  ## how far the family tree is behind the snapshot


## The same figures in an object of their own (its dictionaries are shared).
func copy() -> SimTiming:
	var out := SimTiming.new()
	for field in _fields:
		out.set(field, get(field))
	return out


## Every figure by its name: for a print, or a list to sort.
func to_dict() -> Dictionary:
	var out := {}
	for field in _fields:
		out[String(field)] = get(field)
	return out


static func _field_names() -> Array[StringName]:
	var out: Array[StringName] = []
	for p: Dictionary in (SimTiming as Script).get_script_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			out.append(p["name"])
	return out
