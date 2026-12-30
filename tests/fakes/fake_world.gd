class_name FakeWorld
extends SimBackend
## A test double that keeps a small world on the main thread, for the game screen's tests (freezer_test, dishes_test): dishes by their handles, with
## their bups (ids and places; nothing moves, divides or dies unless a test says so), a real LineageStore, a clock that runs at the speed it
## is told, and the answers to a freeze, an unfreeze, a pipette (a retarget), a trash and a save as the simulation gives them. A
## snapshot is published at each `set_time` (the screen sends one a frame), with the history samples of the multiples of
## DishHistory.INTERVAL the clock crossed and the records of the bups each dish asks after. Each dish keeps a real DishWorld, so the sources and
## plankton the edits place come back in the snapshot's `worlds` as the simulation gives them; the field, the pictures and the probes are left
## out (a nutrient drop or an erase is only logged in `calls`). The tests that read a dish's bups, the game screens' and the title's use it
## as their one simulation double.
##
## A reply completes `reply_frames` set_times after its command (the simulation's come after its next iteration); a save's at once (the quit
## save waits for it). `refuse_next(type)` refuses the next add, freeze, unfreeze, pipette or resize as the memory budget does;
## `refusing_iteration` stands the world still with a reason, as a refused iteration does. `hold_worker` keeps the family tree's work (a
## freeze's export and release, a trash's release, a discard, a dish's founders, a thaw's import, a pipette's retarget, the births `add_bups`
## makes) waiting in order, as the simulation's lineage worker does when it is behind, until `release_worker`; a freeze's reply comes after
## its export, so it waits too, while a pipette's does not. Each snapshot carries the ticket of the family tree's work asked before it, and
## `lineage_done` counts the work done, as the simulation's do (WorldClient.lineage_has). It extends SimBackend, not
## FakeSimBackend: it keeps a world of its own and answers every command itself, where FakeSimBackend serves canned snapshots and scripted
## replies, so the two share only the seam.

const START_CLOCK := 3661.0  ## s: the world's clock when the fake is made (the program has run a while before the game: not a multiple of INTERVAL)
const MAX_FRAME_SECONDS := Governor.MAX_FRAME_SECONDS  ## the longest frame the clock owes

var store := LineageStore.new()
var calls: Array[SimCommand] = []  ## the commands as sent, in order
var reply_frames := 1
var frame_seconds := 1.0 / 60.0  ## the frame each set_time stands for (< 0: the real frame it reports)
var clock := START_CLOCK
var speed := 1.0
var paused := false
var refusing_iteration := ""
var memory_fraction := 0.0  ## the share of the memory budget the snapshots say is held
var need_fraction := 0.0  ## the share of it the running dishes are said to need (what the warning follows)
var device := "fake world"  ## what device_name() answers ("": a world with no device)
var means := {}  ## dish -> the mean every statistic of that dish shows (1 when not set)
var hold_worker := false  ## the family tree's work waits (in order) until `release_worker`
var failed := false  ## the world has failed; `status` reports it, and `can_simulate` is false
var alive := true  ## the thread's `alive` flag, for a failure at start-up as well as a running world
var failure := ""  ## the reason `fail` was given
var silent := false  ## commands are logged but publish nothing and answer no reply
var fail_save := false  ## `SaveAll` answers with an error instead of blobs
var empty_save := false  ## `SaveAll` answers with no blobs, as when every running dish was refused
var unknown_save := false  ## `SaveAll` also returns a blob of a dish the game does not know
var status_calls := 0  ## how often `status` was asked (WorldClient asks it until it reports a failure)

