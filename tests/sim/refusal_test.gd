extends SceneTree
## What the simulation thread does after it refuses an iteration for want of room (the memory budget), and a dish it refuses as it is added.
## Windowed only.
##
## Expected values [derived from SimThread: an iteration SimCore refuses runs no step and the world is tried again, half the steps and then one
## step every REFUSED_RETRY_MSEC or at once after a command that may make room (`_plan_steps`, `SimCommand.may_make_room`); the snapshot says
## `refused_iteration` while the world is refused and a world that does not want to run (paused, or with no dish) waits for nothing]:
##  - 8,000 founders in a 3,000 um dish with the budget at the bytes the pool holds: the iterations are refused (clock at 0, the snapshot says
##    so, one error). With the budget raised again, and no command but the frames' set_time (the memory watch raises it on a timer in the
##    game), the clock runs again within 1.5 s at x600 (a 20 s step: some 300 s of the world's time each 0.5 s) and the snapshot says nothing.
##  - The sim thread tells a memory watch the world is waiting for room while the iterations are refused (`MemoryWatch.waiting`), and not after.
##  - Pausing a refused world: within 0.5 s the snapshot says nothing (a paused world waits for nothing); resuming it, still over the budget, is
##    refused again within 0.5 s.
##  - Two dishes of 8,000 founders in 3,000 um dishes with the budget at the bytes the pool holds: the iterations are refused. A trash of one
##    (and, in a second world, a freeze of one) is then the only thing that happens, and the clock runs again, 100 s of the world's time
##    within 1.5 s at x600, with no change of the budget [derived: the dish that stays asks what one dish asked in the first of these,
##    which the pool held with room to spare; the leaver's record, cloud and husk slots are in the world's counts until a compaction and
##    no step runs while the iterations are refused, so a refusal closes them with no step (`SimCore._close_gaps`) and asks again]. The dish
##    that stayed may outgrow the budget as it grows, so the world is not asked to stay unrefused. A frozen dish is thawed into the room its
##    freeze left (the budget at the bytes held): the dish is added, not refused.
##  - A dish refused as it is added (its limit alone is past the budget), removed and followed by another before the snapshot: the snapshot's
##    `refused` names the first and not the second, and the second dish runs.
##  - Dishes of 400 um (and of 1500 um) added one at a time under a budget the pool passes only by growing a capacity: no accepted add
##    leaves the pool over the budget, a capacity does grow, and one add is refused.
##  - An add and a resize that need both squares and bins, each at the exact-fit budget: the square capacity stays at the aligned top (not
##    grown by GROW before reserving bins) and the held bytes stay within the budget plus the arena's per-buffer rounding slack.
##  - A blob whose limit does not fit the budget loads into an empty world and steps, and beside another dish it is refused [derived: a
##    limit raised while the dish ran asked for no room (`set_params`), so the dish must be able to come back; `load_dish` into an empty
##    world asks for the bups only].
##  - A resize the budget refuses through the thread (a growth; a shrink is never refused, its block being the freed one): the reply carries
##    the error, the dish shows with its bups and not extinct in the next snapshots, and a dish added after has a row of its own.

const GIB := 1024 * 1024 * 1024


func _init() -> void:
	if not SimHarness.begin(self, "refusal_test", "the pooled core (SimCore)"):
		return
	_resumes_by_itself()
	_watch_told()
	_paused()
	_leaver_makes_room(false)
	_leaver_makes_room(true)
	_thaw_into_the_gap()
	_stale_refusal()
	_adds_never_pass_the_budget(400.0, 43941888)
	_adds_never_pass_the_budget(1500.0, 49348608)
	_both_growths_never_pass_the_budget()
	_alone_loads()
	_refused_resize_keeps_the_dish()
	TestUtil.finish(self, "OK refusal_test")


static func _spec(number: int, s: Scenario) -> DishSpec:
	var spec := DishSpec.new()
	spec.number = number
	spec.radius = s.radius
	spec.nutrient_resolution = s.nutrient_resolution
	spec.bup_limit = s.bup_limit
	spec.seed = s.seed_value
	s.switches_to(spec)
	spec.nutrient_density = s.nutrient_density
	spec.feed_density = s.feed_density
	spec.founders = s.founder_records(number)
	return spec


