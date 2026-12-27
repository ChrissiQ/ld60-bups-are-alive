class_name Dish
extends RefCounted
## A petri dish of the game, with nothing of how it is drawn (its picture on the screen is a DishView, which hands it a frame's work with
## `update`). Its bups, nutrient, clouds, husks, plankton and sources run in the simulation's pooled world (SimService's
## WorldClient: a dish of it under `handle`); this is the dish's state here and its link to that one: it asks for the dish (`strike`, `load_blob`),
## sends the player's edits as commands and the questions about it, and keeps what the snapshots say of it (its count and figures, its plankton and
## sources, the answers about the bups it asks after, its history's samples). It also keeps the watch list (pins in the shared LineageStore, held by
## the dish's number) and the names.
## Lengths are µm, positions are the dish's own (from its centre) and times are seconds of simulation time, which runs at real biological rates (see
## Biology); the player's playback speed only multiplies how much of it passes per second. Bups are named by a stable id (an int).
## Whoever drops a dish takes it out of the world first (`leave_world`).

signal extinct(dish: Dish)
signal refused(dish: Dish)  ## the simulation refused this dish (no room for it in the memory budget): it is in no world (`handle` is -1 from now on)
signal begun(struck: bool)  ## a run of the dish begins (struck, loaded or adopted): what was picked in it before is gone. Sent before the dish is in the world
signal radius_changed  ## a resize was asked, or the world refused one: the dish is another size

const DEFAULT_RADIUS := 10000.0  ## µm: 10 mm, the dish before any start (the tests' dish too); goal mode and free mode start from StartConditions.DEFAULT_RADIUS
const NUTRIENT_SCATTER := 5.0  ## radius a dose spreads over, per sqrt(nutrient) in it
const MAX_SOURCES := 1000
const MAX_WATCHED := 1000  ## the most bups on the watch list
const SUGGESTED_BLOOM_DENSITY := 0.08  ## plankton in each mm² every sim-day that the goal text suggests: about one an hour on a 10 mm dish, 300 units an hour
const GOAL_UPKEEP_FACTOR := 3.0  ## how much costlier staying alive is once goal mode reaches experiment 2 (set by GoalTracker.apply_costs; 1 elsewhere) [choice: x10 kills colonies outright, x3 does not]
const BLOOM_DENSITY_STEP := 0.01  ## the bloom density moves in these steps (plankton in each mm² a sim-day)
const MIN_SOURCE_RATE := 0.5  ## nutrients per minute, like the global feed
const MAX_SOURCE_RATE := 60.0
const SOURCE_NEARBY := 60.0  ## how close counts as "near" a source in its details
const ERASE_STRENGTH := 0.9  ## the share of nutrient the eraser takes from the middle of its brush
const FOUNDER_ENERGY := 100.0  ## enough reserve to find a first meal in a sparse dish
const PROBE_SPEED := 20.0  ## the speed and sense range a point's probe is asked with (the founder's): only its concentration is shown
const PROBE_SENSE := 50.0
const PROBE_MOVE := 1.0  ## µm a probed point must move before it is asked again
const HUSK_HERE := 0.01  ## µm: how near a picked husk's place the husk asked after must lie (it is the husk there: a husk does not move)
const SOURCE_HERE := 0.01  ## µm: how near the place a source was put a new source in the world's copy must lie to be that one
const BACKLOG_MAX := 96  ## the most samples a parked dish keeps unrecorded; past it every second one is let go (the history draws a line across the gap)

var world: WorldClient = null  ## the simulation's world (SimService's, taken when the dish first needs it)
var handle := -1  ## what the world knows the dish by (WorldClient; -1: not in it: not struck yet, frozen, refused or gone)
var number := 0  ## the dish's world number, as its bups' ids and its pins carry it (never reused in a game; the screen shows the dish by a number of the game's); it is set before `strike` (0 is taken as 1)
var radius := DEFAULT_RADIUS  ## physical size of the dish; it changes only with a new dish (`strike`, a load) or `resize_to`
var game_settings: StartConditions = null:  ## the game's settings, held once for the game: the one object all of the game's dishes hold. It is set before `strike` or `load_blob`; `adopt` takes its source's. A dish struck or loaded with none set takes a copy of its own (`_own_game`). Never put into a command: the simulation is sent a spec built from it
	set(value):
		game_settings = value
		_own_game = false
var _own_game := false  ## `game_settings` is a copy this dish made for itself, as no game set one (a bare dish of a test, the title screen's, the setup screen's preview)
var bup_limit := StartConditions.DEFAULT_BUP_LIMIT:  ## the most bups the dish holds (chosen once every mechanic is open)
	set(value):
		bup_limit = clampi(value, 1, StartConditions.MAX_BUP_LIMIT)
		send_settings()
var nutrients_placed := 0  ## how many units of nutrient the player has dropped in by hand
var sources: Array[NutrientSource]:  ## the sources, as the newest copy of the dish's world has them (positions in the dish)
	get:
		_take_sources()
		return _sources_list
var feed_density := 3.0:  ## units of nutrient fed in to each mm² of the dish every hour, spread evenly (a density, so the dish's size does not change it)
	set(value):
		feed_density = clampf(value, 0.0, StartConditions.MAX_FEED_DENSITY)
		send_settings()
var bloom_density := 0.0:  ## plankton appearing in each mm² of the dish every sim-day (24 hours), at steady intervals, at random places (see `bloom_per_day`)
	set(value):
		bloom_density = clampf(value, 0.0, StartConditions.MAX_BLOOM_DENSITY)
		send_settings()
var plankton: Array[Plankton]:  ## the plankton, as the newest copy of the dish's world has them (positions in the dish)
	get:
		_take_plankton()
		return _plankton_list
var time := 0.0:  ## the world's clock as the newest snapshot has it (one clock for every dish, read alike whether the dish is in view or parked)
	get:
		return world.latest().sim_time if world != null and handle >= 0 and world.latest().seq > 0 else time
