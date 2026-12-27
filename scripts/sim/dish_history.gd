class_name DishHistory
extends RefCounted
## What the graph shows of one dish: the means of its population and traits, as the simulation sampled them (one schedule for every dish:
## a sample after the step that crosses each multiple of INTERVAL of the world's clock, with that step's exact time). `fine` keeps the last week
## of samples; `whole` keeps the whole run in no more than ALL_LEN samples, each the mean of `whole_factor` fine ones, and when it fills
## up its neighbours are merged in pairs and the factor doubles, so a run of any length is kept, thinner the longer it gets. Sample i of
## `whole` ends at (i + 1) * whole_factor * INTERVAL. The save keeps these under its own names (`write`, `read`, `pad`).

const INTERVAL := 120.0  ## seconds between samples
const LEN := 5040  ## 168 hours (a week) of samples: the longest span of the fine history the graph shows
const ALL_LEN := 1024  ## how many samples the whole-run history holds before its neighbours are merged in pairs
const TRAITS := ["speed", "sense", "metabolism", "size", "harm", "mutator", "donor", "key", "generation"]  ## each gene's mean, mean harm (%) and the mean mutator (a multiple of the usual rate), the share of donors and of lines with the acetate key (%), and the mean generation
const SERIES := ["pop"] + TRAITS  ## every series: the population, then the traits

var fine := {}  ## series name -> samples, the oldest dropped off the front
var whole := {}
var whole_factor := 1
var version := 0  ## bumped whenever the history gains or loses a sample, so views can redraw only on change
var origin := 0.0  ## the world time this history began at (a dish that joins a running world begins at its time): the graph shows a dish's own time from here
var last_time := -1.0  ## the world time of the newest sample (-1: none yet)
var _boundary := 0  ## the multiple of INTERVAL the newest sample was taken for: a sample for it or an earlier one is not taken again
var _sums := {}  ## the running sums for the next whole-run sample
var _count := 0  ## how many fine samples are in them


func _init() -> void:
	reset()


func reset() -> void:
	fine = {}
	whole = {}
	_sums = {}
	for series in SERIES:
		fine[series] = []
		whole[series] = []
		_sums[series] = 0.0
	whole_factor = 1
	_count = 0
	origin = 0.0
	last_time = -1.0
	_boundary = 0
	version += 1


## The history begins at `world_time` (a dish struck, or joining a running world): no sample for a multiple of INTERVAL at or before it is taken.
func begin(world_time: float) -> void:
	origin = world_time
	_boundary = boundary_of(world_time)


## The multiple of INTERVAL a sample taken at `time` is for (the step that crossed it ended at `time`, at most a step later).
static func boundary_of(time: float) -> int:
	return floori(time / INTERVAL + Governor.OWED_TOLERANCE)


## A snapshot's samples of the dish ({time, stats} each, oldest first). Returns how many were new. Samples are one a multiple of INTERVAL; when
## a sample is for a later multiple than the next one (the dish was handed only some of its samples), the multiples between are filled in on
## a straight line from the last figures to the sample's, so the graph's time axis stays the world's (`take_until` does it within a time).
func take(samples: Array) -> int:
	var taken := 0
	for s: Dictionary in samples:
		_fill_to(float(s["time"]), s["stats"], 0)
		if record(float(s["time"]), s["stats"]):
			taken += 1
	return taken


## `take` for as long as the clock (Time.get_ticks_usec) is before `deadline`: returns how many of `samples` it went through, from the first.
## A sample part way through a long gap stays (not counted), the gap filled as far as the time allowed.
func take_until(samples: Array, deadline: int) -> int:
	var k := 0
	while k < samples.size():
		var s: Dictionary = samples[k]
		if not _fill_to(float(s["time"]), s["stats"], deadline):
			break
		record(float(s["time"]), s["stats"])
		k += 1
	return k


## One sample, taken at world time `time`, from these figures (DishState.STATS_KEYS). False, and nothing changes, when the sample is for a
## multiple of INTERVAL the history already has (a snapshot carries a sample until the main thread has taken it, so it can come twice).
func record(time: float, stats: Dictionary) -> bool:
	var boundary := boundary_of(time)
	if boundary <= _boundary:
		return false
	var row: Array
	if stats["count"] == 0 and not fine["harm"].is_empty():  # (nobody left to average: the traits stay as they last were)
		row = _last_row()
		row[0] = 0
	else:
		row = _row_of(stats)
	_push(row, time, boundary)
	return true


## The figures a series shows, from a sample's stats.
static func _row_of(stats: Dictionary) -> Array:
	var row: Array = [stats["count"]]
	for series: String in TRAITS:
		row.append(stats[series] * 100.0 if series == "harm" or series == "donor" or series == "key" else stats[series])
	return row


func _last_row() -> Array:
	var row := []
	for series in SERIES:
		row.append(fine[series][-1])
	return row


func _push(row: Array, time: float, boundary: int) -> void:
	_boundary = boundary
	last_time = time
	for i in SERIES.size():
		fine[SERIES[i]].append(row[i])
	if fine["pop"].size() > LEN:
		for series in fine.values():
			series.pop_front()
	for i in SERIES.size():
		_sums[SERIES[i]] += row[i]
	_count += 1
	if _count >= whole_factor:
		for series in SERIES:
			whole[series].append(_sums[series] / _count)
			_sums[series] = 0.0
		_count = 0
		if whole["pop"].size() >= ALL_LEN:
			_thin()
	version += 1