var _dishes := {}  ## dish -> {number, spec: DishSpec, bups: {id: Vector2 (dish-local)}, had_bups, asked: ids, over: {id: {word: value}}, world: DishWorld, world_version, world_sent}
var _next_number := 1
var _next_id := 1  ## the world's next bup id (one counter for every dish)
var _seq := 0
var _snapshot := Snapshot.new()
var _pending: Array[Dictionary] = []  ## {reply, value, error, due}
var _refuse := {}  ## a command's class -> true: the next of that class is refused
var _refused := {}  ## dish -> why, for the next snapshot
var _frame := 0
var _worker_ops: Array[Callable] = []  ## the family tree's work held back, in the order it was asked
var _lineage_pushed := 0  ## the family tree's work asked for, in all (each one's ticket)
var _lineage_done := 0  ## and done


func _init() -> void:
	store.set_constants(Bup.RESERVE_PER_MASS, Bup.ADD_MASS_FACTOR)
	_publish(clock)  # (a world that has been running has a snapshot before the game asks for anything)


func can_simulate() -> bool:
	return not failed


func status() -> Dictionary:
	status_calls += 1
	return {"ready": true, "alive": alive, "failed": failed, "device": device, "errors": [failure] if failed else []}


## The running world fails with `why`: failed and alive, so WorldClient reports it once.
func fail(why: String) -> void:
	failure = why
	failed = true
	alive = true


func device_name() -> String:
	return device


func latest() -> Snapshot:
	return _snapshot


func lineage() -> LineageStore:
	return store


## The clock goes on by `seconds` at once, with no sample taken for the time, and the newest snapshot shows it (a world that has run on, as a new game's does).
func jump_clock(seconds: float) -> void:
	clock += seconds
	_publish(clock)


## The family tree's work held back by `hold_worker` is done, in order, and no more is held.
func release_worker() -> void:
	hold_worker = false
	while not _worker_ops.is_empty():
		_worker_ops.pop_front().call()


## How much of the family tree's work is waiting.
func worker_backlog() -> int:
	return _worker_ops.size()


## How much of the family tree's work is done, in all (WorldClient.lineage_has).
func lineage_done() -> int:
	return _lineage_done


## `op` is the family tree's work: done now, or after what is held back when the worker is held (the order is kept). Returns its ticket.
func _store_op(op: Callable) -> int:
	_lineage_pushed += 1
	var counted := func() -> void:
		op.call()
		_lineage_done += 1
	if hold_worker or not _worker_ops.is_empty():
		_worker_ops.append(counted)
	else:
		counted.call()
	return _lineage_pushed


func shutdown() -> void:
	for p in _pending:
		(p["reply"] as SimReply).complete(null, "shutdown")
	_pending.clear()


## The next command of the class `type` (SimCommand.AddDish, Freeze, Thaw, Pipette or Resize) is refused, as the memory budget
## refuses one (a refused resize leaves the dish as it was; a refused freeze loses the dish).
func refuse_next(type: GDScript) -> void:
	_refuse[type] = true


func calls_of(type: GDScript) -> Array[SimCommand]:
	return calls.filter(func(c: SimCommand) -> bool: return is_instance_of(c, type))


## The handles of the dishes in the world.
func handles() -> Array:
	return _dishes.keys()


## The handle of the dish numbered `number` (-1: none).
func handle_of(number: int) -> int:
	for dish: int in _dishes:
		if _dishes[dish]["number"] == number:
			return dish
	return -1


## The ids of the bups in dish `dish`.
func ids_in(dish: int) -> PackedInt64Array:
	return PackedInt64Array(_dishes[dish]["bups"].keys()) if _dishes.has(dish) else PackedInt64Array()


## Bups born into dish `dish` at the dish-local places `at`, children of `parent` (-1: founders); their ids.
func add_bups(dish: int, at: Array, parent := -1) -> PackedInt64Array:
	var d: Dictionary = _dishes[dish]
	var recs := PackedByteArray()
	var ids := PackedInt64Array()
	for p: Vector2 in at:
		var id := _next_id
		_next_id += 1
		recs.append_array(_record(id, p))
		d["bups"][id] = p
		ids.append(id)
	var births := SimCore.founder_births(recs, d["number"])
	if parent >= 0:
		for i in ids.size():
			births.encode_u32((i * GpuLayout.BIRTH_WORDS + GpuLayout.EB_PARENT_LO) * 4, parent & 0xFFFFFFFF)
			births.encode_u32((i * GpuLayout.BIRTH_WORDS + GpuLayout.EB_PARENT_HI) * 4, (parent >> 32) & 0xFFFFFFFF)
	var at_clock := clock
	_store_op(func() -> void: store.apply_events(births, PackedByteArray(), at_clock, 0.0))
	d["had_bups"] = true
	return ids


