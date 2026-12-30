class_name Game
extends RefCounted
## The game being played: the dishes that run in it, the numbers they are shown by, its freezer, clock, settings and limits, how it plays,
## its goals and its save. A screen makes one,
## listens to its signals and calls it; a test does the same with no screen. It says what happened and what the player should read, never how
## that is shown, and it moves no view: `in_view` is told to it.
## A dish is taken out of the world here (`_drop`), and `leave` lets go of everything when the screen goes.

## How a notice is to be shown.
enum Notice {
	BRIEF,  ## a few words about what was just done
	LONG,  ## a few words worth a longer look
	ADVICE,  ## a sentence that says why, and what to do
	HELD,  ## it stays until it is cleared
	CLEARED,  ## the one that was up is taken away
}

## What becomes of the dish a pipette took bups from.
enum OldDish { KEEP, FREEZE, TRASH }

## The result of asking for a save. An asynchronous save is known in a later frame.
enum Saved { WRITTEN, NOTHING, FAILED, LATER }

signal play_changed  ## paused or playing, the speed, whether only the game can resume it (`resume_locked`), or whether it waits for the simulation
signal pipette_wait(on: bool)  ## the timer has run out, and the game waits for the pipette; or it no longer does
signal pipette_answered(source: Dish, receiver: Dish, moved: int, left: int)  ## `moved` bups of `source` are in the new dish `receiver` and `left` are still in `source` (as the simulation counted them when it answered): `answer_old_dish` says what becomes of `source`
signal dish_added(d: Dish, struck: bool)  ## a dish runs in the game, and in the world (`struck`: a new one, not one put back or made by a pipette)
signal dish_leaving(d: Dish)  ## a dish is about to go: it is still among `dishes`, and out of them and of the world once this has been heard
signal died_out(d: Dish)  ## a dish has no bups left, and the game pauses on it: this one is to be looked at
signal retiring(d: Dish)  ## play goes on without a dish that died out: it is about to go (`dish_leaving` follows)
signal ended(survived: float)  ## the last dish has no bups and nothing is frozen: only `start_again` goes on. The game lasted `survived` simulated seconds
signal begun_again  ## `start_again` has begun the one dish afresh
signal goal_completed(goal: Goal)
signal freezer_changed  ## a dish went in or came out, or what is known of one changed
signal place_taken(d: Dish)  ## an unfrozen dish takes the place of the last one, left empty, which goes next
signal left_empty_changed  ## `left_empty` is another dish, or none
signal notice(text: String, kind: Notice)  ## something for the player to read
signal world_stopped  ## the simulation failed; its last save is kept and the screen asks what to do

const MAX_DISHES := 999  ## the most dishes running at once, and the highest number a dish is shown by: an interface choice (three digits), not the world's limit (GpuLayout.D_MAX rows)
const RECORD_BUDGET_USEC := 1000  ## the most of a frame spent recording the parked dishes' history samples (about 10 us a dish)
const PIPETTE_WAIT_MSEC := 10000  ## the longest a save on leaving waits for a pipette's reply before reporting a failed save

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
var extinct: Array[Dish] = []  ## dishes that have died out and are not yet deleted (the first is the one that has been said so about)
var left_empty: Dish = null  ## the last running dish, empty while dishes are frozen: the game cannot be played until an unfrozen dish takes its place
var _not_put_back: Array[int] = []  ## the numbers of the save's dishes the simulation refused
var thawing := {}  ## Dish -> its FrozenDish: an unfreeze or a saved running dish the simulation has not shown yet. An unfreeze's entry stays in the freezer; a refusal of either puts the entry back in the freezer.
var paused := false
var speed := 1.0  ## seconds of simulation per real second
var achieved_speed := 1.0  ## what the simulation actually managed lately: lower than `speed` when the frame budget cut a step short
var resume_locked := false:  ## only a hold's release resumes play (`PlayHolds`)
	set(value):
		if value != resume_locked:
			resume_locked = value
			play_changed.emit()
