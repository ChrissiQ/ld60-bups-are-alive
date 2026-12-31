class_name SimThread
extends RefCounted
## The simulation's own thread: it makes the pooled world (SimCore, on a local RenderingDevice made on this
## thread, the only thread that ever touches it), keeps each dish's DishWorld (plankton, bloom, sources), drains the commands between
## iterations, asks the Governor how many steps to run, runs them with the questions due and the main dish's pictures in the same list
## (record, submit, sync, one read back), hands the family events to the LineageWorker and the rest of what it read to the ResultWorker,
## and rests as the governor's duty says. It never touches the scene tree.
##
## The family tree's steps go to the LineageWorker in the order this thread asks them (an iteration's events, a dish added, removed,
## frozen, thawed, pipetted, resized, a frozen dish discarded, a save's exports); a reply that needs the store (a freeze's blob, a save's
## blobs) is completed there. A reply that needs only this thread's work (a pipette's, a resize's) is completed by the ResultWorker in order
## with the snapshots, and never waits for the family tree.
##
## Handles and rows: the main thread names a dish by its handle (WorldClient gives them out); this thread maps each to the core's row, which
## the core picks itself, so a refused dish never puts the two out of step. Snapshots, PayloadInfo.dish and ViewRequest.dish have handles;
## ViewRequest.row, filled in here, is the core's.
##
## The loop:
##   drain commands (each handled at once: an edit lands at the sim clock when drained); the pipettes whose new dish's grid is ready; the
##     grid of the main view's dish's next pipette started ahead on the worker pool
##   nothing owed (paused, or less than a step): if something changed, a pass of no steps (edits made, stats fresh, the questions due
##     answered, a snapshot, and only the pictures that are out of date: see "Currency"); then sleep until the next command (or until the
##     pace of a picture that is out of date comes round: `_owed_msec`)
##   else: k = the governor's steps within the pool's room and the history samples; the dishes' world events for the window, the
##     questions due and the view (with as many bup pictures, at evenly spaced steps, as display frames the last iteration spanned:
##     `_pictures_for`); run (the steps, then the answers and the pictures, with the asked-after bups' places, in one list,
##     split only where a step's diffusion rounds are, SimCore._record_step,
##     and DSTATE, STATS, the family events, the answers and the pictures read back with its one sync); hand on to the workers (`_hand_on`); rest. An
##     iteration the memory budget refuses (no step ran: the questions are answered and the pictures published all the same) puts the
##     dishes' worlds back as they were before its events, and the next tries are fewer steps, then one step at most every
##     REFUSED_RETRY_MSEC (`_plan_steps`)
##
## Currency: a picture (payload, field, husks, thumbnails) shows the world as of `SimCore.version`, which every change that alters what a
## picture shows raises (steps, edits, a dish added, loaded or removed, a pipette, a set field). A picture stays current while its key
## holds: the same version, the same dish in view, the edits waiting and, for the field and the steering, the settings
## that shape it. A pass made for something else (a question's answer, a camera that moved, the pointer over a bup) makes only the pictures
## whose key has changed, so a hover or a pan on a paused world costs the answers and nothing of the pictures. A paced picture (field,
## husks, thumbnails) waits for its pace even when stale. The screen's `ViewRequest.fresh` makes the payload again after it let go of its
## pictures, and the bups a question pins (DishQuestions.pinned: the selection, the pointed bup) make a payload that has their places.
##
## Shared textures: the core makes them on this device; `texture_handles` gives their native handles (for the main device to import,
## after a sync, which every publish has done), and `texture_bound` is how the main side tells each texture it used, on which frame and
## holding which publish (PayloadInfo.seq, FieldViewInfo.seq), so the core never writes one it may still be reading (SimCore's header).

const HUSK_VIEW_MSEC := 100  ## the least real time between two reads of the main dish's husks (dish_view.gd's HUSK_REFRESH_MSEC)
const FIELD_VIEW_MSEC := 100  ## the least real time between two field pictures (dish_view.gd's HAZE_REFRESH_MSEC)
const THUMBS_MSEC := 1000  ## the least real time between two thumbnail atlases
const ANSWER_MSEC := 100  ## the least real time between two answers to a dish's fraction questions
const SPEED_WINDOW_MSEC := 1000  ## the achieved speed is the world time over the real time of about this much
const REST_SLICE_USEC := 1000
const SPIN_SHARE := 0.5  ## with one step a frame, an iteration that fills at least this share of the display's frame keeps the thread spinning between frames
const REFUSED_RETRY_MSEC := 250  ## a world whose iteration of one step was refused is tried again after this long, or at once after a command that may make room
const TEXTURE_KINDS := ["payload", "ids", "haze", "steer", "thumbs"]

var limits: PoolLimits
var store: Object = null  ## the LineageStore the lineage worker writes (null: none)
var queue := CommandQueue.new()
var lineage: LineageWorker
var worker: ResultWorker
var governor := Governor.new()

var _thread := Thread.new()
var _state := Mutex.new()  ## guards the fields below it
var _stop := false
var _status := {"ready": false, "alive": false, "failed": false, "device": "", "errors": []}
var _bound: Array = []  ## [kind, index, frame, seq] the main side reported, not yet given to the core
var _handles := {}  ## kind -> {generation, handles: Array (native handles), width, height, format}

# The sim thread's own (nothing else reads or writes them).
var _core: SimCore = null
var _dishes := {}  ## handle -> the MappedDish there, in the order they were mapped (`_map`, `_unmap`)
var _refused := {}  ## handle -> why, for the next snapshot
var _view: ViewRequest = null
var _view_dirty := false  ## the view's wants, scales or dish changed since the last publish (a camera that only moved does not count: the pictures do not depend on it)
var _current := {}  ## picture kind ("payload", "field", "husks", "thumbs") -> `_view_key` of what the newest one was made of: a pass of no steps makes only the kinds whose key has changed
var _picture_tracked := PackedInt64Array()  ## the ids the newest bup picture looked up the places of
var _passes := 0  ## passes of no steps made, and the ms of the thread they took
var _pass_ms := 0.0
var _retired_waiting := false  ## textures made afresh wait to be freed (under `_state`): the screen's frames wake the thread while they do
var _field_msec := -1000000
var _thumbs_msec := -1000000
var _changed := true  ## a snapshot should go out even with no steps
var _speed_marks: Array = []  ## [msec, clock] of the last iterations
var _iterations := 0
var _payload: PayloadInfo = null
var _field_view: FieldViewInfo = null
var _field_version := 0
var _thumbs: ThumbsInfo = null  ## the newest thumbnails' atlas
var _husk_view := HuskView.new()  ## Snapshot.husk_view as last read
var _husk_msec := -1000000
var _owed_msec := -1  ## a publish left a paced picture (the field's, the husks', the thumbnails') of an older world than the view's: the real time the least pace lets it be made (-1: none is owed); a pass then makes it
var _game_began := 0.0  ## s: the world time the game began at; the family tree's times count from it (WorldClient.begin_game)
var _texture_rids := {}  ## kind -> the RIDs the handles were taken from
var _texture_generation := 0
var _births_per_step := 0.0
var _last_timing := SimTiming.new()
var _last_events: Array = [0, 0]  ## the last iteration's births and deaths
var _refusal := ""  ## why the iterations are being refused (the memory budget), while they are; "" once one runs
var _refused_k := 0  ## the steps of the last iteration if it was refused (0: it ran)
var _retry_msec := -1  ## after a refused iteration of one step: when the next is tried (-1: not waiting to try)
var _pipettes: Array = []  ## pipettes waiting for their new dish's grid, made on the worker pool: {dish_handle, centre, radius, dest, reply, spec, made, task}
var _tick_usec := 0  ## when the last set_time command was drained
var _busy_ema := 0.0  ## ms: the iterations' busy time, smoothed
var _grids := {}  ## the grid a pipette from the main view's dish would give its new dish, made ahead on the worker pool (`_make_grid_ahead`): key (`_grid_key`) -> {task, made}
var cpu_handover := false  ## the pictures reach the main device as bytes, not as shared textures (ViewRenderer.cpu_handover, taken on the main thread); set before `start`
var _mass_um := 0.0  ## a bup's drawn length per unit of mass (SimConstants' mass_um)
var _iterate_usec := 0  ## when the last iteration began
var _period_ms := 0.0  ## ms between the last two iterations' beginnings (0: not known)