## Every bup of dish `dish` dies (the dish dies out at the next snapshot).
func kill(dish: int) -> void:
	var d: Dictionary = _dishes[dish]
	var deaths := PackedByteArray()
	deaths.resize(d["bups"].size() * GpuLayout.DEATH_WORDS * 4)
	var i := 0
	for id: int in d["bups"]:
		deaths.encode_u32((i * GpuLayout.DEATH_WORDS + GpuLayout.ED_ID_LO) * 4, id & 0xFFFFFFFF)
		deaths.encode_u32((i * GpuLayout.DEATH_WORDS + GpuLayout.ED_ID_HI) * 4, (id >> 32) & 0xFFFFFFFF)
		i += 1
	store.apply_events(PackedByteArray(), deaths, clock, 0.0)
	d["bups"] = {}


## Dish `number` holds exactly `count` bups (made first if no dish has the number: under the lowest free handle, from 0), each at a place of its own: what a
## test that wants "a dish with n bups" asks for. Returns its handle.
func serve_dish(number: int, count: int) -> int:
	var dish := handle_of(number)
	if dish < 0:
		dish = 0
		while _dishes.has(dish):
			dish += 1
		var spec := DishSpec.new()
		spec.number = number
		_dishes[dish] = _entry(spec, {})
		_next_number = maxi(_next_number, number + 1)
	var have := ids_in(dish)
	if have.size() > count:
		kill_ids(dish, have.slice(count))
	elif have.size() < count:
		var at := []
		for i in count - have.size():
			at.append(Vector2(10.0 * (have.size() + i), 0.0))
		add_bups(dish, at)
	_publish(clock)
	return dish


## The bups `ids` of dish `dish` die.
func kill_ids(dish: int, ids: PackedInt64Array) -> void:
	var d: Dictionary = _dishes[dish]
	var deaths := PackedByteArray()
	deaths.resize(ids.size() * GpuLayout.DEATH_WORDS * 4)
	for i in ids.size():
		deaths.encode_u32((i * GpuLayout.DEATH_WORDS + GpuLayout.ED_ID_LO) * 4, ids[i] & 0xFFFFFFFF)
		deaths.encode_u32((i * GpuLayout.DEATH_WORDS + GpuLayout.ED_ID_HI) * 4, (ids[i] >> 32) & 0xFFFFFFFF)
		d["bups"].erase(ids[i])
	store.apply_events(PackedByteArray(), deaths, clock, 0.0)


## Bup `id` of dish `dish` moves to the dish-local `at` (what a snapshot's answer says from the next one).
func move_bup(dish: int, id: int, at: Vector2) -> void:
	_dishes[dish]["bups"][id] = at


## Words of bup `id`'s record are set (`words`: GpuLayout.R_* -> value: the energy, the mass, a gene), as a snapshot's answer says them.
func edit_bup(dish: int, id: int, words: Dictionary) -> void:
	var over: Dictionary = _dishes[dish]["over"].get_or_add(id, {})
	over.merge(words, true)


## The DishWorld of dish `dish`, which the world edits reach.
func world_of(dish: int) -> DishWorld:
	return _dishes[dish]["world"]


## The world of dish `dish` was changed through `world_of` (as a burst or a thousand sources placed at once): the next snapshot carries a new copy.
func touch_world(dish: int) -> void:
	_dishes[dish]["world_version"] += 1


## Where bup `id` of dish `dish` is (dish-local).
func place_of(dish: int, id: int) -> Vector2:
	return _dishes[dish]["bups"][id]