var _history := DishHistory.new()
var history: DishHistory:  ## what the graph shows of this dish (a parked dish's samples are recorded when it is read: `take_parked`)
	get:
		if not _unrecorded.is_empty():
			var samples := _unrecorded
			_unrecorded = []
			_history.take(samples)
		return _history
var _unrecorded: Array = []  ## history samples a parked dish was handed and has not recorded yet, oldest first (at most BACKLOG_MAX: `_thin_backlog`)
var edit_count := 0  ## bumped by every change made to the dish by hand and by every new copy of its world, so screens can tell when to look again
var patch_seed := 0  ## which landscape of richer and poorer patches the nutrient follows (see Medium.NUTRIENT_PATCHINESS)
var watched: Array[int] = []  ## the bups the player is watching, newest first (see watch_bup); each holds a pin of this dish's number
static var watch_epoch := 0  ## bumped with every dish's watch_version: the watch list looks at every dish only when it has changed
var watch_version := 0  ## bumped whenever the list changes, so its panel can rebuild only then
var _state: DishState = null  ## what the newest snapshot says of the dish (null until one has it)
var _world_version := -1  ## the copy of the dish's world last taken
var _sources_by_id := {}  ## a source's id in the dish's world -> its NutrientSource (kept, so a selection survives a new copy)
var _plankton_by_id := {}  ## a plankton's id in the dish's world -> its Plankton, likewise
var _plankton_list: Array[Plankton] = []  ## what `plankton` hands out
var _sources_list: Array[NutrientSource] = []  ## what `sources` hands out
var _pending_world: DishWorldCopy = null  ## the newest copy of the dish's world, while its sources or plankton are not unpacked yet: each is unpacked when it is read (`sources`, `plankton`)
var _sources_pending := false  ## the sources of `_pending_world` are not unpacked yet
var _plankton_pending := false  ## the plankton of `_pending_world` are not unpacked yet
var _asked: DishQuestions = null  ## the questions last sent (WorldClient.ask; null: none yet)
var _fractions := {}  ## name -> [gene, threshold] for each share asked lately (fraction_with_gene_at_least)
var _probe := Vector2.INF  ## the point of the dish whose medium is asked after (nutrient_reading)
var _husk_point := Vector2.INF  ## the place the select tool last looked for a husk at (husk_near), and the reach it looked within
var _husk_reach := 0.0
var _husks_seen := {}  ## a picked husk's place -> what an answer last said of it ([x, y, energy, age, pieces let go]), until one says it is gone
var _world_time := 0.0  ## the world time of the newest copy of the dish's world (a source's `emitted` is as of then)
var _pending_names := {}  ## id -> a name given before the bup's family record came
var _extinct_signalled := false
var _parked := false  ## out of the main view (`park`): what the snapshots say of it is read when asked, not taken from each one
var _resizes: Array = []  ## [reply, radius asked] of each resize not yet answered, oldest first (`resize_to`)
var _resize_agreed := 0.0  ## µm: the size the world last agreed to, while resizes are waiting for their answers
var _source_to_select := Vector2.INF  ## where a source was just placed with `select`: it is `_source_placed` when the copy of the world that has it comes
var _seed := 0  ## the dish's seed for the world (0: the world draws one from its own and the number)
var _rng := RandomNumberGenerator.new()  ## where the founders lie and the patches' landscape
static var _constants := {}  ## SimConstants.build(), for RecordCodec
var _source_placed: NutrientSource = null  ## that source, once a copy has it, until the view takes it (`take_placed_source`)


func _init() -> void:
	_rng.randomize()


## The dish leaves the main view. It no longer hears each snapshot: its count and figures are read from the newest when asked, and whoever
## holds the dishes hands it what it must not miss (`take_parked`), so a thousand parked dishes cost a snapshot nothing. It takes back every
## question (only the screen of the dish in view reads the answers, and a world answers few dishes at a time: a parked dish asking would
## take the room of the one in view); the dish in view asks again at once (`ask`).
func park() -> void:
	_parked = true
	if world != null and world.snapshot_changed.is_connected(_on_snapshot):
		world.snapshot_changed.disconnect(_on_snapshot)
	if _asked != null and handle >= 0:
		_asked = DishQuestions.new()
		_world().ask(handle, _asked)


## The dish comes into the main view: it hears every snapshot again (the newest at once).
func unpark() -> void:
	if not _parked:
		return
	_parked = false
	_on_snapshot(_world().latest())


func is_parked() -> bool:
	return _parked


## What a snapshot brings a parked dish that it must not miss: its history's samples, a new copy of its world, and that it has died out. It is
## called only for a dish the snapshot has one of these for; the rest (the count, the figures, the time) is read when asked. The
## samples are only kept here (recording a thousand dishes' samples at once would hold up a frame): they are recorded when the history is
## next read, or a few parked dishes a frame (`record_history`). Returns whether samples were kept.
func take_parked(snap: Snapshot) -> bool:
	if handle < 0:
		return false
	var ds: DishState = snap.dishes.get(handle)
	if ds == null:
		return false
	_state = ds
	var samples: Array = snap.history.get(handle, [])
	_unrecorded.append_array(samples)
	if _unrecorded.size() > BACKLOG_MAX:
		_thin_backlog()
	var copy: DishWorldCopy = snap.worlds.get(handle)
	if copy != null and copy.version != _world_version:
		_hold_world(copy)
	if ds.extinct and not _extinct_signalled:
		_extinct_signalled = true
		extinct.emit(self)
	return not samples.is_empty()


## A frame of the dish in view: the resizes that have answered are taken, and what it asks is sent when it has changed. Its view hands it what
## it shows (see `ask`); a parked dish does nothing a frame.
func update(selected := -1, hovered := -1, pointed := -1, husk_places: Array[Vector2] = []) -> void:
	_take_resizes()
	ask(selected, hovered, pointed, husk_places)


## Lets go of every second unrecorded sample, the oldest and the newest kept, until at most BACKLOG_MAX are left: a dish parked for a long time at
## a high speed would otherwise hold a sample for every interval it missed. The history fills what is missing from a line between the samples
## that remain (the oldest stays so that a dish's history still begins where it began).
func _thin_backlog() -> void:
	while _unrecorded.size() > BACKLOG_MAX:
		var kept := _unrecorded.slice(0, _unrecorded.size(), 2)
		if _unrecorded.size() % 2 == 0:  # (the newest is not one of every second from the oldest)
			kept.append(_unrecorded[-1])
		_unrecorded = kept


