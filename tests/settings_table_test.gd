extends SceneTree
## Run: godot --headless --path . -s tests/settings_table_test.gd
## The SETTINGS table names each dish setting once. Every key is a StartConditions var of its kind (a switch where both ranges
## are null, a number where a range says so), every game and dish setting is a DishSpec var of the same kind and a key of its
## to_dict, and every entry point brings an out-of-range value back to the table's range:
## from_dict to the chosen range, the Dish's setters, the codec and DishSpec.take_live (what a running dish takes through
## set_params) to the run range — the codec refusing a radius or a resolution outside it rather than clamping (the saved grid is
## built for the size it holds). take_live copies the live keys and no other field. A row broken in the table fails a check here.

## The table keys a Dish holds with a setter that clamps to the run range (the others change only when the dish is struck or loaded).
const DISH_SET := ["bup_limit", "feed_density", "bloom_density", "upkeep_factor"]


func _init() -> void:
	_rows_are_vars()
	_dish_keys_are_spec_vars()
	_switch_bits()
	_from_dict_to_chosen()
	_dish_setters_to_run()
	_codec_to_run()
	_spec_takes_live()
	TestUtil.finish(self, "SETTINGS TABLE TEST OK")


## Every key is a var of the StartConditions default, of the kind its ranges say: a switch (a bool) where both are null,
## a number where a range is; the scope is one of the table's and live is a bool.
func _rows_are_vars() -> void:
	var fresh := StartConditions.new()
	var broken: Array[String] = []
	for key: String in StartConditions.SETTINGS:
		var row: Dictionary = StartConditions.SETTINGS[key]
		var value: Variant = fresh.get(key)
		if value == null:
			broken.append("%s: no var" % key)
			continue
		var switch := row["run"] == null and row["chosen"] == null
		if switch != (value is bool):
			broken.append("%s: a %s, the table says %s" % [key, type_string(typeof(value)), "a switch" if switch else "a number"])
		if not switch:
			for part: String in ["run", "chosen"]:
				var range: Variant = row[part]
				if range != null and not (range is Array and range.size() == 2 and range[0] <= range[1]):
					broken.append("%s: its %s is not a range" % [key, part])
		if not (row["scope"] in ["game", "dish", "start"]) or not (row["live"] is bool):
			broken.append("%s: its scope or live is not one of the table's" % key)
	TestUtil.check(broken.is_empty(), "every SETTINGS key is a StartConditions var of its kind%s" % ("" if broken.is_empty() else " (%s)" % [broken]))


## Every game and dish setting is a DishSpec var of the same type as the StartConditions default, and a key of DishSpec.to_dict.
func _dish_keys_are_spec_vars() -> void:
	var fresh := StartConditions.new()
	var spec := DishSpec.new()
	var keys := spec.to_dict()
	var broken: Array[String] = []
	for key: String in StartConditions.SETTINGS:
		if not (StartConditions.SETTINGS[key]["scope"] in ["game", "dish"]):
			continue
		var value: Variant = spec.get(key)
		if value == null:
			broken.append("%s: no DishSpec var" % key)
			continue
		if typeof(value) != typeof(fresh.get(key)):
			broken.append("%s: a DishSpec %s, the table's a %s" % [key, type_string(typeof(value)), type_string(typeof(fresh.get(key)))])
		if not keys.has(key):
			broken.append("%s: not in DishSpec.to_dict()" % key)
	TestUtil.check(broken.is_empty(), "every game and dish setting is a DishSpec var of its kind, in to_dict%s" % ("" if broken.is_empty() else " (%s)" % [broken]))


## The three switches make the DP_FLAGS bits of the dish's switches, each its own bit and no other (the core adds its own).
func _switch_bits() -> void:
	var broken: Array[String] = []
	var spec := DishSpec.new()
	var bits := {"stationary_phase": GpuLayout.DPF_STATIONARY, "death_husks": GpuLayout.DPF_DEATH_HUSKS, "plankton_husks": GpuLayout.DPF_PLANKTON_HUSKS}
	for key: String in bits:
		spec.set(key, true)
		if spec.flag_bits() != (1 << bits[key]):
			broken.append("%s: the bits are %d, want %d" % [key, spec.flag_bits(), 1 << bits[key]])
		spec.set(key, false)
	TestUtil.check(broken.is_empty() and spec.flag_bits() == 0, "each switch makes its own DP_FLAGS bit and no other%s" % ("" if broken.is_empty() else " (%s)" % [broken]))