func submit(cmd: SimCommand) -> void:
	calls.append(cmd)
	if silent:
		return
	if cmd is SimCommand.AddDish:
		var c := cmd as SimCommand.AddDish
		_add(c.dish, c.spec)
	elif cmd is SimCommand.RemoveDish:
		var c := cmd as SimCommand.RemoveDish
		_remove(c.dish)
	elif cmd is SimCommand.Freeze:
		var c := cmd as SimCommand.Freeze
		_freeze(c.dish, c.reply)
	elif cmd is SimCommand.DiscardFrozen:
		var c := cmd as SimCommand.DiscardFrozen
		var number := c.number
		_store_op(func() -> void: store.discard_frozen(number))
	elif cmd is SimCommand.Thaw:
		var c := cmd as SimCommand.Thaw
		_thaw(c.dish, c.blob)
	elif cmd is SimCommand.Pipette:
		var c := cmd as SimCommand.Pipette
		_pipette(c.dish, c.centre, c.radius, c.new_dish, c.reply)
	elif cmd is SimCommand.SetTime:
		var c := cmd as SimCommand.SetTime
		_set_time(c.speed, c.paused, c.real_dt)
	elif cmd is SimCommand.Ask:
		var c := cmd as SimCommand.Ask
		if _dishes.has(c.dish):
			_dishes[c.dish]["asked"] = c.questions.tracked
	elif cmd is SimCommand.SaveAll:
		var blobs := _save_all()
		if unknown_save:
			var unknown := DishBlob.new()
			unknown.spec = {"number": 999999}
			blobs.append(unknown)
		var save_error := "the save could not be written" if fail_save else ""
		_store_op(func() -> void:  # (a save is answered by the family tree's worker, in order with the freezes asked before it)
			_answer_pending()
			cmd.reply.complete(null if fail_save else blobs, save_error))
	elif cmd is SimCommand.BeginGame:
		var c := cmd as SimCommand.BeginGame
		_next_number = maxi(c.first_number, 1)
		for dish: int in _dishes:
			_next_number = maxi(_next_number, (_dishes[dish]["spec"] as DishSpec).number + 1)
	elif cmd is SimCommand.Probe:
		var c := cmd as SimCommand.Probe
		var answers := PackedFloat32Array()
		for i in range(0, c.points.size(), 4):  # (the concentration it answers is the point's distance from the centre, so each point's answer can be told apart)
			answers.append_array([0.0, 0.0, 0.5, Vector2(c.points[i], c.points[i + 1]).length(), 0.0])
		_answer(c.reply, answers)
	elif cmd is SimCommand.EditWorld:
		var c := cmd as SimCommand.EditWorld
		_edit_world(c.dish, c.edit)
	elif cmd is SimCommand.Resize:
		var c := cmd as SimCommand.Resize
		if _refuse.erase(SimCommand.Resize):
			_answer(c.reply, null, "past the memory budget")
		else:
			_answer(c.reply, _resize(c.dish, c.radius))
	elif cmd is SimCommand.SetParams:
		var c := cmd as SimCommand.SetParams
		_set_params(c.dish, c.spec)
	elif cmd is SimCommand.SetView or cmd is SimCommand.WorldSeed or cmd is SimCommand.IdsAt or cmd is SimCommand.Inspect:
		if cmd.reply != null:  # (it draws nothing, draws no seeds and has no core)
			cmd.reply.complete(null)
	else:
		push_error("FakeWorld does not know %s" % SimCommand.name_of(cmd))


func _edit_world(dish: int, e: WorldEdit) -> void:
	if not _dishes.has(dish) or e.is_field_edit():
		return
	var d: Dictionary = _dishes[dish]
	(d["world"] as DishWorld).apply(e.as_world_op())
	d["world_version"] += 1