## Records the samples a parked dish was handed, for as long as the clock (Time.get_ticks_usec) is before `deadline` (0: all of them). Reading the
## history does all of them.
func record_history(deadline := 0) -> void:
	if deadline == 0 or _unrecorded.is_empty():
		var _read := history  # (reading it records them)
		return
	var went := _history.take_until(_unrecorded, deadline)
	_unrecorded = _unrecorded.slice(went)


## The history's version as far as it is recorded: reading it does not record the samples a parked dish is holding (those are recorded within
## a budget each frame, `Game.record_parked_history`), so a screen that only looks for a change can ask every dish every frame.
func history_version() -> int:
	return _history.version


func has_unrecorded() -> bool:
	return not _unrecorded.is_empty()


## The simulation's world, joined on first use: its snapshots and refusals come to the dish from then on.
func _world() -> WorldClient:
	if world == null:
		world = WorldClient.shared()
	if not _parked and not world.snapshot_changed.is_connected(_on_snapshot):
		world.snapshot_changed.connect(_on_snapshot)
	if not world.refused.is_connected(_on_refused):
		world.refused.connect(_on_refused)
	return world


## The dish's family tree: the world's LineageStore (null when the backend keeps none). It runs behind the snapshots (WorldClient's
## header): a bup shown may have no record yet (`lineage_ticket`, `lineage_has`).
func lineage_store() -> Object:
	return _world().lineage()


## The ticket of the family tree's steps behind what the newest snapshot shows (Snapshot.lineage_ticket).
func lineage_ticket() -> int:
	return _world().latest().lineage_ticket


## Whether the family tree has done the steps up to `ticket`: a record still missing then is gone, not just not known yet.
func lineage_has(ticket: int) -> bool:
	return _world().lineage_has(ticket)


## Whether every bup's home in the family tree is known (no pipette's retarget is still to come: WorldClient.homes_known).
func homes_known() -> bool:
	return _world().homes_known()


## The number of the dish a bup lives in, from its family record (`info`): WorldClient.home_of.
func _home(id: int, info: Dictionary) -> int:
	return _world().home_of(id, int(info.get("home", _number())))


## Seeds the dish's founders' places and its patches' landscape, and the dish's own random numbers in the world, so a run repeats.
func set_seed(value: int) -> void:
	_rng.seed = value
	_seed = value & 0x7fffffff


## Everything that belongs to one run of a dish and must start fresh with a new or loaded dish (`struck`: with a new one). `begun` tells the
## dish's view, so it lets go of what it picked in the run before, while the family tree still holds that run's pins.
func _reset_runtime_state(struck := false) -> void:
	for id in watched:
		unpin_bup(id)
	watched.clear()
	watch_version += 1
	watch_epoch += 1
	begun.emit(struck)
	_extinct_signalled = false
	_state = null
	_asked = null
	_fractions = {}
	_pending_names = {}
	_world_version = -1
	_unrecorded = []
	_source_to_select = Vector2.INF
	_source_placed = null
	_husk_point = Vector2.INF
	_husks_seen = {}
	_sources_by_id = {}
	_plankton_by_id = {}
	_pending_world = null
	_sources_pending = false
	_plankton_pending = false
	_resizes = []
	_sources_list.clear()
	_plankton_list.clear()
	history.reset()


## A running dish's settings change from its next step (nothing is sent before it is in the world). All of them are sent, a copy of what the
## dish holds now and the game holds now (its upkeep: it is sent to every running dish when it changes); the simulation takes the live ones
## and leaves what is the same as it was.
func send_settings() -> void:
	if handle >= 0:
		_world().set_params(handle, settings_spec())


## The dish's settings as a spec, with no founders and no world: the one `strike` starts the dish with and `send_settings` sends. The game's keys are
## the game's own (`game_settings`; with none, the spec's initial values).
func settings_spec() -> DishSpec:
	var game := {}
	if game_settings != null:
		game_settings.put_game_into(game)
	var spec := DishSpec.from_dict(game)
	spec.number = _number()
	spec.radius = radius
	spec.bup_limit = bup_limit
	spec.seed = _seed
	spec.feed_density = feed_density
	spec.bloom_density = bloom_density
	spec.patch_seed = patch_seed
	return spec


func _number() -> int:
	if number <= 0:
		number = 1
	return number


## Abiogenesis: founders appear near the centre, part-way through their first growth (no divisions in their line: nothing precedes them).
## Every mode starts a dish through here, so setup can't drift between modes. The dish is asked of the world and appears in a later
## snapshot; it begins at the world's time.
func strike(start: StartConditions = null) -> void:
	if start == null:  # goal mode's dish: the usual conditions
		start = StartConditions.new()
	if game_settings == null or _own_game:  # (no game set this dish's: it is a game of its own, begun by this strike)
		game_settings = MemoryMode.within_limits(start)
		_own_game = true
	leave_world()
	_edited()
	nutrients_placed = 0
	radius = clampf(start.radius, StartConditions.MIN_SIM_RADIUS, StartConditions.MAX_DISH_RADIUS)
	bup_limit = mini(start.bup_limit, MemoryMode.max_bup_limit())  # (a dish is never made over low-memory mode's limits)
	feed_density = start.feed_density
	bloom_density = start.bloom_density
	_reset_runtime_state(true)
	patch_seed = maxi(1, _rng.randi() & 0x7fffffff)
	var spec := settings_spec()
	spec.nutrient_density = clampf(start.nutrient_density, 0.0, StartConditions.MAX_NUTRIENT_DENSITY)
	var founders := clampi(start.bups, 1, bup_limit)
	spec.founders = _founder_records(start, founders)
	for i in founders:
		var chosen: Dictionary = start.founders[i] if i < start.founders.size() else {}
		spec.founder_names.append(chosen.get("name", ""))
	handle = _world().add_dish(spec)
	begin_at(_world().latest().sim_time)


