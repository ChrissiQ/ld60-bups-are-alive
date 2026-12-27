extends SceneTree
## Run: godot --headless --path . -s tests/view_choice_test.gd
## The game moves the main view on its own only so that something is on screen when the dish in view goes (frozen, trashed, died out); it never
## moves it off a dish the player chose, and never later, when an answer from the simulation comes (FakeWorld answers 4 frames after its command).
##
## Expected values [derived from the rule]:
##  - Three dishes, the first in view. It is frozen: the view goes to the one after it at once (the first has no one before it). The player then
##    picks the third, before the freeze has answered; once it has, and after an unfreeze asked meanwhile has shown its dish, the third is in view.
##  - A pipette from the first dish makes a second one when its answer comes: when the player is still looking at the first, the view goes to the
##    new dish; when they chose another dish while the answer was awaited, it stays on that dish and the new dish is parked, with its question asked.
##  - A dish out of view that dies out pauses the game and says which dish, with the view on the dish the player chose; resuming deletes it and the
##    view is still on that dish. A dish in view that dies out is the one shown, and resuming moves the view to its neighbour.
##  - A pipette that takes every bup of a dish: the view is on the new dish (or on the dish the player chose meanwhile), the question about the old one is
##    the only thing said of it, and the view does not move to it. Freeze and Trash say no more; Keep running announces it as a dish that died out, and
##    resuming goes back to the dish the view was on.
##  - The question about the old dish counts the bups it has left after the pipette, even when its answer comes before the snapshot that shows them.
##  - A dead dish that is trashed, not resumed from, leaves nothing behind: when another dies out later, resuming goes back to the dish in view
##    then, whether the dish in view at the first death still runs or not.