var holds := PlayHolds.new(self)  ## what holds the game besides the player: the pipette's timer (&"pipette"), the question about the old dish (&"old_dish"), the tour (&"tour"), the last dish left empty (&"empty"), the end of the game (&"end"), and quietly the wait for the simulation's answer to a pipette, an unfreeze or a save (&"sim_reply"; a freeze holds nothing: its row in the freezer says it is under way)
var old_dish: Dish = null  ## the dish a pipette took bups from, while the question about it is up (null: no question)
var saving: SimReply = null  ## a save waiting for the simulation's dishes
var _save_due := false  ## an asynchronous save asked while a pipette is under way; send it once that pipette has been taken
var pipette_wait_msec := PIPETTE_WAIT_MSEC  ## the bounded wait for a pipette before a save on leaving; tests may shorten it
var stopped := false  ## the simulation failed; no dish can be added, thawed or pipetted and no save can be asked for
var _pipette_hours := 0.0  ## the pipette timer: the game pauses for the pipette every this many simulated hours (0: off)
var _pipette_clock := 0.0  ## simulated seconds since the last pause for the pipette
var _world_last := -1.0  ## the world's time at the last frame (-1: none yet)
var pipetting := {}  ## a pipette waiting for the simulation's answer: {reply, source}
var _freezing: Array[FrozenDish] = []  ## those whose freeze the simulation has not answered yet
var _start: StartConditions  ## what a new game begins with
var _save_path: String  ## where a goal game is saved and loaded from
var _by_handle := {}  ## handle -> the running dish it names (`_dish_of`)
var _by_handle_count := -1  ## how many dishes ran when `_by_handle` was made
var _to_record: Array[Dish] = []  ## parked dishes holding history samples not yet recorded, oldest first (`record_parked_history`; one may be gone meanwhile)


## A game in free mode or goal mode, that begins with `start` (`save_path`: where a goal game is saved; free mode is not saved). Nothing runs until `begin`.
func _init(free: bool, start: StartConditions, save_path := "") -> void:
	free_mode = free
	_start = start
	_save_path = save_path
	tracker.goal_completed.connect(_on_goal_completed)
	WorldClient.shared().snapshot_changed.connect(_on_snapshot)
	WorldClient.shared().failed.connect(_on_world_failed)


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
	if w.failed.is_connected(_on_world_failed):
		w.failed.disconnect(_on_world_failed)


## Begins the game: the one saved, when `load_saved` asks for it, or a new one. A save that will not load is no save, and is deleted: the title screen
## stops offering it.
func begin(load_saved := false) -> void:
	var data := SaveGame.read(_save_path) if load_saved and not free_mode else {}
	if not data.is_empty():
		if _load(data):
			return
		SaveGame.delete(_save_path)
	_begin_new()


## Puts back the game a save holds (`SaveGame`): every running dish, the one that was in view (`in_view`), the frozen dishes in the freezer, the
## game's clock and numbering and the goals. A save whose running dish has no bups and that holds a
## frozen dish is put back as the empty last dish (`set_left_empty`). False, with nothing changed,
## when a dish of the save cannot be read, or when it holds an empty running dish and nothing frozen (the game never writes such a save, and nothing would end it).
func _load(data: Dictionary) -> bool:
	var saved_game := SaveGame.settings_of(data)
	if saved_game == null:
		return false
	var running: Array[DishBlob] = []
	if not _read_blobs(data["dishes"], running, saved_game):
		return false
	var frozen_blobs: Array[DishBlob] = []
	if not _read_blobs(data["frozen"], frozen_blobs, saved_game):
		return false
	var has_bups := false
	for blob: DishBlob in running:
		if blob.count() > 0:
			has_bups = true
			break
	if frozen_blobs.is_empty() and not has_bups:
		return false  # (an empty running dish and nothing frozen: the game never writes such a save, and it would leave an empty dish that nothing ends)
	var floor_number := int(data["next_dish_number"])
	for blob: DishBlob in running + frozen_blobs:
		floor_number = maxi(floor_number, blob.number() + 1)
	var now := world_time()
	begin_clock(now - float(data["clock"]), floor_number)  # (the world's numbers go on past every dish of the game, the frozen ones too, which are in no world)
	settings = saved_game  # (its upkeep is the saved one: nothing applies the goals' costs again)
	next_number = floor_number
	labels_given = int(data["labels_given"])
	label_of = SaveGame.label_of(data)
	var main_dish: Dish = null
	for k in running.size():
		var blob := running[k]
		var entry := SaveGame.running_entry(data["dishes"][k], blob, float(data["clock"])) if blob.count() > 0 and WorldClient.shared().can_simulate() else null
		_carry_by(blob, now - float(blob.world.get("time", now)))
		var d := put_back(blob, int(data["dishes"][k]["label"]), k == int(data["main"]))
		if entry != null:  # (until a snapshot shows the dish: a refusal puts it in the freezer. An empty dish gets none: it is `left_empty`, whose place a thawed one takes)
			thawing[d] = entry
		if k == int(data["main"]):
			main_dish = d
	if not has_bups and main_dish != null:
		set_left_empty(main_dish)
	for k in frozen_blobs.size():
		frozen.append(SaveGame.shelf_entry(data["frozen"][k], frozen_blobs[k]))  # (its history origin moves at the thaw, not here)
	freezer_changed.emit()
	sync_waiting()
	tracker.from_dict(data["goals"])
	return true


