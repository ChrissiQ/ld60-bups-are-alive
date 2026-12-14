extends SceneTree
## Run: godot --headless --path . -s tests/refused_dish_test.gd
## A dish the simulation refuses for want of room (a new dish, an unfrozen one, a pipette's), on the game screen over FakeWorld: every holder
## of the dish lets go of it and nothing reads it after it is freed, and a refusal that comes after its row went to another dish is not that
## dish's.
##
## Expected values [derived from main.gd, dish.gd and WorldClient: a refusal frees the dish's row (`WorldClient.poll`) and `Main._on_refused`
## takes the dish out of the set the way a trash does, with no REMOVE_DISH (the world never had it); the simulation stamps each refusal with the
## epoch the row was handed out under, so one that is of an earlier dish of the row is dropped by the client]:
##  - The game's own first dish, refused as it is added, stays as the screen's dish with its row free: the screen says why and its number goes
##    back to be handed out again.
##  - A dish refused as it is added is gone a frame later: not in `dishes` or the strip or the labels, its node freed, its row free in the
##    client and no command sent for it but its ADD_DISH; the main view stays where it was and the screen says why.
##  - The same when the dish had been brought into the main view before the refusal came: the view goes to a neighbour.
##  - A refusal of a dish that was trashed and whose row was given to another dish before the refusal came leaves that dish alone: it stays in
##    the set, keeps its row and is shown by the world as its own.
##  - A refused new dish's number is handed out again (the numbers shown keep no gap for a dish the world never ran).
##  - Nothing is left holding the refused dish: a further snapshot changes nothing.

func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	var fake := TestUtil.use_fake_world(self)
	var chosen := TestUtil.small_start()
	chosen.bups = 40
	chosen.nutrient_density = 40

	# The game's own first dish, refused as it is added.
	fake.refuse_next(SimCommand.KIND_ADD_DISH)
	var own: Node = TestUtil.game_screen(self, chosen)
	for i in 5:
		await process_frame
	TestUtil.check(own.dish.row == -1, "the game's first dish keeps its place with its row free")
	TestUtil.check(own.banner.text == Strings.t("banner.memory_budget"), "...and the screen says why (%s)" % own.banner.text)
	TestUtil.check(own._labels_given == 0, "...and its number goes back to be handed out again (%d given)" % own._labels_given)
	own.queue_free()
	for i in 2:
		await process_frame

	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	var first: Dish = m.dish
	m.toolbar.set_paused(false)
	var kept: Dish = m.add_dish(chosen)
	for i in 3:
		await process_frame
	TestUtil.check(m.dishes.size() == 2, "two dishes running")

	# A dish refused as it is added.
	fake.refuse_next(SimCommand.KIND_ADD_DISH)
	var refused: Dish = m.add_dish(chosen)
	var refused_row: int = refused.row
	TestUtil.check(m.dishes.size() == 3 and refused_row >= 0, "the dish is in the set until the world says no")
	for i in 3:
		await process_frame
	TestUtil.check(not is_instance_valid(refused), "a refused dish's node is freed")
	TestUtil.check(m.dishes.size() == 2 and m.dish == first and m.dish_strip.count() == 2 and not m._dish_numbers.has(refused), "...it is in no list of the screen and the view stays (%d dishes, %d tabs)" % [m.dishes.size(), m.dish_strip.count()])
	TestUtil.check(not WorldClient.shared().rows().has(refused_row) and fake.calls_of(SimCommand.KIND_REMOVE_DISH).is_empty(), "...its row is free and no REMOVE_DISH was sent for a dish the world never had")
	TestUtil.check(m.banner.text == Strings.t("banner.memory_budget"), "...and the screen says why (%s)" % m.banner.text)
	TestUtil.check(m._labels_given == 2, "...and its number goes back to be handed out again (%d given)" % m._labels_given)
	for i in 5:
		await process_frame
	TestUtil.check(m.dishes.size() == 2 and is_instance_valid(first) and is_instance_valid(kept) and kept.row >= 0, "later frames change nothing")

	# A dish brought into the main view before the refusal comes.
	fake.refuse_next(SimCommand.KIND_ADD_DISH)
	var viewed: Dish = m.add_dish(chosen)
	m.set_main_dish(viewed)
	for i in 3:
		await process_frame
	TestUtil.check(not is_instance_valid(viewed) and m.dishes.size() == 2 and m.dishes.has(m.dish) and is_instance_valid(m.dish) and m.dish.row >= 0, "a refused dish that was the main view's leaves the view to a neighbour (%d dishes)" % m.dishes.size())
	for i in 3:
		await process_frame
	m.set_main_dish(first)
	await process_frame

	# A refusal that comes after the row went to another dish.
	fake.refuse_next(SimCommand.KIND_ADD_DISH)
	var gone: Dish = m.add_dish(chosen)
	var row: int = gone.row
	m.trash_dish(gone)
	gone.free()  # (a node leaves the tree at the end of the frame; here at once, as a frame later would, before the refusal is taken)
	var next: Dish = m.add_dish(chosen)
	TestUtil.check(next.row == row, "the row came to the next dish at once (%d, %d)" % [next.row, row])
	for i in 4:
		await process_frame
	TestUtil.check(is_instance_valid(next) and m.dishes.has(next) and next.row == row and WorldClient.shared().rows().has(row), "a refusal of the dish before it does not take the row's new dish (%s)" % [m.dishes.size()])
	TestUtil.check(m.banner.text != Strings.t("banner.memory_budget") and fake.rows().has(row), "...and says nothing: the world has it")
	TestUtil.finish(self, "OK refused_dish_test")
