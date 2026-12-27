extends SceneTree
## Run: godot --headless --path . -s tests/refused_dish_test.gd
## A dish the simulation refuses for want of room (a new dish, an unfrozen one, a pipette's), on the game screen over FakeWorld: every holder
## of the dish lets go of it and nothing reads it after it is freed, and a refusal that comes after the dish was trashed is not the next
## dish's.
##
## Expected values [derived from main.gd, dish_view.gd and WorldClient: a refusal lets the dish's handle go (`WorldClient.poll`) and
## `Main._on_refused` takes the dish out of the set the way a trash does, with no RemoveDish (the world never had it); a handle is never
## given out again, so a refusal of a trashed dish reaches no dish of the screen]:
##  - The game's own first dish, refused as it is added, stays as the screen's dish with no handle: the screen says why and its shown number goes
##    back to be handed out again.
##  - A dish refused as it is added is gone a frame later: not in `dishes` or the strip or the labels, its node freed, its handle let go of by the
##    client and no command sent for it but its AddDish; the main view stays where it was and the screen says why.
##  - The same when the dish had been brought into the main view before the refusal came: the view goes to a neighbour.
##  - A refusal of a dish that was trashed before the refusal came leaves the dish added after it alone: it stays in the set, keeps its own
##    handle and is shown by the world as its own.
##  - A refused new dish's shown number is handed out again (those numbers keep no gap for a dish the world never ran).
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
	fake.refuse_next(SimCommand.AddDish)
	var own: Node = TestUtil.game_screen(self, chosen)
	for i in 5:
		await process_frame
	TestUtil.check(own.dish.handle == -1, "the game's first dish keeps its place, with no handle")
	TestUtil.check(own.banner.text == Strings.t("banner.memory_budget"), "...and the screen says why (%s)" % own.banner.text)
	TestUtil.check(own._labels_given == 0, "...and its number goes back to be handed out again (%d given)" % own._labels_given)
	own.queue_free()
	for i in 2:
		await process_frame

	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	var first: DishView = m.dish
	m.toolbar.set_paused(false)
	var kept: DishView = m.add_dish(chosen)
	for i in 3:
		await process_frame
	TestUtil.check(m.dishes.size() == 2, "two dishes running")

	# A dish refused as it is added.
	fake.refuse_next(SimCommand.AddDish)
	var refused: DishView = m.add_dish(chosen)
	var refused_handle: int = refused.handle
	TestUtil.check(m.dishes.size() == 3 and refused_handle >= 0, "the dish is in the set until the world says no")
	for i in 3:
		await process_frame
	TestUtil.check(not is_instance_valid(refused), "a refused dish's node is freed")
	TestUtil.check(m.dishes.size() == 2 and m.dish == first and m.dish_strip.count() == 2 and not m._dish_numbers.has(refused), "...it is in no list of the screen and the view stays (%d dishes, %d tabs)" % [m.dishes.size(), m.dish_strip.count()])
	TestUtil.check(not WorldClient.shared().handles().has(refused_handle) and fake.calls_of(SimCommand.RemoveDish).is_empty(), "...its handle is let go of and no RemoveDish was sent for a dish the world never had")
	TestUtil.check(m.banner.text == Strings.t("banner.memory_budget"), "...and the screen says why (%s)" % m.banner.text)
	TestUtil.check(m._labels_given == 2, "...and its number goes back to be handed out again (%d given)" % m._labels_given)
	for i in 5:
		await process_frame
	TestUtil.check(m.dishes.size() == 2 and is_instance_valid(first) and is_instance_valid(kept) and kept.handle >= 0, "later frames change nothing")

	# A dish brought into the main view before the refusal comes.
	fake.refuse_next(SimCommand.AddDish)
	var viewed: DishView = m.add_dish(chosen)
	m.set_main_dish(viewed)
	for i in 3:
		await process_frame
	TestUtil.check(not is_instance_valid(viewed) and m.dishes.size() == 2 and m.dishes.has(m.dish) and is_instance_valid(m.dish) and m.dish.handle >= 0, "a refused dish that was the main view's leaves the view to a neighbour (%d dishes)" % m.dishes.size())
	for i in 3:
		await process_frame
	m.set_main_dish(first)
	await process_frame

	# A refusal that comes after the dish was trashed.
	fake.refuse_next(SimCommand.AddDish)
	var gone: DishView = m.add_dish(chosen)
	var handle: int = gone.handle
	m.trash_dish(gone)
	gone.free()  # (a node leaves the tree at the end of the frame; here at once, as a frame later would, before the refusal is taken)
	var next: DishView = m.add_dish(chosen)
	TestUtil.check(next.handle != handle, "a trashed dish's handle is never given out again (%d, %d)" % [next.handle, handle])
	for i in 4:
		await process_frame
	TestUtil.check(is_instance_valid(next) and m.dishes.has(next) and WorldClient.shared().handles().has(next.handle), "a refusal of the dish before it does not take the next dish (%s)" % [m.dishes.size()])
	TestUtil.check(m.banner.text != Strings.t("banner.memory_budget") and fake.handles().has(next.handle), "...and says nothing: the world has it")
	TestUtil.finish(self, "OK refused_dish_test")