## Appends the blobs a save's dishes hold, in the save's order, to `into` (false: one of them cannot be read).
static func _read_blobs(entries: Array, into: Array, of_game: StartConditions) -> bool:
	for entry: Dictionary in entries:
		var blob := DishCodec.read_blob(entry["dish"], of_game)
		if blob == null:
			return false
		into.append(blob)
	return true


## A save is read into a world whose clock is not the one it was saved on: the world time a dish's history began at goes with the world's clock (`gap`: how
## far it has moved from the one the blob was saved on).
static func _carry_by(blob: DishBlob, gap: float) -> void:
	var saved: Variant = blob.host.get("history")
	if saved is Dictionary and Validate.is_number(saved.get("history_origin")):
		saved["history_origin"] = float(saved["history_origin"]) + gap


## Begins with one new dish, at the world's time.
func _begin_new() -> void:
	begin_clock(world_time())
	_take_new_settings()
	var d := Dish.new()
	d.number = next_number
	next_number += 1
	d.game_settings = settings
	d.strike(settings)
	in_view = d
	register(d, -1, true)
	set_paused(free_mode)  # (the playground starts paused so you can set the scene)


## A frame of `real_dt` real seconds (`frozen_behind_menu`: a menu is up, and the game stands still behind it). What the simulation has answered is taken before
## it is told of the frame, and what follows its clock comes after.
func frame(real_dt: float, frozen_behind_menu := false) -> void:
	if stopped:
		return
	holds.enforce()  # (the game waits while the tour is up, even on a step that asks the player to act)
	_take_pipette()
	if _save_due and pipetting.is_empty():
		_save_due = false
		save(false)
	take_answers()
	if saving != null and saving.is_done():
		var result := _write_save(saving)
		saving = null
		if result == Saved.FAILED:
			notice.emit(Strings.t("hud.save_failed_notice"), Notice.ADVICE)
	sync_waiting()
	_settle()
	record_parked_history()
	var moved := _advance_world(real_dt, frozen_behind_menu)
	if paused or frozen_behind_menu:
		return
	var snap := WorldClient.shared().latest()
	if snap.seq > 0 and not holds.stills_world():
		achieved_speed = snap.achieved_speed
	if _pipette_hours > 0.0 and not holds.has(&"pipette"):
		_pipette_clock += moved
		if _pipette_clock >= _pipette_hours * 3600.0:
			_begin_pipette_wait()
	if not free_mode:
		tracker.update(in_view, moved)


## The world is told the speed, whether it stands still (the player's pause, the menu, a wait for the simulation's answer) and the frame's real length
## (it owes speed x the frame, and caps it). Returns how far its clock moved since the last frame.
func _advance_world(real_dt: float, frozen_behind_menu: bool) -> float:
	WorldClient.shared().set_time(speed, paused or frozen_behind_menu or holds.stills_world(), real_dt)
	var now := world_time()
	var moved := 0.0 if _world_last < 0.0 else maxf(now - _world_last, 0.0)
	_world_last = now
	return moved


