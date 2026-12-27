class_name StartConditions
extends RefCounted
## How a dish begins. Goal mode uses `StartConditions.new()`; free mode lets the player choose.

const MIN_BUPS := 1
const UM_PER_MM := 1000.0  ## the dish is chosen and shown in mm; the game works in µm
const MAX_BUPS := 250  ## the most founders a dish starts with (each can be named and coloured before the start)
const MIN_BUP_LIMIT := 10
const DEFAULT_RADIUS := 45000.0  ## µm: 45 mm, the dish goal mode uses and free mode starts with
const DEFAULT_BUP_LIMIT := 100000  ## what goal mode uses, and free mode starts with
const MAX_BUP_LIMIT := 2000000  ## how far the limit slider goes: how many the machine can run is for the player to find out (crowds near the top are for a machine with a strong GPU)
const MAX_SQUARES := 300  ## the smallest carrying limit; see `Dish.cap_for`. Past the limit room for growth is taken near where the bups grow
const MAX_NUTRIENT_DENSITY := 1000.0  ## units of nutrient in each mm² of the dish at the start (the info panel reads the nutrient in the same units/mm²)
const MAX_FEED_DENSITY := 20.0  ## units of nutrient added to each mm² of the dish every hour
const MIN_NUTRIENT_RESOLUTION := 100  ## the fewest grid squares across the dish's nutrient grid (the default: what a dish up to 2.5 mm across gets anyway)
const MAX_NUTRIENT_RESOLUTION := 400  ## the most (a grid square is the dish's width over this, so the biggest dish's are coarse; see Medium.FIELD_MAX_ACROSS)
const NUTRIENT_RESOLUTION_STEP := 50
const MIN_MEDIUM_THICKNESS := 1.0  ## water
const DEFAULT_MEDIUM_THICKNESS := 1.0  ## what `medium_thickness` starts as (water); the other settings start as their `var` says
const MAX_MEDIUM_THICKNESS := 100.0
const MAX_BLOOM_DENSITY := 100.0  ## plankton blooming in each mm² of the dish every sim-day (a big dish at a high bloom reaches Plankton.MAX_FLOATING, the most that float at once)
const MIN_DISH_RADIUS := 1000.0  ## µm: 1 mm, the smallest dish a player can choose (smaller ones are not much use)
const MIN_SIM_RADIUS := 150.0  ## µm: the smallest dish the simulation itself will run (the tests use small ones)
const MAX_DISH_RADIUS := 240000.0  ## µm: 240 mm in radius; the nutrient grid has the same number of grid squares at any size, so a big dish has coarse ones

const MIN_UPKEEP_FACTOR := 1.0  ## what staying alive costs in `Bup`'s figures; below it life is cheaper than real
const MAX_UPKEEP_FACTOR := 100.0  ## the most the cost of staying alive is raised to

## Each dish setting, named once. The key is the `StartConditions` var (its kind is the default's type, as `from_dict` reads it).
## `run`: the range the game accepts once a dish exists (`Dish`'s setters, `set_params`, the codec); null for a switch.
## `chosen`: the range a player chooses within (the setup screens, `from_dict`, `free_settings.json`); null: not chosen and not
##   in that file. A switch is chosen (read from the file) with no range of its own.
## `scope`: "game" (held once for the game), "dish" (per dish) or "start" (read when a dish is struck).
## `live`: a running dish takes a change through `set_params`.
const SETTINGS := {
	"radius": {"run": [MIN_SIM_RADIUS, MAX_DISH_RADIUS], "chosen": [MIN_DISH_RADIUS, MAX_DISH_RADIUS], "scope": "dish", "live": false},
	"bup_limit": {"run": [1, MAX_BUP_LIMIT], "chosen": [MIN_BUP_LIMIT, MAX_BUP_LIMIT], "scope": "dish", "live": true},
	"feed_density": {"run": [0.0, MAX_FEED_DENSITY], "chosen": [0.0, MAX_FEED_DENSITY], "scope": "dish", "live": true},
	"bloom_density": {"run": [0.0, MAX_BLOOM_DENSITY], "chosen": [0.0, MAX_BLOOM_DENSITY], "scope": "dish", "live": true},
	"upkeep_factor": {"run": [MIN_UPKEEP_FACTOR, MAX_UPKEEP_FACTOR], "chosen": null, "scope": "game", "live": true},
	"nutrient_resolution": {"run": [MIN_NUTRIENT_RESOLUTION, MAX_NUTRIENT_RESOLUTION], "chosen": [MIN_NUTRIENT_RESOLUTION, MAX_NUTRIENT_RESOLUTION], "scope": "game", "live": false},
	"medium_thickness": {"run": [MIN_MEDIUM_THICKNESS, MAX_MEDIUM_THICKNESS], "chosen": [MIN_MEDIUM_THICKNESS, MAX_MEDIUM_THICKNESS], "scope": "game", "live": false},
	"stationary_phase": {"run": null, "chosen": null, "scope": "game", "live": false},
	"death_husks": {"run": null, "chosen": null, "scope": "game", "live": false},
	"plankton_husks": {"run": null, "chosen": null, "scope": "game", "live": false},
	"nutrient_density": {"run": [0.0, MAX_NUTRIENT_DENSITY], "chosen": [0.0, MAX_NUTRIENT_DENSITY], "scope": "start", "live": false},
	"bups": {"run": [MIN_BUPS, MAX_BUPS], "chosen": [MIN_BUPS, MAX_BUPS], "scope": "start", "live": false},
	"tutorial": {"run": null, "chosen": null, "scope": "start", "live": false},
}