## The dish's new radius: the bups past a smaller dish's edge die. Returns how many (null: no such dish).
func _resize(dish: int, radius: float) -> Variant:
	if not _dishes.has(dish):
		return null
	var d: Dictionary = _dishes[dish]
	(d["spec"] as DishSpec).radius = radius
	var out := PackedInt64Array()
	for id: int in d["bups"]:
		if (d["bups"][id] as Vector2).length() > radius:
			out.append(id)
	kill_ids(dish, out)
	(d["world"] as DishWorld).radius = radius
	d["world_version"] += 1
	return out.size()


func _set_params(dish: int, sent: DishSpec) -> void:
	if not _dishes.has(dish):
		return
	var spec: DishSpec = _dishes[dish]["spec"]
	spec.take_live(sent)
	(_dishes[dish]["world"] as DishWorld).set_bloom(spec.bloom_density)


func _answer(reply: SimReply, value: Variant, error := "") -> void:
	if reply == null:
		return
	if reply_frames <= 0:
		reply.complete(value, error)
	else:
		_pending.append({"reply": reply, "value": value, "error": error, "due": _frame + reply_frames})


## Refuses the dish a command asked for under `dish`, for the next snapshot.
func _refuse_dish(dish: int, why: String) -> void:
	_refused[dish] = why


func _add(dish: int, spec: DishSpec) -> void:
	if _refuse.erase(SimCommand.AddDish):
		_refuse_dish(dish, "past the memory budget")
		return
	var bups := {}
	for i in spec.founders.size() / GpuLayout.RECORD_BYTES:
		GpuLayout.set_id(spec.founders, i, _next_id)
		_next_id += 1
		var id := GpuLayout.id_of(spec.founders, i)
		var o := i * GpuLayout.RECORD_BYTES
		bups[id] = Vector2(spec.founders.decode_float(o + GpuLayout.R_X * 4), spec.founders.decode_float(o + GpuLayout.R_Y * 4))
	_dishes[dish] = _entry(spec.copy(), bups)
	_next_number = maxi(_next_number, spec.number + 1)
	if spec.founders.size() > 0:
		var births := SimCore.founder_births(spec.founders, spec.number)
		var founders := spec.founders
		var names := spec.founder_names
		var at_clock := clock
		_store_op(func() -> void:
			store.apply_events(births, PackedByteArray(), at_clock, 0.0)
			for i in mini(names.size(), founders.size() / GpuLayout.RECORD_BYTES):  # (as SimThread binds them)
				if names[i] != "":
					store.set_custom_name(GpuLayout.id_of(founders, i), BupNames.clean(names[i])))


func _entry(spec: DishSpec, bups: Dictionary) -> Dictionary:
	var world := DishWorld.new(spec.radius, maxi(spec.seed, 1))
	world.set_bloom(spec.bloom_density)
	return {"number": spec.number, "spec": spec, "bups": bups, "had_bups": not bups.is_empty(), "asked": [], "over": {}, "world": world, "world_version": 1, "world_sent": 0}


func _live(dish: int) -> PackedInt64Array:
	return PackedInt64Array(_dishes[dish]["bups"].keys())


func _remove(dish: int) -> void:
	if not _dishes.has(dish):
		return
	var number: int = _dishes[dish]["number"]
	var live := _live(dish)
	var minutes := int(clock / 60.0)
	_store_op(func() -> void: store.release_dish(number, live, minutes))
	_dishes.erase(dish)