## The founders' records (GpuLayout's bup record, as SimCore.add_dish takes them): the founder's genome in the colour the player chose for
## each, a newborn's mass grown by up to as much again (not all at the same point in the cycle), FOUNDER_ENERGY (no more than the body can hold), in a disc that grows with
## their number (4 in a spot 40 µm across, 100 across about 430 µm); the world gives them their ids when the dish is added.
func _founder_records(start: StartConditions, count: int) -> PackedByteArray:
	var w := GpuLayout.RECORD_WORDS
	var spread := minf(radius * 0.8, 40.0 + 40.0 * sqrt(maxf(count - 4.0, 0.0)))
	var all := PackedFloat32Array()
	all.resize(count * w)
	for i in count:
		var founder := Genome.founder()
		var chosen: Dictionary = start.founders[i] if i < start.founders.size() else {}
		if chosen.has("color"):
			founder = Genome.with_color(founder, Genome.color_from_hex(chosen["color"]))
		var born: float = Bup.mass_to_add(founder)
		var o := i * w
		for g in GpuLayout.GENE_NAMES.size():
			all[o + GpuLayout.R_SPEED + g] = founder[GpuLayout.GENE_NAMES[g]]
		all[o + GpuLayout.R_MUTATOR] = founder["mutator"]
		all[o + GpuLayout.R_HUE] = founder["hue"]
		all[o + GpuLayout.R_SAT] = founder["sat"]
		all[o + GpuLayout.R_VAL] = founder["val"]
		all[o + GpuLayout.R_BIRTH_MASS] = born
		var mass := born * (1.0 + _rng.randf())
		all[o + GpuLayout.R_MASS] = mass
		all[o + GpuLayout.R_ENERGY] = minf(FOUNDER_ENERGY, Bup.RESERVE_PER_MASS * mass)  # a body holds at most this
		var at := Vector2.from_angle(_rng.randf() * TAU) * (spread * sqrt(_rng.randf()))
		all[o + GpuLayout.R_X] = at.x
		all[o + GpuLayout.R_Y] = at.y
		all[o + GpuLayout.R_DX] = 1.0
		all[o + GpuLayout.R_DY] = 0.0
		all[o + GpuLayout.R_PX] = GpuLayout.NO_PICTURE
		all[o + GpuLayout.R_PY] = GpuLayout.NO_PICTURE
		all[o + GpuLayout.R_FAST] = -1.0
	return all.to_byte_array()


## A saved or frozen dish (DishBlob, from DishCodec.read_blob or a freeze's reply) comes back into the world at its time, in place of this
## dish's own. False, leaving the dish as it was, for no blob.
func load_blob(blob: DishBlob) -> bool:
	if blob == null:
		return false
	leave_world()
	if game_settings == null or _own_game:  # (no game set this dish's: the blob's own are its game's)
		game_settings = StartConditions.new()
		game_settings.take_game_from(blob.spec)
		_own_game = true
	var saved := blob.spec.duplicate()  # (the blob runs on the game's settings, whatever it was made with)
	game_settings.put_game_into(saved)
	blob.spec = saved
	var spec := DishSpec.from_dict(saved)
	number = spec.number if spec.number > 0 else _number()
	radius = spec.radius
	patch_seed = spec.patch_seed
	_reset_runtime_state()
	bup_limit = spec.bup_limit
	feed_density = spec.feed_density
	bloom_density = spec.bloom_density
	nutrients_placed = int(blob.host.get("nutrients_placed", 0))
	handle = _world().thaw(blob)
	time = _world().latest().sim_time
	var saved_history := DishHistory.read(blob.host.get("history", {}))
	if saved_history.is_empty():
		history.begin(time)
	else:
		history.load(saved_history, time)
	for id: int in blob.host.get("watched", PackedInt64Array()):  # (the store pins them for this dish as it merges the blob's lineage)
		if not watched.has(id):
			watched.append(id)
	watch_version += 1
	watch_epoch += 1
	_edited()
	return true


## What the host keeps with the dish in a DishBlob (DishCodec.write_blob): its history, its watch list (newest first) and the nutrient dropped in.
func host_part() -> Dictionary:
	return {"history": history.write(), "watched": PackedInt64Array(watched), "nutrients_placed": nutrients_placed}


## The dish leaves the world whole: the reply's value is its DishBlob, with its lineage, once the simulation has gathered it; the
## dish here is then out of the world (put `host_part` into the blob's `host`). Null when it is not in the world.
func freeze() -> SimReply:
	if handle < 0:
		return null
	var reply := _world().freeze(handle)
	handle = -1
	return reply


## The pipette: the bups within `disc_radius` of the point `at` of the dish move, alive and with their ids, into a new dish like this one.
## The reply's value is a PipetteResult (null when refused); a new Dish takes that dish with `adopt`.
func pipette(at: Vector2, disc_radius: float) -> SimReply:
	if handle < 0:
		return null
	_edited()
	return _world().pipette(handle, at, disc_radius)


## Takes a dish the simulation already made (a pipette's new dish, named `new_handle` and numbered `new_number`) as this one, with the settings of
## `like` (the dish it was made like). They are sent once, whole: one at a time, the first sends would hold values this dish had before, and a
## bloom sent as off and then on starts its clock again.
func adopt(new_handle: int, new_number: int, like: Dish) -> void:
	leave_world()
	_reset_runtime_state()
	number = new_number
	game_settings = like.game_settings  # (the same object: the dishes of a game share its settings)
	radius = like.radius
	patch_seed = like.patch_seed
	bup_limit = like.bup_limit
	feed_density = like.feed_density
	bloom_density = like.bloom_density
	handle = new_handle
	send_settings()
	begin_at(_world().latest().sim_time)
	_edited()


## The dish leaves the world for good, unless it is out of it already (a freeze, a refusal): its pins go with it. Whoever drops a dish calls
## this first; leaving twice does nothing.
func leave_world() -> void:
	if handle >= 0 and world != null:
		world.remove_dish(handle)
	handle = -1


