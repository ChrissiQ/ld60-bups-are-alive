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
signal freezer_changed  ## a dish went in or came out, or what is known of one changed
signal place_taken(d: Dish)  ## an unfrozen dish takes the place of the last one, left empty, which goes next
signal left_empty_changed  ## `left_empty` is another dish, or none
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
var frozen: Array[FrozenDish] = []  ## the freezer's dishes, in the order they went in
var left_empty: Dish = null  ## the last running dish, empty while dishes are frozen: the game cannot be played until an unfrozen dish takes its place
var thawing := {}  ## Dish -> its FrozenDish: an unfrozen dish the simulation has not shown yet (its entry stays in the freezer until it has; a refusal puts it back as it was)
var pipetting := {}  ## a pipette waiting for the simulation's answer: {reply, source}
var _freezing: Array[FrozenDish] = []  ## those whose freeze the simulation has not answered yet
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
		w.discard_frozen(int(entry.number))  # (ordered after a freeze still under way: its claims are let go of when they are made)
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
	_say_leaving(d)
	_drop(d)


func _say_leaving(d: Dish) -> void:
	dish_leaving.emit(d)
	if in_view == d:
		in_view = neighbour(d)


func _drop(d: Dish) -> void:
	dishes.erase(d)
	_by_handle_count = -1  # (the handles' table is made again)
	labels.erase(d)
	if thawing.has(d):
		(thawing[d] as FrozenDish).thawing = false
		thawing.erase(d)
		freezer_changed.emit()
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


## Puts a dish in the freezer, with the `picture` of it to show there: it leaves the running dishes at once, and the simulation takes it out of the world
## whole (its DishBlob, with its part of the family tree, a frame or a few later: longer for a big dish, or while the family tree's worker is behind). It is
## freezing until then, and everything else goes on meanwhile (another dish can be frozen, thawed or pipetted from, any can be trashed, nothing is held).
## It does not advance until `thaw` brings it back under its own number. The last running dish cannot be frozen. The view leaves it first, so what the
## screen held of its bups is let go of before the dish's family is written out.
func freeze(d: Dish, picture: Texture2D = null) -> void:
	if not dishes.has(d) or dishes.size() < 2 or pipetting_from(d):
		return
	var entry := FrozenDish.new()
	entry.label = label(d)
	_say_leaving(d)
	entry.number = d.number
	entry.time = time()
	entry.host = d.host_part()
	entry.bups = d.population()
	entry.picture = picture
	entry.reply = d.freeze()
	if entry.reply != null:
		_freezing.append(entry)  # (until `take_answers` has seen its answer, which is nothing when the simulation could not freeze it: it leaves the freezer then)
	frozen.append(entry)
	_drop(d)
	freezer_changed.emit()
	notice.emit(Strings.t("hud.banner_frozen", [entry.label]), Notice.BRIEF)


## Takes a frozen dish out of the freezer for good: the family tree lets go of the records it was keeping the death times of for it (LineageStore.discard_frozen).
## The simulation does that in order with the dish's freeze, so a dish still on its way out of the world is trashed at once too: its blob is dropped when it comes
## and its claims on those records are let go of right after they are made.
func trash_frozen(entry: FrozenDish) -> void:
	if not frozen.has(entry):
		return
	_freezing.erase(entry)
	frozen.erase(entry)
	WorldClient.shared().discard_frozen(entry.number)
	freezer_changed.emit()
	notice.emit(Strings.t("hud.banner_trashed", [entry.label]), Notice.BRIEF)


## A frozen dish runs again, as one of the running dishes, from the world's time on (the time it was frozen is not simulated: the blob's world block stays
## as saved, and the simulation moves its plankton's and bloom's times on from the blob's own time, and its history goes on level for the time it was away),
## under the number it had. It leaves the freezer when a snapshot shows it (`_thawed`), which does not wait for a freeze still under way;
## its bups' family records come when the family tree gets to them. Not while its own freeze has not answered: its dish has no blob yet.
func thaw(entry: FrozenDish) -> void:
	if not frozen.has(entry) or entry.thawing:
		return
	if too_many_running():
		return
	var blob := entry.blob()
	if blob == null:
		return
	blob.host.merge(entry.host, true)
	var frozen_world := began + entry.taken_at(began)
	var history: Dictionary = (entry.host["history"] as Dictionary).duplicate(true)
	DishHistory.pad(history, frozen_world, world_time())  # (the graph's time axis stays the world's)
	history["history_origin"] = float(history.get("history_origin", 0.0)) + (frozen_world - float(blob.world.get("time", frozen_world)))  # (a blob a load left as saved has its history origin on the clock it was saved on: it moves to this one at the thaw, by the world time the dish was frozen at less the blob's own time)
	blob.host["history"] = history
	var d := put_back(blob, entry.label)  # (not struck: a new dish under its number would put founders' records under the frozen dish's own ids)
	entry.thawing = true
	thawing[d] = entry
	if WorldClient.shared().can_simulate():
		freezer_changed.emit()
	else:
		_thawed(d)  # (the stub backend shows no dish: there is nothing to wait for)


## An unfrozen dish is in the world: it leaves the freezer, and takes the place of the last running dish if that one had died out.
func _thawed(d: Dish) -> void:
	frozen.erase(thawing[d])
	thawing.erase(d)
	freezer_changed.emit()
	if left_empty == null:
		return
	if dishes.has(left_empty) and dishes.has(d):
		place_taken.emit(d)
		in_view = d
		remove(left_empty)
	set_left_empty(null)


func set_left_empty(d: Dish) -> void:
	left_empty = d
	left_empty_changed.emit()


## Once a frame: the freezes that have answered. A dish whose blob has come is frozen; one the simulation could not freeze (it answered with nothing)
## leaves the freezer.
func take_answers() -> void:
	var answered := false
	for entry: FrozenDish in _freezing.duplicate():
		if entry.is_freezing():
			continue
		_freezing.erase(entry)
		answered = true
		if entry.blob() == null:
			frozen.erase(entry)
	if answered:
		freezer_changed.emit()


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
		held[entry.label] = true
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
		if int(entry.number) == world_number:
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
		(thawing[d] as FrozenDish).thawing = false
		thawing.erase(d)
		freezer_changed.emit()
	_by_handle_count = -1  # (the handles' table is made again)
	if not thawed and label(d) == labels_given:
		labels_given -= 1  # (the newest number goes back to be handed out again: a dish the world never ran leaves no gap in the numbers)
	if dishes.has(d) and dishes.size() > 1:
		remove(d)
	notice.emit(Strings.t("banner.memory_budget"), Notice.ADVICE)


## The newest snapshot: the parked dishes hear only what they must not miss (new history samples, a new copy of their world, dying out),
## and an unfrozen dish it shows is in the world for good.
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
	for d: Dish in thawing.keys():
		if snap.dishes.has(d.handle):
			_thawed(d)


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
		"freezer": frozen.map(func(entry: FrozenDish) -> Dictionary: return {"number": entry.label, "world_number": entry.number, "bups": entry.bups, "frozen_at": entry.time}),
	}
