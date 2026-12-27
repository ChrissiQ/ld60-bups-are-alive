extends SceneTree
## Run: godot --headless --path . -s tests/game_test.gd
## The Game's rules with no screen, on a FakeWorld: a Game is made, called as a screen would call it, and its signals and state are read.

const SCRATCH := "user://game_test_save.json"

var fake: FakeWorld
var added: Array[Dish] = []
var notices: Array = []  ## [text, kind] of each notice


func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	_registry()
	_limits()
	_freezer()
	TestUtil.finish(self, "OK game_test")


## A new game in free mode on a fresh FakeWorld, its first snapshot taken.
func _game() -> Game:
	fake = TestUtil.use_fake_world(self)
	added.clear()
	notices.clear()
	var g := Game.new(true, TestUtil.small_start())
	_listen(g)
	g.begin_new()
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