## Pauses the game, or plays it on at the speed it had (not while a hold locks it: `resume_locked`).
func set_paused(on: bool) -> void:
	if on == paused or (not on and resume_locked):
		return
	paused = on
	if not on:
		achieved_speed = speed
		_plays_on()
	play_changed.emit()


## Plays at `multiplier` seconds of simulation per real second; while a hold locks the game the speed is kept for when it resumes.
func play_at(multiplier: float) -> void:
	achieved_speed = multiplier
	if speed == multiplier and paused == resume_locked:
		return
	speed = multiplier
	if paused and not resume_locked:
		_plays_on()
	paused = resume_locked
	play_changed.emit()


## Play was resumed: a dish that died out goes, once whatever resumed it is done.
func _plays_on() -> void:
	if not extinct.is_empty():
		_retire_extinct.call_deferred()


## The quiet hold (PlayHolds.hold_quietly) is on while an answer is awaited: a pipette's, an unfrozen dish not shown yet, a save. A freeze's is not
## waited for: the dish has left the running dishes and its row in the freezer says it is freezing.
func sync_waiting() -> void:
	if not pipetting.is_empty() or not thawing.is_empty() or saving != null:
		holds.hold_quietly(&"sim_reply")
	else:
		holds.release(&"sim_reply")


## The last dish died out and the player chose to begin again: the same beginning as `begin`'s, a new game, so the dish (the only one left) leaves the world
## first and the numbers (the world's and those shown) start again from 1 with it.
func start_again() -> void:
	holds.release(&"end", PlayHolds.Then.STAY)
	var d := dishes[0]
	end_pipette_wait(false)
	_pipette_clock = 0.0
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
	set_paused(free_mode)
	begun_again.emit()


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
	if stopped:
		return null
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
	d.extinct.connect(_on_extinct)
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
	extinct.erase(d)


func _drop(d: Dish) -> void:
	dishes.erase(d)
	_by_handle_count = -1  # (the handles' table is made again)
	labels.erase(d)
	if thawing.has(d):
		(thawing[d] as FrozenDish).thawing = false
		thawing.erase(d)
		sync_waiting()
		freezer_changed.emit()
	d.leave_world()


## The pipette timer was switched or set (hours; 0 is off). Switching it off ends a wait for the pipette (play stays paused).
func set_pipette_timer(hours: float) -> void:
	_pipette_hours = hours
	_pipette_clock = 0.0
	if hours <= 0.0:
		end_pipette_wait(false)


## The timer has run out: the game pauses, and only using the pipette resumes it.
func _begin_pipette_wait() -> void:
	_pipette_clock = 0.0
	holds.hold(&"pipette")
	pipette_wait.emit(true)


func end_pipette_wait(resume: bool) -> void:
	if not holds.has(&"pipette"):
		return
	holds.release(&"pipette", PlayHolds.Then.RESUME if resume else PlayHolds.Then.STAY)
	pipette_wait.emit(false)


## The pipette: every bup of `d` in the circle about `at` (a point of the dish) moves to a new dish (a droplet in the middle of a fresh dish like this one, as the
## player started it), and the old dish goes on without them. The simulation moves them (a retarget: the same bups, alive, with their ids) and answers a frame or
## a few later (`_take_pipette`); a circle with nothing in it, or no room, makes no dish. The world stands still meanwhile, so the circle takes the bups that
## were in it.
func pipette(d: Dish, at: Vector2, circle_radius: float) -> void:
	if stopped or saving != null:
		return
	if at_dish_limit() or not pipetting.is_empty():
		return
	var reply := d.pipette(at, circle_radius)
	if reply == null:
		return
	pipetting = {"reply": reply, "source": d}
	next_number += 1  # (the simulation gives the new dish a number past every dish's so far: one added before it answers must not take that one)
	sync_waiting()