## The dish as the simulation gathers it: its records and a DSTATE that counts them, an empty field of its grid's size and its world (its plankton, sources and
## bloom) at the clock (what DishCodec needs to read it back), and its part of the family tree.
func _blob(dish: int, with_lineage := true) -> DishBlob:
	var d: Dictionary = _dishes[dish]
	var spec: DishSpec = d["spec"]
	var blob := DishBlob.new()
	blob.spec = spec.to_dict()
	for id: int in d["bups"]:
		blob.records.append_array(_record(id, d["bups"][id], d["over"].get(id, {})))
	blob.dstate.resize(GpuLayout.DS_WORDS * 4)
	blob.dstate.encode_u32(GpuLayout.DS_COUNT * 4, d["bups"].size())
	var squares := DishGrid.squares_across(spec.radius, spec.nutrient_resolution)
	blob.conc.resize(squares * squares)
	blob.conc2.resize(squares * squares)
	blob.dplo.resize(squares * squares * 4)
	blob.dphi.resize(squares * squares * 4)
	var w := DishWorld.new(spec.radius, maxi(spec.seed, 1))
	w.load_blob((d["world"] as DishWorld).save(), clock, spec)
	blob.world = w.save()
	if with_lineage:
		var ex: Dictionary = store.export_dish(d["number"], _live(dish))
		blob.host["lineage"] = ex["bytes"]
		blob.host["lineage_ids"] = ex["ids"]
	return blob


## The dish leaves the world at once; its lineage is exported and released, and the reply completes, once the worker gets to it. A refused freeze
## answers with nothing and the dish is lost: it leaves the world as a freeze takes it out, and the screen drops its freezer entry.
func _freeze(dish: int, reply: SimReply) -> void:
	if not _dishes.has(dish):
		_answer(reply, null, "no such dish")
		return
	if _refuse.erase(SimCommand.Freeze):
		_remove(dish)
		_answer(reply, null, "past the memory budget")
		return
	var blob := _blob(dish, false)
	var number: int = _dishes[dish]["number"]
	var live := _live(dish)
	var minutes := int(clock / 60.0)
	_dishes.erase(dish)
	_store_op(func() -> void:
		var ex: Dictionary = store.export_dish(number, live)
		blob.host["lineage"] = ex["bytes"]
		blob.host["lineage_ids"] = ex["ids"]
		store.release_dish(number, live, minutes, ex["ids"])
		_answer(reply, blob))


func _thaw(dish: int, blob: DishBlob) -> void:
	if _refuse.erase(SimCommand.Thaw):
		_refuse_dish(dish, "past the memory budget")
		return
	var spec := DishSpec.from_dict(blob.spec)
	var bups := {}
	for i in blob.count():
		var id := GpuLayout.id_of(blob.records, i)
		var o := i * GpuLayout.RECORD_BYTES
		bups[id] = Vector2(blob.records.decode_float(o + GpuLayout.R_X * 4), blob.records.decode_float(o + GpuLayout.R_Y * 4))
		_next_id = maxi(_next_id, id + 1)
	_dishes[dish] = _entry(spec, bups)
	_next_number = maxi(_next_number, spec.number + 1)
	var data: PackedByteArray = blob.host.get("lineage", PackedByteArray())
	if data.size() > 0:
		var watched := PackedInt64Array(blob.host.get("watched", []))
		var live := PackedInt64Array(bups.keys())
		var number := spec.number
		_store_op(func() -> void: store.import_bytes(data, watched, live, number))


func _pipette(dish: int, centre: Vector2, radius: float, dest: int, reply: SimReply) -> void:
	if not _dishes.has(dish):
		_refuse_dish(dest, "no such dish")
		_answer(reply, null, "no such dish")
		return
	if _refuse.erase(SimCommand.Pipette):
		_refuse_dish(dest, "past the memory budget")
		_answer(reply, null, "past the memory budget")
		return
	var source: Dictionary = _dishes[dish]
	var number := _next_number
	_next_number += 1
	var spec := (source["spec"] as DishSpec).copy()
	spec.number = number
	spec.founders = PackedByteArray()
	var moved := {}
	var ids := PackedInt64Array()
	for id: int in source["bups"].keys():
		var at: Vector2 = source["bups"][id]
		if at.distance_to(centre) <= radius:
			moved[id] = at - centre
			ids.append(id)
			source["bups"].erase(id)
	_dishes[dest] = _entry(spec, moved)
	var ticket := _store_op(func() -> void: store.retarget_ids(ids, number))
	var result := PipetteResult.new()
	result.dish = dest
	result.number = number
	result.moved = ids.size()
	result.left = source["bups"].size()
	result.ids = ids
	result.lineage = ticket
	_answer(reply, result)


