extends SceneTree
## Run: godot --headless --path . -s tests/game_test.gd
## The Game's rules with no screen, on a FakeWorld: a Game is made, called as a screen would call it, and its signals and state are read.

const SCRATCH := "user://game_test_save.json"

var fake: FakeWorld
var added: Array[Dish] = []
var notices: Array = []  ## [text, kind] of each notice


class RefusingWorld extends FakeWorld:
	var refuse: Array = []
	var thaws := 0

	func _thaw(dish: int, blob: DishBlob) -> void:
		if refuse.has(thaws):
			refuse_next(SimCommand.Thaw)
		thaws += 1
		super(dish, blob)


func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	_registry()
	_limits()
	_freezer()
	_continue_refused()
	_continue_refused_more()
	_pipette()
	_extinction()
	_extinction_beside_others()
	_pipette_takes_everything()
	_goals_and_save()
	_failed_saves()
	_null_blob_saves()
	_world_failed()
	TestUtil.finish(self, "OK game_test")


## A new game on a fresh FakeWorld, its first snapshot taken: in free mode, or in goal mode when `goals`, saved at SCRATCH.
func _game(goals := false) -> Game:
	fake = TestUtil.use_fake_world(self)
	added.clear()
	notices.clear()
	var g := Game.new(not goals, TestUtil.small_start(), SCRATCH)
	_listen(g)
	g.begin()
	_frames(g)
	return g


func _listen(g: Game) -> void:
	g.dish_added.connect(func(d: Dish, _struck: bool) -> void: added.append(d))
	g.notice.connect(func(text: String, kind: Game.Notice) -> void: notices.append([text, kind]))


## Frames of the game, as a screen gives them.
func _frames(_g: Game, count := 4) -> void:
	for i in count:
		WorldClient.shared().poll()
		WorldClient.shared().set_time(1.0, true, 1.0 / 60.0)


func _said(text: String) -> bool:
	return not notices.is_empty() and notices[-1][0] == text


## The dishes and the numbers they are known by.
func _registry() -> void:
	var g := _game()
	var first := g.dishes[0]
	TestUtil.check(added == [first] and g.in_view == first and g.label(first) == 1 and first.number == 1 and first.population() > 0, "a new game says its first dish was added: it is number 1, runs, and is the one in view")
	var second := g.add_dish(TestUtil.small_start())
	TestUtil.check(added == [first, second] and g.label(second) == 2 and g.dishes == [first, second] and second.handle >= 0, "another dish is added, said once, in the world, under the next number")
	_frames(g)

	# A dish the simulation refuses.
	fake.refuse_next(SimCommand.AddDish)
	var refused := g.add_dish(TestUtil.small_start())
	var refused_number := refused.number
	TestUtil.check(g.label(refused) == 3, "a dish has its number until the simulation refuses it")
	_frames(g)
	TestUtil.check(g.dishes == [first, second] and refused.handle < 0 and _said(Strings.t("banner.memory_budget")) and notices[-1][1] == Game.Notice.ADVICE, "a refused dish goes, and a notice says why")
	TestUtil.check(fake.calls_of(SimCommand.RemoveDish).is_empty(), "...with nothing taken out of the world, which never had it")
	var third := g.add_dish(TestUtil.small_start())
	TestUtil.check(g.label(third) == 3 and third.number > refused_number, "its shown number is handed out again, its world number is not (%d, then %d)" % [refused_number, third.number])
	_frames(g)

	# A dish that goes.
	var handle := second.handle
	g.in_view = second
	g.trash(second)
	_frames(g)
	TestUtil.check(g.dishes == [first, third] and second.handle < 0 and not fake.handles().has(handle) and g.in_view == first, "a trashed dish leaves the game and the world, and the one before it is in view")
	TestUtil.check(g.label(second) == 0 and g.label_for(second.number) == 0 and g.label_for(third.number) == 3, "a dish that is gone has the number 0, one that runs its own")
	var fourth := g.add_dish(TestUtil.small_start())
	TestUtil.check(g.label(fourth) == 4 and fourth.number > third.number, "a new dish takes neither number of one that is gone")
	g.trash(third)
	g.trash(fourth)
	g.trash(first)
	TestUtil.check(g.dishes == [first], "the last running dish cannot be trashed")
	g.leave()
	_frames(g)
	TestUtil.check(fake.handles().is_empty(), "leaving takes every dish out of the world")


## The numbers 1 to MAX_DISHES, then the lowest free one; and nothing is added when they are all held.
func _limits() -> void:
	var g := _game()
	while g.dishes.size() < Game.MAX_DISHES:
		g.add_dish(TestUtil.small_start())
	TestUtil.check(g.dishes.map(func(d: Dish) -> int: return g.label(d)) == range(1, Game.MAX_DISHES + 1), "dishes are numbered 1 to %d in turn" % Game.MAX_DISHES)
	var known := added.size()
	var next := g.next_number
	TestUtil.check(g.add_dish(TestUtil.small_start()) == null and added.size() == known and g.next_number == next and g.dishes.size() == Game.MAX_DISHES, "with every number held nothing is added")
	TestUtil.check(_said(Strings.t("banner.dish_limit")), "...and a notice says why")
	g.trash(g.dishes[499])
	g.trash(g.dishes[6])
	var lowest := g.add_dish(TestUtil.small_start())
	TestUtil.check(g.label(lowest) == 7 and lowest.number == next, "once they have all been handed out the lowest free number is taken (%d), under a new world number" % g.label(lowest))
	g.leave()