## The pipette's answer has come: the new dish runs in the game, and what becomes of the old one is the player's to say (the game holds until they have:
## `answer_old_dish`). A circle with no bups makes no dish. A refusal while the dish is still there means the graphics memory had no room for the new dish
## (the pipette is then undone in the simulation).
func _take_pipette() -> void:
	if pipetting.is_empty() or not (pipetting["reply"] as SimReply).is_done():
		return
	var source: Dish = pipetting["source"]
	var reply: SimReply = pipetting["reply"]
	var got: PipetteResult = reply.value()
	pipetting = {}
	sync_waiting()
	if got == null:
		if dishes.has(source) and reply.error() != "":  # (the stub backend, CpuSimBackend, answers with nothing and no error: nothing ran)
			notice.emit(Strings.t("banner.memory_budget"), Notice.ADVICE)
		_say_if_empty(source)
		return
	if got.moved == 0 or not dishes.has(source):
		WorldClient.shared().remove_dish(got.dish)
		notice.emit(Strings.t("hud.banner_pipette_empty"), Notice.BRIEF)
		_say_if_empty(source)
		return
	next_number = maxi(next_number, got.number + 1)
	WorldClient.shared().moved(got.ids, got.number, got.lineage)  # (their homes in the family tree follow when it gets to the retarget)
	var receiver := Dish.new()
	receiver.adopt(got.dish, got.number, source)
	register(receiver)
	for id: int in got.ids:  # (the same bup in its new dish: a watched one stays on the watch list, now as one of that dish's)
		if source.is_watched(id):
			source.unwatch_bup(id)
			receiver.watch_bup(id)
	old_dish = source
	holds.hold(&"old_dish")
	pipette_answered.emit(source, receiver, got.moved, got.left)


## The player has said what becomes of the dish a pipette took bups from (`picture`: of it, for the freezer).
func answer_old_dish(choice: OldDish, picture: Texture2D = null) -> void:
	var source := old_dish
	old_dish = null
	if dishes.has(source):
		match choice:
			OldDish.FREEZE:
				freeze(source, picture)
			OldDish.TRASH:
				trash(source)
	holds.release(&"old_dish")  # (the question held the game; answering gives it back as it was, unless the pipette's timer still holds it ...)
	end_pipette_wait(true)  # (... the pause the pipette's timer held is what using the pipette ends)
	if choice == OldDish.KEEP:
		_say_if_empty(source)


## The pipette is done with `source`: when it has no bups left (the pipette took them all, or they died while its answer was awaited) it is a dish that
## died out, which `_on_extinct` left unsaid until now.
func _say_if_empty(source: Dish) -> void:
	if dishes.has(source) and source.is_empty():
		_on_extinct(source)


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
	if stopped:
		return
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
	sync_waiting()
	if WorldClient.shared().can_simulate():
		freezer_changed.emit()
	else:
		_thawed(d)  # (the stub backend shows no dish: there is nothing to wait for)


## An unfrozen dish is in the world: it leaves the freezer, and takes the place of the last running dish if that one had died out.
func _thawed(d: Dish) -> void:
	frozen.erase(thawing[d])
	thawing.erase(d)
	sync_waiting()
	freezer_changed.emit()
	if left_empty == null:
		return
	if dishes.has(left_empty) and dishes.has(d):
		place_taken.emit(d)
		in_view = d
		remove(left_empty)
	set_left_empty(null)


## A dish has no bups left. The game pauses on that dish and says so; resuming goes on without it (it is deleted). When it was the last running dish,
## `_settle` says whether the game is over.
func _on_extinct(d: Dish) -> void:
	if holds.has(&"end") or not dishes.has(d) or extinct.has(d) or pipetting_from(d) or d == old_dish:  # (a pipette's answer or the question about the old dish comes first: `_say_if_empty`)
		return
	extinct.append(d)
	if extinct.size() == 1:
		_announce_extinct()


func _announce_extinct() -> void:
	var d := extinct[0]
	died_out.emit(d)
	set_paused(true)
	if dishes.size() == 1:
		_settle()
	else:
		notice.emit(Strings.t("hud.banner_dish_extinct", [label(d)]), Notice.HELD)