func _save_all() -> Array:
	if empty_save:
		return []
	var handles := _dishes.keys()
	handles.sort()
	return handles.map(func(dish: int) -> DishBlob: return _blob(dish))


func _set_time(p_speed: float, p_paused: bool, real_dt: float) -> void:
	speed = p_speed
	paused = p_paused
	var t0 := clock
	if not paused and refusing_iteration == "":
		clock += speed * minf(frame_seconds if frame_seconds >= 0.0 else real_dt, MAX_FRAME_SECONDS)
	_frame += 1
	var still: Array[Dictionary] = []
	for p in _pending:
		if p["due"] <= _frame:
			(p["reply"] as SimReply).complete(p["value"], p["error"])
		else:
			still.append(p)
	_pending = still
	_publish(t0)


## Every reply asked for so far is answered now.
func _answer_pending() -> void:
	for p in _pending:
		(p["reply"] as SimReply).complete(p["value"], p["error"])
	_pending.clear()


func _publish(t0: float) -> void:
	var snap := Snapshot.new()
	_seq += 1
	snap.seq = _seq
	snap.sim_time = clock
	snap.achieved_speed = 0.0 if paused or refusing_iteration != "" else speed
	snap.paused = paused
	snap.lineage_ticket = _lineage_pushed
	for dish: int in _dishes:
		var d: Dictionary = _dishes[dish]
		var count: int = d["bups"].size()
		var ds := FakeScenes.dish_state(d["number"], count, float(means.get(dish, 1.0)))
		ds.extinct = d["had_bups"] and count == 0
		snap.dishes[dish] = ds
		var samples: Array = []
		for b in range(DishHistory.boundary_of(t0) + 1, DishHistory.boundary_of(clock) + 1):
			samples.append({"time": b * DishHistory.INTERVAL, "stats": FakeScenes.stats(count)})
		snap.history[dish] = samples
		var tracked := {}
		for id: int in d["asked"]:
			if d["bups"].has(id):
				tracked[id] = _record(id, d["bups"][id], d["over"].get(id, {})).slice(0, GpuLayout.ANSWER_BYTES)
		ds.tracked = tracked
		if d["world_version"] != d["world_sent"]:
			d["world_sent"] = d["world_version"]
			snap.worlds[dish] = _copy_of(d["world"], d["world_version"])
	snap.totals = DishState.aggregate(snap.dishes)
	snap.timing.refused_iteration = refusing_iteration
	snap.timing.memory_fraction = memory_fraction
	snap.timing.memory_need_fraction = need_fraction
	snap.timing.next_growth_bytes = 123
	snap.refused = _refused
	_refused = {}
	_snapshot = snap


## A bup's record at the dish-local `at`, with the founder's genes.
static func _copy_of(w: DishWorld, version: int) -> DishWorldCopy:
	var c := w.copy()
	var out := DishWorldCopy.new()
	out.version = version
	out.plankton = c["plankton"]
	for id: int in c["sources"]:
		out.sources.append({"id": id, "pos": c["sources"][id]["pos"], "rate": c["sources"][id]["rate"]})
	return out


static func _record(id: int, at: Vector2, over := {}) -> PackedByteArray:
	var words := {
		GpuLayout.R_X: at.x, GpuLayout.R_Y: at.y, GpuLayout.R_DX: 1.0,
		GpuLayout.R_SPEED: 10.0, GpuLayout.R_SENSE: 1.0, GpuLayout.R_METABOLISM: 1.0, GpuLayout.R_SIZE: 1.0,
		GpuLayout.R_ENERGY: 5.0, GpuLayout.R_MASS: 1.0, GpuLayout.R_BIRTH_MASS: 1.0, GpuLayout.R_MUTATOR: 1.0,
	}
	words.merge(over, true)
	return FakeScenes.record(id, words)