## Fills the multiples of INTERVAL between the newest sample and one at `time`, on a straight line from the newest figures to the new ones (held
## level when either end has nobody: no figures to join). False when `deadline` (a Time.get_ticks_usec value; 0: none) passed first: the line
## goes on from where it got to the next time.
func _fill_to(time: float, stats: Dictionary, deadline: int) -> bool:
	var gap := boundary_of(time) - _boundary - 1
	if gap <= 0 or fine["pop"].is_empty():
		return true
	var from := _last_row()
	var level: bool = stats["count"] == 0 or from[0] == 0
	var to := from if level else _row_of(stats)
	var spans := gap + 1
	for j in range(1, spans):
		if deadline > 0 and Time.get_ticks_usec() >= deadline:
			return false
		var t := float(j) / spans
		var row := []
		for i in SERIES.size():
			row.append(from[i] + (to[i] - from[i]) * t)
		if not level:
			row[0] = roundi(row[0])
		_push(row, (_boundary + 1) * INTERVAL, _boundary + 1)
	return true


## Merges the whole-run history's neighbours in pairs (each the mean of two), so it holds twice the time in half the samples.
func _thin() -> void:
	for series in SERIES:
		whole[series] = _merged(whole[series])
	whole_factor *= 2


static func _merged(samples: Array) -> Array:
	var merged := []
	for i in range(0, samples.size() - 1, 2):
		merged.append((samples[i] + samples[i + 1]) * 0.5)
	return merged


## Takes a history `read` has checked, for a dish whose clock is at `time`: the next sample taken is for the next multiple of the interval.
func load(read_back: Dictionary, time: float) -> void:
	fine = read_back["fine"]
	whole = read_back["whole"]
	whole_factor = read_back["factor"]
	while whole["pop"].size() >= ALL_LEN:
		_thin()
	origin = read_back["origin"]
	_boundary = boundary_of(time)
	last_time = time
	version += 1


## The history's part of a dish's save.
func write() -> Dictionary:
	return {"history": fine, "history_all": whole, "history_all_factor": whole_factor, "history_origin": origin}


## The history in a save, checked and made ready for `load`: an empty dictionary if anything is unusable.
static func read(d: Dictionary) -> Dictionary:
	var saved_fine = d.get("history", {})
	if not (saved_fine is Dictionary):
		return {}
	var read_fine := {}
	for key in SERIES:
		var series = saved_fine.get(key)
		if not (series is Array) or not Validate.all_numbers(series):
			return {}
		read_fine[key] = series.slice(maxi(0, series.size() - LEN))
	var saved_whole = d.get("history_all")
	if not (saved_whole is Dictionary) or not Validate.is_number(d.get("history_all_factor")) or float(d["history_all_factor"]) < 1.0:
		return {}
	var read_whole := {}
	for key in SERIES:
		var series = saved_whole.get(key)
		if not (series is Array) or not Validate.all_numbers(series):
			return {}
		read_whole[key] = series
	return {"fine": read_fine, "whole": read_whole, "factor": int(d["history_all_factor"]), "origin": float(d["history_origin"]) if Validate.is_number(d.get("history_origin")) else 0.0}


## A save made at world time `saved_at`, coming back at `now`: its history goes on level (the last figures it had, which is what a frozen
## dish was) with a sample for each multiple of INTERVAL the clock crossed meanwhile (and a whole-run sample for each multiple of the
## whole run's factor of them), the samples it would have taken, so the graph's time axis stays the world's. A whole run that would fill up is
## thinned first, as a running dish's is.
static func pad(data: Dictionary, saved_at: float, now: float) -> void:
	var from := boundary_of(saved_at)
	var to := boundary_of(now)
	var saved_fine: Variant = data.get("history")
	if saved_fine is Dictionary:
		_pad_series(saved_fine, clampi(to - from, 0, LEN))
	var saved_whole: Variant = data.get("history_all")
	if saved_whole is Dictionary and Validate.is_number(data.get("history_all_factor")):
		var factor := maxi(int(data["history_all_factor"]), 1)
		var count := _crossed(from, to, factor)
		if not saved_whole.values().all(func(series: Variant) -> bool: return series is Array and Validate.all_numbers(series)):
			return  # (`read` refuses it)
		while count > 0 and _longest(saved_whole) + count >= ALL_LEN:
			for key in saved_whole:
				saved_whole[key] = _merged(saved_whole[key])
			factor *= 2
			count = _crossed(from, to, factor)
		data["history_all_factor"] = factor
		_pad_series(saved_whole, count)


## The multiples of `factor` crossed between two multiples of INTERVAL.
static func _crossed(from: int, to: int, factor: int) -> int:
	return maxi(floori(float(to) / factor) - floori(float(from) / factor), 0)


static func _longest(series_by_name: Dictionary) -> int:
	var longest := 0
	for series: Array in series_by_name.values():
		longest = maxi(longest, series.size())
	return longest


static func _pad_series(series_by_name: Dictionary, count: int) -> void:
	for key in series_by_name:
		var series: Variant = series_by_name[key]
		if series is Array and not series.is_empty():
			var last: Variant = series[-1]
			for i in count:
				series.append(last)