## The freezer.
func _freezer() -> void:
	var g := _game()
	var first := g.dishes[0]
	g.freeze(first)
	TestUtil.check(g.dishes == [first] and g.frozen.is_empty(), "the last running dish cannot be frozen")
	var second := g.add_dish(TestUtil.small_start())
	_frames(g)
	var bups := second.population()
	var number := second.number
	g.in_view = second
	fake.hold_worker = true
	g.freeze(second)
	var entry := g.frozen[0]
	_frames(g)
	g.take_answers()
	TestUtil.check(g.dishes == [first] and g.in_view == first and second.handle < 0 and entry.is_freezing() and entry.label == 2 and entry.number == number and entry.bups == bups, "a frozen dish leaves the running ones at once, and is freezing while the simulation has not answered")
	g.thaw(entry)
	TestUtil.check(g.dishes == [first] and g.thawing.is_empty(), "...and cannot be unfrozen yet")
	fake.release_worker()
	_frames(g)
	g.take_answers()
	TestUtil.check(not entry.is_freezing() and entry.blob() != null and g.frozen == [entry], "it is frozen once the answer has come")
	TestUtil.check(g.label_for(number) == 2, "a frozen dish keeps its number")

	# A thaw the simulation refuses leaves it as it was.
	fake.refuse_next(SimCommand.Thaw)
	g.thaw(entry)
	TestUtil.check(g.dishes.size() == 2 and entry.thawing and g.frozen == [entry], "an unfrozen dish runs, and stays in the freezer until a snapshot shows it")
	_frames(g)
	TestUtil.check(g.dishes == [first] and g.frozen == [entry] and not entry.thawing and g.thawing.is_empty() and _said(Strings.t("banner.memory_budget")), "a refused one is in the freezer as it was, and a notice says why")
	g.thaw(entry)
	var back := g.dishes[1]
	_frames(g)
	TestUtil.check(g.frozen.is_empty() and g.thawing.is_empty() and g.label(back) == 2 and back.number == number and back.population() == bups, "a snapshot that shows it takes it out of the freezer, under the number it had")

	# A trashed one is let go of by the family tree.
	g.freeze(back)
	_frames(g)
	g.take_answers()
	g.trash_frozen(g.frozen[0])
	TestUtil.check(g.frozen.is_empty() and fake.calls_of(SimCommand.DiscardFrozen).size() == 1 and g.label_for(number) == 0, "a trashed frozen dish is discarded")

	# Frozen dishes hold their numbers.
	while g.dishes.size() < Game.MAX_DISHES:
		var made := g.add_dish(TestUtil.small_start())
		if made == null:
			break
	_frames(g)
	var kept := g.label(g.dishes[4])
	g.freeze(g.dishes[4])
	_frames(g)
	g.take_answers()
	TestUtil.check(g.labels_full() and g.add_dish(TestUtil.small_start()) == null, "a frozen dish holds its number: nothing can be added")
	g.trash(g.dishes[8])
	var after := g.add_dish(TestUtil.small_start())
	TestUtil.check(after != null and g.label(after) != kept, "...and a new dish takes another (%d, not %d)" % [g.label(after), kept])
	g.leave()
	TestUtil.check(fake.calls_of(SimCommand.DiscardFrozen).size() == 2, "leaving discards what is frozen")


## The pipette and its timer. A game frame is a snapshot taken and `Game.frame`.
func _pipette() -> void:
	var g := _game()
	var first := g.dishes[0]
	var waits: Array[bool] = []
	var answers: Array = []
	g.pipette_wait.connect(func(on: bool) -> void: waits.append(on))
	g.pipette_answered.connect(func(source: Dish, receiver: Dish, moved: int, left: int) -> void: answers.append([source, receiver, moved, left]))
	TestUtil.check(g.paused, "free mode begins paused")

	# The timer: an hour of the simulation's clock.
	g.set_pipette_timer(1.0)
	g.play_at(10000.0)
	fake.speed = 1.0
	_play(g, 3)
	TestUtil.check(not g.paused and waits.is_empty(), "the timer lets the game play until its hours are up")
	fake.jump_clock(3600.0)
	_play(g, 2)
	TestUtil.check(g.paused and g.resume_locked and g.holds.has(&"pipette") and waits == [true], "then the game is held for the pipette")
	g.set_paused(false)
	TestUtil.check(g.paused, "...and nothing else resumes it")

	# A circle with nothing in it.
	var known := added.size()
	g.pipette(first, Vector2(250.0, 0.0), 0.5)
	TestUtil.check(g.holds.stills_world(), "the world stands still while a pipette's answer is awaited")
	_play(g, 4)
	TestUtil.check(added.size() == known and g.pipetting.is_empty() and _said(Strings.t("hud.banner_pipette_empty")) and g.holds.has(&"pipette") and not g.holds.stills_world(), "a circle with no bups makes no dish, and the game still waits for the pipette")

	# Bups moved.
	var ids := fake.add_bups(first.handle, [Vector2(100.0, 0.0), Vector2(101.0, 0.0)])
	_play(g, 2)
	var before := first.population()
	first.watch_bup(ids[0])
	g.pipette(first, Vector2(100.0, 0.0), 5.0)
	_play(g, 4)
	var receiver: Dish = g.dishes[-1]
	var moved: int = answers[0][2] if answers.size() == 1 else 0
	TestUtil.check(answers.size() == 1 and answers[0][0] == first and answers[0][1] == receiver and receiver != first and moved >= 2 and receiver.population() == moved and first.population() == before - moved and answers[0][3] == before - moved, "an answered pipette adds the dish its bups moved to (%d moved)" % moved)
	TestUtil.check(receiver.is_watched(ids[0]) and not first.is_watched(ids[0]), "...and a watched bup stays watched there")
	TestUtil.check(g.old_dish == first and g.holds.has(&"old_dish") and g.paused, "the game holds until the player says what becomes of the old dish")
	g.answer_old_dish(Game.OldDish.FREEZE)
	TestUtil.check(g.old_dish == null and g.dishes == [receiver] and g.frozen.size() == 1 and not g.paused and not g.resume_locked and waits == [true, false], "the answer freezes it, and the pipette having been used the game plays on")

	# At the limit of dishes nothing is pipetted.
	while not g.labels_full():
		g.add_dish(TestUtil.small_start())
	_play(g, 1)
	var asked := fake.calls_of(SimCommand.Pipette).size()
	g.pipette(receiver, Vector2(100.0, 0.0), 5.0)
	TestUtil.check(fake.calls_of(SimCommand.Pipette).size() == asked and g.pipetting.is_empty() and _said(Strings.t("banner.dish_limit")), "with every number held nothing is pipetted, and a notice says why")
	g.leave()


