class_name DishSpec
extends RefCounted
## A new dish for `SimCore.add_dish`: its size, grid, limit, settings, seed and founders. Positions are dish-local (µm
## from the centre). The founders are whole records (GpuLayout.RECORD_BYTES each, from RecordCodec or a test's builder); the core writes
## them as the dish's first segment and gives them the world's next ids in founder order.
## A running dish's change of settings (`SimCore.set_params`) is a spec too, without founders or world: only its live settings are read (`take_live`).

var number := 1  ## the dish's number (its name, and what a birth event carries); never reused in a game
var radius := 3000.0  ## µm
var nutrient_resolution := StartConditions.MIN_NUTRIENT_RESOLUTION  ## the most grid squares across the nutrient grid (as StartConditions.nutrient_resolution)
var bup_limit := StartConditions.DEFAULT_BUP_LIMIT  ## the most bups the dish holds (as StartConditions.bup_limit)
var seed := 0  ## the dish's random seed; 0: derived from the world's seed and the number
var step := 0  ## the dish's own step at the start (0 for a new dish)
var stationary_phase := false  ## starving bups stop growing, shrink and die (as StartConditions.stationary_phase)
var death_husks := false  ## a dead bup leaves a husk (as StartConditions.death_husks)
var plankton_husks := false  ## a dead plankton leaves a husk (as StartConditions.plankton_husks)
var nutrient_density := 32.0  ## units of nutrient in each mm² at the start (StartConditions.nutrient_density)
var feed_density := 0.0  ## units fed in to each mm² every hour (StartConditions.feed_density)
var bloom_density := 0.0  ## plankton in each mm² every sim-day (StartConditions.bloom_density): the dish's DishWorld acts on it; the core's spec keeps it for a pipette's new dish and a freeze
var upkeep_factor := 1.0  ## the upkeep factor (StartConditions.upkeep_factor)
var medium_thickness := Biology.MEDIUM_THICKNESS  ## as StartConditions.medium_thickness: the medium's diffusion is the water's over this
var patch_seed := 0  ## the landscape of richer and poorer patches the nutrient follows; 0: derived from the seed
var patchiness := Medium.NUTRIENT_PATCHINESS
var noise_reference := -1.0  ## the dish's receptor-noise scale for chemotaxis (DP_NOISE_REFERENCE); under 0: the constants' (every game dish; the motion table's pseudo-dishes each set their own)
var cloud_quota := 262144  ## clouds the dish may hold
var husk_quota := 200000  ## husks the dish may hold (MAX_HUSKS)
var founders := PackedByteArray()  ## the founders' records
var founder_names: Array[String] = []  ## the names the founders were given, in their order ("" for none): the simulation binds each to its founder's id when it adds the dish
var world := {}  ## what the dish's DishWorld starts with (plankton, sources), for the host that keeps it


## The medium's diffusion coefficient (µm²/s).
func diffusion() -> float:
	return Biology.WATER_DIFFUSION / medium_thickness


## The DP_FLAGS bits the switches make (GpuLayout.DPF_STATIONARY, DPF_DEATH_HUSKS, DPF_PLANKTON_HUSKS); the core adds its own.
func flag_bits() -> int:
	return (int(stationary_phase) << GpuLayout.DPF_STATIONARY) | (int(death_husks) << GpuLayout.DPF_DEATH_HUSKS) | (int(plankton_husks) << GpuLayout.DPF_PLANKTON_HUSKS)


## Takes `other`'s live settings (the keys of StartConditions.SETTINGS a running dish takes a change of), each held to its run range; every
## other field stays as it is, so a spec sent for a change cannot change a dish's size, medium or switches.
func take_live(other: DishSpec) -> void:
	for key: String in StartConditions.SETTINGS:
		var row: Dictionary = StartConditions.SETTINGS[key]
		if not row["live"]:
			continue
		var run: Array = row["run"]
		if typeof(get(key)) == TYPE_INT:
			set(key, clampi(int(other.get(key)), int(run[0]), int(run[1])))
		else:
			set(key, clampf(float(other.get(key)), float(run[0]), float(run[1])))


## The spec as plain data (a DishBlob keeps it).
func to_dict() -> Dictionary:
	return {
		"number": number, "radius": radius, "nutrient_resolution": nutrient_resolution, "bup_limit": bup_limit, "seed": seed, "step": step,
		"stationary_phase": stationary_phase, "death_husks": death_husks, "plankton_husks": plankton_husks,
		"nutrient_density": nutrient_density, "feed_density": feed_density, "bloom_density": bloom_density, "upkeep_factor": upkeep_factor,
		"medium_thickness": medium_thickness, "patch_seed": patch_seed, "patchiness": patchiness, "cloud_quota": cloud_quota,
		"husk_quota": husk_quota, "noise_reference": noise_reference,
	}


static func from_dict(d: Dictionary) -> DishSpec:
	var s := DishSpec.new()
	for k: String in d:
		s.set(k, d[k])
	return s


func copy() -> DishSpec:
	var s := DishSpec.from_dict(to_dict())
	s.founders = founders.duplicate()
	s.founder_names = founder_names.duplicate()
	s.world = world.duplicate(true)
	return s
