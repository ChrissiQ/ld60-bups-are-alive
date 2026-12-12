extends SceneTree
## Run: godot --headless --path . -s tests/settings_table_test.gd
## The SETTINGS table names each dish setting once. Every key is a StartConditions var of its kind (a switch where both ranges
## are null, a number where a range says so), and every entry point brings an out-of-range value back to the table's range:
## from_dict to the chosen range, the Dish's setters and the codec to the run range — the codec refusing a radius or a
## resolution outside it rather than clamping (the saved grid is built for the size it holds). A row broken in the table fails
## a check here.

## The dish's and the spec's name for the table keys they carry under another name.
const DISH_NAME := {"dish_radius": "radius", "nutrient_resolution": "resolution"}

## The table keys a Dish holds with a setter that clamps to the run range (the others change only when the dish is struck or loaded).
const DISH_SET := ["bup_limit", "feed_density", "bloom_density", "upkeep_factor"]


func _init() -> void:
	_rows_are_vars()
	_from_dict_to_chosen()
	_dish_setters_to_run()
	_codec_to_run()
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
		var prop: String = DISH_NAME.get(key, key)
		d.set(prop, range[1] + 1000)
		if d.get(prop) != range[1]:
			broken.append("%s: %s above the range read %s" % [key, prop, d.get(prop)])
		d.set(prop, range[0] - 1000)
		if d.get(prop) != range[0]:
			broken.append("%s: %s below the range read %s" % [key, prop, d.get(prop)])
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
		var spec_key: String = DISH_NAME.get(key, key)
		if not DishSpec.new().to_dict().has(spec_key):
			continue  # (a start setting the spec does not carry: the founders' number, the tutorial)
		var base := DishSpec.new().to_dict()
		if key in ["dish_radius", "nutrient_resolution"]:
			var far := base.duplicate()
			far[spec_key] = range[1] + 1000
			if DishCodec._read_spec(far) != null:
				broken.append("%s: a size above the run range was not refused" % key)
			var near := base.duplicate()
			near[spec_key] = range[0] - 1000
			if DishCodec._read_spec(near) != null:
				broken.append("%s: a size below the run range was not refused" % key)
			continue
		var high := base.duplicate()
		high[spec_key] = range[1] + 1000
		var back_high: Variant = DishCodec._read_spec(high)
		if back_high == null or back_high[spec_key] != range[1]:
			broken.append("%s: above the range read %s" % [key, back_high[spec_key] if back_high != null else "refused"])
		var low := base.duplicate()
		low[spec_key] = range[0] - 1000
		var back_low: Variant = DishCodec._read_spec(low)
		if back_low == null or back_low[spec_key] != range[0]:
			broken.append("%s: below the range read %s" % [key, back_low[spec_key] if back_low != null else "refused"])
	TestUtil.check(broken.is_empty(), "the codec holds the run range%s" % ("" if broken.is_empty() else " (%s)" % [broken]))
