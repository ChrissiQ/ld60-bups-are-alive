class_name Game
extends RefCounted
## The game being played: the dishes that run in it, the numbers they are shown by, its clock, its settings and its limits. A screen makes one,
## listens to its signals and calls it; a test does the same with no screen. It says what happened and what the player should read, never how
## that is shown, and it moves no view: `in_view` is told to it.
## A dish is taken out of the world here (`_remove`), and `leave` lets go of everything when the screen goes.

## How a notice is to be shown.
enum Notice {
	BRIEF,  ## a few words about what was just done
	LONG,  ## a few words worth a longer look
	ADVICE,  ## a sentence that says why, and what to do
	HELD,  ## it stays until it is cleared
	CLEARED,  ## the one that was up is taken away
}

signal dish_added(d: Dish, struck: bool)  ## a dish runs in the game, and in the world (`struck`: a new one, not one put back or made by a pipette)
signal dish_leaving(d: Dish)  ## a dish is about to go: it is still among `dishes`, and out of them and of the world once this has been heard
signal notice(text: String, kind: Notice)  ## something for the player to read

const MAX_DISHES := 999  ## the most dishes running at once, and the highest number a dish is shown by: an interface choice (three digits), not the world's limit (GpuLayout.D_MAX rows)
const RECORD_BUDGET_USEC := 1000  ## the most of a frame spent recording the parked dishes' history samples (about 10 us a dish)

var free_mode: bool  ## no goals and no saving; goal mode has the mechanics of several dishes locked until `all_unlocked`
## The game's settings, held once for the game and by every dish of it (`Dish.game_settings`): how a free game began, kept as it was (the setup screens'
## choices change later), or goal mode's defaults; the load of a goal game puts back the saved ones. Its upkeep is the one key that changes during a game
## (`apply_costs`).
var settings: StartConditions = null
var tracker := GoalTracker.new()
var dishes: Array[Dish] = []  ## every dish that runs, in the order they came
var in_view: Dish = null  ## the running dish the screen shows (the screen says so; the first one until it does)
var labels := {}  ## Dish -> the number it is shown by, 1 to MAX_DISHES (`Game._take_label`); its ids and the family tree use its world number, Dish.number
var label_of := {}  ## world number -> the number it was shown by, for every dish of this game (a bup that moved to a dish since gone names it so)
var labels_given := 0  ## the shown numbers handed out so far this game: one by one up to MAX_DISHES, then the lowest free one is taken again
var next_number := 1  ## the world number (Dish.number) the next dish takes: never reused in a game, so no two bups ever share an id (a pipette's new dish takes the one the simulation gives it, and this moves past it)
var began := 0.0  ## the world time this game began at: the world's clock runs from the start of the program, so what is shown is the time since
var frozen: Array[Dictionary] = []  ## the freezer's entries, in the order they went in
var thawing := {}  ## Dish -> its freezer entry: an unfrozen dish the simulation has not shown yet (its entry stays in the freezer until it has; a refusal puts it back as it was)
var pipetting := {}  ## a pipette waiting for the simulation's answer: {reply, source}
var _start: StartConditions  ## what a new game begins with
var _by_handle := {}  ## handle -> the running dish it names (`_dish_of`)
var _by_handle_count := -1  ## how many dishes ran when `_by_handle` was made
var _to_record: Array[Dish] = []  ## parked dishes holding history samples not yet recorded, oldest first (`record_parked_history`; one may be gone meanwhile)


## A game in free mode or goal mode, that begins with `start`. Nothing runs until `begin_new` or a load.
func _init(free: bool, start: StartConditions) -> void:
	free_mode = free
	_start = start
	WorldClient.shared().snapshot_changed.connect(_on_snapshot)


