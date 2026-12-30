extends SceneTree
## Run: godot --headless --path . -s tests/dish_codec_test.gd
## DishCodec's blob format, on blobs built here (no device).
##
## Expected values:
## - Round trip: a blob with records, device blocks, clouds, husks, a world with pending rows of all four kinds, history, watch list and lineage
##   bytes, written, put through JSON text and read back, is the same blob: every block byte for byte, the spec and the world as dictionaries (equal and equal in hash), the
##   host's history keys, watch list (order kept), lineage bytes and nutrients_placed [derived: the blocks are bytes and the spec and
##   world are binary variants, so nothing is rounded]. Every key `Dish.host_part()` gives a dish comes back from a round trip with its value.
##   The lineage bytes imported into an empty LineageStore give the family tree the
##   source store exported: the same record count, the same `info` for every id [derived: import_bytes inserts every id of an export].
## - Malformed blobs refused: a dict that is of another format, lacks a block, has a block that does not decompress to its size or of the wrong size for
##   its part (a record, the dish's state, a grid, a slot, the lineage), a spec out of range in its radius, a world with a missing or
##   non-finite number: read_blob returns null each time, and the dictionary it was given is as it was (nothing is built on it). A limit or
##   feed out of range is made safe, not refused: limit 0 with 5 bups reads as 5, a feed of -3 as 0. Lineage bytes LineageStore.import_bytes cannot read whole are refused: a count with no count of names
##   after it (4 bytes, and a record with none), a name cut short by a byte, a byte past the names; read are none at all, a lineage of
##   no records (8 bytes) and one of two records and two names, which the store then holds (the second named "Ada").
## - Pending nutrient rows are refused when the pending value is missing or not a dictionary, a kind is unknown, a value is a plain array,
##   a row's size is not a multiple of its kind's stride, a number is not finite, or a row does not start at step 0. The input is not changed.
## - The game's settings are the save's, once: the saved spec holds no game or start key (settings_table_test), and read_blob puts
##   the game's keys into the spec it builds, before it checks the grid (a game with another resolution refuses a grid built for the first). A game
##   written and read back is the same (SaveGame.settings_of), and the part is read as strictly as a spec: each key missing, or of the wrong kind,
##   refuses the save (SaveGame.read gives {}), a resolution out of range refuses it, and the other numbers out of range are made safe: upkeep 1000
##   as 100 and 0.4 as 1, a medium of 1000 as 100.
## - Save in a format this reader does not know: a dictionary with "cells", "lineage" as a block and "moved_out" is refused, as is a file
##   of version 2: SaveGame.read gives {} for it.
## - Save layout: a save of two running dishes (the second in the main view), a frozen one with a 4 x 4 picture, the clock and the numbering reads back as it was written
##   (SaveGame.read, the picture's size, the label pairs as a dictionary), the frozen dish's shelf entry holds every key of the blob's host as its own copy of it, and
##   the save is refused when any part is missing or of the wrong kind: no dishes, the main
##   dish out of range or negative, no frozen list, a frozen dish with no time or freeze moment or a picture that is not a block, a dish of another format, an entry with no label,
##   a pair of labels of three numbers, a clock that is text, goals that are a list; and a save of version 3 (the one-dish layout).
## - Atomic write: a write that fails keeps the last save, a file cut short is told by its length, and a save left only in the temporary file is read (`_atomic_write`).
## - Save file round trip: a tracker at index 2 holding 1234.5678 seconds, and a dish, written with SaveGame.write to a scratch file and read back: the
##   tracker's index is 2 and its held time within 0.001 of 1234.5678, and the dish blob reads back equal to the one written.

const SCRATCH := "user://dish_codec_test_save.json"
## A lineage export recorded from the game's earlier CPU simulation, the one the pooled world replaced.
const LINEAGE_GOLDEN := "res://tools/gpu/golden/parity/lineage_export.bin.gz"
const NUMBER := 7


## The game the blob below was made in: every game key at a value no default has.
static func _game() -> StartConditions:
	var game := StartConditions.new()
	game.nutrient_resolution = StartConditions.MIN_NUTRIENT_RESOLUTION
	game.medium_thickness = 2.5
	game.upkeep_factor = 1.7
	game.stationary_phase = false
	game.death_husks = true
	game.plankton_husks = false
	return game


## `spec` (a spec as a dictionary) as the codec keeps it: without the start's keys (the game's come back from the game).
static func _as_saved(spec: Dictionary) -> Dictionary:
	var kept := spec.duplicate()
	for key in StartConditions.keys_of("start"):
		kept.erase(key)
	return kept


## `d` with its keys in order: the game's keys come back at the end of a read spec, and a dictionary's hash follows the order.
static func _sorted(d: Dictionary) -> Dictionary:
	var keys := d.keys()
	keys.sort()
	var out := {}
	for key: Variant in keys:
		out[key] = d[key]
	return out