static func _wait(reply: SimReply) -> void:
	var until := Time.get_ticks_msec() + 20000
	while not reply.is_done() and Time.get_ticks_msec() < until:
		OS.delay_msec(5)


## Frames of x600 for about `msec` ms.
static func _frames(thread: SimThread, msec: int, paused := false) -> void:
	var until := Time.get_ticks_msec() + msec
	while Time.get_ticks_msec() < until:
		thread.submit(SimCommand.SetTime.new(600.0, paused, 1.0 / 60.0))
		OS.delay_msec(16)


static func _start(limits: PoolLimits) -> SimThread:
	var thread := SimThread.new(limits, null)
	thread.start()
	var until := Time.get_ticks_msec() + 20000
	while not thread.status()["ready"] and Time.get_ticks_msec() < until:
		OS.delay_msec(10)
	return thread


static func _held(thread: SimThread) -> int:
	var r := SimReply.new()
	thread.submit(SimCommand.Inspect.new(func(core: SimCore, _rows: Dictionary) -> int:
		return core.arena.bytes_now(), r))
	_wait(r)
	return int(r.value())


static func _snap(thread: SimThread) -> Snapshot:
	return thread.worker.latest()


static func _refused(thread: SimThread) -> bool:
	return _snap(thread).timing.refused_iteration != ""


## Frames until `test` holds of the newest snapshot or `msec` has passed.
static func _until(thread: SimThread, msec: int, test: Callable, paused := false) -> bool:
	var until := Time.get_ticks_msec() + msec
	while Time.get_ticks_msec() < until:
		_frames(thread, 100, paused)
		if bool(test.call(_snap(thread))):
			return true
	return false


func _resumes_by_itself() -> void:
	var limits := PoolLimits.new()
	var thread := _start(limits)
	var s := Scenario.small(8000, 3000.0).seed(51)
	s.bup_limit = 1000000
	thread.submit(SimCommand.AddDish.new(0, _spec(1, s)))
	var held := _held(thread)
	limits.memory_budget_bytes = held
	TestUtil.show(_until(thread, 3000, func(sn: Snapshot) -> bool: return sn.timing.refused_iteration != ""), "the iterations are refused with the budget at what the pool holds")
	var clock := _snap(thread).sim_time
	_frames(thread, 600)
	TestUtil.show(_refused(thread) and _snap(thread).sim_time == clock, "...and the world stands still while they are (clock %.1f, was %.1f)" % [_snap(thread).sim_time, clock])
	limits.memory_budget_bytes = 6 * GIB  # (what the memory watch does when the machine has room again: no command)
	var ran := _until(thread, 1500, func(sn: Snapshot) -> bool: return sn.timing.refused_iteration == "" and sn.sim_time > clock + 300.0)
	TestUtil.show(ran, "with room again the world runs by itself (clock %.1f, was %.1f; refused '%s')" % [_snap(thread).sim_time, clock, _snap(thread).timing.refused_iteration])
	thread.stop()


func _watch_told() -> void:
	var limits := PoolLimits.new()
	var thread := _start(limits)
	var watch := MemoryWatch.new(limits, func() -> Variant: return null)  # (it reads nothing: the test moves the budget itself)
	limits.watch = watch
	var s := Scenario.small(8000, 3000.0).seed(52)
	s.bup_limit = 1000000
	thread.submit(SimCommand.AddDish.new(0, _spec(1, s)))
	var held := _held(thread)
	TestUtil.show(not watch.waiting, "the memory watch is not told to wait while the world runs")
	limits.memory_budget_bytes = held
	_until(thread, 3000, func(sn: Snapshot) -> bool: return sn.timing.refused_iteration != "")
	_frames(thread, 300)
	TestUtil.show(watch.waiting, "...it is while the iterations are refused")
	limits.memory_budget_bytes = 6 * GIB
	_until(thread, 2000, func(sn: Snapshot) -> bool: return sn.timing.refused_iteration == "")
	_frames(thread, 300)
	TestUtil.show(not watch.waiting, "...and not once they run again")
	thread.stop()