## The game's screen goes: every dish leaves the world, the one a pipette still under way makes too, and the family tree lets go of what it kept for the
## frozen dishes (they are kept beyond the game only in a goal game's save).
func leave() -> void:
	var w := WorldClient.shared()
	for d in dishes:
		d.leave_world()
	if w == null:
		return
	for entry in frozen:
		w.discard_frozen(int(entry["number"]))  # (ordered after a freeze still under way: its claims are let go of when they are made)
	if not pipetting.is_empty():
		w.remove_dish((pipetting["reply"] as SimReply).new_dish)  # (if it is not made yet this does nothing, and the simulation then refuses the pipette: its source has left)
	if w.snapshot_changed.is_connected(_on_snapshot):
		w.snapshot_changed.disconnect(_on_snapshot)


## Begins with one new dish, at the world's time.
func begin_new() -> void:
	begin_clock(world_time())
	_take_new_settings()
	var d := Dish.new()
	d.number = next_number
	next_number += 1
	d.game_settings = settings
	d.strike(settings)
	in_view = d
	register(d, -1, true)


## A new game after this one, in the dish left (the only one): it leaves the world first, and the numbers (the world's and those shown) start again from 1
## with it.
func begin_again() -> void:
	var d := dishes[0]
	d.leave_world()
	d.number = 1
	next_number = 2
	labels_given = 1
	labels = {d: 1}
	label_of = {1: 1}
	begin_clock(world_time())
	_take_new_settings()
	d.game_settings = settings
	d.strike(settings)


## What a new game runs with: its start held to the memory mode here, once (the value held is the one that runs), and what the experiments done cost
## (a new game of the same goals begins with them).
func _take_new_settings() -> void:
	settings = MemoryMode.within_limits(_start)
	apply_costs()


## What the experiments done cost: the game's upkeep (`GoalTracker.apply_costs`), sent to every running dish.
func apply_costs() -> void:
	tracker.apply_costs(settings)
	for d in dishes:
		d.send_settings()


## The game's clock begins at `world` (the world's time then): the readout, the graph with every dish together, the freezer and the family
## tree's births and deaths count from it. The world is told before the game's first dish is asked for (WorldClient.begin_game: the dishes'
## numbers start again too, from `first_number`).
func begin_clock(world: float, first_number := 1) -> void:
	began = world
	WorldClient.shared().begin_game(world, first_number)


## The world's time, as the newest snapshot has it.
func world_time() -> float:
	return WorldClient.shared().latest().sim_time


## The game's own time: since it began.
func time() -> float:
	return world_time() - began


## Nutrient tools are a free-mode toy and a reward in goal mode: they unlock with experiment 2,
## so experiment 1 is about what a random supply does and experiment 2 about what a placed one does.
func tools_unlocked() -> bool:
	return free_mode or tracker.tools_unlocked()


## Every mechanic is open: free mode has them from the start, goal mode once every experiment is complete. What several dishes need (the pipette, the
## freezer, a dish's size and bup limit, the low-memory limit on running dishes) follows this; a goal game's experiments, its saving and its tour follow the mode.
func all_unlocked() -> bool:
	return free_mode or tracker.all_done()


## Another dish, run beside the others in the same world. It is started as `start` says (null: the usual dish) at the world's time. Returns it, or null
## when no dish can be added (`at_dish_limit`: nothing changes then); a dish the graphics memory has no room for goes again (`_on_refused`).
func add_dish(start: StartConditions) -> Dish:
	if at_dish_limit():
		return null
	var d := Dish.new()
	d.number = next_number
	next_number += 1
	d.game_settings = settings
	d.strike(start)
	register(d, -1, true)
	return d


## Takes a dish that is in the world into the game under the number it is shown by (`shown_by`; -1: a new one, `Game._take_label`; a dish out of the freezer
## comes back under the one it had). Its world number (Dish.number) is set already.
func register(d: Dish, shown_by := -1, struck := false) -> void:
	if shown_by < 0:
		shown_by = _take_label()
	dishes.append(d)
	_by_handle_count = -1  # (the handles' table is made again)
	labels[d] = shown_by
	label_of[d.number] = shown_by
	d.refused.connect(_on_refused)
	dish_added.emit(d, struck)