## What this thread keeps of one mapped dish: its whole entry, made by `_map` and gone with `_unmap`.
class MappedDish:
	const NEVER_MSEC := -1000000  ## `answered_msec` of a dish whose questions have not been answered since they were asked

	var core_row := -1  ## the core's row for it
	var number := 0  ## the dish's number
	var world: DishWorld = null  ## its DishWorld
	var world_dirty := false  ## its world copy must go out with the next snapshot
	var plankton_seen := -1  ## the plankton count the last copy had (-1: none went out)
	var had_bups := false  ## true once it held a bup (an empty dish that never did is not extinct)
	var questions: DishQuestions = null  ## the questions asked (WorldClient.ask; null: none yet)
	var answers: Dictionary = {}  ## the newest answers: {fractions: {name: share}, tracked: {id: record bytes}, steer: {id: Vector3}, probes: PackedFloat32Array}
	var answered_msec := NEVER_MSEC  ## when its questions were last answered


func _init(p_limits: PoolLimits = null, p_store: Object = null) -> void:
	limits = p_limits if p_limits != null else PoolLimits.new()
	store = p_store
	lineage = LineageWorker.new(store)
	worker = ResultWorker.new(lineage)
	cpu_handover = ViewRenderer.cpu_handover()


func start() -> void:
	lineage.start()
	worker.start()
	_thread.start(_run)


## Stops the loop, frees the device on its own thread, lets the two workers finish what is queued (the family tree's steps all run, so a
## reply waiting on one is completed), and joins the three threads. Neither worker waits on the other, and the pushes stop waiting for room
## before the sim thread is joined, so no wait is left that nothing will end. Replies of commands that were never drained are completed with
## the error "shutdown".
func stop() -> void:
	_state.lock()
	_stop = true
	_state.unlock()
	queue.wake()
	worker.release_pushes()
	lineage.release_pushes()
	if _thread.is_started():
		_thread.wait_to_finish()
	worker.stop()
	lineage.stop()
	for cmd in queue.drain():
		if cmd.reply != null:
			cmd.reply.complete(null, "shutdown")


func submit(cmd: SimCommand) -> void:
	queue.push(cmd)


## The items the two workers hold, queued or (the family tree's) under way: 0 once everything handed on so far is done.
func queued() -> int:
	return worker.queued() + lineage.queued()


## {ready, alive, failed, device, errors}: ready once the device and kernels are made (failed when they could not be); alive while the loop
## runs; errors: what went wrong since (a refused iteration, a command SimCore cannot do).
func status() -> Dictionary:
	_state.lock()
	var s := _status.duplicate(true)
	_state.unlock()
	return s


## The main side used texture `index` of `kind`, holding publish `seq`, on its frame `frame` (see the header).
func texture_bound(kind: String, index: int, frame: int, seq: int) -> void:
	_state.lock()
	_bound.append([kind, index, frame, seq])
	var waiting := _retired_waiting
	_state.unlock()
	if waiting:
		queue.wake()  # (textures made afresh are freed on the frames the screen tells of, which a paused thread would not see)


## kind -> {generation, handles (native, for texture_create_from_extension), width, height, format}: the shared textures as last made.
func texture_handles() -> Dictionary:
	_state.lock()
	var h := _handles.duplicate(true)
	_state.unlock()
	return h


func _stopping() -> bool:
	_state.lock()
	var s := _stop
	_state.unlock()
	return s


func _set_status(key: String, value: Variant) -> void:
	_state.lock()
	_status[key] = value
	_state.unlock()


func _error(what: String) -> void:
	_state.lock()
	(_status["errors"] as Array).append(what)
	_state.unlock()
	push_warning("SimThread: " + what)


# ---- the loop ------------------------------------------------------------------------------------------------------------------------

## The core this thread makes on its own thread.
func _make_core() -> SimCore:
	return SimCore.new(limits)


func _run() -> void:
	_core = _make_core()
	_core.cpu_handover = cpu_handover
	_set_status("device", _core.rd.get_device_name() if _core.rd != null else "")
	if not _core.errors.is_empty():
		for e in _core.errors:
			_error(e)
		_set_status("failed", true)
		_set_status("ready", true)
		_core.release()
		_core = null
		_refuse_all()
		return
	_set_status("ready", true)
	_set_status("alive", true)
	_mass_um = float(SimConstants.build()["mass_um"])
	_core.warm_up_pipette()
	limits.start_watch()
	while not _stopping():
		if _core.failure != "":
			_fail_world()
			break
		_watch_memory()
		for cmd in queue.drain():
			_handle(cmd)
		if _core.failure != "":
			continue  # (the top of the loop stops the world)
		_finish_pipettes()
		if _core.failure != "":
			continue  # (the top of the loop stops the world)
		_make_grid_ahead()
		if _stopping():
			break
		if _refusal == "" and _retry_msec < 0:
			_core.prepare_pipette_room()  # (between iterations and never while a pipette runs: both are this thread's)
		if _core.failure != "":
			continue  # (the top of the loop stops the world)
		_give_bound()
		var k := _plan_steps()
		if k <= 0:
			if _changed or _view_dirty:
				_quiet_pass()
				if _core.failure != "":
					continue  # (the top of the loop stops the world)
			var retry_at := _retry_msec if _retry_msec > Time.get_ticks_msec() else -1  # (a refused world's next try, still to come)
			if _owed_msec >= 0:
				_wait_for_command(_owed_msec if retry_at < 0 else mini(_owed_msec, retry_at))
				if Time.get_ticks_msec() >= _owed_msec:
					_changed = true  # (a pass of no steps makes it; a command that came first is drained before it)
			elif retry_at >= 0:
				_wait_for_command(retry_at)
			else:
				_wait_for_tick()
			continue
		var busy := _iterate(k)
		if _core.failure != "":
			continue  # (the top of the loop stops the world)
		_busy_ema = busy if _busy_ema == 0.0 else lerpf(_busy_ema, busy, 0.1)
		_rest(governor.rest_ms(busy))
	_answer_pipettes("shutdown")
	for key: Array in _grids:
		WorkerThreadPool.wait_for_task_completion(_grids[key]["task"])
	_grids.clear()
	_core.release()
	_core = null
	_set_status("alive", false)


## The memory watch's timer (once a loop, a clock compare): the working budget follows the free memory, and while the machine is short the
## arena gives back the classes it uses little after seconds, not a minute.
func _watch_memory() -> void:
	if limits.watch == null:
		return
	limits.watch.waiting = _refusal != ""
	limits.watch.tick(Time.get_ticks_msec(), _core.arena.bytes_now())
	_core.arena.shrink_after_msec = SimArena.SHORT_SHRINK_MSEC if limits.watch.short else SimArena.SHRINK_EVERY_MSEC


## The world could not be made: every command that wants a reply is answered with an error until the thread is stopped.
func _refuse_all(why := "the simulation could not start") -> void:
	while not _stopping():
		for cmd in queue.drain():
			if cmd.reply != null:
				cmd.reply.complete(null, why)
		queue.wait()


## A pipette already waiting for its new dish's grid cannot wait for the result worker after the world has failed. Each grid task is
## finished or already waited for, its reply is completed with the reason, and the list is emptied; the same cleanup is used when the thread stops.
func _answer_pipettes(why: String) -> void:
	for p: Dictionary in _pipettes:
		if p["task"] >= 0:
			WorkerThreadPool.wait_for_task_completion(p["task"])
		if p["reply"] != null:
			p["reply"].complete(null, why)
	_pipettes.clear()


## The core can no longer be trusted (SimCore.failure: a read back the device never finished, or one no state of the world explains): the
## error is recorded in the status, the status is failed, and every command that wants a reply is answered with the reason until the
## thread is stopped. Nothing the failed read back held is used: the iteration that met it hands nothing on. The status is failed before
## a pipette's reply is completed, so the game reports the stopped world rather than mistaking its error for a memory refusal.
func _fail_world() -> void:
	_error(_core.failure)
	_set_status("failed", true)
	_answer_pipettes(_core.failure)
	_refuse_all(_core.failure)