## A saved goal game for the Continue cases. `freeze` and `kill` are indices into the dishes in save order;
## `main` chooses the viewed dish, and `history` gives the dishes samples before the save.
func _continue_made(count: int, freeze := [], main := -1, kill := [], extra_bups := false, history := false) -> Dictionary:
	SaveGame.delete(SCRATCH)
	fake = TestUtil.use_fake_world(self)
	var g := Game.new(false, TestUtil.small_start(), SCRATCH)
	g.begin()
	_play(g, 400)
	g.tracker.index = g.tracker.goals.size()
	while g.dishes.size() < count:
		g.add_dish(TestUtil.small_start())
		_play(g)
	var all := g.dishes.duplicate()
	if extra_bups:
		for d: Dish in all:
			var at: Array = []
			for i in 5:
				at.append(Vector2(float(i), 0.0))
			fake.add_bups(d.handle, at)
	if history:
		g.speed = 100.0
		_play(g, 300)
		g.speed = 1.0
	for i: int in freeze:
		g.freeze(all[i])
	_play(g)
	g.take_answers()
	for i: int in kill:
		fake.kill(all[i].handle)
	_play(g)
	g.in_view = all[main] if main >= 0 and g.dishes.has(all[main]) else g.dishes[-1]
	g.save()
	var saved := SaveGame.read(SCRATCH)
	g.leave()
	return saved


## Continue the save with the indicated zero-based running dishes refused, counting ends for the caller.
func _continue_load(refuse: Array, ended: Array) -> Game:
	var rf := RefusingWorld.new()
	rf.refuse = refuse
	get_root().get_node("SimService").use_backend(rf)
	var g := Game.new(false, TestUtil.small_start(), SCRATCH)
	ended[0] = 0
	g.ended.connect(func(_s: float) -> void: ended[0] += 1)
	notices.clear()
	g.notice.connect(func(text: String, kind: Game.Notice) -> void: notices.append([text, kind]))
	g.begin(true)
	return g


func _continue_labels(entries: Array) -> Array:
	return entries.map(func(entry: Dictionary) -> int: return int(entry["label"]))


func _continue_saved_labels(saved: Dictionary) -> Array:
	if saved.is_empty():
		return []
	var out := _continue_labels(saved["dishes"])
	out.append_array(_continue_labels(saved["frozen"]))
	out.sort()
	return out


func _continue_held(g: Game) -> Array:
	var out: Array = g.dishes.map(func(d: Dish) -> int: return g.label(d))
	out.append_array(g.frozen.map(func(entry: FrozenDish) -> int: return entry.label))
	out.sort()
	return out


## One of three running dishes is refused in every position, including the viewed and newest ones. The same
## refusal is tried with one running dish, and beside dishes already in the freezer. Each refused dish keeps
## its number in the freezer, the next new dish gets a new number, and a save and a later thaw hold every dish.
func _continue_refused() -> void:
	var scenarios := [
		[3, [], 2, 0], [3, [], 2, 1], [3, [], 1, 1], [3, [], 2, 2], [3, [], 0, 0],
		[1, [], 0, 0], [2, [1], 0, 0], [3, [2], 1, 0],
	]
	for scenario: Array in scenarios:
		var saved := _continue_made(scenario[0], scenario[1], scenario[2], [], true)
		var ended := [0]
		var g := _continue_load([scenario[3]], ended)
		var refused_label := int(saved["dishes"][scenario[3]]["label"])
		var pending: FrozenDish = null
		for d: Dish in g.thawing:
			if g.thawing[d].label == refused_label:
				pending = g.thawing[d]
		_play(g, 3)
		TestUtil.check(pending != null and g.frozen.has(pending) and not pending.thawing, "a refused saved dish is in the freezer under its number (%d)" % refused_label)
		TestUtil.check(g.labels_given == int(saved["labels_given"]), "a refused saved dish does not give back its shown number")
		var expected := Strings.t("banner.memory_freezer", [str(refused_label)])
		TestUtil.check(notices.any(func(n: Array) -> bool: return n[0] == expected), "the notice names the refused dish in the freezer")
		var before := _continue_saved_labels(saved)
		g.save()
		var after := SaveGame.read(SCRATCH)
		TestUtil.check(not after.is_empty() and _continue_saved_labels(after) == before, "a save after the refusal holds every saved dish once")
		var n := g.add_dish(TestUtil.small_start())
		TestUtil.check(n != null and g.label(n) == int(saved["labels_given"]) + 1, "the next new dish gets a new number")
		for entry: FrozenDish in g.frozen.duplicate():
			g.thaw(entry)
		_play(g, 6)
		var held := _continue_held(g)
		var all_kept := true
		for number in before:
			all_kept = all_kept and held.has(number)
		TestUtil.check(all_kept, "Continue and a later thaw hold every dish of the save")
		g.leave()