## Puts a dish's blob back into the world as a running dish shown by `shown_by`, the one in view when `viewed`.
func put_back(blob: DishBlob, shown_by: int, viewed := false) -> Dish:
	var d := Dish.new()
	d.game_settings = settings
	d.load_blob(blob)
	if viewed:
		in_view = d
	register(d, shown_by)
	return d


## The dish the view goes to when `d` leaves it: the one before it in the tabs, or the next when it is the first.
func neighbour(d: Dish) -> Dish:
	var at := dishes.find(d)
	return dishes[at - 1] if at > 0 else dishes[1]


## Takes a dish out of the running set for good: it leaves the world, unless a freeze or a refusal took it out already.
func remove(d: Dish) -> void:
	dish_leaving.emit(d)
	if in_view == d:
		in_view = neighbour(d)
	dishes.erase(d)
	_by_handle_count = -1  # (the handles' table is made again)
	labels.erase(d)
	if thawing.has(d):
		(thawing[d] as Dictionary).erase("thawing")
		thawing.erase(d)
	d.leave_world()


## Whether a pipette's answer is awaited from `d`: until it comes the dish stays as it is (it is neither frozen nor trashed meanwhile).
func pipetting_from(d: Dish) -> bool:
	return not pipetting.is_empty() and pipetting["source"] == d


## Takes a dish out of the game: its bups die with it and nothing of it is kept. The last running dish cannot be trashed.
func trash(d: Dish) -> void:
	if not dishes.has(d) or dishes.size() < 2 or pipetting_from(d):
		return
	var number := label(d)
	remove(d)
	notice.emit(Strings.t("hud.banner_trashed", [number]), Notice.BRIEF)


## The number a running dish is shown by (0: it is not in the game).
func label(d: Dish) -> int:
	return labels.get(d, 0)


## The number a new dish is shown by: 1, 2, 3... until MAX_DISHES have been handed out in this game, then the lowest that no running or frozen dish
## holds (a frozen dish keeps its number for when it is unfrozen). `at_dish_limit` makes sure there is one; 0 when there is not.
func _take_label() -> int:
	if labels_given < MAX_DISHES:
		labels_given += 1
		return labels_given
	var held := {}
	for d: Dish in labels:
		held[labels[d]] = true
	for entry in frozen:
		held[entry["label"]] = true
	for each in range(1, MAX_DISHES + 1):
		if not held.has(each):
			return each
	return 0


## The number a dish of this game was shown by, from its world number (as a bup's family record has it); the world number itself for one never shown;
## 0 for one that is gone (trashed, or retired when it died out), as its number may since be another dish's.
func label_for(world_number: int) -> int:
	if not label_of.has(world_number):
		return world_number
	for d in dishes:
		if d.number == world_number:
			return int(label_of[world_number])
	for entry in frozen:
		if int(entry["number"]) == world_number:
			return int(label_of[world_number])
	return 0


## Whether every shown number is held: by the running dishes, the frozen ones (one on its way back out of the freezer is among the running already)
## and a pipette's dish not made yet. A freeze or a thaw only moves a number between the two, so at most MAX_DISHES run.
func labels_full() -> bool:
	return dishes.size() + frozen.size() - thawing.size() + (0 if pipetting.is_empty() else 1) >= MAX_DISHES


## Whether every number is held, by the running dishes and the frozen ones together: then nothing that would add a dish (a pipette, a new dish)
## is done, and a notice says why. An unfrozen dish has its own number.
func at_dish_limit() -> bool:
	if next_number > GpuLayout.EV_DISH_MASK:  # (an event's dish number has no more bits: see EV_DISH_BITS)
		notice.emit(Strings.t("banner.dish_numbers"), Notice.BRIEF)
		return true
	if labels_full():
		notice.emit(Strings.t("banner.dish_limit"), Notice.BRIEF)
		return true
	return too_many_running()


## Whether low-memory mode allows no more running dishes (a goal game has one dish until `all_unlocked`, and no limit to reach). A pipette's dish not made
## yet counts; an unfrozen dish is among `dishes` already.
func running_full() -> bool:
	return all_unlocked() and dishes.size() + (0 if pipetting.is_empty() else 1) >= MemoryMode.max_dishes()