## The refusal is over (or no longer means anything): the next iteration asks for its whole room, and the next snapshot says nothing is refused.
func _forget_refusal() -> void:
	_refusal = ""
	_refused_k = 0
	_retry_msec = -1
	_changed = true


## The steps of the next iteration (0: nothing owed). After a refused iteration (the memory budget: SimCore.run ran nothing) the next asks
## for half its steps; after a refused iteration of one step none is tried until REFUSED_RETRY_MSEC has passed or a command that may
## make room was drained (`_handle`), and that try is of one step: a world that stays over the budget is tried a few times a second, not
## once a loop. A paused world, or one with no dish, waits for nothing: the refusal is forgotten (`_forget_refusal`).
func _plan_steps() -> int:
	if _refusal != "" and (governor.paused or _dishes.is_empty()):
		_forget_refusal()  # (a world that does not want to run waits for nothing: the banner goes, and the first iteration after the pause tries the whole window again)
	var want := governor.owed_steps()
	if want <= 0 or _dishes.is_empty():
		if _dishes.is_empty() and want > 0:
			governor.skip(want)  # (an empty world's clock runs on: a dish added later joins at the world's time)
		return 0
	if _retry_msec >= 0:
		if Time.get_ticks_msec() < _retry_msec:
			return 0
		_retry_msec = -1
		want = 1  # (one step first: the room it needs is the least an iteration can need)
	elif _refused_k > 1:
		want = mini(want, _refused_k / 2)
	var d := governor.delta()
	var cap := mini(want, governor.steps_by_time())
	var room := _room_steps(cap)
	var samples := Governor.steps_for_samples(governor.clock, d, DishHistory.INTERVAL, GpuLayout.STATS_ITER_SAMPLES, room)
	return governor.steps(room, samples)


## The most steps (up to `most`) whose room fits the memory budget: every dish's segment after k steps of births (`SimCore.births_series`,
## never past its dish's cap), and the family events they can make.
func _room_steps(most: int) -> int:
	if _fits(most):
		return most
	var k := 1
	while k < most and _fits(k + 1):
		k += 1
	return k


func _fits(k: int) -> bool:
	var slots := 0
	var bound := 0
	var delta := maxf(_core.step_length(), governor.delta())  # (the step the next iteration takes, which the core has not been told yet when it grows)
	for dish_handle: int in _dishes:
		var cr := (_dishes[dish_handle] as MappedDish).core_row
		var series := SimCore.births_series(_core.count(cr), _core.mass_of(cr), _core.cap_of(cr), k, delta)
		slots += _align(series[k])
		for j in k:
			bound += series[j]
	var events := bound
	if events >= SimCore.EVENT_EXACT_MOST:
		events = mini(events, maxi(SimCore.EVENT_EXACT_MOST, int(4.0 * _births_per_step * k)))
	return _core.arena.fits(maxi(slots, _core.world_word(GpuLayout.WD_SLOTS)), 0, 0, 0, 0, maxi(events, SimCore.EVENT_FLOOR))


static func _align(v: int) -> int:
	return ((v + GpuLayout.BLK_SLOTS - 1) / GpuLayout.BLK_SLOTS) * GpuLayout.BLK_SLOTS


## One iteration of `k` steps. Returns the ms the thread was busy with it.
func _iterate(k: int) -> float:
	var d := governor.delta()
	var t0 := governor.clock
	var began := Time.get_ticks_usec()
	_period_ms = (began - _iterate_usec) / 1000.0 if _iterate_usec > 0 else 0.0
	_iterate_usec = began
	var plan := IterationPlan.new()
	plan.k = k
	plan.delta = d
	plan.pictures = _pictures_for(k)
	var sampled := Governor.sample_steps(t0, k, d, DishHistory.INTERVAL, GpuLayout.STATS_ITER_SAMPLES)
	var flags := PackedByteArray()
	flags.resize(k)
	for j in sampled:
		flags[j] = 1
	plan.history_flags = flags
	var times := PackedFloat64Array()
	for j in k:
		times.append(t0 + (j + 1) * d)
	plan.step_times = times
	plan.questions = _due_questions()
	plan.view = _view_request()
	var bursts := {}
	var before := {}  ## handle -> its world before the window (DishWorld.checkpoint)
	for dish_handle: int in _dishes:
		var dish := _dishes[dish_handle] as MappedDish
		var w := dish.world
		before[dish_handle] = w.checkpoint()
		var ev: Dictionary = w.events(t0, k, d)
		plan.events[dish.core_row] = ev
		if (ev["discs"] as PackedFloat64Array).size() > 0 or (ev["husks"] as PackedFloat64Array).size() > 0:
			bursts[dish_handle] = true
	var start := Time.get_ticks_usec()
	var res: Dictionary = _core.run(k, d, plan)
	if _core.failure != "":
		return 0.0  # (nothing of the failed read back is used: not the governor's figures, the worlds' events, the rows or the pictures)
	var ran: int = res["steps"]
	var run_ms := (Time.get_ticks_usec() - start) / 1000.0
	governor.advanced(ran, d, run_ms)
	if ran == 0:
		for dish_handle: int in before:  # (nothing ran: the window's bursts, releases and arrivals are owed to the next one, as if never asked)
			(_dishes[dish_handle] as MappedDish).world.restore(before[dish_handle])
		bursts.clear()
		var why := "an iteration of %d steps was refused (%s)" % [k, String(res.get("refused", "")) if String(res.get("refused", "")) != "" else "?"]
		if _refusal == "":
			_error(why)  # (once while it lasts: the next iterations ask for the same room and are refused alike)
		_refusal = why
		_refused_k = k
		if k <= 1:
			_retry_msec = Time.get_ticks_msec() + REFUSED_RETRY_MSEC
	else:
		_refusal = ""
		_refused_k = 0
	_iterations += 1
	for dish_handle: int in bursts:
		(_dishes[dish_handle] as MappedDish).world_dirty = true
	var samples: Array = []
	for i in sampled.size():
		samples.append([i + 1, t0 + (sampled[i] + 1) * d])
	var item := _results(ran, d, t0, samples if ran > 0 else [], res, plan)
	var busy := (Time.get_ticks_usec() - start) / 1000.0
	# (sync_ms is the submit and wait in which the card runs the steps, the answers and the pictures, with the field's own submits when a
	# step's diffusion rounds are split, and submit_ms_most the longest of those submits and waits; answer_ms, readback_ms and publish_ms are the host's own time on each, before the list and after the sync)
	_last_timing = SimTiming.new()
	_last_timing.iteration_ms = busy
	_last_timing.steps = ran
	_last_timing.step_ms_ema = governor.step_ms_ema
	_last_timing.stretch = governor.stretch
	_last_timing.step_cost_ms = governor.step_cost_ms
	_last_timing.fixed_ms = governor.fixed_ms
	_last_timing.duty = governor.duty
	_last_timing.sync_ms = float(res.get("gpu_usec", 0)) / 1000.0
	_last_timing.submit_ms_most = float(res.get("submit_usec_most", 0)) / 1000.0
	_last_timing.record_ms = float(res.get("record_usec", 0)) / 1000.0
	_last_timing.publish_ms = item["publish_ms"]
	_last_timing.readback_ms = item["readback_ms"]
	_last_timing.answer_ms = item["answer_ms"]
	_last_timing.rest_ms = governor.rest_ms(busy)
	_last_timing.run_ms = run_ms
	_last_timing.births = _last_events[0]
	_last_timing.deaths = _last_events[1]

	item["timing"] = _timing()
	_hand_on(item)
	_changed = false
	return busy


## The bup pictures an iteration of `k` steps publishes: one a display frame the iterations take (the last one's period, from beginning
## to beginning: the next iteration's pictures arrive about that much later, so the display can show one a frame in between), at least
## one, at most GpuLayout.PICTURES_MOST and `k`; only the last while the interface's frames run long (the governor's duty under 1), as
## each picture shown costs the main device a build of the view, which with many bups takes the frames past the display's.
func _pictures_for(k: int) -> int:
	if k <= 1 or governor.display_ms <= 0.0 or _period_ms <= 0.0 or governor.duty < 1.0:
		return 1
	return clampi(floori(_period_ms / governor.display_ms), 1, mini(k, GpuLayout.PICTURES_MOST))