func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	var fake := TestUtil.use_fake_world(self)
	fake.reply_frames = 4
	var chosen := TestUtil.small_start()
	chosen.bups = 40
	chosen.nutrient_density = 40
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	var first: Dish = m.dish
	var second: Dish = m.game.add_dish(chosen)
	var third: Dish = m.game.add_dish(chosen)
	for i in 3:
		await process_frame

	# A freeze that answers late, and an unfreeze after it.
	m.freeze_dish(first)
	TestUtil.check(m.dish == second and m.game.dishes.size() == 2, "freezing the dish in view brings its neighbour into view at once")
	m.set_main_dish(third)
	for i in 8:
		await process_frame
	TestUtil.check(m.game.frozen.size() == 1 and not (m.game.frozen[0].reply as SimReply).value() == null, "the freeze has answered")
	TestUtil.check(m.dish == third, "the freeze's answer leaves the view on the dish chosen after the freeze")
	m.game.thaw(m.game.frozen[0])
	m.set_main_dish(second)
	for i in 8:
		await process_frame
	TestUtil.check(m.game.dishes.size() == 3 and m.game.frozen.is_empty(), "the unfrozen dish is among the running ones")
	TestUtil.check(m.dish == second, "an unfrozen dish showing up leaves the view on the dish chosen meanwhile")

	# A pipette whose answer comes after the player chose another dish.
	var home: Dish = m.dish
	var other: Dish = third
	var at: Array = []
	for i in 6:
		at.append(Vector2(i * 4.0, 0.0))
	fake.add_bups(home.handle, at)
	await process_frame
	m.game.pipette(m.dish, Vector2(8.0, 0.0), 30.0)
	m.set_main_dish(other)
	var count: int = m.game.dishes.size()
	for i in 8:
		await process_frame
	TestUtil.check(m.game.dishes.size() == count + 1 and m.game.old_dish == home, "the pipette made its dish and asks about the old one")
	TestUtil.check(m.dish == other, "the pipette's answer leaves the view on the dish chosen while it was awaited")
	var made: Dish = m.game.dishes.back()
	TestUtil.check(made.is_parked() and not m.view_of(made).visible, "...and the new dish waits parked")
	m._answer_old_dish("keep")
	# The same pipette with the player still on the dish it was made in: the view follows the bups.
	m.set_main_dish(home)
	fake.add_bups(home.handle, at)
	await process_frame
	m.game.pipette(m.dish, Vector2(8.0, 0.0), 30.0)
	for i in 8:
		await process_frame
	TestUtil.check(m.dish == m.game.dishes.back() and m.dish != home, "a pipette answered while the player is still on its dish brings the new dish into view")
	m._answer_old_dish("keep")

	# A dish out of view that dies out.
	m.set_main_dish(home)
	var dying: Dish = m.game.dishes.filter(func(d: Dish) -> bool: return d != home)[0]
	var its_view: DishView = m.view_of(dying)
	fake.kill(dying.handle)
	for i in 8:
		await process_frame
	TestUtil.check(m.game.extinct.has(dying) and m.game.paused and m.banner.text == Strings.t("hud.banner_dish_extinct", [m.game.labels[dying]]), "a dish out of view that dies out pauses the game and says which")
	TestUtil.check(m.dish == dying, "...and brings it into view, wherever the view was (a surprise, not the player's doing)")
	m.toolbar.set_paused(false)
	for i in 4:
		await process_frame
	TestUtil.check(not m.game.dishes.has(dying) and not is_instance_valid(its_view) and m.dish == home, "resuming deletes it and the view goes back to the dish the player chose")

	# The dish in view dying out is the one shown, and its neighbour comes into view when play resumes.
	var before: int = m.game.dishes.size()
	fake.kill(home.handle)
	for i in 8:
		await process_frame
	TestUtil.check(m.game.extinct.has(home) and m.dish == home and m.game.paused, "the dish in view dying out is the one shown")
	m.toolbar.set_paused(false)
	for i in 4:
		await process_frame
	TestUtil.check(m.game.dishes.size() == before - 1 and m.dish != home and m.game.dishes.has(m.dish), "resuming moves the view to a dish that is there")

	# A dead dish trashed, then another death.
	for gone: bool in [false, true]:
		while m.game.dishes.size() < 5:
			m.game.add_dish(chosen)
		for i in 3:
			await process_frame
		var at_first: Dish = m.game.dishes[0]
		var trashed: Dish = m.game.dishes[1]
		var dead: Dish = m.game.dishes[2]
		var looked_at: Dish = m.game.dishes[4]  # (not beside the dead one, whose neighbour the view would go to)
		m.set_main_dish(at_first)
		fake.kill(trashed.handle)
		for i in 8:
			await process_frame
		TestUtil.check(m.dish == trashed, "the first dish that dies out is brought into view")
		m.game.trash(trashed)
		if gone:
			m.game.trash(at_first)
		m.toolbar.set_paused(false)
		m.set_main_dish(looked_at)
		fake.kill(dead.handle)
		for i in 8:
			await process_frame
		TestUtil.check(m.dish == dead, "...and so is the next")
		m.toolbar.set_paused(false)
		for i in 4:
			await process_frame
		TestUtil.check(not m.game.dishes.has(dead) and m.dish == looked_at, "resuming goes back to the dish in view at the second death, with the one in view at the first %s" % ("gone" if gone else "still running"))

	# A pipette that takes every bup of the dish in view, and one that leaves some.
	fake.reply_frames = 4
	for choice: String in ["keep", "freeze", "trash"]:
		while m.game.dishes.size() < 3:
			m.game.add_dish(chosen)
		for i in 3:
			await process_frame
		var emptied: Dish = m.game.dishes[0]
		m.set_main_dish(emptied)
		fake.add_bups(emptied.handle, [Vector2(1.0, 0.0)])
		await process_frame
		var extinct_text := Strings.t("hud.banner_dish_extinct", [m.game.labels[emptied]])
		m.toolbar.set_paused(false)
		m.game.pipette(emptied, Vector2.ZERO, 1e5)
		for i in 12:
			await process_frame
		var receiver: Dish = m.game.dishes.back()
		TestUtil.check(m.game.old_dish == emptied and m.old_dish_dialog.visible and m.dish == receiver and receiver != emptied, "%s: a pipette that takes every bup brings the new dish into view and asks about the old one" % choice)
		TestUtil.check(m.banner.text != extinct_text and m.game.extinct.is_empty() and m.dish == receiver, "%s: ...and nothing announces the empty dish or moves the view, while the question is open" % choice)
		m._answer_old_dish(choice)
		for i in 4:
			await process_frame
		if choice == "keep":
			TestUtil.check(m.game.extinct == [emptied] and m.banner.text == extinct_text and m.dish == emptied and m.game.paused, "keep: the empty dish is then announced, and shown, as any dish that died out")
			m.toolbar.set_paused(false)
			for i in 4:
				await process_frame
			TestUtil.check(not m.game.dishes.has(emptied) and m.dish == receiver, "keep: resuming deletes it and the view goes back to the new dish")
		else:
			TestUtil.check(m.banner.text != extinct_text and m.game.extinct.is_empty() and m.dish == receiver and not m.game.dishes.has(emptied), "%s: nothing more is said of it" % choice)
	# A pipette whose answer comes before the snapshot that has its effect: the question counts the bups left after it.
	fake.reply_frames = 0
	var counted: Dish = m.game.dishes[0]
	m.set_main_dish(counted)
	var kept_at: Array = [Vector2(250.0, 0.0), Vector2(251.0, 0.0), Vector2(252.0, 0.0)]
	fake.kill(counted.handle)
	fake.add_bups(counted.handle, kept_at + [Vector2(1.0, 0.0), Vector2(2.0, 0.0)])
	for i in 3:
		await process_frame
	m.game.pipette(counted, Vector2.ZERO, 20.0)
	await process_frame
	var left_after: int = fake.ids_in(counted.handle).size()
	TestUtil.check(left_after == 3, "the pipette left 3 bups in the dish (%d)" % left_after)
	TestUtil.check(m.old_dish_dialog.visible and m.old_dish_dialog.dialog_text == Strings.t("hud.old_text", [2, m.game.labels[m.game.dishes.back()], 3]), "the question counts the bups left after the pipette, not those the newest snapshot shows (%s)" % m.old_dish_dialog.dialog_text)
	m._answer_old_dish("keep")
	fake.reply_frames = 4
	# The same with the player on another dish when the answer comes: the view stays on it.
	while m.game.dishes.size() < 3:
		m.game.add_dish(chosen)
	for i in 3:
		await process_frame
	var taken: Dish = m.game.dishes[0]
	var chosen_dish: Dish = m.game.dishes[1]
	m.set_main_dish(taken)
	fake.add_bups(taken.handle, [Vector2(1.0, 0.0)])
	await process_frame
	m.game.pipette(taken, Vector2.ZERO, 1e5)
	m.set_main_dish(chosen_dish)
	for i in 12:
		await process_frame
	TestUtil.check(m.game.old_dish == taken and m.dish == chosen_dish and m.game.extinct.is_empty(), "a pipette that takes every bup leaves the view on the dish the player chose meanwhile")
	m._answer_old_dish("trash")
	await process_frame
	TestUtil.check(m.dish == chosen_dish and m.game.extinct.is_empty(), "...also once the old dish is trashed")
	m.queue_free()
	await process_frame
	TestUtil.finish(self, "VIEW CHOICE TESTS OK")