## A dish the simulation refused (no room in the memory budget, or no free row) is in no world: it lets go of its handle and says so
## (`refused`).
func _on_refused(refused_dish: int, _why: String) -> void:
	if refused_dish == handle:
		handle = -1
		refused.emit(self)


## What a new snapshot says of the dish: its state, the world's time, the history's new samples, a new copy of its world, the answers to
## its questions; `extinct` once when it has died out.
func _on_snapshot(snap: Snapshot) -> void:
	if handle < 0:
		return
	time = snap.sim_time
	var ds: DishState = snap.dishes.get(handle)
	if ds == null:
		return
	_state = ds
	history.take(snap.history.get(handle, []))
	var copy: DishWorldCopy = snap.worlds.get(handle)
	if copy != null and copy.version != _world_version:
		_hold_world(copy)
	_flush_names()
	if ds.extinct and not _extinct_signalled:
		_extinct_signalled = true
		extinct.emit(self)


## The newest copy of the dish's world, kept to be unpacked when its sources or plankton are read: a dish that nothing reads (one out of view,
## or one whose layers are hidden) does not pay for thousands of plankton every snapshot. `edit_count` tells screens that it came.
func _hold_world(copy: DishWorldCopy) -> void:
	_world_version = copy.version
	_pending_world = copy
	_sources_pending = true
	_plankton_pending = true
	edit_count += 1


## Unpacks the sources of the newest copy of the dish's world, each kept as the same object while it lasts (so what is picked stays picked).
func _take_sources() -> void:
	if not _sources_pending:
		return
	_sources_pending = false
	var copy := _pending_world
	if not _plankton_pending:
		_pending_world = null
	_world_time = copy.time
	var by_id := {}
	var list: Array[NutrientSource] = []
	for s: Dictionary in copy.sources:
		var at: Vector2 = s["pos"]
		var source: NutrientSource = _sources_by_id.get(s["id"])
		if source == null:
			source = NutrientSource.new(at, s["rate"])
			if _source_to_select.is_finite() and at.distance_to(_source_to_select) <= SOURCE_HERE:
				_source_to_select = Vector2.INF
				_source_placed = source
		source.pos = at
		source.rate = s["rate"]
		source.emitted = s.get("emitted", 0.0)
		by_id[s["id"]] = source
		list.append(source)
	_sources_by_id = by_id
	_sources_list = list


## The source placed to be selected (`place_source`), handed out once: when the newest copy of the dish's world has it, else null.
func take_placed_source() -> NutrientSource:
	if _source_to_select.is_finite():
		_take_sources()
	var placed := _source_placed
	_source_placed = null
	return placed


## Whether the newest copy of the dish's world still has this source (the same object).
func has_source(source: NutrientSource) -> bool:
	return sources.has(source)


## Unpacks the plankton of the newest copy of the dish's world, each kept as the same object while it floats (so what is picked stays picked).
func _take_plankton() -> void:
	if not _plankton_pending:
		return
	_plankton_pending = false
	var copy := _pending_world
	if not _sources_pending:
		_pending_world = null
	var by_id := {}
	var floating: Array[Plankton] = []
	for p: Dictionary in copy.plankton:
		var id: int = p["id"]
		var cell: Plankton = _plankton_by_id.get(id)
		if cell == null:
			cell = Plankton.new(p["pos"], p["born_at"], p["burst_at"], p["units"], p["shape"])
			cell.id = id
		by_id[id] = cell
		floating.append(cell)
	_plankton_by_id = by_id
	_plankton_list = floating


## Whether the newest copy of the dish's world still has this plankton (the same object).
func has_plankton(cell: Plankton) -> bool:
	_take_plankton()
	return _plankton_by_id.get(cell.id) == cell


## Sends the questions about the dish when they change: the shares a goal watches, the records of the bups its view has `selected`, `hovered` and
## `pointed` out (and the steering at each; -1: none), the medium at the probed point, and the husks where one was last looked for and at
## `husk_places`, where the view has one picked.
func ask(selected := -1, hovered := -1, pointed := -1, husk_places: Array[Vector2] = []) -> void:
	if handle < 0:
		return
	var tracked: Array = []
	for id: int in [selected, hovered, pointed]:
		if id >= 0 and not tracked.has(id):
			tracked.append(id)
	var husks: Array = []
	if has_husks():
		if _husk_point.is_finite():
			husks.append([_husk_point.x, _husk_point.y, _husk_reach])
		for place in husk_places:
			if not husks.has([place.x, place.y, HUSK_HERE]):
				husks.append([place.x, place.y, HUSK_HERE])
	for place: Vector2 in _husks_seen.keys():
		if not husk_places.has(place):
			_husks_seen.erase(place)
	var pinned: Array = []  ## the ones the screen holds (not the one the pointer passes over): their places in the bups' picture are looked up whenever one is made, and a picture is made that has them
	for id: int in [selected, pointed]:
		if id >= 0 and not pinned.has(id):
			pinned.append(id)
	var q := DishQuestions.new()
	q.fractions = _fractions.duplicate()
	q.tracked = tracked
	q.pinned = pinned
	q.probes = [[_probe.x, _probe.y, PROBE_SPEED, PROBE_SENSE]] if _probe.is_finite() else []
	q.husks = husks
	if _asked == null or not q.same_as(_asked):
		_asked = q
		_world().ask(handle, q)


func _flush_names() -> void:
	var store := lineage_store()
	if store == null:
		return
	if _pending_names.is_empty():
		return
	for id: int in _pending_names.keys():
		if store.has_record(id):
			store.set_custom_name(id, _pending_names[id])
			_pending_names.erase(id)


## A dish that joins a world already under way begins at the world's time, and its history begins then too.
func begin_at(world_time: float) -> void:
	time = world_time
	history.begin(world_time)


## Changes the dish's size about its centre, with everything in it (SimCore.resize: larger, the bups, the nutrient and the sources stay;
## smaller, what is past the new edge goes, the bups there dying like any other death). The feed and the bloom are densities.
func resize_to(new_radius: float) -> void:
	new_radius = clampf(new_radius, StartConditions.MIN_DISH_RADIUS, StartConditions.MAX_DISH_RADIUS)
	if is_equal_approx(new_radius, radius) or handle < 0:
		return
	if _resizes.is_empty():
		_resize_agreed = radius
	_resizes.append([_world().resize(handle, new_radius), new_radius])
	radius = new_radius
	_edited()
	radius_changed.emit()


