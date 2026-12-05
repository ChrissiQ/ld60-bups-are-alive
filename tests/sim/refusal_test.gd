extends SceneTree
## What the simulation thread does after it refuses an iteration for want of room (the memory budget), and a dish it refuses as it is added.
## Windowed only. On macOS:
##   tools/run_windowed.sh <out> -- --path . --rendering-driver metal --position 6000,6000 -s tests/sim/refusal_test.gd
##
## Expected values [derived from SimThread: an iteration SimCore refuses runs no step and the world is tried again, half the steps and then one
## step every REFUSED_RETRY_MSEC or at once after a command that may make room (`_plan_steps`, ROOM_KINDS); the snapshot says
## `refused_iteration` while the world is refused and a world that does not want to run (paused, or with no dish) waits for nothing]:
##  - 8,000 founders in a 3,000 um dish with the budget at the bytes the pool holds: the iterations are refused (clock at 0, the snapshot says
##    so, one error). With the budget raised again, and no command but the frames' set_time (the memory watch raises it on a timer in the
##    game), the clock runs again within 1.5 s at x600 (a 20 s step: some 300 s of the world's time each 0.5 s) and the snapshot says nothing.
##  - The sim thread tells a memory watch the world is waiting for room while the iterations are refused (`MemoryWatch.waiting`), and not after.
##  - Pausing a refused world: within 0.5 s the snapshot says nothing (a paused world waits for nothing); resuming it, still over the budget, is
##    refused again within 0.5 s.
##  - A dish refused as it is added (its limit alone is past the budget) with its row freed and given to another dish before the snapshot: the
##    snapshot says the refusal is of the epoch the first dish was asked under, not the second's, and the second dish runs.

const GIB := 1024 * 1024 * 1024


func _init() -> void:
	if not SimHarness.begin(self, "refusal_test", "the pooled core (SimCore)"):
		return
	_resumes_by_itself()
	_watch_told()
	_paused()
	_stale_refusal()
	TestUtil.finish(self, "OK refusal_test")


static func _spec(number: int, s: Scenario) -> DishSpec:
	var spec := DishSpec.new()
	spec.number = number
	spec.radius = s.radius
	spec.resolution = s.resolution
	spec.limit = s.limit
	spec.seed = s.seed_value
	spec.flags = s.dish_flags()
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
		thread.submit(SimCommand.new(SimCommand.KIND_SET_TIME, {"speed": 600.0, "paused": paused, "real_dt": 1.0 / 60.0}))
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
	thread.submit(SimCommand.new(SimThread.KIND_INSPECT, {"call": func(core: SimCore, _rows: Dictionary) -> int:
		return core.arena.bytes_now()}, r))
	_wait(r)
	return int(r.value())


static func _snap(thread: SimThread) -> Snapshot:
	return thread.worker.latest()


static func _refused(thread: SimThread) -> bool:
	return String(_snap(thread).timing.get("refused_iteration", "")) != ""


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
	s.limit = 1000000
	thread.submit(SimCommand.new(SimCommand.KIND_ADD_DISH, {"row": 0, "spec": _spec(1, s)}))
	var held := _held(thread)
	limits.memory_budget_bytes = held
	TestUtil.show(_until(thread, 3000, func(sn: Snapshot) -> bool: return String(sn.timing.get("refused_iteration", "")) != ""), "the iterations are refused with the budget at what the pool holds")
	var clock := _snap(thread).sim_time
	_frames(thread, 600)
	TestUtil.show(_refused(thread) and _snap(thread).sim_time == clock, "...and the world stands still while they are (clock %.1f, was %.1f)" % [_snap(thread).sim_time, clock])
	limits.memory_budget_bytes = 6 * GIB  # (what the memory watch does when the machine has room again: no command)
	var ran := _until(thread, 1500, func(sn: Snapshot) -> bool: return String(sn.timing.get("refused_iteration", "")) == "" and sn.sim_time > clock + 300.0)
	TestUtil.show(ran, "with room again the world runs by itself (clock %.1f, was %.1f; refused '%s')" % [_snap(thread).sim_time, clock, _snap(thread).timing.get("refused_iteration", "")])
	thread.stop()