## from_dict brings a chosen number back to its range and keeps the default for what is not a number; a switch is kept only
## as a bool; a number with no chosen range (the game's upkeep) is not read from the file at all.
func _from_dict_to_chosen() -> void:
	var fresh := StartConditions.new()
	var broken: Array[String] = []
	for key: String in StartConditions.SETTINGS:
		var row: Dictionary = StartConditions.SETTINGS[key]
		var range: Variant = row["chosen"]
		if range == null:
			if fresh.get(key) is bool:
				if StartConditions.from_dict({key: "on"}).get(key) != fresh.get(key):
					broken.append("%s: a switch read a non-bool" % key)
			elif StartConditions.from_dict({key: 99.0}).get(key) != fresh.get(key):
				broken.append("%s: a number with no chosen range was read from the file" % key)
			continue
		if StartConditions.from_dict({key: range[1] + 1000}).get(key) != range[1]:
			broken.append("%s: above the chosen range read %s" % [key, StartConditions.from_dict({key: range[1] + 1000}).get(key)])
		if StartConditions.from_dict({key: range[0] - 1000}).get(key) != range[0]:
			broken.append("%s: below the chosen range read %s" % [key, StartConditions.from_dict({key: range[0] - 1000}).get(key)])
		if StartConditions.from_dict({key: "x"}).get(key) != fresh.get(key):
			broken.append("%s: a non-number was not the default" % key)
	TestUtil.check(broken.is_empty(), "from_dict holds the chosen range%s" % ("" if broken.is_empty() else " (%s)" % [broken]))


## A Dish's setter brings an out-of-range value back to the run range (the bare dish is not in the world, so nothing is sent).
func _dish_setters_to_run() -> void:
	var d := Dish.new()
	var broken: Array[String] = []
	for key: String in DISH_SET:
		var range: Array = StartConditions.SETTINGS[key]["run"]
		d.set(key, range[1] + 1000)
		if d.get(key) != range[1]:
			broken.append("%s: above the range read %s" % [key, d.get(key)])
		d.set(key, range[0] - 1000)
		if d.get(key) != range[0]:
			broken.append("%s: below the range read %s" % [key, d.get(key)])
	d.free()
	TestUtil.check(broken.is_empty(), "the Dish's setters hold the run range%s" % ("" if broken.is_empty() else " (%s)" % [broken]))


## The codec holds the run range: it clamps what the simulation can take and refuses a radius or resolution outside it.
func _codec_to_run() -> void:
	var broken: Array[String] = []
	for key: String in StartConditions.SETTINGS:
		var row: Dictionary = StartConditions.SETTINGS[key]
		var range: Variant = row["run"]
		if range == null:
			continue
		if not DishSpec.new().to_dict().has(key):
			continue  # (a start setting the spec does not carry: the founders' number, the tutorial)
		var base := DishSpec.new().to_dict()
		if key in ["radius", "nutrient_resolution"]:
			var far := base.duplicate()
			far[key] = range[1] + 1000
			if DishCodec._read_spec(far) != null:
				broken.append("%s: a size above the run range was not refused" % key)
			var near := base.duplicate()
			near[key] = range[0] - 1000
			if DishCodec._read_spec(near) != null:
				broken.append("%s: a size below the run range was not refused" % key)
			continue
		var high := base.duplicate()
		high[key] = range[1] + 1000
		var back_high: Variant = DishCodec._read_spec(high)
		if back_high == null or back_high[key] != range[1]:
			broken.append("%s: above the range read %s" % [key, back_high[key] if back_high != null else "refused"])
		var low := base.duplicate()
		low[key] = range[0] - 1000
		var back_low: Variant = DishCodec._read_spec(low)
		if back_low == null or back_low[key] != range[0]:
			broken.append("%s: below the range read %s" % [key, back_low[key] if back_low != null else "refused"])
	TestUtil.check(broken.is_empty(), "the codec holds the run range%s" % ("" if broken.is_empty() else " (%s)" % [broken]))


## DishSpec.take_live copies the table's live keys from the other spec and no other field (all the fields of the other differ), and holds
## each live key to its run range, at either end.
func _spec_takes_live() -> void:
	var broken: Array[String] = []
	var live: Array[String] = []
	for key: String in StartConditions.SETTINGS:
		if StartConditions.SETTINGS[key]["live"]:
			live.append(key)
	var mine := DishSpec.new()
	var other := DishSpec.new()
	for key: String in other.to_dict():
		var value: Variant = mine.get(key)
		other.set(key, not value if value is bool else value + 1)
	var before := mine.to_dict()
	mine.take_live(other)
	var after := mine.to_dict()
	for key: String in after:
		if (after[key] != before[key]) != (key in live):
			broken.append("%s: %s" % [key, "not copied" if key in live else "copied, and it is not live"])
		elif key in live and after[key] != other.get(key):
			broken.append("%s: copied as %s, not %s" % [key, after[key], other.get(key)])
	for key: String in live:
		var range: Array = StartConditions.SETTINGS[key]["run"]
		for ends: Array in [[range[1] + 1000, range[1]], [range[0] - 1000, range[0]]]:
			var far := DishSpec.new()
			far.set(key, ends[0])
			var held := DishSpec.new()
			held.take_live(far)
			if held.get(key) != ends[1]:
				broken.append("%s: %s held as %s, not %s" % [key, ends[0], held.get(key), ends[1]])
	TestUtil.check(not live.is_empty() and broken.is_empty(), "DishSpec.take_live copies the live keys, held to the run range, and no other field%s" % ("" if broken.is_empty() else " (%s)" % [broken]))