## A pass of no steps: the queued edits are made, the stats are current, the questions due are answered and the pictures go out, in one
## list, and a snapshot shows what the commands did.
func _quiet_pass() -> void:
	var began := Time.get_ticks_usec()
	var plan := IterationPlan.new()
	plan.delta = governor.delta()
	plan.questions = _due_questions()
	plan.view = _view_request(true)
	var res := _core.run(0, governor.delta(), plan)
	if _core.failure != "":
		return
	var item := _results(0, governor.delta(), governor.clock, [], res, plan)
	_passes += 1
	_pass_ms += (Time.get_ticks_usec() - began) / 1000.0
	item["timing"] = _timing()
	_hand_on(item)
	_changed = false


## An iteration's results handed on: its family events to the lineage worker (which may make this thread wait when it is far behind: see
## LineageWorker.MAX_BYTES), the rest to the result worker, with the ticket the store has the events by.
func _hand_on(item: Dictionary) -> void:
	var births: PackedByteArray = item["births"]
	var deaths: PackedByteArray = item["deaths"]
	item.erase("births")
	item.erase("deaths")
	var steps: int = item["steps"]
	if steps > 0:
		var began: float = item["game_began"]  # (the family tree's times are the game's: WorldClient.begin_game)
		var delta: float = item["delta"]
		lineage.push_events(births, deaths, float(item["t0"]) + delta - began, delta, float(item["sim_time"]) - began)
	item["lineage_ticket"] = lineage.pushed()
	worker.push_iteration(item)


## What the workers need of the state now (bytes and plain values only: they never touch the device), from what the iteration's list
## read back (`res`: SimCore.run's) and what `plan` asked of it: the answers (before the rows, which carry them: a pass answers what was
## asked before it), the rows, the stats, the family events and the pictures.
func _results(steps: int, d: float, t0: float, samples: Array, res: Dictionary, plan: IterationPlan) -> Dictionary:
	var t_answer := Time.get_ticks_usec()
	_take_answers(plan.questions, res.get("answers", {}))
	var answer_ms := (Time.get_ticks_usec() - t_answer + int(res.get("answer_usec", 0))) / 1000.0
	var t_read := Time.get_ticks_usec()
	var rows: Array = []
	var births := 0
	var deaths := 0
	for dish_handle: int in _dishes:
		var dish := _dishes[dish_handle] as MappedDish
		var cr := dish.core_row
		var ds := _core.dstate_row(cr)
		var count := ds.decode_u32(GpuLayout.DS_COUNT * 4)
		if count > 0:
			dish.had_bups = true
		births += ds.decode_u32(GpuLayout.DS_BIRTHS * 4)
		deaths += ds.decode_u32(GpuLayout.DS_DEATHS * 4)
		rows.append({
			"row": dish_handle, "core_row": cr, "number": dish.number, "count": count,
			"clouds": ds.decode_u32(GpuLayout.DS_CLOUD_SLOTS * 4), "husks": ds.decode_u32(GpuLayout.DS_HUSKS * 4),
			"lost": ds.decode_u32(GpuLayout.DS_BIRTHS_LOST * 4), "extinct": dish.had_bups and count == 0,
			"fractions": dish.answers.get("fractions", {}),
			"answers": dish.answers,
		})
	if steps > 0:
		_births_per_step = maxf(float(births) / steps, _births_per_step * 0.9)
	var stats: PackedByteArray = res.get("stats", PackedByteArray())
	var eb: PackedByteArray = res.get("births", PackedByteArray()) if steps > 0 else PackedByteArray()
	var ed: PackedByteArray = res.get("deaths", PackedByteArray()) if steps > 0 else PackedByteArray()
	_last_events = [births if steps > 0 else 0, deaths if steps > 0 else 0]
	var readback_ms := (Time.get_ticks_usec() - t_read + int(res.get("read_usec", 0))) / 1000.0
	var worlds := {}
	for dish_handle: int in _dishes:
		var dish := _dishes[dish_handle] as MappedDish
		var w := dish.world
		if dish.world_dirty or w.plankton_count() != dish.plankton_seen:
			worlds[dish_handle] = _copy_world(w)
			dish.plankton_seen = w.plankton_count()
		dish.world_dirty = false
	var refused := _refused
	_refused = {}
	var t_pub := Time.get_ticks_usec()
	var payloads := _published(plan.view, res.get("published", {}), res.get("husk_list"), t0, d)
	return {
		"steps": steps, "delta": d, "t0": t0, "sim_time": governor.clock, "achieved": _achieved(), "paused": governor.paused,
		"births": eb, "deaths": ed, "rows": rows, "stats": stats, "samples": samples, "worlds": worlds, "refused": refused,
		"payload": _payload, "payloads": payloads, "field_view": _field_view, "thumbs": _thumbs, "husk_view": _husk_view, "readback_ms": readback_ms,
		"publish_ms": (Time.get_ticks_usec() - t_pub + int(res.get("publish_usec", 0))) / 1000.0, "answer_ms": answer_ms, "game_began": _game_began,
	}


## A copy each time: the result worker writes its own figures into the one it is handed.
func _timing() -> SimTiming:
	var t := _last_timing.copy()
	t.owed_s = governor.owed()
	t.dropped_s = governor.dropped
	t.steps_total = governor.steps_total
	t.clock = governor.clock
	t.delta = governor.delta()
	t.iterations = _iterations
	t.passes = _passes
	t.pass_ms = _pass_ms
	t.device = _status.get("device", "")
	t.refused_iteration = _refusal if _refusal != "" else _core.draw_refusal
	t.pool = _core.arena.report()
	t.pool_in_use = _core.in_use()
	t.memory_fraction = _core.arena.memory_fraction()
	t.memory_budget_bytes = limits.memory_budget_bytes
	t.memory_need_fraction = float(_core.need_bytes()) / maxf(float(limits.memory_budget_bytes), 1.0)
	t.machine = limits.watch.report() if limits.watch != null else {}
	t.next_growth_bytes = _core.arena.next_growth_bytes()
	t.overflow = _core.overflow()
	t.syncs_unfinished = _core.unfinished
	return t


## The world time over the real time across about the last SPEED_WINDOW_MSEC of iterations (0 while paused).
func _achieved() -> float:
	var now := Time.get_ticks_msec()
	_speed_marks.append([now, governor.clock])
	while _speed_marks.size() > 2 and now - int(_speed_marks[1][0]) >= SPEED_WINDOW_MSEC:
		_speed_marks.pop_front()
	if governor.paused or _speed_marks.size() < 2:
		return 0.0
	var first: Array = _speed_marks[0]
	var span := (now - int(first[0])) / 1000.0
	return (governor.clock - float(first[1])) / span if span > 0.0 else 0.0


## Sleeps until the real time `until_msec`, a command or the stop, whichever comes first.
func _wait_for_command(until_msec: int) -> void:
	while Time.get_ticks_msec() < until_msec and queue.size() == 0 and not _stopping():
		OS.delay_usec(REST_SLICE_USEC)


## Nothing is owed: waits for the next command (the interface's frame). With one step a frame and iterations that fill much of it the
## thread spins in place of the block, up to two frames: a thread that sleeps between iterations runs the next one's GPU wait slower
## (a one-step sync of about 4.3 ms against about 3.0 ms).
func _wait_for_tick() -> void:
	if not governor.paused and governor.display_ms > 0.0 and governor.frame_steps() > 0 and _busy_ema >= SPIN_SHARE * governor.display_ms:
		var deadline := _tick_usec + 2 * int(governor.display_ms * 1000.0)
		while queue.size() == 0 and Time.get_ticks_usec() < deadline and not _stopping():
			pass
	queue.wait()


func _rest(ms: float) -> void:
	var until := Time.get_ticks_usec() + int(ms * 1000.0)
	while Time.get_ticks_usec() < until and not _stopping():
		OS.delay_usec(mini(REST_SLICE_USEC, maxi(until - Time.get_ticks_usec(), 1)))