## Settles a game whose running dishes are all empty (a snapshot has shown each with no bups): the dish in view stays as the last one, any other goes, and
## the game is over if the freezer is empty, else the last one waits for an unfrozen dish to take its place (`set_left_empty`). It does nothing while a thaw
## or a pipette is under way (either can bring bups), and while one of several dishes that died out is still to be retired (`_retire_extinct`). Called once
## a frame, so whatever emptied the last dish or the freezer is seen.
func _settle() -> void:
	if holds.has(&"end") or not thawing.is_empty() or not pipetting.is_empty():
		return
	if dishes.size() > 1 and not extinct.is_empty():
		return
	if not dishes.all(func(d: Dish) -> bool: return d.is_empty() or d.handle < 0):  # (a dish no snapshot has shown yet counts 0 bups too, and is not empty; one the simulation refused is in no world)
		return
	for d: Dish in dishes.duplicate():
		if d != in_view:
			remove(d)
	if frozen.is_empty():
		_end()
	elif left_empty != in_view:
		set_left_empty(in_view)


## `d` is the last running dish and empty, with dishes frozen: there is nothing to play, so the game stays paused until an unfrozen dish has taken its place
## (`place_taken`) or the game is over. Null: no dish is left so; play can then go on if nothing else holds it, but the game stays paused until the player resumes it.
func set_left_empty(d: Dish) -> void:
	if d != null:
		extinct.clear()
	left_empty = d
	if d == null:
		holds.release(&"empty", PlayHolds.Then.STAY)
	else:
		holds.hold(&"empty")
	left_empty_changed.emit()


## The game is over: the last dish has no bups and nothing is frozen. It lets go of `left_empty`: `start_again` uses the same dish.
func _end() -> void:
	extinct.clear()
	set_left_empty(null)
	holds.hold(&"end")
	ended.emit(in_view.time - began)


## Play was resumed after a dish died out: it is deleted as though it had never been.
func _retire_extinct() -> void:
	if extinct.is_empty() or holds.has(&"end") or dishes.size() < 2:  # (the last running dish is `_settle`'s)
		return
	var d: Dish = extinct.pop_front()
	retiring.emit(d)
	remove(d)
	notice.emit("", Notice.CLEARED)
	if not extinct.is_empty():
		_announce_extinct()


func _on_goal_completed(goal: Goal) -> void:
	apply_costs()
	set_paused(true)  # so the colony isn't left running while the player reads and sets up what comes next
	goal_completed.emit(goal)
	notice.emit(Strings.t("hud.banner_complete", [goal.title]), Notice.LONG)
	save(false)


## A goal game is saved whole: every running dish and every frozen one (free mode is not saved). It is saved when a running dish is not known empty, the
## freezer holds a dish, a saved running dish is still waiting to be put back (`thawing`), or a pipette is under way, so a wipe-out with nothing frozen
## never overwrites a good save. An unshown dish is not known empty. With dishes frozen it is saved even when no running dish has a bup alive, holding one
## empty running dish in its place (`_write_save`). The simulation gathers every running dish for it. A save with `now` waits for its own answer and for a
## pipette already under way, the latter for at most `pipette_wait_msec`; an asynchronous save asked during a pipette is sent by `frame` once the pipette
## has been taken. `Saved.FAILED` means that no new save was written, and the last good save stays.
func save(now := true) -> Saved:
	if free_mode or stopped:
		return Saved.NOTHING
	if not dishes.any(func(d: Dish) -> bool: return d.handle >= 0 and not d.is_empty()) and frozen.is_empty() and thawing.is_empty() and pipetting.is_empty():
		return Saved.NOTHING
	if now and not pipetting.is_empty():
		var pipette_reply: SimReply = pipetting["reply"]
		if not pipette_reply.wait_for(pipette_wait_msec):
			return Saved.FAILED
		WorldClient.shared().poll()
		if stopped:
			return Saved.NOTHING
		_take_pipette()
		_save_due = false  # (this synchronous save also satisfies a save deferred while the pipette was under way)
	if not pipetting.is_empty():
		if now:
			return Saved.FAILED
		_save_due = true
		sync_waiting()
		return Saved.LATER
	if saving != null:
		if not now:
			return Saved.LATER
		saving.wait()
		var previous := _write_save(saving)
		saving = null
		return previous
	var reply := WorldClient.shared().save_all()
	if now:
		reply.wait()
		return _write_save(reply)
	saving = reply
	sync_waiting()
	return Saved.LATER