## The answers to the resizes asked (`resize_to`), in the order asked: the size the world agreed to last is the dish's once all have
## answered (a resize the memory budget refused leaves the world's dish as it was, so this one goes back too).
func _take_resizes() -> void:
	var answered := false
	while not _resizes.is_empty() and (_resizes[0][0] as SimReply).is_done():
		var asked: Array = _resizes.pop_front()
		if (asked[0] as SimReply).error() == "":
			_resize_agreed = asked[1]
		answered = true
	if answered and _resizes.is_empty() and not is_equal_approx(radius, _resize_agreed):
		radius = _resize_agreed
		_edited()
		radius_changed.emit()


## Changes how many bups the dish holds, without ever going below how many there are now, and not above low-memory mode's most (a dish that
## already holds more keeps what it has).
func change_limit(value: int) -> void:
	bup_limit = maxi(mini(value, MemoryMode.max_bup_limit(bup_limit)), population())


## The default limit for a dish of this radius. It grows with the radius, so a bigger dish keeps a
## comparable crowd per length of rim; a limit is also a cap on how much work the simulation does.
static func cap_for(dish_radius: float) -> int:
	return maxi(StartConditions.MAX_SQUARES, int(dish_radius))


# --- The bups --------------------------------------------------------------------------------

## What the newest snapshot says of the dish (null until one has it): taken from each snapshot while in view, looked up while parked.
func _now() -> DishState:
	if _parked and world != null and handle >= 0:
		var ds: DishState = world.latest().dishes.get(handle)
		if ds != null:
			_state = ds
	return _state


## How many bups the newest snapshot counts in the dish.
func population() -> int:
	var ds := _now()
	return ds.count if ds != null else 0


## Whether the newest snapshot has shown the dish and it holds no bups. A dish no snapshot has shown yet counts 0 bups too, and is not empty.
func is_empty() -> bool:
	var ds := _now()
	return ds != null and ds.count == 0


## Whether `id` is alive in this dish (its family record is alive and its home is this dish).
func has_bup(id: int) -> bool:
	if id < 0:
		return false
	var store := lineage_store()
	if store == null:
		return false
	var info: Dictionary = store.info(id)
	return not info.is_empty() and info["alive"] and _home(id, info) == _number()


## The ids of the bups alive in this dish, from the family tree.
func bup_ids() -> PackedInt64Array:
	var out := PackedInt64Array()
	var store := lineage_store()
	if store == null:
		return out
	for id: int in store.alive_ids():
		if _home(id, store.info(id)) == _number():
			out.append(id)
	return out


## Everything about a living bup the dish asks after (what its view picks: see `ask`), from its record in the newest answer
## (RecordCodec.info_from_record): its position is relative to the dish centre. Empty for a bup not asked after, or until it is answered.
func bup_info(id: int) -> Dictionary:
	if id < 0 or _state == null or not _state.tracked.has(id):
		return {}
	var record: PackedByteArray = (_state.tracked[id] as PackedByteArray).duplicate()
	record.resize(GpuLayout.RECORD_BYTES)  # (the answer leaves out the chemotaxis memory, which the panel does not read)
	if _constants.is_empty():
		_constants = SimConstants.build()
	var store := lineage_store()
	var family: Dictionary = store.info(id) if store != null else {}
	return RecordCodec.info_from_record(record, 0, _constants, int(family.get("born", 0)), bup_steering(id).z, game_settings.upkeep_factor)


## Which way the bup's drift tends where it is and how surely (the newest answer's steering: x, y the way, z the chance).
func bup_steering(id: int) -> Vector3:
	var unsteered := Vector3(0.0, 0.0, 0.5)
	return _state.steer.get(id, unsteered) if _state != null else unsteered


## The nutrient at a point of the dish: the concentration, and the gradient's x and y. The point is asked after from now on; the
## answer is the newest for the point asked before (a frame or two behind).
func nutrient_reading(local: Vector2) -> Vector3:
	if not _probe.is_finite() or _probe.distance_to(local) > PROBE_MOVE:
		_probe = local
	if _state == null or _state.probes.size() < GpuLayout.PROBE_FLOATS:
		return Vector3.ZERO
	var p := _state.probes
	return Vector3(p[3], p[0] * p[4], p[1] * p[4])  # (the probe gives the way up as a unit vector, and the gradient's size)


## What a bup is called: the name the player gave it, or else its size word and its number ("lil bup #578",
## 578 being its id). Empty if there is no such bup. This is the only way to get a bup's name.
func bup_name(id: int) -> String:
	var custom := bup_custom_name(id)
	return custom if custom != "" else bup_default_name(id)


## What founder number `id` is called until it is named: the setup screens show it as the hint for a founder's name.
static func default_founder_name(id: int) -> String:
	return BupNames.default_name(Genome.founder()["size"], id)


## A typed name as it will be kept (tidied, and a sensible length).
static func cleaned_name(text: String) -> String:
	return BupNames.clean(text)


## What a panel shows for a bup, from one look-up: {"name", "info"} (its info or family record; empty if there is no record).
func bup_display(id: int) -> Dictionary:
	var info := lineage_info(id)
	if info.is_empty():
		return {}
	var custom := bup_custom_name(id)
	return {
		"name": custom if custom != "" else BupNames.default_name(info["size_gene"], id),
		"info": info,
	}


## The name a bup has without one from the player (for showing as a hint while renaming).
func bup_default_name(id: int) -> String:
	var store := lineage_store()
	var info: Dictionary = store.info(id) if store != null and id >= 0 else {}
	return "" if info.is_empty() else BupNames.default_name(info["size_gene"], id)


## The name the player gave the bup, or "" if it has none (it still has its number).
func bup_custom_name(id: int) -> String:
	if _pending_names.has(id):
		return _pending_names[id]
	var store := lineage_store()
	return store.custom_name(id) if store != null and id >= 0 else ""