# ---- publishing and answers ----------------------------------------------------------------------------------------------------------

func _give_bound() -> void:
	_state.lock()
	var bound := _bound
	_bound = []
	_state.unlock()
	for b: Array in bound:
		_core.texture_bound(b[0], b[1], b[2], b[3])
	var waiting := not _core.retired_textures().is_empty()
	_state.lock()
	_retired_waiting = waiting
	_state.unlock()


## What the next list publishes: the main view's dish's pictures (null when no dish is in view). The textures the main side has told of
## using are given to the core first, so it chooses from the newest.
func _view_request(quiet := false) -> ViewRequest:
	if _view == null or not _dishes.has(_view.dish):
		_current.clear()
		return null
	_give_bound()
	var now := Time.get_ticks_msec()
	var dish := _dishes[_view.dish] as MappedDish
	var v := ViewRequest.new()
	v.row = dish.core_row
	v.camera = _view.camera
	v.pixel_um = _view.pixel_um
	v.steer = _view.steer
	v.haze = _view.haze
	v.steer_alpha = _view.steer_alpha
	v.track = PackedInt64Array(dish.questions.tracked) if dish.questions != null else PackedInt64Array()
	if quiet:
		# Nothing moved: a picture is made again only if what it shows has changed since (the world, the view's wants, an edit waiting), the
		# paced ones no earlier than their pace says.
		v.want_payload = not _is_current("payload", true) or _lacks_places()
		v.want_field_view = _view.want_field_view and not _is_current("field", true) and (now - _field_msec >= FIELD_VIEW_MSEC or _view_dirty or _world_moved("field") or _core.retired_await_publish())
		v.want_thumbnails = _view.want_thumbnails and not _is_current("thumbs", true) and (now - _thumbs_msec >= THUMBS_MSEC or _view_dirty)
		v.want_husks = _view.want_husks and not _is_current("husks", true) and (now - _husk_msec >= HUSK_VIEW_MSEC or _view_dirty)
		return v
	v.want_field_view = _view.want_field_view and (now - _field_msec >= FIELD_VIEW_MSEC or _view_dirty)
	v.want_thumbnails = _view.want_thumbnails and now - _thumbs_msec >= THUMBS_MSEC
	v.want_husks = _view.want_husks and (now - _husk_msec >= HUSK_VIEW_MSEC or _view_dirty)
	return v


## What the view's picture `kind` is made of now: the dish, the world's version (`SimCore.version`) and, for the field's
## pictures, how they are drawn. `pending`: edits are queued, which the next list makes, so the picture it makes is of another version.
func _view_key(kind: String, pending: bool) -> Array:
	var key: Array = [_view.dish, _core.version, pending]
	if kind == "field":
		key.append_array([_view.haze, _view.steer, _view.steer_alpha])
	return key


## Whether the world changed since the picture of `kind` the screen holds was made (not only a queued edit): such a picture is made at
## once, not at its pace, which is for a screen asking again and again about a world that stands still.
func _world_moved(kind: String) -> bool:
	var held: Array = _current.get(kind, [])
	return held.size() > 1 and held[1] != _core.version


func _is_current(kind: String, check_edits: bool) -> bool:
	if kind == "field" and _core.retired_await_publish():
		return false
	return _current.get(kind, []) == _view_key(kind, check_edits and _core.edits_pending())


## Whether the screen holds a bup (selected, or pointed out) that the newest bup picture did not look up the place of: its ring is drawn from
## the picture's place and length, so a picture is made that has it.
func _lacks_places() -> bool:
	var dish: MappedDish = _dishes.get(_view.dish)
	if dish == null or dish.questions == null:
		return false
	for id: Variant in dish.questions.pinned:
		if not _picture_tracked.has(int(id)):
			return true
	return false


## The view the screen asks for, taken. Returns whether a pass is owed for it: what the pictures are made of changed (the dish, what is
## wanted, how the field's pictures are drawn), or the screen let go of what it held (`ViewRequest.fresh`).
func _take_view(v: ViewRequest) -> bool:
	var old := _view
	_view = v
	if old == null or old.dish != v.dish or v.fresh:
		_current.clear()
		_view_dirty = true
		return true
	for pair: Array in [["field", old.want_field_view, v.want_field_view], ["husks", old.want_husks, v.want_husks], ["thumbs", old.want_thumbnails, v.want_thumbnails]]:
		if bool(pair[2]) and not bool(pair[1]):  # (newly wanted: what the screen holds of it is from before)
			_current.erase(pair[0])
	var drawn := old.want_field_view != v.want_field_view or old.want_husks != v.want_husks or old.want_thumbnails != v.want_thumbnails \
		or old.steer != v.steer or old.haze != v.haze or old.steer_alpha != v.steer_alpha
	if drawn:
		_view_dirty = true
	return drawn


## After the list: what it published of `v` (`out`: SimCore.run's "published") as the snapshot's pictures, and the husks' list the list
## read when `v` asked for it (`husks`: SimCore.run's "husk_list"; null when not read or not complete). Returns the bup pictures
## published, oldest first (those made within the steps, each at the time of its step from the window's start `t0` in steps of `d`,
## then the last).
func _published(v: ViewRequest, out: Dictionary, husks: Variant, t0: float, d: float) -> Array:
	var payloads: Array = []
	if v == null or _view == null or not _dishes.has(_view.dish):
		_view_dirty = false
		_owed_msec = -1
		return payloads
	var now := Time.get_ticks_msec()
	if not cpu_handover:
		_take_handles()
	var handed := _core.handed
	if v.want_husks:
		_husk_msec = now
		if husks != null:
			var read := HuskView.new()
			read.dish = _view.dish
			read.version = _husk_view.version + 1
			read.transforms = husks
			_husk_view = read
	var generation := int((_handles.get("payload", {}) as Dictionary).get("generation", 0))
	for shot: Dictionary in out.get("shots", []):
		var q := PayloadInfo.new()
		q.texture_index = shot["payload"]
		q.count = shot["count"]
		q.sim_time = t0 + int(shot["step"]) * d
		q.dish = _view.dish
		q.generation = generation
		if cpu_handover:
			q.bytes = shot["bytes"]
			q.prev_bytes = shot["prev"]
		q.seq = shot["seq"]
		q.places = _places(shot.get("tracked", {}))
		q.places_before = _places_before(shot.get("tracked", {}))
		payloads.append(q)
		_payload = q
	if out.has("payload"):
		var p := PayloadInfo.new()
		p.texture_index = out["payload"]
		p.count = _core.count(v.row)
		p.sim_time = governor.clock
		p.dish = _view.dish
		p.generation = generation
		if cpu_handover:
			p.bytes = handed["payload"]
			p.prev_bytes = handed["prev"]
		p.seq = _core.publish_seq
		p.places = _places(out.get("tracked", {}))
		p.places_before = _places_before(out.get("tracked", {}))
		_payload = p
		payloads.append(p)
	if out.has("haze") or out.has("steer"):
		_field_msec = now
		_field_version += 1
		var f := FieldViewInfo.new()  # (a new one: the snapshots hand the last one out to the main thread)
		f.dish = _view.dish
		var s := _core.spec_of(v.row)
		f.n = DishGrid.squares_across(s.radius, s.nutrient_resolution)
		var same := _field_view != null and _field_view.dish == _view.dish and _field_view.n == f.n  # (a kind not written this time keeps its last picture, of the same dish and grid)
		f.texture_index = out.get("haze", _field_view.texture_index if same else -1)
		f.seq = _core.publish_seq if out.has("haze") else (_field_view.seq if same else 0)
		f.steer_index = out.get("steer", _field_view.steer_index if same else -1)
		f.steer_seq = _core.publish_seq if out.has("steer") else (_field_view.steer_seq if same else 0)
		f.version = _field_version
		if cpu_handover:  # (a kind not written this time keeps its last picture, which the main side has: its publish number is the old one)
			f.haze_bytes = handed["haze"] if out.has("haze") else (_field_view.haze_bytes if same else PackedByteArray())
			f.steer_bytes = handed["steer"] if out.has("steer") else (_field_view.steer_bytes if same else PackedByteArray())
		_field_view = f
	if out.has("thumbs"):
		_thumbs_msec = now
		var t := ThumbsInfo.new()  # (a new one: the snapshots hand the last one out to the main thread)
		t.texture_index = out["thumbs"]
		t.seq = _core.publish_seq
		t.version = (_thumbs.version if _thumbs != null else 0) + 1
		t.tiles = _core_rows()
		if cpu_handover:
			t.bytes = handed["thumbs"]
			t.tile_rows = int(handed["thumb_rows"])
		_thumbs = t
	if out.has("payload"):
		_current["payload"] = _view_key("payload", false)
		_picture_tracked = v.track
	if out.has("haze") or out.has("steer"):
		_current["field"] = _view_key("field", false)
	if out.has("thumbs"):
		_current["thumbs"] = _view_key("thumbs", false)
	if v.want_husks and husks != null:  # (a list that came back incomplete is read again, made for the count it found)
		_current["husks"] = _view_key("husks", false)
	_view_dirty = false
	_owed_msec = -1
	for owed: Array in [["field", _view.want_field_view, _field_msec, FIELD_VIEW_MSEC], ["husks", _view.want_husks, _husk_msec, HUSK_VIEW_MSEC], ["thumbs", _view.want_thumbnails, _thumbs_msec, THUMBS_MSEC]]:
		if bool(owed[1]) and not _is_current(owed[0], false):
			var due := int(owed[2]) + int(owed[3])
			_owed_msec = due if _owed_msec < 0 else mini(_owed_msec, due)
	return payloads