## Writes the save from the running dishes' blobs (`save_all`). The frozen dishes' blobs are the replies of their freezes, which the simulation answers in order
## with a save asked after them (both are completed by the family tree's worker, in the order they were asked), so a freeze asked before the save has answered when the
## save has, even in the quit save, which does not wait for `take_answers` to see it. A dish that has died out and waits to be retired is left out, as retiring it
## would — unless no running dish has a bup alive and a frozen dish is saved, when one empty running dish (the main view's, or the first there is a blob for) is saved
## in its place, and the load puts it back as the empty last dish. A saved running dish still waiting to be put back is saved as frozen if it has no running blob;
## if every running dish was refused, one saved entry is written as running again on its old clock so Continue can try it. The reply's error is a
## failed save; a non-array value without an error is the stub backend's nothing; a blob of no dish of this game is a failed save. The result says
## whether a new save was written, so a failure never gets mistaken for a successful quit.
func _write_save(reply: SimReply) -> Saved:
	if not reply.is_done():
		return Saved.LATER
	if reply.error() != "":
		return Saved.FAILED
	var blobs: Variant = reply.value()
	if not (blobs is Array):
		return Saved.NOTHING
	var running := []
	var main_at := 0
	var clock_saved := 0.0  # (the game's clock at the save: the first saved running blob's world time less the game's)
	var taken := {}
	var by_number := {}  # (the running dishes by their world number, so each blob finds its dish once)
	for d: Dish in dishes:
		if d.handle >= 0 or not by_number.has(d.number):  # (a refused dish left as the empty last one has the number of the dish that is thawed to take its place)
			by_number[d.number] = d
	var held := frozen + thawing.values().filter(func(entry: FrozenDish) -> bool: return not frozen.has(entry))
	held = held.filter(func(entry: FrozenDish) -> bool: return entry.blob() != null)  # (a null entry cannot be the running fallback; the kept loop skips it too)
	var blobs_arr: Array = blobs if blobs is Array else []
	for blob: DishBlob in blobs_arr:
		var d: Dish = by_number.get(blob.number())
		if d == null:
			return Saved.FAILED
		if blob.count() == 0:
			continue
		blob.host.merge(d.host_part(), true)
		if d == in_view:
			main_at = running.size()
		if running.is_empty():
			clock_saved = float(blob.world.get("time", 0.0)) - began
		running.append(SaveGame.dish_entry(label(d), blob))
		taken[blob.number()] = true
	var had_living := not running.is_empty()
	if not had_living and blobs_arr.is_empty() and not held.is_empty():
		# The simulation runs no dish: it refused every one of a save. One of them is saved as the running dish again, as it was saved, on the clock it was saved on.
		var entry: FrozenDish = held.back()
		for each: FrozenDish in held:
			if in_view != null and each.number == in_view.number:
				entry = each
		var as_saved := entry.blob()
		as_saved.host.merge(entry.host, true)
		clock_saved = entry.taken_at(began)
		running.append(SaveGame.dish_entry(entry.label, as_saved))
		taken[entry.number] = true
		had_living = true
	if not had_living:
		# No running dish has a bup alive: save one empty running dish, the main view's or the first there is a blob for, chosen before the frozen
		# dishes are gathered and added to `taken`, so a dish is never in both lists. Any other dead dish is left out, as retiring it would.
		var empty_blob: DishBlob = null
		for blob: DishBlob in blobs_arr:
			if by_number.get(blob.number()) == in_view:
				empty_blob = blob
				break
		if empty_blob == null:
			for blob: DishBlob in blobs_arr:
				if by_number.get(blob.number()) != null:
					empty_blob = blob
					break
		if empty_blob == null:
			return Saved.NOTHING
		var empty_dish: Dish = by_number[empty_blob.number()]
		empty_blob.host.merge(empty_dish.host_part(), true)
		main_at = 0
		clock_saved = float(empty_blob.world.get("time", 0.0)) - began
		running.append(SaveGame.dish_entry(label(empty_dish), empty_blob))
		taken[empty_blob.number()] = true
	var kept := []
	for entry: FrozenDish in held:
		var blob := entry.blob()
		if blob == null or taken.has(entry.number):
			continue  # (a dish being unfrozen runs already and is saved as running; one the simulation refused its thaw has no running blob, and its entry is saved as frozen)
		blob.host.merge(entry.host, true)
		kept.append(SaveGame.frozen_entry(entry, blob, began))
	if not had_living and kept.is_empty():
		return Saved.NOTHING  # (no running dish has a bup alive and nothing is frozen to save: a wipe-out never overwrites a good save)
	return Saved.WRITTEN if SaveGame.write(SaveGame.make(running, main_at, kept, clock_saved, next_number, labels_given, label_of, tracker.to_dict(), settings), _save_path) else Saved.FAILED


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
	return dishes.size() + frozen.filter(func(entry: FrozenDish) -> bool: return not entry.thawing).size() + (0 if pipetting.is_empty() else 1) >= MAX_DISHES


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