func _paused() -> void:
	var limits := PoolLimits.new()
	var thread := _start(limits)
	var s := Scenario.small(8000, 3000.0).seed(54)
	s.bup_limit = 1000000
	thread.submit(SimCommand.AddDish.new(0, _spec(1, s)))
	var held := _held(thread)
	limits.memory_budget_bytes = held
	_until(thread, 3000, func(sn: Snapshot) -> bool: return sn.timing.refused_iteration != "")
	TestUtil.show(_refused(thread), "a world over the budget is refused")
	var quiet := _until(thread, 500, func(sn: Snapshot) -> bool: return sn.timing.refused_iteration == "", true)
	TestUtil.show(quiet, "paused, it waits for nothing: the snapshot says nothing (refused '%s')" % _snap(thread).timing.refused_iteration)
	var again := _until(thread, 1500, func(sn: Snapshot) -> bool: return sn.timing.refused_iteration != "")
	TestUtil.show(again, "resumed, still over the budget, it is refused again")
	thread.stop()


## Two dishes with the budget at the bytes held, refused; one leaves (`freeze`: frozen, else trashed) and nothing else changes.
func _leaver_makes_room(freeze: bool) -> void:
	var what := "a freeze" if freeze else "a trash"
	var limits := PoolLimits.new()
	var thread := _start(limits)
	for k in 2:
		var s := Scenario.small(8000, 3000.0).seed(57 + k)
		s.bup_limit = 1000000
		thread.submit(SimCommand.AddDish.new(k, _spec(k + 1, s)))
	var held := _held(thread)
	limits.memory_budget_bytes = held
	TestUtil.show(_until(thread, 3000, func(sn: Snapshot) -> bool: return sn.timing.refused_iteration != ""), "%s: two dishes with the budget at what the pool holds are refused" % what)
	var clock := _snap(thread).sim_time
	if freeze:
		var reply := SimReply.new()
		thread.submit(SimCommand.Freeze.new(1, reply))
		_wait(reply)
	else:
		thread.submit(SimCommand.RemoveDish.new(1))
	var ran := _until(thread, 1500, func(sn: Snapshot) -> bool: return sn.sim_time > clock + 100.0)  # (the dish that stayed may outgrow the budget again, as it grows)
	TestUtil.show(ran, "...%s of one makes room for the other and the world runs with no change of the budget (clock %.1f, was %.1f)" % [what, _snap(thread).sim_time, clock])
	thread.stop()


## A dish frozen from a world held at its budget is thawed into the room it left, with no step between.
func _thaw_into_the_gap() -> void:
	var limits := PoolLimits.new()
	var core := SimCore.new(limits)
	for k in 2:
		var s := Scenario.small(3000, 1500.0).seed(61 + k)
		s.bup_limit = 6000
		core.add_dish(_spec(k + 1, s))
	core.run(3, 20.0)
	limits.memory_budget_bytes = core.arena.bytes_now()
	var blob := core.freeze(1)
	var row := core.thaw(blob)
	TestUtil.show(row >= 0 and core.errors.is_empty(), "a frozen dish is thawed into the room it left, with the budget at what the pool held (row %d)" % row)
	core.run(2, 20.0)
	TestUtil.show(core.errors.is_empty() and core.world_word(GpuLayout.WD_SLOTS) > 0, "...and the world runs on %s" % [core.errors])
	core.release()