## Names a bup. An empty name takes the name away. The name goes when its record does.
func rename_bup(id: int, text: String) -> void:
	var store := lineage_store()
	if store != null and store.has_record(id):
		store.set_custom_name(id, BupNames.clean(text))
	else:
		_pending_names[id] = BupNames.clean(text)  # (its record comes when the family tree gets to its birth: `_flush_names` gives it the name then)


## Everything known about a bup, alive or dead (LineageStore.info; empty once its record is dropped), with a living bup's present figures
## when the dish asks after it. A bup whose home is another dish now (a pipette took it there) says so in "moved_to".
func lineage_info(id: int) -> Dictionary:
	var store := lineage_store()
	if store == null or id < 0:
		return {}
	var info: Dictionary = store.info(id)
	if info.is_empty():
		return {}
	if info["alive"]:
		info.merge(bup_info(id), true)
	var home := _home(id, info)
	if home != _number():
		info["moved_to"] = home
	return info


## The family line that led to a bup: its oldest known ancestor first, the bup itself last.
func lineage_chain(id: int) -> PackedInt64Array:
	var store := lineage_store()
	return store.chain(id) if store != null and id >= 0 else PackedInt64Array()


func has_record(id: int) -> bool:
	var since := Time.get_ticks_usec()
	var store := lineage_store()
	var has: bool = id >= 0 and store != null and store.has_record(id)
	FrameRecord.note_look(since)
	return has


## For each id of `chain`, how many living bups of this dish have it in their line (by their homes in the family tree: see `homes_known`).
func living_descendants_of(chain: PackedInt64Array) -> PackedInt32Array:
	var store := lineage_store()
	if store == null:
		var none := PackedInt32Array()
		none.resize(chain.size())
		return none
	return store.living_descendants_of(chain, _number())


## Asks for a bup's record (and its ancestors') to be kept after it dies, until it is unpinned: a pin held by this dish's number.
## False when there was no record to pin (the store may have dropped it since `has_record` answered: the lineage worker prunes a dead bup's record
## whenever nothing holds it).
func pin_bup(id: int) -> bool:
	var store := lineage_store()
	return store != null and id >= 0 and store.pin(id, _number())


func unpin_bup(id: int) -> void:
	var store := lineage_store()
	if store != null and id >= 0:
		store.unpin(id, _number())


func is_watched(id: int) -> bool:
	return watched.has(id)


## Adds a bup, alive or dead, to the watch list, and keeps its record and its ancestors' until it is taken off. False if
## it has no record, is already there, or the list is full.
func watch_bup(id: int) -> bool:
	if not has_record(id) or watched.has(id) or watched.size() >= MAX_WATCHED:
		return false
	if not pin_bup(id):
		return false
	watched.push_front(id)
	watch_version += 1
	watch_epoch += 1
	return true


func unwatch_bup(id: int) -> void:
	if watched.has(id):
		watched.erase(id)
		unpin_bup(id)  # (that may drop its record, if nothing else needs it now)
		watch_version += 1
		watch_epoch += 1


## The count and averages the readouts show (DishState.STATS_KEYS: each gene, "harm", "mutations", and "generation", the dish's: the most divisions a bup's line has made in it), as the newest snapshot has them.
func population_stats() -> Dictionary:
	var ds := _now()
	if ds != null and not ds.stats.is_empty():
		return ds.stats
	var none := {}
	for k: String in DishState.STATS_KEYS:
		none[k] = 0 if k == "count" else 0.0
	return none


## The share of the dish's bups whose `gene` is at least `threshold`, as the newest answer has it (asked from now on).
func fraction_with_gene_at_least(gene: String, threshold: float) -> float:
	var name := "%s>=%s" % [gene, threshold]
	if not _fractions.has(name):
		if _fractions.size() >= GpuKernels.FRACTIONS:
			_fractions.clear()  # (asked for something else now: the old pairs go)
		_fractions[name] = [gene, threshold]
	var ds := _now()
	return float(ds.fractions.get(name, 0.0)) if ds != null else 0.0


## Whether the dish can have husks at all: a dead bup or a dying plankton leaves one only with its switch on.
func has_husks() -> bool:
	return game_settings != null and (game_settings.death_husks or game_settings.plankton_husks)


## How many husks lie in the dish, as the newest snapshot counts them.
func husk_count() -> int:
	var ds := _now()
	return ds.husk_count if ds != null else 0


## The id a source has in the dish's world (-1: none known).
func _source_id(source: NutrientSource) -> int:
	_take_sources()
	for id: int in _sources_by_id:
		if _sources_by_id[id] == source:
			return id
	return -1


## Takes a source away (from the next copy of the dish's world on; it goes from `sources` at once).
func remove_source(source: NutrientSource) -> void:
	var id := _source_id(source)
	if id >= 0 and handle >= 0:
		var e := WorldEdit.new()
		e.kind = WorldEdit.Kind.REMOVE_SOURCE
		e.id = id
		_world().edit_world(handle, e)
		_sources_by_id.erase(id)
	sources.erase(source)
	edit_count += 1


## Sets a source's rate (nutrients a minute, within MIN_SOURCE_RATE and MAX_SOURCE_RATE).
func set_source_rate(source: NutrientSource, rate: float) -> void:
	source.rate = clampf(rate, MIN_SOURCE_RATE, MAX_SOURCE_RATE)
	var id := _source_id(source)
	if id >= 0 and handle >= 0:
		var e := WorldEdit.new()
		e.kind = WorldEdit.Kind.SET_SOURCE_RATE
		e.id = id
		e.amount = source.rate
		_world().edit_world(handle, e)


## Whether nutrient (a dose or a source) can be put at a point of the dish: inside it, and in a cell of its grid whose centre is inside
## the rim (DishGrid.accepts: the thin band at the rim has no cell to hold it).
func can_place_at(at: Vector2) -> bool:
	if at.length() > radius:
		return false
	var n := DishGrid.squares_across(radius, game_settings.nutrient_resolution)
	var spacing := 2.0 * radius / n
	var cell := Vector2(clampi(int((at.x + radius) / spacing), 0, n - 1), clampi(int((at.y + radius) / spacing), 0, n - 1))
	return ((cell + Vector2(0.5, 0.5)) * spacing - Vector2(radius, radius)).length() <= radius