func _init() -> void:
	var source := _blob()
	var original := source["blob"] as DishBlob
	var written := DishCodec.write_blob(original)
	var parsed: Variant = JSON.parse_string(JSON.stringify(written))
	_round_trip(original, parsed, source["store"])
	_host_part_round_trips(original)
	_refusals(written)
	_saved_world_keys(written)
	_grid_follows_the_game()
	_safe_values(original)
	_game_settings_part(original)
	_old_formats(written)
	_goal_tracker_through_a_save(original)
	_save_layout(original)
	_atomic_write(original)
	SaveGame.delete(SCRATCH)
	TestUtil.finish(self, "DISH CODEC TEST OK")


# ---- a blob made by hand ------------------------------------------------------------------------------------------------

## {blob, store}: five bups, a grid, clouds and husks of made-up numbers (the floats not exactly representable in decimal), a world with
## a source, plankton and a pending release, a history, a watch list and the lineage of the recorded export (its living bups the dish's).
func _blob() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var game_keys := {}
	_game().put_game_into(game_keys)
	var spec := DishSpec.from_dict(game_keys)
	spec.number = NUMBER
	spec.radius = 300.0
	spec.bup_limit = 1000
	spec.seed = 9223372036854775000  # (past a double's 53 bits)
	spec.step = 4321
	spec.feed_density = 9.1
	spec.bloom_density = 2.3
	var blob := DishBlob.new()
	blob.spec = spec.to_dict()
	blob.records = _random_bytes(rng, 5 * GpuLayout.RECORD_BYTES)
	blob.dstate = _random_bytes(rng, GpuLayout.DS_WORDS * 4)
	blob.dstate.encode_u32(GpuLayout.DS_COUNT * 4, 5)
	var n := DishGrid.squares_across(spec.radius, spec.nutrient_resolution)
	blob.conc = _random_floats(rng, n * n)
	blob.conc2 = _random_floats(rng, n * n)
	blob.dplo = _random_bytes(rng, n * n * 4)
	blob.dphi = _random_bytes(rng, n * n * 4)
	blob.clouds = _random_floats(rng, 3 * 8)
	blob.husks = _random_floats(rng, 2 * 8)
	var world := DishWorld.new(spec.radius, 5)
	world.set_bloom(2.3)
	world.apply({"op": "add_source", "pos": Vector2(12.5, -40.25), "rate": 4.1})
	world.apply({"op": "add_plankton", "pos": Vector2(-30.1, 77.7)})
	world.apply({"op": "add_plankton", "pos": Vector2(100.3, 5.9)})
	world.set_medium(500.0, 400.0, 0.5, 16.0)
	world.events(0.0, 3, 20.0)
	world.apply({"op": "move_source", "id": 1, "pos": Vector2(12.5, -40.25)})
	blob.world = world.save()
	var history := DishHistory.new()
	for i in 4:
		var stats := {"count": 10 + i, "harm": 0.01 * i, "mutator": 1.0, "donor": 0.1, "key": 0.0, "generation": 2.0 + i}
		for gene in Genome.GENES:
			stats[gene] = rng.randf()
		history.record((i + 1) * DishHistory.INTERVAL, stats)
	var f := FileAccess.open_compressed(LINEAGE_GOLDEN, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	var golden := f.get_buffer(f.get_length())
	var store := LineageStore.new()
	store.set_constants(Bup.RESERVE_PER_MASS, Bup.ADD_MASS_FACTOR)
	var live := _living_ids(golden)
	store.import_bytes(golden, PackedInt64Array(), live, NUMBER)
	var watched := PackedInt64Array([live[3], live[1], live[7]])
	for id in watched:
		store.pin(id, NUMBER)
	var exported := store.export_dish(NUMBER, live)
	blob.host = {"history": history.write(), "watched": watched, "lineage": exported["bytes"], "nutrients_placed": 3}
	return {"blob": blob, "store": store}


static func _random_bytes(rng: RandomNumberGenerator, size: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(size)
	for i in size:
		out[i] = rng.randi() & 0xFF
	return out


static func _random_floats(rng: RandomNumberGenerator, count: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(count)
	for i in count:
		out[i] = rng.randf() * 100.0 / 3.0
	return out


static func _living_ids(export: PackedByteArray) -> PackedInt64Array:
	var out := PackedInt64Array()
	var count := export.decode_u32(0)
	for i in count:
		var at := 4 + i * LineageStore.RECORD_BYTES
		if export.decode_s32(at + 8 + 8 + 4) < 0:
			out.append(export.decode_s64(at))
	return out


# ---- round trip ----------------------------------------------------------------------------------------------------------------

func _round_trip(original: DishBlob, parsed: Variant, store: LineageStore) -> void:
	var pending: Variant = original.world.get("pending", {})
	TestUtil.check(pending is Dictionary and pending.size() == 4 and not (pending["puffs"] as PackedFloat64Array).is_empty(), "the round-trip blob has a pending release and all four kinds")
	var back := DishCodec.read_blob(parsed, _game())
	TestUtil.check(back != null, "the blob reads back after JSON text")
	if back == null:
		return
	for part: String in ["records", "dstate", "conc", "conc2", "dplo", "dphi", "clouds", "husks"]:
		TestUtil.check(back.get(part) == original.get(part), "%s are the same after a save" % part)
	TestUtil.check(back.spec == _as_saved(original.spec) and _sorted(back.spec).hash() == _sorted(_as_saved(original.spec)).hash(), "the spec is the same, the 64-bit seed too (%s), the game's keys put back from the game" % back.spec.get("seed"))
	TestUtil.check(back.world == original.world and back.world.hash() == original.world.hash(), "the world is the same (plankton, sources, bloom, generator state)")
	TestUtil.check(back.host["history"] == original.host["history"], "the history is the same")
	TestUtil.check(back.host["watched"] == original.host["watched"], "the watch list keeps its order")
	TestUtil.check(back.host["lineage"] == original.host["lineage"], "the lineage bytes are the same")
	TestUtil.check(back.host["nutrients_placed"] == 3, "nutrients_placed is the same")
	TestUtil.check(not back.host.has("moved_out") and not written_has_moved_out(DishCodec.write_blob(original)), "no moved_out is kept")
	var fresh := LineageStore.new()
	fresh.set_constants(Bup.RESERVE_PER_MASS, Bup.ADD_MASS_FACTOR)
	fresh.import_bytes(back.host["lineage"], back.host["watched"], _living_ids(back.host["lineage"]), NUMBER)
	var exported := store.export_dish(NUMBER, _living_ids(original.host["lineage"]))
	TestUtil.check(fresh.record_count() == (exported["ids"] as PackedInt64Array).size(), "the merged family tree has the %d records exported (%d)" % [(exported["ids"] as PackedInt64Array).size(), fresh.record_count()])
	var same := true
	for id: int in exported["ids"]:
		same = same and fresh.info(id) == store.info(id)
	TestUtil.check(same, "every merged record has the figures of the source store's")
	for id in back.host["watched"]:
		TestUtil.check(fresh.holds(id) > 0, "the watched bup %d is held after the merge" % id)


## Every key Dish.host_part() gives a dish comes back from a round trip, with its value (DishCodec names the host's keys in
## write_blob and read_blob; this catches the two drifting apart).
func _host_part_round_trips(original: DishBlob) -> void:
	var dish := Dish.new()
	var stats := {"count": 5, "harm": 0.1, "mutator": 1.0, "donor": 0.2, "key": 0.0, "generation": 2.0}
	for gene in Genome.GENES:
		stats[gene] = 0.5
	dish.history.record(DishHistory.INTERVAL, stats)
	var part := dish.host_part()
	var blob := DishBlob.new()
	blob.version = original.version
	blob.spec = original.spec
	blob.dstate = original.dstate
	blob.records = original.records
	blob.conc = original.conc
	blob.conc2 = original.conc2
	blob.dplo = original.dplo
	blob.dphi = original.dphi
	blob.clouds = original.clouds
	blob.husks = original.husks
	blob.world = original.world
	blob.host = part.merged({"lineage": original.host["lineage"]})
	var parsed: Variant = JSON.parse_string(JSON.stringify(DishCodec.write_blob(blob)))
	var back := DishCodec.read_blob(parsed, _game())
	TestUtil.check(back != null, "a blob whose host is a dish's host_part() round-trips")
	if back == null:
		return
	for key: String in part:
		TestUtil.check(back.host.has(key) and back.host[key] == part[key], "the round trip keeps the host's %s key and its value" % key)


## Lineage bytes as LineageStore.export_dish writes them: `records` records (ids 1 on, the rest 0), a name for each of the first of them
## from `names`, then `drop` bytes taken off the end.
static func _lineage(records: int, names: Array, drop: int) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(4 + records * LineageStore.RECORD_BYTES + 4)
	out.encode_u32(0, records)
	for i in records:
		out.encode_s64(4 + i * LineageStore.RECORD_BYTES, i + 1)
	out.encode_u32(4 + records * LineageStore.RECORD_BYTES, names.size())
	for i in names.size():
		var text: PackedByteArray = String(names[i]).to_utf8_buffer()
		var head := PackedByteArray()
		head.resize(12)
		head.encode_s64(0, i + 1)
		head.encode_u32(8, text.size())
		out.append_array(head + text)
	return out.slice(0, out.size() - drop)


static func written_has_moved_out(d: Dictionary) -> bool:
	return d.has("moved_out")


# ---- malformed blobs refused ----------------------------------------------------------------------------------------------------------------

func _refusals(written: Dictionary) -> void:
	var cases := {
		"another format": func(d: Dictionary) -> void: d["format"] = DishCodec.FORMAT + 1,
		"no format": func(d: Dictionary) -> void: d.erase("format"),
		"a block missing": func(d: Dictionary) -> void: d.erase("conc2"),
		"a block that does not decompress to its size": func(d: Dictionary) -> void: d["records"]["raw"] = int(d["records"]["raw"]) + 112,
		"a block cut short": func(d: Dictionary) -> void: d["meta"]["z"] = str(d["meta"]["z"]).substr(0, 20),
		"records of the wrong size": func(d: Dictionary) -> void: d["records"] = DishCodec.pack_bytes(PackedByteArray([1, 2, 3])),
		"a state of the wrong size": func(d: Dictionary) -> void: d["dstate"] = DishCodec.pack_bytes(PackedByteArray([1, 2, 3, 4])),
		"a grid of the wrong size": func(d: Dictionary) -> void: d["conc"] = DishCodec.pack_bytes(PackedByteArray([0, 0, 0, 0])),
		"a slot block of the wrong size": func(d: Dictionary) -> void: d["clouds"] = DishCodec.pack_bytes(PackedByteArray([0, 0, 0, 0])),
		"lineage bytes that claim more records than they hold": func(d: Dictionary) -> void: d["lineage"] = DishCodec.pack_bytes(PackedByteArray([200, 0, 0, 0, 1, 2])),
		"lineage bytes of a count alone (no count of names)": func(d: Dictionary) -> void: d["lineage"] = DishCodec.pack_bytes(PackedByteArray([0, 0, 0, 0])),
		"lineage bytes of a record and no count of names": func(d: Dictionary) -> void: d["lineage"] = DishCodec.pack_bytes(_lineage(1, [], 4)),
		"lineage bytes with a name cut short": func(d: Dictionary) -> void: d["lineage"] = DishCodec.pack_bytes(_lineage(1, ["bup"], 1)),
		"lineage bytes with more after the names": func(d: Dictionary) -> void: d["lineage"] = DishCodec.pack_bytes(_lineage(1, ["bup"], 0) + PackedByteArray([0])),
	}
	for what: String in cases:
		var d: Dictionary = written.duplicate(true)
		cases[what].call(d)
		TestUtil.check(DishCodec.read_blob(d, _game()) == null, "refused: %s" % what)
	var wrong_count: Dictionary = written.duplicate(true)
	var state: PackedByteArray = DishCodec.unpack_bytes(wrong_count["dstate"])
	state.encode_u32(GpuLayout.DS_COUNT * 4, 6)
	wrong_count["dstate"] = DishCodec.pack_bytes(state)
	TestUtil.check(DishCodec.read_blob(wrong_count, _game()) == null, "refused: a count in the state that is not the records'")
	var meta_edits := {
		"a radius out of range": func(m: Dictionary) -> void: m["spec"]["radius"] = 1.0e9,
		"a radius that is not finite": func(m: Dictionary) -> void: m["spec"]["radius"] = INF,
		"a spec number missing": func(m: Dictionary) -> void: m["spec"].erase("bup_limit"),
		"a spec number that is text": func(m: Dictionary) -> void: m["spec"]["feed_density"] = "9",
		"a world number that is not finite": func(m: Dictionary) -> void: m["world"]["time"] = NAN,
		"a world number missing": func(m: Dictionary) -> void: m["world"].erase("rng_state"),
		"pending missing": func(m: Dictionary) -> void: m["world"].erase("pending"),
		"pending that is not a dictionary": func(m: Dictionary) -> void: m["world"]["pending"] = [],
		"pending with an unknown kind": func(m: Dictionary) -> void: m["world"]["pending"] = {"unknown": PackedFloat64Array()},
		"pending with a plain array": func(m: Dictionary) -> void: m["world"]["pending"] = {"discs": [0.0, 1.0, 2.0, 3.0, 4.0]},
		"a pending row of the wrong size": func(m: Dictionary) -> void: m["world"]["pending"] = {"discs": PackedFloat64Array([0.0])},
		"a pending number that is not finite": func(m: Dictionary) -> void: m["world"]["pending"] = {"discs": PackedFloat64Array([0.0, NAN, 2.0, 3.0, 4.0])},
		"a pending row not at step zero": func(m: Dictionary) -> void: m["world"]["pending"] = {"discs": PackedFloat64Array([1.0, 1.0, 2.0, 3.0, 4.0])},
		"a plankton with no place": func(m: Dictionary) -> void: m["world"]["plankton"][0].erase("pos"),
		"a source of the wrong kind": func(m: Dictionary) -> void: m["world"]["sources"][1] = 5,
		"a watch list of text": func(m: Dictionary) -> void: m["host"]["watched"] = ["a"],
		"a history that is not one": func(m: Dictionary) -> void: m["host"]["history"] = 5,
	}
	for what: String in meta_edits:
		var d: Dictionary = written.duplicate(true)
		var meta: Dictionary = bytes_to_var(DishCodec.unpack_bytes(d["meta"]))
		meta_edits[what].call(meta)
		d["meta"] = DishCodec.pack_bytes(var_to_bytes(meta))
		TestUtil.check(DishCodec.read_blob(d, _game()) == null, "refused: %s" % what)
	for kept: Array in [[PackedByteArray(), "no lineage"], [_lineage(0, [], 0), "a lineage of no records (8 bytes)"], [_lineage(2, ["bup", "Ada"], 0), "two records and two names"]]:
		var d: Dictionary = written.duplicate(true)
		d["lineage"] = DishCodec.pack_bytes(kept[0])
		TestUtil.check(DishCodec.read_blob(d, _game()) != null, "read: lineage bytes of %s" % kept[1])
	var named := LineageStore.new()
	named.import_bytes(_lineage(2, ["bup", "Ada"], 0), PackedInt64Array(), PackedInt64Array([1, 2]), NUMBER)
	TestUtil.check(named.has_record(1) and named.has_record(2) and String(named.info(2).get("name", "")) == "Ada", "the store reads every lineage the codec lets through (2 records, the second named Ada: %s)" % [named.info(2)])
	var before := written.hash()
	DishCodec.read_blob(written, _game())
	TestUtil.check(written.hash() == before, "reading leaves the dictionary as it was")
	TestUtil.check(DishCodec.read_blob({}, _game()) == null and DishCodec.read_blob({"nope": 1}, _game()) == null, "refused: garbage")


## The saved world holds none of what the spec says of it (size, bloom, husks, medium); which keys the saved spec holds is settings_table_test's.
func _saved_world_keys(written: Dictionary) -> void:
	var world: Dictionary = (bytes_to_var(DishCodec.unpack_bytes(written["meta"])) as Dictionary)["world"]
	TestUtil.check(not world.has("radius") and not world.has("bloom_density") and not world.has("plankton_husks") and not world.has("diffusion") and not world.has("handover_len") and not world.has("nutrient_energy"), "the saved world holds none of what the spec says of it (size, bloom, husks, medium)")


## The grid is checked against the game's resolution, which the saved spec does not hold: a dish whose grid depends on it reads with the game it was made in
## and is refused with another.
func _grid_follows_the_game() -> void:
	var spec := DishSpec.new()
	spec.number = NUMBER
	spec.radius = 1500.0
	spec.nutrient_resolution = 100
	spec.bup_limit = 1000
	var n := DishGrid.squares_across(spec.radius, 100)
	var blob := DishBlob.new()
	blob.spec = spec.to_dict()
	blob.dstate.resize(GpuLayout.DS_WORDS * 4)
	blob.conc.resize(n * n)
	blob.conc2.resize(n * n)
	blob.dplo.resize(n * n * 4)
	blob.dphi.resize(n * n * 4)
	blob.world = DishWorld.new(spec.radius, 5).save()
	blob.host = {"history": DishHistory.new().write(), "watched": PackedInt64Array(), "lineage": PackedByteArray(), "nutrients_placed": 0}
	var written := DishCodec.write_blob(blob)
	var same := StartConditions.new()
	same.nutrient_resolution = 100
	var finer := StartConditions.new()
	finer.nutrient_resolution = 200
	TestUtil.check(DishGrid.squares_across(1500.0, 100) != DishGrid.squares_across(1500.0, 200), "the dish below has a grid that depends on the resolution")
	TestUtil.check(DishCodec.read_blob(written, same) != null, "a dish reads with the resolution it was made with, which its saved spec does not hold")
	TestUtil.check(DishCodec.read_blob(written, finer) == null, "refused: a game whose resolution makes another grid than the saved one")


func _safe_values(original: DishBlob) -> void:
	var edited := DishBlob.new()
	edited.spec = original.spec.duplicate()
	edited.spec["bup_limit"] = 0
	edited.spec["feed_density"] = -3.0
	for part: String in ["records", "dstate", "conc", "conc2", "dplo", "dphi", "clouds", "husks", "world", "host"]:
		edited.set(part, original.get(part))
	var back := DishCodec.read_blob(DishCodec.write_blob(edited), _game())
	TestUtil.check(back != null, "an out-of-range limit and feed are not refused")
	if back == null:
		return
	TestUtil.check(back.spec["bup_limit"] == 5, "a limit of 0 with 5 bups reads as 5 (%s)" % back.spec["bup_limit"])
	TestUtil.check(back.spec["feed_density"] == 0.0, "a feed of -3 reads as 0 (%s)" % back.spec["feed_density"])


## The game's settings in a save: written and read back the same; read as strictly as a spec (a key missing or of the wrong kind refuses the save, a
## resolution out of range too), and the other numbers out of range made safe.
func _game_settings_part(original: DishBlob) -> void:
	var game := _game()
	var good := TestUtil.single(original, {}, game)
	TestUtil.check(SaveGame.write(good, SCRATCH), "a save with the game's settings is written")
	var saved := SaveGame.read(SCRATCH)
	var back := SaveGame.settings_of(saved) if not saved.is_empty() else null
	TestUtil.check(back != null and back.game_dict() == game.game_dict(), "the game's settings read back as they were written (%s)" % [back.game_dict() if back != null else "no save"])
	TestUtil.check(not good["settings"].has("bup_limit") and not good["settings"].has("radius") and good["settings"].size() == StartConditions.keys_of("game").size(), "the save's settings hold the game's keys and no other")
	var edits := {}
	for key: String in StartConditions.keys_of("game"):
		edits["no %s" % key] = func(d: Dictionary) -> void: d["settings"].erase(key)
		var wrong: Variant = "x" if game.get(key) is bool else "x"
		edits["%s that is text" % key] = func(d: Dictionary) -> void: d["settings"][key] = wrong
		if game.get(key) is bool:
			edits["%s that is a number" % key] = func(d: Dictionary) -> void: d["settings"][key] = 1
		else:
			edits["%s that is a switch" % key] = func(d: Dictionary) -> void: d["settings"][key] = true
	edits["no settings"] = func(d: Dictionary) -> void: d.erase("settings")
	edits["settings that are a list"] = func(d: Dictionary) -> void: d["settings"] = []
	edits["a resolution above the run range"] = func(d: Dictionary) -> void: d["settings"]["nutrient_resolution"] = StartConditions.MAX_NUTRIENT_RESOLUTION + 1
	edits["a resolution below the run range"] = func(d: Dictionary) -> void: d["settings"]["nutrient_resolution"] = StartConditions.MIN_NUTRIENT_RESOLUTION - 1
	for what: String in edits:
		var bad: Dictionary = JSON.parse_string(JSON.stringify(good))
		(edits[what] as Callable).call(bad)
		TestUtil.check(SaveGame.write(bad, SCRATCH) and SaveGame.read(SCRATCH).is_empty(), "refused: a save with %s" % what)
	var safe: Dictionary = JSON.parse_string(JSON.stringify(good))
	safe["settings"]["upkeep_factor"] = 1000.0
	safe["settings"]["medium_thickness"] = 1000.0
	SaveGame.write(safe, SCRATCH)
	var big := SaveGame.settings_of(SaveGame.read(SCRATCH))
	TestUtil.check(big != null and big.upkeep_factor == StartConditions.MAX_UPKEEP_FACTOR and big.medium_thickness == StartConditions.MAX_MEDIUM_THICKNESS, "an upkeep of 1000 reads as %s and a medium of 1000 as %s" % [StartConditions.MAX_UPKEEP_FACTOR, StartConditions.MAX_MEDIUM_THICKNESS])
	safe["settings"]["upkeep_factor"] = 0.4
	safe["settings"]["medium_thickness"] = 0.0
	SaveGame.write(safe, SCRATCH)
	var low := SaveGame.settings_of(SaveGame.read(SCRATCH))
	TestUtil.check(low != null and low.upkeep_factor == StartConditions.MIN_UPKEEP_FACTOR and low.medium_thickness == StartConditions.MIN_MEDIUM_THICKNESS, "an upkeep of 0.4 reads as %s and a medium of 0 as %s" % [StartConditions.MIN_UPKEEP_FACTOR, StartConditions.MIN_MEDIUM_THICKNESS])
	SaveGame.delete(SCRATCH)


# ---- unknown save format ----------------------------------------------------------------------------------------------------------------

func _old_formats(written: Dictionary) -> void:
	var old := {"next_id": 5, "radius": 300.0, "cells": written["records"], "lineage": written["lineage"], "moved_out": [], "time": 0.0}
	TestUtil.check(DishCodec.read_blob(old, _game()) == null, "refused: a dish save in a format this reader does not know")
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(JSON.stringify({"version": 2, "dish": old, "goals": {}}))
	file.close()
	TestUtil.check(SaveGame.read(SCRATCH).is_empty() and not SaveGame.has_save(SCRATCH), "refused: a save file of version 2")


# ---- save layout ------------------------------------------------------------------------------------------------------------------------

func _save_layout(original: DishBlob) -> void:
	var picture := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	picture.fill(Color8(64, 128, 192))
	var frozen_shelf := FrozenDish.new()
	frozen_shelf.label = 3
	frozen_shelf.time = 12.5
	frozen_shelf.saved_at = 77.25
	frozen_shelf.bups = 5
	frozen_shelf.picture = ImageTexture.create_from_image(picture)
	var good := SaveGame.make([SaveGame.dish_entry(1, original), SaveGame.dish_entry(2, original)], 1, [SaveGame.frozen_entry(frozen_shelf, original, 0.0)], 40.0, 4, 3, {NUMBER: 1, 9: 2}, {"index": 1, "held": 0.0}, _game())
	TestUtil.check(SaveGame.write(good, SCRATCH), "a save of two running dishes and a frozen one is written")
	var saved := SaveGame.read(SCRATCH)
	TestUtil.check(not saved.is_empty() and saved["dishes"].size() == 2 and int(saved["main"]) == 1 and saved["frozen"].size() == 1, "...and read back with its dishes, its main dish and its frozen dish")
	if saved.is_empty():
		return
	var shown := SaveGame.picture_of(saved["frozen"][0])
	TestUtil.check(shown != null and shown.get_size() == Vector2i(4, 4) and shown.get_pixel(1, 1) == Color8(64, 128, 192), "the frozen dish's picture comes back as it was")
	TestUtil.check(SaveGame.label_of(saved) == {NUMBER: 1, 9: 2} and int(saved["next_dish_number"]) == 4 and int(saved["labels_given"]) == 3 and float(saved["clock"]) == 40.0, "the numbering and the clock come back")
	TestUtil.check(float(saved["frozen"][0]["time"]) == 12.5 and float(saved["frozen"][0]["frozen_at"]) == 77.25, "the frozen dish's game-clock time and its freeze moment on the game's clock come back")
	var bare := FrozenDish.new()
	bare.saved_at = 0.0
	TestUtil.check(SaveGame.picture_of(SaveGame.frozen_entry(bare, original, 0.0)) == null, "a frozen dish with no picture has none")
	var frozen_blob := DishCodec.read_blob(saved["frozen"][0]["dish"], _game())
	var shelf := SaveGame.shelf_entry(saved["frozen"][0], frozen_blob)
	TestUtil.check(shelf.host == frozen_blob.host, "the frozen dish's shelf entry holds every key of the blob's host")
	shelf.host["history"] = {}
	TestUtil.check(frozen_blob.host.has("history"), "the shelf entry's host is its own dictionary: writing to it leaves the blob's")
	TestUtil.check(shelf.number == frozen_blob.number() and shelf.label == 3 and shelf.time == 12.5 and shelf.saved_at == 77.25 and shelf.bups == 5, "the shelf entry's number, label, time, freeze moment and count come from the save")
	TestUtil.check(shelf.picture != null and shelf.reply != null and shelf.reply.value() == frozen_blob, "the shelf entry's picture and reply hold the dish")
	var broken := {
		"no dishes": func(s: Dictionary) -> void: s["dishes"] = [],
		"dishes of no kind": func(s: Dictionary) -> void: s["dishes"] = "x",
		"a main dish out of range": func(s: Dictionary) -> void: s["main"] = 2,
		"a negative main dish": func(s: Dictionary) -> void: s["main"] = -1,
		"no main dish": func(s: Dictionary) -> void: s.erase("main"),
		"no frozen list": func(s: Dictionary) -> void: s.erase("frozen"),
		"a frozen dish with no time": func(s: Dictionary) -> void: s["frozen"][0].erase("time"),
		"a frozen dish with no freeze moment": func(s: Dictionary) -> void: s["frozen"][0].erase("frozen_at"),
		"a frozen dish whose freeze moment is text": func(s: Dictionary) -> void: s["frozen"][0]["frozen_at"] = "77",
		"a frozen dish with no bups": func(s: Dictionary) -> void: s["frozen"][0].erase("bups"),
		"a picture that is not a block": func(s: Dictionary) -> void: s["frozen"][0]["picture"] = "x",
		"a dish of another format": func(s: Dictionary) -> void: s["dishes"][0]["dish"]["format"] = DishCodec.FORMAT - 1,
		"no settings": func(s: Dictionary) -> void: s.erase("settings"),
		"a frozen dish of another format": func(s: Dictionary) -> void: s["frozen"][0]["dish"]["format"] = DishCodec.FORMAT + 1,
		"an entry with no label": func(s: Dictionary) -> void: s["dishes"][1].erase("label"),
		"an entry with no dish": func(s: Dictionary) -> void: s["dishes"][1].erase("dish"),
		"a pair of labels of three numbers": func(s: Dictionary) -> void: s["label_of"][0].append(1),
		"labels of no kind": func(s: Dictionary) -> void: s["label_of"] = {},
		"a clock that is text": func(s: Dictionary) -> void: s["clock"] = "40",
		"no next dish number": func(s: Dictionary) -> void: s.erase("next_dish_number"),
		"goals that are a list": func(s: Dictionary) -> void: s["goals"] = [],
	}
	for what: String in broken:
		var bad: Dictionary = JSON.parse_string(JSON.stringify(good))
		(broken[what] as Callable).call(bad)
		TestUtil.check(SaveGame.write(bad, SCRATCH) and SaveGame.read(SCRATCH).is_empty() and not SaveGame.has_save(SCRATCH), "refused: a save with %s" % what)
	var old := {"version": 3, "dish": good["dishes"][0]["dish"], "goals": {}}
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(JSON.stringify(old))
	file.close()
	TestUtil.check(SaveGame.read(SCRATCH).is_empty(), "refused: a save file of version 3, whose layout holds one dish")


## A save is written to a temporary file beside it and renamed over it: a write that fails (a folder at the temporary file's path) leaves the old save as it was, and a
## successful one leaves no temporary file behind. A file cut short is told by its length. When the rename fails and no save is at the path (a folder there), the
## temporary file is kept, a further write that fails leaves it, and it is read as the save; a write that succeeds puts the new save at the path, and a delete
## takes both. A temporary file that is cut short is no save.
func _atomic_write(original: DishBlob) -> void:
	var good := SaveGame.make([SaveGame.dish_entry(1, original)], 0, [], 0.0, 2, 1, {NUMBER: 1}, {}, _game())
	TestUtil.check(SaveGame.write(good, SCRATCH), "a save is written")
	var before := FileAccess.get_file_as_string(SCRATCH)
	var tmp := SCRATCH + ".tmp"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(tmp))
	var better := SaveGame.make([SaveGame.dish_entry(1, original)], 0, [], 1.0, 2, 1, {NUMBER: 1}, {}, _game())
	TestUtil.check(not SaveGame.write(better, SCRATCH), "a write with a folder at the temporary file's path fails")
	TestUtil.check(FileAccess.get_file_as_string(SCRATCH) == before, "...and the old save is as it was")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
	TestUtil.check(SaveGame.write(good, SCRATCH), "a save is written again")
	TestUtil.check(not FileAccess.file_exists(tmp), "...and no temporary file is left behind")

	# The length tells a file cut short from a whole one.
	var whole := FileAccess.get_file_as_bytes(SCRATCH)
	TestUtil.check(SaveGame._is_whole(SCRATCH, whole.size()), "a file that holds every byte is whole")
	_store(tmp, whole.slice(0, whole.size() - 1))
	TestUtil.check(not SaveGame._is_whole(tmp, whole.size()), "a file one byte short is not whole")

	# The rename fails with no save at the path: the temporary file is the only save.
	SaveGame.delete(SCRATCH)
	TestUtil.check(not FileAccess.file_exists(SCRATCH) and not FileAccess.file_exists(tmp), "a delete takes the save and the temporary file")
	var at := ProjectSettings.globalize_path(SCRATCH)
	DirAccess.make_dir_recursive_absolute(at)
	TestUtil.check(not SaveGame.write(good, SCRATCH), "a write whose rename fails (a folder at the save's path) fails")
	TestUtil.check(FileAccess.get_file_as_bytes(tmp) == whole, "...and keeps the temporary file, the only save there is")
	TestUtil.check(not SaveGame.write(better, SCRATCH), "a further write fails too")
	TestUtil.check(FileAccess.get_file_as_bytes(tmp) == whole, "...and leaves the only save as it was")
	DirAccess.remove_absolute(at)
	TestUtil.check(SaveGame.has_save(SCRATCH) and SaveGame.read(SCRATCH)["clock"] == 0.0, "with no file at the save's path the temporary file is read as the save")
	TestUtil.check(SaveGame.write(better, SCRATCH) and SaveGame.read(SCRATCH)["clock"] == 1.0 and not FileAccess.file_exists(tmp), "the next write puts the new save at its path, with no temporary file left")
	SaveGame.delete(SCRATCH)
	_store(tmp, whole.slice(0, whole.size() / 2))
	TestUtil.check(not SaveGame.has_save(SCRATCH), "a temporary file cut short is no save")
	SaveGame.delete(SCRATCH)


func _store(path: String, bytes: PackedByteArray) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


# ---- save file round trip ----------------------------------------------------------------------------------------------------------------

func _goal_tracker_through_a_save(original: DishBlob) -> void:
	var tracker := GoalTracker.new()
	tracker.index = 2
	tracker.held = 1234.5678
	TestUtil.check(SaveGame.write(TestUtil.single(original, tracker.to_dict(), _game()), SCRATCH), "the scratch save is written")
	var saved := SaveGame.read(SCRATCH)
	TestUtil.check(not saved.is_empty(), "the scratch save is read")
	if saved.is_empty():
		return
	var again := GoalTracker.new()
	again.from_dict(saved["goals"])
	TestUtil.check(again.index == 2, "the goal tracker's index is restored (%d)" % again.index)
	TestUtil.check(absf(again.held - 1234.5678) < 0.001, "the goal tracker's held time is restored (%s)" % again.held)
	var back := DishCodec.read_blob(saved["dishes"][0]["dish"], SaveGame.settings_of(saved))
	TestUtil.check(back != null and back.records == original.records and back.world == original.world and back.spec == _as_saved(original.spec), "the dish in the save file is the dish that was written")