func _stale_refusal() -> void:
	var limits := PoolLimits.new()
	var thread := _start(limits)
	var big := Scenario.small(20, 3000.0).seed(55)
	big.bup_limit = 200000000  # (GpuLayout.RECORD_BYTES a slot: over 20 GB, past the 6 GiB the budget is)
	var small := Scenario.small(30, 600.0).seed(56)
	var first := _spec(1, big)
	var second := _spec(2, small)
	thread.submit(SimCommand.AddDish.new(7, first))
	thread.submit(SimCommand.RemoveDish.new(7))
	thread.submit(SimCommand.AddDish.new(8, second))
	TestUtil.show(_until(thread, 3000, func(sn: Snapshot) -> bool: return sn.refused.has(7)), "the dish that is past the budget is refused")
	var snap := _snap(thread)
	TestUtil.show(not snap.refused.has(8), "...and the one after it is not (refused %s)" % [snap.refused])
	var ds: DishState = snap.dishes.get(8)
	TestUtil.show(ds != null and ds.count > 0, "...which runs (count %d)" % (ds.count if ds != null else -1))
	thread.stop()


## Dishes of `radius` um (20 founders, limit 400) added one at a time under `budget`, until one is refused. The budgets are fixed test
## inputs chosen so each sequence grows a capacity and then refuses an add. No accepted add may leave the pool over the budget.
func _adds_never_pass_the_budget(radius: float, budget: int) -> void:
	var limits := PoolLimits.new()
	limits.memory_budget_bytes = budget
	var core := SimCore.new(limits)
	var accepted := 0
	var caps_grown := false
	for k in 40:
		var s := Scenario.small(20, radius).seed(80 + k)
		s.bup_limit = 400
		if core.add_dish(_spec(k + 1, s)) < 0:
			break
		accepted += 1
		var a := core.arena
		caps_grown = caps_grown or a.square_cap > 65536 or a.bin_cap > 65536
		TestUtil.show(a.bytes_now() <= budget, "%0.0f um dish %d added under the budget %d: the pool holds %d" % [radius, k + 1, budget, a.bytes_now()])
	TestUtil.show(accepted > 0 and accepted < 40 and caps_grown, "%0.0f um dishes: %d added (a capacity grew: %s), one refused, the pool at %d of the %d" % [radius, accepted, caps_grown, core.arena.bytes_now(), budget])
	core.release()


## An add and a resize whose field block needs both squares and bins. Each budget is the exact-fit point for the operation: growing
## squares by GROW as well would pass it, so the square capacity must stay at the aligned top and the held bytes may include only the
## arena's existing per-buffer 16-byte rounding slack.
func _both_growths_never_pass_the_budget() -> void:
	var add_limits := PoolLimits.new()
	var add_core := SimCore.new(add_limits)
	for k in 2:
		var s := Scenario.small(20, 2000.0).seed(100 + k)
		s.bup_limit = 400
		s.nutrient_resolution = 200
		add_core.add_dish(_spec(k + 1, s))
	add_limits.memory_budget_bytes = 50561172
	var next := Scenario.small(20, 2000.0).seed(102)
	next.bup_limit = 400
	next.nutrient_resolution = 200
	var row := add_core.add_dish(_spec(3, next))
	var add_arena := add_core.arena
	TestUtil.show(row >= 0, "an add needing squares and bins is accepted at its exact-fit budget (row %d)" % row)
	TestUtil.show(add_arena.square_cap == SimArena._align(add_arena.square_top), "the add does not grow squares by GROW before reserving bins (square cap %d, top %d)" % [add_arena.square_cap, add_arena.square_top])
	TestUtil.show(add_arena.bytes_now() <= 50561172 + 64, "the add stays within its budget (held %d, budget %d)" % [add_arena.bytes_now(), 50561172])
	add_core.release()

	var resize_limits := PoolLimits.new()
	var resize_core := SimCore.new(resize_limits)
	for k in 2:
		var s := Scenario.small(20, 2000.0).seed(100 + k)
		s.bup_limit = 400
		s.nutrient_resolution = 200
		resize_core.add_dish(_spec(k + 1, s))
	resize_limits.memory_budget_bytes = 50496636
	var resized := resize_core.resize(1, 2550.0, 256)
	var resize_arena := resize_core.arena
	TestUtil.show(not resized.is_empty(), "a resize needing squares and bins is accepted at its exact-fit budget (%s)" % resized)
	TestUtil.show(resize_arena.square_cap == SimArena._align(resize_arena.square_top), "the resize does not grow squares by GROW before reserving bins (square cap %d, top %d)" % [resize_arena.square_cap, resize_arena.square_top])
	TestUtil.show(resize_arena.bytes_now() <= 50496636 + 64, "the resize stays within its budget (held %d, budget %d)" % [resize_arena.bytes_now(), 50496636])
	resize_core.release()