## Adds a feeder inside the dish (it shows from the next copy of the dish's world on; with `select` the view then selects it:
## `take_placed_source`). Returns false when the dish can't take another, or the spot can't hold one (too close to the rim).
func place_source(at: Vector2, rate: float, select := false) -> bool:
	if sources.size() >= MAX_SOURCES or not can_place_at(at) or handle < 0:
		return false
	var e := WorldEdit.new()
	e.kind = WorldEdit.Kind.PLACE_SOURCE
	e.position = at
	e.amount = clampf(rate, MIN_SOURCE_RATE, MAX_SOURCE_RATE)
	_world().edit_world(handle, e)
	edit_count += 1
	if select:
		_source_to_select = e.position
	return true


## What a source has released so far: the newest copy of the dish's world's figure, and its rate's worth for each second since.
func source_emitted(source: NutrientSource) -> float:
	return source.emitted + source.rate / 60.0 * maxf(time - _world_time, 0.0)


## The place of the live husk nearest `at` within `reach`, or DishPick.NO_HUSK. The place is asked after from now on (until `forget_husk_point`);
## the answer is the newest the simulation gave of any husk asked after (a frame or two behind), the nearest of them within reach of the point.
func husk_near(at: Vector2, reach: float) -> Vector2:
	if not _husk_point.is_finite() or _husk_point.distance_to(at) > PROBE_MOVE or not is_equal_approx(reach, _husk_reach):
		_husk_point = at
		_husk_reach = reach
	var best := DishPick.NO_HUSK
	var best_d2 := reach * reach
	for a: Dictionary in (_state.husks if _state != null else []):
		var found: PackedFloat32Array = a["found"]
		if found.size() < 5:
			continue
		var place := Vector2(found[0], found[1])
		var d2 := place.distance_squared_to(at)
		if d2 <= best_d2:
			best = place
			best_d2 = d2
			_husks_seen[place] = found
	return best


## No husk is looked for any more where one was last (`husk_near`).
func forget_husk_point() -> void:
	_husk_point = Vector2.INF


## The husk at a place in the dish: {age (s it has lain), units (of nutrient it still holds), left (that as a share)}; empty once it has leaked
## away. From the newest answer about it; until the place is answered, from what the answer that found it said.
func husk_info(place: Vector2) -> Dictionary:
	var found := PackedFloat32Array()
	var gone := false
	for a: Dictionary in (_state.husks if _state != null else []):
		var f: PackedFloat32Array = a["found"]
		if f.size() >= 5 and Vector2(f[0], f[1]).distance_to(place) <= HUSK_HERE:
			found = f
			break
		if f.is_empty() and (a["at"] as Vector2).distance_to(place) <= HUSK_HERE:
			gone = true  # (asked after exactly there, and none was found: it has leaked away)
	if found.is_empty() and not gone:
		found = _husks_seen.get(place, PackedFloat32Array())
	if found.is_empty():
		_husks_seen.erase(place)
		return {}
	_husks_seen[place] = found
	var left := exp(-0.25 * found[4])  # (what is left after the pieces already let go: see husk_share in gpu/src/include/husk.glsl)
	return {"age": found[3], "units": found[2] * left / Medium.NUTRIENT_ENERGY, "left": left}


## Puts a plankton in the dish (it shows from the next copy of the dish's world on). False when the dish holds as many as it can, or the
## spot can't take one.
func place_plankton(at: Vector2) -> bool:
	if plankton.size() >= Plankton.MAX_FLOATING or not can_place_at(at) or handle < 0:
		return false
	var e := WorldEdit.new()
	e.kind = WorldEdit.Kind.PLACE_PLANKTON
	e.position = at
	_world().edit_world(handle, e)
	edit_count += 1
	return true


## Puts in the plankton a bloom of this density keeps floating (what arrives in the time one floats, on average), at
## random places: the dish as it looks once the bloom has been going a while. For a preview, which does not run.
func add_steady_state_plankton() -> void:
	var wanted := mini(int(round(bloom_per_day() * Plankton.MEAN_LIFE / 86400.0)), Plankton.MAX_FLOATING - plankton.size())
	for i in wanted:
		place_plankton(Vector2.from_angle(_rng.randf() * TAU) * ((radius - Plankton.DRAW_RADIUS) * sqrt(_rng.randf())))


## How many plankton the bloom adds in a sim-day: its density over the dish's area.
func bloom_per_day() -> float:
	return bloom_density * PI * pow(radius / StartConditions.UM_PER_MM, 2)


## Radius of the circle a dose of `count` nutrients spreads over. One nutrient lands on the point.
static func scatter_radius(count: int) -> float:
	return 0.0 if count <= 1 else NUTRIENT_SCATTER * sqrt(count)


## Drops `count` units of nutrient into the medium at a point of the dish, spread over a small disc when there are several (`scatter_radius`:
## the circle the tool's preview shows; WorldEdit.DROP). Returns false when the point is outside the dish.
func drop_nutrients(at: Vector2, count: int) -> bool:
	if not can_place_at(at) or count <= 0 or handle < 0:
		return false
	_world().edit_world(handle, WorldEdit.drop(at, count * Medium.NUTRIENT_ENERGY, scatter_radius(count)))
	edit_count += 1
	nutrients_placed += count
	return true


## The eraser: takes most of the nutrient out of a disc of the medium, a little less towards its edge. Returns how many units were
## removed: not known here (the simulation erases on its own thread), so 0.
func erase_nutrient(at: Vector2, brush_radius: float) -> float:
	edit_count += 1
	if handle >= 0:
		_world().edit_world(handle, WorldEdit.erase(at, brush_radius, ERASE_STRENGTH))
	return 0.0


## A hand edit was made (what `edit_count` counts), and the picture is out of date.
func _edited() -> void:
	edit_count += 1