## The less frequent Continue cases: all refused, a save in the load frame, the only dish refused, history,
## and an empty last dish beside a frozen one.
func _continue_refused_more() -> void:
	var ended := [0]
	var saved: Dictionary
	var g: Game
	var after: Dictionary
	var all: Array
	var late: Dictionary
	var usual: Dictionary
	var entry: FrozenDish
	var back: Dish

	# Two dishes, both refused: the game waits, and a save holds each once on the old clock.
	saved = _continue_made(2)
	g = _continue_load([0, 1], ended)
	_play(g)
	TestUtil.check(_continue_labels(g.frozen.map(func(e: FrozenDish) -> Dictionary: return {"label": e.label})) == [1, 2] and not g.dishes.is_empty() and g.dishes.size() == 1 and g.left_empty == g.dishes[0] and ended[0] == 0, "two refused dishes are both in the freezer, and the game waits")
	var expected_many := Strings.t("banner.memory_freezer_many", ["1, 2"])
	TestUtil.check(notices.any(func(n: Array) -> bool: return n[0] == expected_many), "the notice uses the plural freezer wording for two refused dishes")
	g.save()
	after = SaveGame.read(SCRATCH)
	all = _continue_saved_labels(after)
	TestUtil.check(all == [1, 2], "the save after two refusals holds each dish once")
	TestUtil.check(not after.is_empty() and is_equal_approx(float(after["clock"]), float(saved["clock"])), "the save keeps the clock it had")
	g.leave()
	g = _continue_load([], ended)
	_play(g)
	TestUtil.check(g.dishes.size() + g.frozen.size() == 2 and not g.dishes.is_empty() and g.dishes[0].population() > 0 and absf(g.time() - float(saved["clock"])) < 5.0, "Continue without a refusal has both dishes")
	g.leave()

	# A save asked in the frame of the load, before any snapshot.
	saved = _continue_made(3)
	g = _continue_load([1], ended)
	g.save()
	after = SaveGame.read(SCRATCH)
	TestUtil.check(_continue_saved_labels(after) == [1, 2, 3], "a save before any snapshot misses no dish")
	g.leave()

	# The only dish refused: it waits as the empty last dish, and trashing its freezer entry ends the game.
	saved = _continue_made(1)
	g = _continue_load([0], ended)
	g.save()
	after = SaveGame.read(SCRATCH)
	TestUtil.check(not after.is_empty() and _continue_labels(after["dishes"]) == [1] and after["frozen"].is_empty() and is_equal_approx(float(after["clock"]), float(saved["clock"])), "the only refused dish is saved as running again on the old clock")
	_play(g)
	TestUtil.check(ended[0] == 0 and g.left_empty != null, "the only refused dish waits instead of ending")
	if not g.frozen.is_empty():
		g.trash_frozen(g.frozen[0])
	_play(g)
	TestUtil.check(ended[0] == 1, "trashing the only refused dish's freezer entry ends the game")
	g.leave()

	# A refused dish and one frozen at the save have the same history after a later thaw. The save has samples.
	saved = _continue_made(2, [], -1, [], false, true)
	g = _continue_load([0], ended)
	_play(g, 300)
	if not g.frozen.is_empty():
		entry = g.frozen[0]
		g.thaw(entry)
	_play(g, 6)
	if not g.dishes.is_empty():
		back = g.dishes[-1]
		late = back.history.write()
	g.leave()
	_continue_made(2, [0], -1, [], false, true)
	g = _continue_load([], ended)
	_play(g, 300)
	if not g.frozen.is_empty():
		g.thaw(g.frozen[0])
	_play(g, 6)
	if not g.dishes.is_empty():
		back = g.dishes[-1]
		usual = back.history.write()
	TestUtil.check(not late.is_empty() and not usual.is_empty() and late.keys() == usual.keys() and not (late["history"]["pop"] as Array).is_empty(), "the history comparison has the same parts and real samples")
	for key in late:
		TestUtil.check(usual.has(key) and str(late[key]) == str(usual[key]), "the refused and originally frozen dish histories agree (%s)" % key)
	g.leave()

	# An empty last dish beside a frozen one waits as before, and the unfrozen dish takes its place.
	_continue_made(2, [0], -1, [1])
	g = _continue_load([], ended)
	_play(g)
	TestUtil.check(g.left_empty != null and g.thawing.is_empty() and g.frozen.size() == 1 and ended[0] == 0, "an empty last dish beside a frozen one waits as before")
	if not g.frozen.is_empty():
		g.thaw(g.frozen[0])
	_play(g, 6)
	TestUtil.check(g.left_empty == null and g.dishes.size() == 1 and g.dishes[0].population() > 0, "the unfrozen dish takes the empty dish's place")
	g.leave()
	SaveGame.delete(SCRATCH)