## Where the bups the main view's dish asks after (its selected and hovered: DishQuestions.tracked) are in the payload just published
## (`found`: SimCore.publish's "tracked", looked up in the publish's own list): id -> Vector3(x, y, drawn length in µm), dish-local. The
## camera's follow and the rings take a bup's place from the payload they draw (between pictures, part of the way from its place before:
## `_places_before`), so neither lags the drawing.
func _places(found: Dictionary) -> Dictionary:
	var out := {}
	for id: int in found:
		var r: PackedByteArray = found[id]
		out[id] = Vector3(r.decode_float(GpuLayout.R_X * 4), r.decode_float(GpuLayout.R_Y * 4), r.decode_float(GpuLayout.R_MASS * 4) * _mass_um)
	return out


## Where the same bups were in the picture before (`found`'s answers carry it in R_PX and R_PY: `pool_track_picture`): id -> Vector2,
## dish-local; a bup in no picture before has its place in this one.
func _places_before(found: Dictionary) -> Dictionary:
	var out := {}
	for id: int in found:
		var r: PackedByteArray = found[id]
		out[id] = Vector2(r.decode_float(GpuLayout.R_PX * 4), r.decode_float(GpuLayout.R_PY * 4))
	return out


## The native handles of every shared texture the core has made, taken again when a kind was made anew.
func _take_handles() -> void:
	for kind: String in TEXTURE_KINDS:
		var rids: Array = _core.textures(kind)
		if rids.is_empty() or rids == _texture_rids.get(kind, []):
			continue
		_texture_rids[kind] = rids.duplicate()
		_texture_generation += 1
		var fmt := _core.rd.texture_get_format(rids[0])
		var handles: Array = []
		for rid: RID in rids:
			handles.append(_core.rd.get_driver_resource(RenderingDevice.DRIVER_RESOURCE_TEXTURE, rid, 0))
		_state.lock()
		_handles[kind] = {"generation": _texture_generation, "handles": handles, "width": fmt.width, "height": fmt.height, "format": fmt.format}
		_state.unlock()


## The questions asked (WorldClient.ask) that are due, at most every ANSWER_MSEC a dish, for the next list (SimCore.answer's form, keyed
## by handle). A dish never asked about has no answers; one asked nothing (all five empty) is still answered at its interval.
func _due_questions() -> Array:
	var now := Time.get_ticks_msec()
	var out: Array = []
	for dish_handle: int in _dishes:
		var dish := _dishes[dish_handle] as MappedDish
		var q := dish.questions
		if q == null:  # (always due: an ask restarts the dish's wait)
			if not dish.answers.is_empty():
				dish.answers = {}
			continue
		if now - dish.answered_msec < ANSWER_MSEC:
			continue
		var probes := PackedFloat32Array()
		for p: Variant in q.probes:
			probes.append_array(PackedFloat32Array(p))
		var places := PackedFloat32Array()
		for h: Variant in q.husks.slice(0, GpuLayout.HUSK_QUERIES):
			places.append_array(PackedFloat32Array(h))
		out.append({"key": dish_handle, "row": dish.core_row, "asked_msec": now, "fractions": q.fractions,
			"tracked": PackedInt64Array(q.tracked), "probes": probes, "husks": places})
	return out


## The answers the list gave (`answers`: SimCore.run's, by handle) to the questions it was asked: a dish not answered (no set of the
## question buffers was left for it) asks again in the next list.
func _take_answers(questions: Array, answers: Dictionary) -> void:
	for q: Dictionary in questions:
		var dish_handle: int = q["key"]
		var dish: MappedDish = _dishes.get(dish_handle)
		if answers.has(dish_handle) and dish != null:
			dish.answers = answers[dish_handle]
			dish.answered_msec = q["asked_msec"]


static func _copy_world(w: DishWorld) -> DishWorldCopy:
	var c := w.copy()
	var out := DishWorldCopy.new()
	out.version = Time.get_ticks_usec()
	out.time = c["time"]
	out.plankton = c["plankton"]
	var sources: Array = []
	var ss: Dictionary = c["sources"]
	for id: int in ss:
		sources.append({"id": id, "pos": ss[id]["pos"], "rate": ss[id]["rate"], "emitted": ss[id]["emitted"]})
	out.sources = sources
	return out


# ---- commands ------------------------------------------------------------------------------------------------------------------------

func _handle(cmd: SimCommand) -> void:
	if cmd is SimCommand.SetTime:
		var c := cmd as SimCommand.SetTime
		_tick_usec = Time.get_ticks_usec()
		governor.frame(c.real_dt * 1000.0, c.display_ms)
		governor.set_time(c.speed, c.paused, c.real_dt)
		if governor.paused:
			_speed_marks.clear()
		return
	elif cmd is SimCommand.AddDish:
		var c := cmd as SimCommand.AddDish
		_add_dish(c.dish, c.spec)
	elif cmd is SimCommand.RemoveDish:
		var c := cmd as SimCommand.RemoveDish
		_remove_dish(c.dish)
	elif cmd is SimCommand.Freeze:
		var c := cmd as SimCommand.Freeze
		_freeze(c.dish, c.reply)
	elif cmd is SimCommand.Thaw:
		var c := cmd as SimCommand.Thaw
		_thaw(c.dish, c.blob)
	elif cmd is SimCommand.Pipette:
		var c := cmd as SimCommand.Pipette
		_pipette(c.dish, c.centre, c.radius, c.new_dish, c.reply)
	elif cmd is SimCommand.Resize:
		var c := cmd as SimCommand.Resize
		_resize(c.dish, c.radius, c.resolution, c.reply)
	elif cmd is SimCommand.SetParams:
		var c := cmd as SimCommand.SetParams
		_set_params(c.dish, c.spec)
	elif cmd is SimCommand.EditWorld:
		var c := cmd as SimCommand.EditWorld
		_edit(c.dish, c.edit)
	elif cmd is SimCommand.SetView:
		var c := cmd as SimCommand.SetView
		if not _take_view(c.view):
			return  # (a camera that only moved: nothing to publish, no pass owed)
	elif cmd is SimCommand.Ask:
		var c := cmd as SimCommand.Ask
		# (a handle with no dish is asked only by a dish whose add or thaw was refused, before the refusal reached it: its questions are
		# dropped)
		var asked: MappedDish = _dishes.get(c.dish)
		if asked != null:
			asked.questions = c.questions
			asked.answered_msec = MappedDish.NEVER_MSEC
	elif cmd is SimCommand.SaveAll:
		_save_all(cmd.reply)
	elif cmd is SimCommand.WorldSeed:
		var c := cmd as SimCommand.WorldSeed
		_core.world_seed = c.seed_value
	elif cmd is SimCommand.BeginGame:
		var c := cmd as SimCommand.BeginGame
		_core.begin_game(c.first_number)
		_game_began = c.game_began
	elif cmd is SimCommand.DiscardFrozen:
		var c := cmd as SimCommand.DiscardFrozen
		var number := c.number
		lineage.push_op(func(st: Object) -> void:
			if st != null:
				st.discard_frozen(number))
		return  # (it changes nothing the snapshot shows: none is owed)
	elif cmd is SimCommand.Probe:
		var c := cmd as SimCommand.Probe
		if c.reply != null:
			var probed: MappedDish = _dishes.get(c.dish)
			c.reply.complete(_core.probe(probed.core_row, c.points) if probed != null else PackedFloat32Array())
		return  # (it changes nothing: no snapshot is owed)
	elif cmd is SimCommand.IdsAt:
		var c := cmd as SimCommand.IdsAt
		if c.reply != null:
			c.reply.complete(_core.ids_at(c.seq, c.indices) if _core.cpu_handover else PackedInt64Array())
		return  # (it changes nothing: no snapshot is owed)
	elif cmd is SimCommand.Inspect:
		var c := cmd as SimCommand.Inspect
		var value: Variant = c.call.call(_core, _core_rows())
		if c.reply != null:
			c.reply.complete(value)
	else:
		_unsupported(cmd)
	if cmd.may_make_room() and _retry_msec > 0:
		_retry_msec = 0  # (a refused world is tried again at once: this may have made room)
	_changed = true