var bups := 4
var nutrient_density := 32.0  ## units of nutrient in each mm² of the dish at the start, spread evenly: enough that a few founders grow past the first goal (1,000 bups) with room to spare ([measured] at 10 mm radius, 10,000 units in all, about this much: all of 110 runs reached 1,000, at about 25-27 sim-hours; twice the nutrient gets there in about 12). A density, not a total, so the dish can be made any size without choosing the nutrient again.
var feed_density := 0.0  ## units of nutrient fed in to each mm² of the dish every hour, spread evenly (none by default: the starting nutrient is the medium they begin in)
var bloom_density := 0.0  ## plankton appearing in each mm² of the dish every sim-day, at random places, each bursting into nutrient some time later (a density, like the nutrient and the feed, so the dish can be any size without choosing it again)
var radius := DEFAULT_RADIUS  ## physical size of the dish
var medium_thickness := DEFAULT_MEDIUM_THICKNESS  ## how many times thicker than water the medium is: the nutrient spreads that many times slower in it (swimming is not slowed). An advanced option
var nutrient_resolution := MIN_NUTRIENT_RESOLUTION  ## grid squares across the dish's nutrient grid: more shows small nutrient clouds true in a big dish (a cell is the dish's width over this) and slows the simulation
## What the player chose for the founders, in order: {"name": "", "color": "#rrggbb"}. Founders beyond the list, and
## any with nothing chosen, start unnamed and in the default colour.
var founders: Array = []
var tutorial := true  ## the guided tour of the screen runs when the dish starts (goal mode always has it); on by default, as every free-mode default is goal mode's
var bup_limit := DEFAULT_BUP_LIMIT  ## the most bups the dish holds: past it the room for growth is taken from the bups near where the bups grow
var upkeep_factor := MIN_UPKEEP_FACTOR  ## multiplies what staying alive costs every bup (its base and per-mass maintenance); a game setting no player chooses: only the goals raise it (from experiment 2 on)
var stationary_phase := true  ## starving bups stop growing, shrink and die at a constant rate, as E. coli does (Biology.STARVE_*), instead of dying when the reserve is gone (an advanced option)
var plankton_husks := true  ## a plankton that dies leaves a husk that leaks its nutrient back slowly (Biology.HUSK_SECONDS) instead of bursting into a cloud (an advanced option)
var death_husks := true  ## a dead bup leaves a husk that leaks its nutrient back slowly (Biology.HUSK_SECONDS) instead of giving it back at once (an advanced option)


## Where free mode remembers the player's last choices (separate from the experiment save).
static var settings_path := "user://free_settings.json"


## Gives the founders evenly spaced colours (as far apart in hue as they can be), at random. This is how goal mode and
## the title screen's dish start.
## Every dish begins from these defaults, goal mode's included: free mode differs only in letting them be changed. The founders are in evenly spaced colours.
func _init() -> void:
	spread_founders()