## The same, and a notice says why.
func too_many_running() -> bool:
	if not running_full():
		return false
	notice.emit(Strings.t("banner.low_dish_limit", [MemoryMode.max_dishes()]), Notice.ADVICE)
	return true


## The simulation refused a dish of the game: there was no room for it in the graphics memory (with MAX_DISHES rows far below the world's, that is the only
## refusal it can have). The dish has let go of its handle, so it goes without the world being told. An unfrozen dish's entry stays in the freezer, as it
## was. A pipette's refusal comes with its reply.
func _on_refused(d: Dish) -> void:
	var thawed := thawing.has(d)
	if thawed:
		(thawing[d] as Dictionary).erase("thawing")
		thawing.erase(d)
	_by_handle_count = -1  # (the handles' table is made again)
	if not thawed and label(d) == labels_given:
		labels_given -= 1  # (the newest number goes back to be handed out again: a dish the world never ran leaves no gap in the numbers)
	if dishes.has(d) and dishes.size() > 1:
		remove(d)
	notice.emit(Strings.t("banner.memory_budget"), Notice.ADVICE)


## The newest snapshot: the parked dishes hear only what they must not miss (new history samples, a new copy of their world, dying out).
func _on_snapshot(snap: Snapshot) -> void:
	var due := {}
	for handle: int in snap.history:
		if not (snap.history[handle] as Array).is_empty():
			due[handle] = true
	for handle: int in snap.worlds:
		due[handle] = true
	for handle: int in snap.totals.extinct:
		due[handle] = true
	for handle: int in due:
		var d := _dish_of(handle)
		if d != null and d.is_parked():
			var had := d.has_unrecorded()
			if d.take_parked(snap) and not had:
				_to_record.append(d)


## Records the history samples the parked dishes were handed, oldest first, for at most RECORD_BUDGET_USEC a frame: a snapshot can bring a
## sample for every dish at once, and recording a thousand at once would hold up a frame. (A history that is read records its own first.)
func record_parked_history() -> void:
	var until := Time.get_ticks_usec() + RECORD_BUDGET_USEC
	var k := 0
	while k < _to_record.size() and Time.get_ticks_usec() < until:
		var d := _to_record[k]
		if dishes.has(d):
			d.record_history(until)
			if d.has_unrecorded():  # (the time ran out part way through it: it goes on next frame)
				break
		k += 1
	if k > 0:
		_to_record = _to_record.slice(k)


## The running dish named `handle` (null: none). The table is made again after a dish came, went or lost its handle (`_by_handle_count` -1),
## and when a dish it has goes by another handle now.
func _dish_of(handle: int) -> Dish:
	var found: Dish = _by_handle.get(handle)
	if _by_handle_count != dishes.size() or (found != null and found.handle != handle):
		_by_handle.clear()
		_by_handle_count = dishes.size()
		for each in dishes:
			if each.handle >= 0:
				_by_handle[each.handle] = each
		found = _by_handle.get(handle)
	return found


## What the game knows of itself, for the debug log.
func debug_state() -> Dictionary:
	return {
		"mode": "free" if free_mode else "goals",
		"game_settings": settings.to_dict() if settings != null else {},
		"goal_index": tracker.index,
		"watched_total": dishes.reduce(func(n: int, d: Dish) -> int: return n + d.watched.size(), 0),
		"world_time": world_time(),
		"game_time": time(),
		"dishes": dishes.map(func(d: Dish) -> Dictionary: return {"number": labels[d], "world_number": d.number, "bups": d.population(), "time": d.time, "history_origin": d.history.origin, "handle": d.handle, "husks": d.husk_count()}),
		"freezer": frozen.map(func(entry: Dictionary) -> Dictionary: return {"number": entry["label"], "world_number": entry["number"], "bups": entry["bups"], "frozen_at": entry["data"].get("time", 0.0)}),
	}