## A save that cannot be written says so and keeps the last good file. Leaving takes a pipette's answer before gathering the dishes, with a
## bounded wait when the answer never comes; an asynchronous save asked during a pipette is sent after the answer is taken.
func _failed_saves() -> void:
	SaveGame.delete(SCRATCH)
	var g := _game(true)
	g._save_path = "user://game_test_missing_folder/save.json"
	TestUtil.check(g.save() == Game.Saved.FAILED, "a save path in a folder that does not exist is a failed save")
	g.leave()

	SaveGame.delete(SCRATCH)
	g = _game(true)
	TestUtil.check(g.save() == Game.Saved.WRITTEN, "a good save is written before the failure cases")
	var before := FileAccess.get_file_as_string(SCRATCH)
	fake.fail_save = true
	TestUtil.check(g.save() == Game.Saved.FAILED and FileAccess.get_file_as_string(SCRATCH) == before, "a save_all error is FAILED and leaves the last good file's bytes as they were")
	fake.fail_save = false
	g.leave()

	SaveGame.delete(SCRATCH)
	g = _game(true)
	g.save()
	before = FileAccess.get_file_as_string(SCRATCH)
	fake.unknown_save = true
	TestUtil.check(g.save() == Game.Saved.FAILED and FileAccess.get_file_as_string(SCRATCH) == before, "a blob of no dish of the game is FAILED and does not replace the save")
	fake.unknown_save = false
	g.leave()

	SaveGame.delete(SCRATCH)
	g = _game(true)
	g.tracker.index = g.tracker.goals.size()
	fake.fail_save = true
	var due := g.save(false)
	var pipette_calls := fake.calls_of(SimCommand.Pipette).size()
	var notice_count := notices.size()
	g.pipette(g.dishes[0], Vector2.ZERO, g.dishes[0].radius * 2.0)
	TestUtil.check(fake.calls_of(SimCommand.Pipette).size() == pipette_calls and notices.size() == notice_count, "a pipette is refused while a save is under way, without another notice")
	_play(g, 3)
	TestUtil.check(due == Game.Saved.LATER and g.saving == null and notices.any(func(n: Array) -> bool: return n[0] == Strings.t("hud.save_failed_notice") and n[1] == Game.Notice.ADVICE), "an asynchronous save failure is known in a later frame and emits its advice notice")
	fake.fail_save = false
	g.leave()

	# The pipette's reply is done but has not been taken: leaving takes it, then saves both dishes and every bup once.
	SaveGame.delete(SCRATCH)
	g = _game(true)
	g.tracker.index = g.tracker.goals.size()
	var source: Dish = g.dishes[0]
	fake.add_bups(source.handle, [Vector2(250.0, 250.0), Vector2(-250.0, -250.0)])
	_play(g, 2)
	var total := fake.ids_in(source.handle).size()
	fake.reply_frames = 0
	g.pipette(source, Vector2(250.0, 250.0), 1.0)
	TestUtil.check(not g.pipetting.is_empty(), "the pipette's answer is done but not taken when leaving asks for the save")
	var result := g.save()
	var saved := SaveGame.read(SCRATCH)
	var counts: Array[int] = []
	for entry: Dictionary in saved.get("dishes", []):
		var blob := DishCodec.read_blob(entry["dish"], SaveGame.settings_of(saved))
		counts.append(blob.count() if blob != null else -1)
	var saved_total := 0
	for count: int in counts:
		saved_total += count
	TestUtil.check(result == Game.Saved.WRITTEN and g.pipetting.is_empty() and saved.get("dishes", []).size() == 2 and counts.all(func(count: int) -> bool: return count > 0) and saved_total == total, "leaving takes the pipette and saves both dishes and every bup once (%s, total %d of %d)" % [str(counts), saved_total, total])
	g.leave()

	# A reply that never comes hits the short test limit rather than waiting for ever.
	g = _game(true)
	g.tracker.index = g.tracker.goals.size()
	source = g.dishes[0]
	fake.silent = true
	g.pipette(source, Vector2.ZERO, source.radius * 2.0)
	g.pipette_wait_msec = 1
	var started := Time.get_ticks_msec()
	result = g.save()
	TestUtil.check(result == Game.Saved.FAILED and not g.pipetting.is_empty() and Time.get_ticks_msec() - started < 2000, "a silent pipette makes the save fail at its bounded wait")
	fake.silent = false
	g.leave()

	# An asynchronous save asked during a pipette is not sent until the answer has been taken.
	SaveGame.delete(SCRATCH)
	g = _game(true)
	g.tracker.index = g.tracker.goals.size()
	source = g.dishes[0]
	fake.reply_frames = 4
	var save_calls := fake.calls_of(SimCommand.SaveAll).size()
	g.pipette(source, Vector2.ZERO, source.radius * 2.0)
	due = g.save(false)
	TestUtil.check(due == Game.Saved.LATER and g._save_due and fake.calls_of(SimCommand.SaveAll).size() == save_calls, "a goal's save due during a pipette is deferred, with no SaveAll sent yet")
	_play(g, 1)
	TestUtil.check(not g.pipetting.is_empty() and fake.calls_of(SimCommand.SaveAll).size() == save_calls, "the deferred save still waits while the pipette's answer is pending")
	_play(g, 4)
	TestUtil.check(g.pipetting.is_empty() and fake.calls_of(SimCommand.SaveAll).size() == save_calls + 1, "the frame that takes the pipette sends the deferred save")
	_play(g, 5)
	TestUtil.check(g.saving == null and SaveGame.has_save(SCRATCH), "the deferred save is written when its own answer comes")
	g.leave()

	# A synchronous leave-save that takes the pipette also satisfies a deferred save.
	SaveGame.delete(SCRATCH)
	g = _game(true)
	g.tracker.index = g.tracker.goals.size()
	source = g.dishes[0]
	fake.reply_frames = 0
	g.pipette(source, Vector2.ZERO, source.radius * 2.0)
	due = g.save(false)
	save_calls = fake.calls_of(SimCommand.SaveAll).size()
	result = g.save()
	TestUtil.check(due == Game.Saved.LATER and result == Game.Saved.WRITTEN and not g._save_due and fake.calls_of(SimCommand.SaveAll).size() == save_calls + 1, "a synchronous save that takes the pipette satisfies the deferred save")
	_play(g, 2)
	TestUtil.check(fake.calls_of(SimCommand.SaveAll).size() == save_calls + 1, "the satisfied deferred save is not sent again")
	g.leave()