func spread_founders() -> void:
	founders = []
	for color in Genome.spread_colors(bups):
		founders.append({"color": Genome.hex_of(color)})


## The table's keys of one scope ("game", "dish" or "start"), in the table's order.
static func keys_of(scope: String) -> Array[String]:
	var keys: Array[String] = []
	for key: String in SETTINGS:
		if SETTINGS[key]["scope"] == scope:
			keys.append(key)
	return keys


## The game's settings: every key of the game scope and its value.
func game_dict() -> Dictionary:
	var d := {}
	for key: String in keys_of("game"):
		d[key] = get(key)
	return d


## Puts the game's settings into `spec` (a spec as a dictionary: `DishSpec.to_dict`, a saved blob's): each game key, over what is there. The one
## place a game's keys reach a spec as data; a dish's spec takes them from here whether it is struck, loaded or thawed.
func put_game_into(spec: Dictionary) -> void:
	spec.merge(game_dict(), true)


## Takes the game's settings from `spec` (a spec as a dictionary): each game key it holds, as it is; a key it lacks stays.
func take_game_from(spec: Dictionary) -> void:
	for key: String in keys_of("game"):
		if spec.has(key):
			set(key, spec[key])


## An independent copy with the same values (not brought into range: a start a test builds outside it stays as it is). Goes through to_dict, so a new
## field only has to be added there.
func copy() -> StartConditions:
	var c := StartConditions.new()
	var d := to_dict()
	for key: String in d:
		c.set(key, d[key])
	return c


func to_dict() -> Dictionary:
	var d := {"founders": founders.slice(0, bups).duplicate(true)}  # (only the founders there are: nothing hidden is carried over)
	for key: String in SETTINGS:
		d[key] = get(key)
	return d


## The free-mode file's keys: every switch and the chosen numbers (not the game's upkeep, which no player chooses).
func chosen_dict() -> Dictionary:
	var d := {"founders": founders.slice(0, bups).duplicate(true)}
	for key: String in SETTINGS:
		if get(key) is bool or SETTINGS[key]["chosen"] != null:
			d[key] = get(key)
	return d


## Anything missing, malformed or out of range falls back to the default / the nearest valid value. The chosen keys only are
## read (the game's upkeep is not among them); a switch is read when it is a bool.
static func from_dict(d: Dictionary) -> StartConditions:
	var c := StartConditions.new()
	for key: String in SETTINGS:
		if c.get(key) is bool:
			if d.get(key) is bool:
				c.set(key, d[key])
		elif SETTINGS[key]["chosen"] != null:
			var range: Array = SETTINGS[key]["chosen"]
			var value := clampf(_number(d, key, float(c.get(key))), range[0], range[1])
			c.set(key, int(value) if c.get(key) is int else value)
	c.bup_limit = maxi(c.bup_limit, c.bups)  # the dish holds at least its founders
	var saved_founders: Variant = d.get("founders")
	if saved_founders is Array:
		c.founders = []  # (what was saved replaces the default colours)
		for entry in saved_founders.slice(0, MAX_BUPS):
			var founder := {}
			if entry is Dictionary:
				if entry.get("name") is String:
					founder["name"] = BupNames.clean(entry["name"])
				if Genome.is_hex_color(entry.get("color")):
					founder["color"] = entry["color"].to_lower()
			c.founders.append(founder)
	return c


func save() -> bool:
	var file := FileAccess.open(settings_path, FileAccess.WRITE)
	if file == null:
		push_warning("Could not save free-mode settings: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(chosen_dict()))
	return true


## The last saved choices, or the defaults if free mode has never been started.
static func load_saved() -> StartConditions:
	if not FileAccess.file_exists(settings_path):
		return StartConditions.new()
	var json := JSON.new()  # unlike JSON.parse_string, a bad file fails quietly
	if json.parse(FileAccess.get_file_as_string(settings_path)) != OK:
		return StartConditions.new()
	return from_dict(json.data) if json.data is Dictionary else StartConditions.new()


static func _number(d: Dictionary, key: String, fallback: float) -> float:
	var v: Variant = d.get(key)
	return float(v) if Validate.is_number(v) else fallback