func _unsupported(cmd: SimCommand) -> void:
	var why := "%s: not a command the simulation thread knows" % SimCommand.name_of(cmd)
	_error(why)
	if cmd.reply != null:
		cmd.reply.complete(null, why)


func _add_dish(dish_handle: int, spec: DishSpec) -> void:
	var cr := _core.add_dish(spec)
	if cr < 0:
		_refuse_dish(dish_handle, _core.errors[-1] if not _core.errors.is_empty() else "no free row")
		return
	var dish := _map(dish_handle, cr)
	dish.world = _new_world(_core.spec_of(cr), spec.world)
	dish.had_bups = spec.founders.size() > 0
	if spec.founders.size() > 0:
		var births := SimCore.founder_births(spec.founders, spec.number)
		var now := governor.clock - _game_began
		var founders := spec.founders  # (the core gave them the world's ids)
		var names := spec.founder_names
		lineage.push_op(func(st: Object) -> void:
			if st != null:
				st.apply_events(births, PackedByteArray(), now, 0.0)
				for i in mini(names.size(), founders.size() / GpuLayout.RECORD_BYTES):
					if names[i] != "":
						st.set_custom_name(GpuLayout.id_of(founders, i), BupNames.clean(names[i])))


## The dish asked for under `dish_handle` is refused: the next snapshot says so.
func _refuse_dish(dish_handle: int, why: String) -> void:
	_refused[dish_handle] = why


## Maps the handle `dish_handle` to core row `cr`: its MappedDish (made if none is there) is given its core row and number, and its
## world is to go out with the next snapshot. Returns it.
func _map(dish_handle: int, cr: int) -> MappedDish:
	var dish: MappedDish = _dishes.get(dish_handle)
	if dish == null:
		dish = MappedDish.new()
		_dishes[dish_handle] = dish
	dish.core_row = cr
	dish.number = _core.spec_of(cr).number
	dish.world_dirty = true
	return dish


func _unmap(dish_handle: int) -> void:
	_dishes.erase(dish_handle)


## The mapped dishes' core rows by handle, in the order they were mapped.
func _core_rows() -> Dictionary:
	var out := {}
	for dish_handle: int in _dishes:
		out[dish_handle] = (_dishes[dish_handle] as MappedDish).core_row
	return out


## A dish's world at the world's time: its medium (the grid's square), its bloom, and what its spec starts it with ({sources: [{pos, rate}],
## plankton: [Vector2]}).
func _new_world(s: DishSpec, start: Dictionary) -> DishWorld:
	var w := DishWorld.new(s.radius, s.seed)
	w.time = governor.clock
	w.configure(s)
	for src: Dictionary in start.get("sources", []):
		w.apply({"op": "add_source", "pos": src["pos"], "rate": src["rate"]})
	for p: Vector2 in start.get("plankton", []):
		w.apply({"op": "add_plankton", "pos": p})
	return w


## The game's time in whole minutes (the family tree's).
func _minutes() -> int:
	return int((governor.clock - _game_began) / 60.0)


func _remove_dish(dish_handle: int) -> void:
	var dish: MappedDish = _dishes.get(dish_handle)
	if dish == null:
		return
	var number := dish.number
	var live := _core.remove_dish(dish.core_row)
	_unmap(dish_handle)
	var minutes := _minutes()
	lineage.push_op(func(st: Object) -> void:
		if st != null:
			st.release_dish(number, live, minutes))


## Freeze: the dish is read whole and leaves the world; then, after the events before it, the lineage worker exports its lineage into the
## blob and completes the reply with the blob, and only then releases the dish from the store (the blob is complete once exported, and the
## release of a big dish takes about as long as its export). The other dishes and the snapshots go on meanwhile.
func _freeze(dish_handle: int, reply: SimReply) -> void:
	var dish: MappedDish = _dishes.get(dish_handle)
	if dish == null:
		if reply != null:
			reply.complete(null, "no such dish")
		return
	var number := dish.number
	var cr := dish.core_row
	var blob := _core.gather(cr)
	if _core.failure != "":
		if reply != null:
			reply.complete(null, _core.failure)
		return
	var live := _core.remove_dish(cr)
	blob.world = dish.world.save()
	_unmap(dish_handle)
	var minutes := _minutes()
	lineage.push_op(func(st: Object) -> void:
		if st != null:
			var ex: Dictionary = st.export_dish(number, live)
			blob.host["lineage"] = ex["bytes"]
			blob.host["lineage_ids"] = ex["ids"]
			if reply != null:
				reply.complete(blob)
			st.release_dish(number, live, minutes, ex["ids"])
		elif reply != null:
			reply.complete(blob))


## Thaw or load: the dish comes back at the world's time, and the lineage worker merges its lineage into the store (an idempotent merge).
## The dish runs and shows at once; its records reach the store when the lineage worker gets to them.
func _thaw(dish_handle: int, blob: DishBlob) -> void:
	var cr := _core.load_dish(blob)
	if cr < 0:
		_refuse_dish(dish_handle, _core.errors[-1] if not _core.errors.is_empty() else "no free row")
		return
	var dish := _map(dish_handle, cr)
	var w: DishWorld
	if blob.world.is_empty():
		w = _new_world(_core.spec_of(cr), {})
	else:
		w = DishWorld.new()
		w.load_blob(blob.world, governor.clock, _core.spec_of(cr))
	dish.world = w
	var live := _core.live_ids(cr)
	dish.had_bups = live.size() > 0
	var number := dish.number
	var data: PackedByteArray = blob.host.get("lineage", PackedByteArray())
	var watched := PackedInt64Array(blob.host.get("watched", []))
	lineage.push_op(func(st: Object) -> void:
		if st != null and data.size() > 0:
			st.import_bytes(data, watched, live, number))


## The pipette's retarget into a new dish like the source, under the handle `dest`. The new dish's grid (its landscape takes a while
## in script: 135 ms for 100 grid squares across) is the one made ahead for the main view's dish when it is that one (`_make_grid_ahead`), or else
## made on the worker pool now while the dishes run on; the retarget is the first thing done once it is ready, between iterations. The reply
## (a PipetteResult) comes from the result worker, before the snapshot of the next iteration; the store gives
## the moved bups their new home when the lineage worker gets to it, which `lineage` (its ticket: WorldClient.lineage_has, `moved`) tells. A command
## about the source drained before then (a freeze, a trash) is done first.
func _pipette(dish_handle: int, centre: Vector2, radius: float, dest: int, reply: SimReply) -> void:
	var dish: MappedDish = _dishes.get(dish_handle)
	if dish == null:
		_refuse_dish(dest, "no such dish")
		if reply != null:
			reply.complete(null, "no such dish")
		return
	var spec := _core.receiver_spec(dish.core_row)
	var key := _grid_key(spec)
	var ahead: Dictionary = _grids.get(key, {})
	_grids.erase(key)
	if ahead.is_empty():
		ahead = _grid_task(spec)
	_pipettes.append({"dish_handle": dish_handle, "centre": centre, "radius": radius, "dest": dest, "reply": reply, "spec": spec, "made": ahead["made"], "task": ahead["task"]})