func _watch_told() -> void:
	var limits := PoolLimits.new()
	var thread := _start(limits)
	var watch := MemoryWatch.new(limits, func() -> Variant: return null)  # (it reads nothing: the test moves the budget itself)
	limits.watch = watch
	var s := Scenario.small(8000, 3000.0).seed(52)
	s.limit = 1000000
	thread.submit(SimCommand.new(SimCommand.KIND_ADD_DISH, {"row": 0, "spec": _spec(1, s)}))
	var held := _held(thread)
	TestUtil.show(not watch.waiting, "the memory watch is not told to wait while the world runs")
	limits.memory_budget_bytes = held
	_until(thread, 3000, func(sn: Snapshot) -> bool: return String(sn.timing.get("refused_iteration", "")) != "")
	_frames(thread, 300)
	TestUtil.show(watch.waiting, "...it is while the iterations are refused")
	limits.memory_budget_bytes = 6 * GIB
	_until(thread, 2000, func(sn: Snapshot) -> bool: return String(sn.timing.get("refused_iteration", "")) == "")
	_frames(thread, 300)
	TestUtil.show(not watch.waiting, "...and not once they run again")
	thread.stop()


func _paused() -> void:
	var limits := PoolLimits.new()
	var thread := _start(limits)
	var s := Scenario.small(8000, 3000.0).seed(54)
	s.limit = 1000000
	thread.submit(SimCommand.new(SimCommand.KIND_ADD_DISH, {"row": 0, "spec": _spec(1, s)}))
	var held := _held(thread)
	limits.memory_budget_bytes = held
	_until(thread, 3000, func(sn: Snapshot) -> bool: return String(sn.timing.get("refused_iteration", "")) != "")
	TestUtil.show(_refused(thread), "a world over the budget is refused")
	var quiet := _until(thread, 500, func(sn: Snapshot) -> bool: return String(sn.timing.get("refused_iteration", "")) == "", true)
	TestUtil.show(quiet, "paused, it waits for nothing: the snapshot says nothing (refused '%s')" % _snap(thread).timing.get("refused_iteration", ""))
	var again := _until(thread, 1500, func(sn: Snapshot) -> bool: return String(sn.timing.get("refused_iteration", "")) != "")
	TestUtil.show(again, "resumed, still over the budget, it is refused again")
	thread.stop()


func _stale_refusal() -> void:
	var limits := PoolLimits.new()
	var thread := _start(limits)
	var big := Scenario.small(20, 3000.0).seed(55)
	big.limit = 200000000  # (112 bytes a slot: 22 GB, past the 6 GiB the budget is)
	var small := Scenario.small(30, 600.0).seed(56)
	var first := _spec(1, big)
	var second := _spec(2, small)
	thread.submit(SimCommand.new(SimCommand.KIND_ADD_DISH, {"row": 0, "epoch": 7, "spec": first}))
	thread.submit(SimCommand.new(SimCommand.KIND_REMOVE_DISH, {"row": 0}))
	thread.submit(SimCommand.new(SimCommand.KIND_ADD_DISH, {"row": 0, "epoch": 8, "spec": second}))
	TestUtil.show(_until(thread, 3000, func(sn: Snapshot) -> bool: return (sn.timing.get("refused", {}) as Dictionary).has(0)), "the dish that is past the budget is refused")
	var timing := _snap(thread).timing
	TestUtil.show((timing.get("refused_epoch", {}) as Dictionary).get(0, -1) == 7, "...the snapshot says it is the dish asked for under epoch 7 (%s)" % [timing.get("refused_epoch", {})])
	var ds: DishState = _snap(thread).dishes.get(0)
	TestUtil.show(ds != null and ds.epoch == 8 and ds.count > 0, "...and the dish that has the row is the second (epoch %s)" % [ds.epoch if ds != null else -1])
	thread.stop()