## The simulation stopped: replies that were under way cannot bring a dish back, and no later snapshot can do so either. Keep the freezer's
## entries, but take their thaw wait out of the game; the screen shows why and what to do next.
func _on_world_failed(_why: String) -> void:
	if stopped:
		return
	stopped = true
	for d: Dish in thawing:
		(thawing[d] as FrozenDish).thawing = false
	thawing.clear()
	pipetting.clear()
	saving = null
	_save_due = false
	sync_waiting()
	world_stopped.emit()


## The simulation refused a dish of the game: there was no room for it in the graphics memory (with MAX_DISHES rows far below the world's, that is the only
## refusal it can have). The dish has let go of its handle, so it goes without the world being told. An unfrozen dish's entry stays in the freezer, as it
## was. A running dish of a save being continued joins the freezer under its shown number, and the notice names the refused saved dishes. A pipette's
## refusal comes with its reply.
func _on_refused(d: Dish) -> void:
	if stopped:
		return
	var thawed := thawing.has(d)
	var why := Strings.t("banner.memory_budget")
	if thawed:
		var entry: FrozenDish = thawing[d]
		entry.thawing = false
		thawing.erase(d)
		if not frozen.has(entry):  # (a dish of the save)
			frozen.append(entry)
			_not_put_back.append(entry.label)
			var numbers := ", ".join(_not_put_back.map(func(n: int) -> String: return str(n)))
			why = Strings.t("banner.memory_freezer" if _not_put_back.size() == 1 else "banner.memory_freezer_many", [numbers])
		sync_waiting()
		freezer_changed.emit()
	_by_handle_count = -1  # (the handles' table is made again)
	if not thawed and label(d) == labels_given:
		labels_given -= 1  # (the newest number goes back to be handed out again: a dish the world never ran leaves no gap in the numbers)
	if dishes.has(d) and dishes.size() > 1:
		remove(d)
	notice.emit(why, Notice.ADVICE)


## The newest snapshot: the parked dishes hear only what they must not miss (new history samples, a new copy of their world, dying out),
## and an unfrozen dish it shows is in the world for good.
func _on_snapshot(snap: Snapshot) -> void:
	if stopped:
		return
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
		"sim_speed": speed,
		"achieved_speed": achieved_speed,
		"paused": paused,
		"waiting_for_sim": holds.stills_world(),
		"world_time": world_time(),
		"game_time": time(),
		"dishes": dishes.map(func(d: Dish) -> Dictionary: return {"number": labels[d], "world_number": d.number, "bups": d.population(), "time": d.time, "history_origin": d.history.origin, "handle": d.handle, "husks": d.husk_count()}),
		"freezer": frozen.map(func(entry: FrozenDish) -> Dictionary: return {"number": entry.label, "world_number": entry.number, "bups": entry.bups, "frozen_at": entry.time}),
	}