static func _grid_key(s: DishSpec) -> Array:
	return [s.radius, s.nutrient_resolution, s.patchiness, s.patch_seed]


## {task, made}: `spec`'s grid being made on the worker pool (made["grid"] once the task is done).
func _grid_task(spec: DishSpec) -> Dictionary:
	var made := {}
	var task := WorkerThreadPool.add_task(func() -> void:
		made["grid"] = DishGrid.make(spec.radius, spec.nutrient_resolution, spec.patchiness, spec.patch_seed)
		queue.wake())
	return {"task": task, "made": made}


## Makes ahead, on the worker pool, the grid a pipette from the main view's dish would give its new dish now (SimCore.receiver_spec's
## size, settings and next number), so the pipette's retarget need not wait for it. One is made at a time; a grid no longer the one a
## pipette would take (another dish took the number, the dish was resized, another dish came into view) is dropped once made.
func _make_grid_ahead() -> void:
	var busy := false
	for key: Array in _grids.keys():
		if WorkerThreadPool.is_task_completed(_grids[key]["task"]):
			continue
		busy = true
	if busy or _view == null or not _dishes.has(_view.dish):
		return
	var spec := _core.receiver_spec((_dishes[_view.dish] as MappedDish).core_row, false)
	var key := _grid_key(spec)
	for old: Array in _grids.keys():
		if old != key:
			WorkerThreadPool.wait_for_task_completion(_grids[old]["task"])
			_grids.erase(old)
	if not _grids.has(key):
		_grids[key] = _grid_task(spec)


## The pipettes whose new dish's grid is ready, done now in the order they were asked.
func _finish_pipettes() -> void:
	while not _pipettes.is_empty() and _core.failure == "" and WorkerThreadPool.is_task_completed(_pipettes[0]["task"]):
		var p: Dictionary = _pipettes[0]
		WorkerThreadPool.wait_for_task_completion(p["task"])
		_retarget(p["dish_handle"], p["centre"], p["radius"], p["dest"], p["reply"], p["spec"], p["made"]["grid"])
		if _core.failure != "":
			_pipettes[0]["task"] = -1  # (the task was waited for above; _fail_world answers the entry without waiting again)
			break
		_pipettes.pop_front()
		_changed = true


func _retarget(dish_handle: int, centre: Vector2, radius: float, dest: int, reply: SimReply, spec: DishSpec, grid: DishGrid) -> void:
	var source: MappedDish = _dishes.get(dish_handle)
	if source == null:  # (it left the world while the grid was made)
		_refuse_dish(dest, "no such dish")
		if reply != null:
			reply.complete(null, "no such dish")
		return
	var t0 := Time.get_ticks_usec()
	var res := _core.pipette(source.core_row, centre, radius, spec, grid)
	var pass_ms := (Time.get_ticks_usec() - t0) / 1000.0
	if _core.failure != "":
		return  # (_finish_pipettes leaves the entry for _fail_world to answer)
	if res.is_empty():
		_refuse_dish(dest, _core.errors[-1] if not _core.errors.is_empty() else "the pipette was refused")
		if reply != null:
			reply.complete(null, _refused[dest])
		return
	var nr: int = res["new_row"]
	var made := _map(dest, nr)
	var made_spec := _core.spec_of(nr)
	made.world = _new_world(made_spec, {})
	var moved: int = res["moved"]
	made.had_bups = moved > 0
	var ids: PackedInt64Array = res["ids"]
	var number := made_spec.number
	var ticket := lineage.push_op(func(st: Object) -> void:
		if st != null and ids.size() > 0:
			st.retarget_ids(ids, number))
	var result := PipetteResult.new()
	result.dish = dest
	result.number = number
	result.moved = moved
	result.left = res["left"]
	result.ids = ids
	result.lineage = ticket
	result.pass_ms = pass_ms
	worker.push_op(func() -> void:
		if reply != null:
			reply.complete(result))


## A running dish's settings (`sent`, a DishSpec): the core's spec takes its live settings (SimCore.set_params), and the dish's world its bloom.
func _set_params(dish_handle: int, sent: DishSpec) -> void:
	var dish: MappedDish = _dishes.get(dish_handle)
	if dish == null:
		return
	_core.set_params(dish.core_row, sent)
	dish.world.set_bloom(_core.spec_of(dish.core_row).bloom_density)


## A running dish's new size (and, with `resolution` > 0, its grid's most grid squares across): SimCore.resize, its world's size and medium, and
## when smaller its sources and plankton past the new edge gone; the bups the edge passed died, so their deaths go to the family tree in
## event order. The reply: how many were removed, or an error when the budget refused it (the dish is then as it was); it comes from the result
## worker, in order with the snapshots, without waiting for the family tree.
func _resize(dish_handle: int, radius: float, resolution: int, reply: SimReply) -> void:
	var dish: MappedDish = _dishes.get(dish_handle)
	if dish == null:
		if reply != null:
			reply.complete(null, "no such dish")
		return
	var res := _core.resize(dish.core_row, radius, resolution)
	if res.is_empty():
		if _core.failure != "":
			if reply != null:
				reply.complete(null, _core.failure)
			return
		var err := _core.errors[-1] if not _core.errors.is_empty() else "the resize was refused"
		_error(err)
		if reply != null:
			reply.complete(null, err)
		return
	var s := _core.spec_of(dish.core_row)
	var w := dish.world
	if radius < w.radius:
		var c := w.copy()
		var sources: Dictionary = c["sources"]
		for id: int in sources:
			if (sources[id]["pos"] as Vector2).length() > radius:
				w.apply({"op": "remove_source", "id": id})
		for p: Dictionary in c["plankton"]:
			if (p["pos"] as Vector2).length() > radius:
				w.apply({"op": "remove_plankton", "pos": p["pos"], "radius": 0.0})
	w.radius = radius
	w.set_medium(s.diffusion(), 2.0 * radius / DishGrid.squares_across(radius, s.nutrient_resolution), Medium.CLOUD_HANDOVER, Medium.NUTRIENT_ENERGY)
	dish.world_dirty = true
	var deaths: PackedByteArray = res["deaths"]
	var now := governor.clock - _game_began
	lineage.push_op(func(st: Object) -> void:
		if st != null and deaths.size() > 0:
			st.apply_events(PackedByteArray(), deaths, now, 0.0))
	var removed: int = res["removed"]
	worker.push_op(func() -> void:
		if reply != null:
			reply.complete(removed))


func _edit(dish_handle: int, e: WorldEdit) -> void:
	var dish: MappedDish = _dishes.get(dish_handle)
	if dish == null:
		return
	if e.is_field_edit():
		_core.queue_edit(dish.core_row, e)
	else:
		dish.world.apply(e.as_world_op())
		dish.world_dirty = true


## Every running dish read whole (and kept running), its lineage exported (no claims: the dish runs on) by the lineage worker after the
## events before it, the blobs in the order of their handles; the reply comes once the last export is done.
func _save_all(reply: SimReply) -> void:
	var blobs: Array = []
	var handles: Array = _dishes.keys()
	handles.sort()
	for dish_handle: int in handles:
		var dish := _dishes[dish_handle] as MappedDish
		var blob := _core.gather(dish.core_row)
		if _core.failure != "":  # (what was read back is not the dish: nothing is saved over a good save)
			if reply != null:
				reply.complete(null, _core.failure)
			return
		blob.world = dish.world.save()
		var live := _core.live_ids(dish.core_row)
		var number := dish.number
		blobs.append(blob)
		lineage.push_op(func(st: Object) -> void:
			if st != null:
				var ex: Dictionary = st.export_dish(number, live)
				blob.host["lineage"] = ex["bytes"]
				blob.host["lineage_ids"] = ex["ids"])
	lineage.push_op(func(_st: Object) -> void:
		if reply != null:
			reply.complete(blobs))