## A save with no running blobs uses only freezer entries that have a blob. A null entry is not a running dish and cannot be dereferenced;
## a valid sibling can still be written as the running dish on its old clock.
func _null_blob_saves() -> void:
	SaveGame.delete(SCRATCH)
	var g := _game(true)
	var null_entry := FrozenDish.new()
	null_entry.number = g.dishes[0].number
	null_entry.label = g.label(g.dishes[0])
	g.frozen.append(null_entry)
	fake.empty_save = true
	var result := g.save()
	TestUtil.check(result == Game.Saved.NOTHING and not SaveGame.has_save(SCRATCH), "a null-blob freezer entry alone makes the save NOTHING, not a written save")
	fake.empty_save = false
	g.leave()

	SaveGame.delete(SCRATCH)
	g = _game(true)
	var first: Dish = g.dishes[0]
	var second := g.add_dish(TestUtil.small_start())
	_frames(g)
	g.freeze(second)
	_frames(g)
	g.take_answers()
	TestUtil.check(g.frozen.size() == 1 and g.frozen[0].blob() != null, "the valid freezer sibling has a blob")
	var valid: FrozenDish = g.frozen[0]
	null_entry = FrozenDish.new()
	null_entry.number = first.number
	null_entry.label = g.label(first)
	g.frozen.append(null_entry)
	g.in_view = first
	fake.empty_save = true
	result = g.save()
	var saved := SaveGame.read(SCRATCH)
	TestUtil.check(result == Game.Saved.WRITTEN and not saved.is_empty() and saved["dishes"].size() == 1 and int(saved["dishes"][0]["label"]) == valid.label, "the save skips the viewed null entry and writes the valid sibling")
	fake.empty_save = false
	g.leave()


## A running world fails while a pipette, an unfreeze and a save are under way. The failure is said once, all three waits are let go,
## and a failed status that is not alive is only a start-up failure, which the game already handles.
func _world_failed() -> void:
	var g := _game(true)
	fake.reply_frames = 0
	var first := g.dishes[0]
	var second := g.add_dish(TestUtil.small_start())
	_frames(g)
	g.freeze(second)
	_frames(g)
	g.take_answers()
	var entry: FrozenDish = g.frozen[0]
	TestUtil.check(entry.blob() != null, "the unfreeze has a blob before the world fails")
	fake.silent = true  # (no later snapshot or reply can take the waits before the failure is polled)
	g.thaw(entry)
	g.pipette(first, Vector2.ZERO, first.radius * 2.0)
	var due_save := g.save(false)
	var stopped := [0]
	g.world_stopped.connect(func() -> void: stopped[0] += 1)
	fake.status_calls = 0
	fake.fail("the device did not finish")
	for i in 4:
		WorldClient.shared().poll()
	TestUtil.check(stopped[0] == 1 and g.stopped, "a failed and alive world is reported once over several polls")
	TestUtil.check(fake.status_calls == 1, "the world's status is not asked again after the failure")
	TestUtil.check(due_save == Game.Saved.LATER and g.thawing.is_empty() and not entry.thawing and g.frozen.has(entry) and g.pipetting.is_empty() and g.saving == null and not g.holds.stills_world(), "the pipette, unfreeze and save waits are let go, and the freezer keeps its entry")
	var calls := fake.calls.size()
	if g.stopped:
		TestUtil.check(g.save() == Game.Saved.NOTHING, "a stopped game does not ask for a save")
	else:
		TestUtil.check(false, "a stopped game does not ask for a save")
	g.pipette(first, Vector2.ZERO, first.radius * 2.0)
	g.thaw(entry)
	var added := g.add_dish(TestUtil.small_start())
	TestUtil.check(added == null and fake.calls.size() == calls, "a stopped game does not add, thaw or pipette")
	g.leave()

	var h := _game()
	var h_stopped := [0]
	h.world_stopped.connect(func() -> void: h_stopped[0] += 1)
	fake.status_calls = 0
	fake.failed = true
	fake.alive = false
	fake.failure = "the device could not be made"
	for i in 4:
		WorldClient.shared().poll()
	TestUtil.check(h_stopped[0] == 0 and not h.stopped and fake.status_calls == 4, "failed without alive is a start-up failure, not a stopped running world")
	h.leave()


func _play(g: Game, frames := 4) -> void:
	for i in frames:
		WorldClient.shared().poll()
		g.frame(1.0 / 60.0)