## A dish whose limit was raised while it ran (set_params asks for no room) is frozen, and its blob loaded: into an empty world it loads
## and steps (the load asks for its bups only); beside another dish it is refused.
func _alone_loads() -> void:
	var h := SimHarness.make([Scenario.small(3000, 1500.0).seed(5)])
	var core: SimCore = h.core
	h.step(20)
	var sent: DishSpec = core.spec_of(0).copy()
	sent.bup_limit = 2000000
	core.set_params(0, sent)
	var blob: DishBlob = core.freeze(0)
	var limits: PoolLimits = core.limits
	limits.memory_budget_bytes = int(core.arena.bytes_now() * 1.2)
	var row := core.load_dish(blob)
	TestUtil.show(row == 0 and core.count(0) == blob.count(), "a blob whose limit does not fit loads into an empty world (row %d, %d bups, budget %d)" % [row, core.count(0), limits.memory_budget_bytes])
	for i in 5:
		h.step(1)  # (as the thread does once a longer iteration is refused)
	TestUtil.show(core.failure == "" and core.overflow() == 0 and core.count(0) > 0, "...and steps (%d bups, overflow %d, %s)" % [core.count(0), core.overflow(), core.errors])
	var other: DishBlob = core.freeze(0)
	var small := h.add(Scenario.small(20, 400.0).seed(6))
	var again := core.load_dish(other)
	TestUtil.show(again == -1 and core.count(0) > 0, "beside another dish it is refused (%s, %d; %s)" % [small, again, core.errors])
	core.release()


## A resize the budget refuses, as the game sends it: the dish keeps its place, and the row map never gives two dishes one row. The refused
## resize is a growth of a dish of 400 grid squares across: its field block grows with the radius and passes the 65536-square capacity at
## 4000 um. A shrink is never refused, as its block is the freed one (`SimCore.resize` asks for the new field block alone, before anything is
## changed).
func _refused_resize_keeps_the_dish() -> void:
	var limits := PoolLimits.new()
	var thread := _start(limits)
	var s := Scenario.small(3000, 1500.0).seed(72)
	s.bup_limit = 200000
	s.nutrient_resolution = 400  # (so the grid, and with it the field block, grows with the radius: at 100 across it is capped at 100)
	thread.submit(SimCommand.AddDish.new(0, _spec(1, s)))
	_frames(thread, 1500)
	var held := _held(thread)
	limits.memory_budget_bytes = held  # (what the memory watch does when the free memory has fallen: the budget is what is held)
	_frames(thread, 800)
	var reply := SimReply.new()
	thread.submit(SimCommand.Resize.new(0, 4000.0, -1, reply))
	_wait(reply)
	TestUtil.show(reply.error() != "", "the refused resize answers with its error ('%s')" % reply.error())
	_frames(thread, 1500)
	var ds: DishState = _snap(thread).dishes.get(0)
	TestUtil.show(ds != null and ds.count > 0 and not ds.extinct, "the dish shows with its bups and not extinct (count %d, extinct %s)" % [(ds.count if ds != null else -1), (ds.extinct if ds != null else "?")])
	limits.memory_budget_bytes = 6 * GIB
	thread.submit(SimCommand.AddDish.new(1, _spec(2, Scenario.small(40, 400.0).seed(73))))
	_frames(thread, 800)
	var r := SimReply.new()
	thread.submit(SimCommand.Inspect.new(func(_core: SimCore, rows: Dictionary) -> Dictionary: return rows, r))
	_wait(r)
	var rows: Dictionary = r.value()
	TestUtil.show(rows.get(0, -2) >= 0 and rows.get(1, -2) >= 0 and rows.get(0) != rows.get(1), "the dish added after has a row of its own (%s)" % rows)
	thread.stop()