## Dishes that die out, the end of the game and the one after it. Resuming deletes a dead dish at the end of the frame, which the test does itself.
func _extinction() -> void:
	var g := _game()
	var first := g.dishes[0]
	var second := g.add_dish(TestUtil.small_start())
	var third := g.add_dish(TestUtil.small_start())
	var died: Array[Dish] = []
	var retired: Array[Dish] = []
	var lasted: Array[float] = []
	var again := [0]
	g.died_out.connect(func(d: Dish) -> void: died.append(d))
	g.retiring.connect(func(d: Dish) -> void: retired.append(d))
	g.ended.connect(func(survived: float) -> void: lasted.append(survived))
	g.begun_again.connect(func() -> void: again[0] += 1)
	_play(g, 2)
	g.play_at(100.0)
	fake.kill(second.handle)
	fake.kill(third.handle)
	_play(g, 2)
	TestUtil.check(g.paused and not g.resume_locked and died.size() == 1 and g.extinct.size() == 2 and g.dishes.size() == 3, "of two dishes that died out one is announced, the other waits its turn, and the game is paused")
	TestUtil.check(_said(Strings.t("hud.banner_dish_extinct", [g.label(died[0])])) and notices[-1][1] == Game.Notice.HELD, "...with a notice that stays")
	var one := died[0]
	g.set_paused(false)
	g._retire_extinct()  # (what resuming asks for, done here at once)
	TestUtil.check(retired == [one] and one.handle < 0 and not g.dishes.has(one) and died.size() == 2 and died[1] != one and g.paused, "resuming deletes it, and pauses on the next")
	g.set_paused(false)
	g._retire_extinct()
	_play(g, 1)
	TestUtil.check(g.dishes == [first] and g.extinct.is_empty() and not g.paused and notices[-1][1] == Game.Notice.CLEARED, "with both gone the game plays on and the notice is cleared")

	# The last running dish dies out with a dish frozen.
	var kept := g.add_dish(TestUtil.small_start())
	_play(g, 2)
	var kept_label := g.label(kept)
	g.freeze(kept)
	_play(g, 3)
	fake.kill(first.handle)
	_play(g, 2)
	TestUtil.check(g.left_empty == first and g.dishes == [first] and g.holds.has(&"empty") and g.resume_locked and lasted.is_empty(), "the last running dish is left empty while one is frozen, and the game cannot be played")
	var places: Array[Dish] = []
	g.place_taken.connect(func(d: Dish) -> void: places.append(d))
	g.thaw(g.frozen[0])
	var back := g.dishes[-1]
	_play(g, 3)
	TestUtil.check(places == [back] and g.dishes == [back] and first.handle < 0 and g.left_empty == null and g.label(back) == kept_label, "an unfrozen dish takes its place, and the empty one goes")
	TestUtil.check(g.paused and not g.resume_locked, "...and the game can be played, and is paused until it is")

	# The last dish dies out with nothing frozen.
	g.in_view = back
	g.play_at(100.0)
	fake.jump_clock(500.0)
	fake.kill(back.handle)
	_play(g, 3)
	TestUtil.check(lasted.size() == 1 and is_equal_approx(lasted[0], back.time - g.began) and lasted[0] >= 500.0, "the last dish's end is the game's, and says how long it lasted")
	g.set_paused(false)
	TestUtil.check(g.holds.has(&"end") and g.paused and g.resume_locked, "...and holds it")

	# Beginning again.
	g.start_again()
	TestUtil.check(again[0] == 1 and g.dishes == [back] and back.number == 1 and g.label(back) == 1 and g.next_number == 2 and g.labels_given == 1 and g.label_of == {1: 1}, "starting again is a new game: its dish is number 1")
	TestUtil.check(is_equal_approx(g.began, g.world_time()) and back.handle >= 0 and not g.holds.has(&"end") and g.paused, "...its clock begins now, and free mode begins paused")
	_play(g, 3)
	TestUtil.check(back.population() > 0 and lasted.size() == 1, "...with bups in it")
	g.leave()


## A dish that is empty or dead while something else is under way.
func _extinction_beside_others() -> void:
	# A pipette that takes every bup of the only dish.
	var g := _game()
	var only := g.dishes[0]
	fake.reply_frames = 4
	g.play_at(100.0)
	g.pipette(only, Vector2.ZERO, only.radius * 2.0)
	var empty_seen := false
	for i in 12:
		_play(g, 1)
		empty_seen = empty_seen or (not g.pipetting.is_empty() and only.is_empty())
		if g.holds.has(&"end"):
			break
	TestUtil.check(empty_seen, "a pipette can leave the only dish empty before its answer comes")
	TestUtil.check(not g.holds.has(&"end") and g.dishes.size() == 2 and g.old_dish == only and g.dishes[1].population() > 0, "...and the game goes on: the bups are in the new dish")
	g.leave()

	# A dead dish trashed, not resumed from.
	g = _game()
	var kept := g.dishes[0]
	var dead := g.add_dish(TestUtil.small_start())
	var retired: Array[Dish] = []
	g.retiring.connect(func(d: Dish) -> void: retired.append(d))
	_play(g, 2)
	g.play_at(100.0)
	fake.kill(dead.handle)
	_play(g, 2)
	TestUtil.check(g.extinct == [dead] and g.paused, "a dish that died out waits to be deleted")
	g.trash(dead)
	TestUtil.check(g.extinct.is_empty() and g.dishes == [kept], "...and waits no more once it is trashed")
	g.set_paused(false)
	g._retire_extinct()
	TestUtil.check(retired.is_empty() and g.dishes == [kept] and not g.paused, "resuming then deletes nothing")
	g.leave()


## A pipette that takes every bup of a dish: the question about the old dish is the only thing said of it. While it is up nothing announces the empty dish
## (no `died_out`, no notice, no pause of its own, nothing in `extinct`); Freeze or Trash then say no more, and Keep running announces it as any dish that
## died out.
func _pipette_takes_everything() -> void:
	for choice: Game.OldDish in [Game.OldDish.KEEP, Game.OldDish.FREEZE, Game.OldDish.TRASH]:
		var name: String = Game.OldDish.find_key(choice)
		var g := _game()
		var source := g.dishes[0]
		var died: Array[Dish] = []
		g.died_out.connect(func(d: Dish) -> void: died.append(d))
		fake.reply_frames = 4
		g.play_at(100.0)
		g.pipette(source, Vector2.ZERO, source.radius * 2.0)
		for i in 12:
			_play(g, 1)
			if g.old_dish != null:
				break
		_play(g, 4)  # (snapshots that show the dish empty come both before and after the answer)
		source.extinct.emit(source)  # (the order the real simulation may take: its snapshot with the count 0 after the answer)
		var extinct_text := Strings.t("hud.banner_dish_extinct", [g.label(source)])
		var said_extinct := func() -> bool: return notices.any(func(n: Array) -> bool: return n[0] == extinct_text)
		TestUtil.check(g.old_dish == source and g.holds.has(&"old_dish") and g.paused, "%s: the question about the emptied dish is up and holds the game" % name)
		TestUtil.check(died.is_empty() and g.extinct.is_empty() and not said_extinct.call(), "%s: while it is up nothing announces the dish's extinction (%d said, %d waiting)" % [name, died.size(), g.extinct.size()])
		g.answer_old_dish(choice)
		_play(g, 3)
		if choice == Game.OldDish.KEEP:
			TestUtil.check(died == [source] and g.extinct == [source] and g.paused and said_extinct.call(), "%s: the dish is then announced as any dish that died out" % name)
			g.set_paused(false)
			g._retire_extinct()
			TestUtil.check(not g.dishes.has(source) and g.dishes.size() == 1 and not g.holds.has(&"end"), "%s: resuming deletes it, and the game goes on with the new dish" % name)
		else:
			TestUtil.check(died.is_empty() and g.extinct.is_empty() and not said_extinct.call() and not g.paused, "%s: nothing more is said of it, and the game plays on" % name)
		g.leave()

	# The new dish dies out too while the question is up: with both empty the game still ends.
	var g := _game()
	var source := g.dishes[0]
	var lasted: Array[float] = []
	g.ended.connect(func(survived: float) -> void: lasted.append(survived))
	fake.reply_frames = 4
	g.play_at(100.0)
	g.pipette(source, Vector2.ZERO, source.radius * 2.0)
	for i in 12:
		_play(g, 1)
		if g.old_dish != null:
			break
	fake.kill(g.dishes[1].handle)
	_play(g, 3)
	g.answer_old_dish(Game.OldDish.KEEP)
	_play(g, 2)
	g.set_paused(false)
	g._retire_extinct()
	_play(g, 2)
	TestUtil.check(lasted.size() == 1 and g.holds.has(&"end"), "with the new dish dead too, keeping the empty one ends the game once the dead one is deleted")
	g.leave()

	# The dish dies out while a pipette's answer is awaited, and the pipette takes nothing or is refused: no question comes, and the dish is announced.
	for refused: bool in [false, true]:
		var h := _game()
		h.add_dish(TestUtil.small_start())
		_play(h, 3)
		var dying := h.dishes[1]
		var said: Array[Dish] = []
		h.died_out.connect(func(d: Dish) -> void: said.append(d))
		fake.reply_frames = 4
		if refused:
			fake.refuse_next(SimCommand.Pipette)
		fake.kill(dying.handle)
		h.pipette(dying, Vector2.ZERO, dying.radius * 2.0)
		TestUtil.check(h.pipetting_from(dying), "(the pipette's answer is awaited)")
		_play(h, 12)
		TestUtil.check(h.pipetting.is_empty() and h.old_dish == null and said == [dying] and h.extinct == [dying] and h.paused, "a dish that died out under a pipette that %s is announced once the answer is in (%d said)" % ["was refused" if refused else "took nothing", said.size()])
		h.leave()


## A goal completed, and the save it asks for, read back by another game.
func _goals_and_save() -> void:
	SaveGame.delete(SCRATCH)
	var g := _game(true)
	var d := g.dishes[0]
	var completed: Array[Goal] = []
	g.goal_completed.connect(func(goal: Goal) -> void: completed.append(goal))
	TestUtil.check(not g.paused and not g.tools_unlocked() and is_equal_approx(g.settings.upkeep_factor, 1.0), "goal mode begins playing, with the tools locked")
	var goal := g.tracker.current()
	var at: Array = []
	for i in GoalTracker.POP_TARGET:
		at.append(Vector2(float(i % 40), float(i / 40)))
	fake.add_bups(d.handle, at)
	fake.hold_worker = true
	_play(g, 2)
	TestUtil.check(completed == [goal] and g.paused and g.tools_unlocked() and _said(Strings.t("hud.banner_complete", [goal.title])), "a goal completed pauses the game, says so and unlocks the tools")
	TestUtil.check(is_equal_approx(g.settings.upkeep_factor, Dish.GOAL_UPKEEP_FACTOR), "...and staying alive costs more")
	TestUtil.check(g.saving != null and g.holds.stills_world() and not SaveGame.has_save(SCRATCH), "its save waits for the simulation")
	fake.release_worker()
	_play(g, 3)
	TestUtil.check(g.saving == null and not g.holds.stills_world() and SaveGame.has_save(SCRATCH), "...and is written when the answer has come")
	var bups := d.population()
	var played := g.time()
	g.leave()

	fake = TestUtil.use_fake_world(self)
	var loaded := Game.new(false, TestUtil.small_start(), SCRATCH)
	loaded.begin(true)
	_play(loaded, 2)
	TestUtil.check(loaded.dishes.size() == 1 and loaded.in_view == loaded.dishes[0] and loaded.in_view.population() == bups and loaded.tracker.index == 1 and absf(loaded.time() - played) < 1.0, "a game begun from the save has its dish, goals and clock (%s, was %s)" % [loaded.time(), played])
	loaded.leave()
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string("not a save")
	file.close()
	fake = TestUtil.use_fake_world(self)
	var fresh := Game.new(false, TestUtil.small_start(), SCRATCH)
	fresh.begin(true)
	TestUtil.check(fresh.dishes.size() == 1 and fresh.tracker.index == 0, "one that cannot be read begins a new game")
	fresh.leave()
	SaveGame.delete(SCRATCH)
