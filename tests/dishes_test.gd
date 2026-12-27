extends SceneTree
## Run: godot --headless --path . -s tests/dishes_test.gd
## Several dishes on the game screen (free mode), over FakeWorld (a small world kept on the main thread:
## SimService.use_backend): a second dish runs beside the main one, has a thumbnail in the strip, and a click on it brings it into the main
## view (the graph, the panels and the camera follow); dishes that die out; the pipette, whose answer comes a frame later; its timer.
##
## Expected values [derived from the rules in game.gd and FakeWorld; the fake's clock starts at 3,661 s and
## each frame stands for 1/60 s of real time, times the speed]:
##  - A second dish joins the set and the strip (2 tabs); every dish sits at the origin and only the main view's dish is shown (the
##    other is parked: hidden, not processing, nothing made to draw); the next-dish step wraps. A dish has one overlay (DishOverlay)
##    whether it was shown from the start or first shown later: an overlay made twice leaves one that is never drawn again, and the
##    strike's flash stays on it [derived].
##  - Dishes of 100 bups (every mean 10) and 300 bups (every mean 20) show a speed of (100 x 10 + 300 x 20) / 400 = 17.5 in the
##    all-dishes section, with 2 dishes and 400 bups [derived].
##  - The source tool: a click selects nothing at once (the world's copy has not come), and the source placed once it has (1-2 frames).
##  - Dishes are shown by 1 to Game.MAX_DISHES (999) in turn. With 998 running and one frozen every number is held: add and pipette are refused
##    with banner.dish_limit, the dish actions show the warning, and nothing changes (dish count, next world number, no AddDish or Pipette
##    sent). Trashing dish 8 (after the frozen 7) frees 8: the next dish is shown by 8, not 7, its founders' ids are none of the ids alive
##    before, its world number is its own, and no number is above 999. The frozen dish unfreezes with every number in use (999 running).
##    Trashing the 501st dish of the strip frees its number for a pipette: while its answer is awaited no dish can be added, and its new
##    dish is shown by that number.
##  - Whether a dish was zoomed or panned by hand is kept for each dish: a change of the window's size frames the dish in view again only if it was not.
##  - The dishes have one clock: their times are equal after any frame, and both move while the game runs.
##  - A dish that dies out (FakeWorld.kill) out of view: the game pauses on it with banner "DISH 2 EXTINCT", one `extinct`
##    signal however many snapshots say so; resuming sends one RemoveDish for it and deletes it; the view goes to the dish before it
##    (or back to the one being looked at); number 2 is not reused (not all 999 have been handed out).
##    The top bar then reads no bups and the averages of an empty dish, not the figures the dish had; before a snapshot has shown a dish it shows none.
##  - The last dish dying out ends the game: the end dialog, and neither the pause button nor Space resumes; starting again strikes
##    a dish afresh (bups once a snapshot shows it).
##  - The pipette at (18, 0) with radius 30 over 10 bups at (4i, 0), 5 at (200 + i, 100), a parent at (300, 0) and its child
##    "Zed" at (12, 0) (watched) moves the 10 and the child: 11 in the new dish, 6 left of 17. Until its answer (one frame) the world waits
##    quietly (paused set_time, no input). Then the new dish is in view, of the world number the answer gives (past every dish the world
##    has had: the family tree's home of the moved bups) and shown by a number of its own, at the world's time, its history from
##    then; the child keeps its id, its name and its line [parent, child] and its place on the watch list (now the new dish's); the old
##    dish's question is up; the panel's line names the new dish; the old dish's lineage says 1 bup of the parent's line lives in dish 2.
##    The new dish is sent its source's settings (bloom 0.25, feed 7) in one SetParams.
##    A circle with no bups makes no dish: one RemoveDish for the empty new dish and "No bups there". A pipette the memory budget refuses
##    shows banner.memory_budget once and makes no dish.
##  - With the timer at 1 h and 1 s to go, at x100 (1.67 s a frame) the game pauses for the pipette within 20 frames and says so;
##    Space and a speed button do not resume; an empty pipette does not; one that moves bups holds the game until its question is answered,
##    and the answer resumes play.
##  - A game left while a pipette's answer is awaited takes the pipette's new dish out of the world with its own.
##  - A dish added while a pipette's answer is awaited takes another number than the one the simulation gives the new dish, and one
##    added after the answer takes a third.
##  - A size chosen for one dish goes to that dish; a layer key works with its buttons hidden; Follow centres the bup in the stage.
##  - The graph puts a dish's samples where the world took them: a history begun at world time 3,661 s with samples taken at 3,720.4,
##    3,840.2, 3,960.9 and 4,080.3 s (after the steps that crossed 3,720, 3,840, 3,960 and 4,080) shows them at 59, 179, 299 and 419 s of
##    the dish's own time, in the last-24-hours view and the whole-run view alike; with every dish together, in a game begun at 3,000 s,
##    at 720, 840, 960 and 1,080 s.

const EXTINCT_BANNER := "hud.banner_dish_extinct"


func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	var fake := TestUtil.use_fake_world(self)
	var chosen := TestUtil.small_start()
	chosen.bups = 40
	chosen.nutrient_density = 40
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	var first: Dish = m.dish
	TestUtil.check(m.game.dishes.size() == 1 and not m.dish_strip.visible, "one dish: no strip")
	m.toolbar.set_paused(false)
	var other: Dish = m.game.add_dish(chosen)
	TestUtil.check(m.game.dishes.size() == 2 and m.dish == first and m.dish_strip.visible and m.dish_strip.count() == 2, "a second dish joins the set and shows in the strip; the main view stays")
	TestUtil.check(m.view_of(other).position == Vector2.ZERO and m.view_of(first).position == Vector2.ZERO, "every dish sits at the screen's origin (what is drawn is in the main dish's own coordinates)")
	TestUtil.check(m.view_of(first).visible and not m.view_of(other).visible and other.is_parked() and not m.view_of(other).can_process() and m.view_of(other).drawing.bups_mesh == null, "only the dish in the main view is shown; the other is parked, does nothing a frame and has made nothing to draw")
	TestUtil.check(_overlays(m.view_of(first)) == 1, "the shown dish has one overlay: what it draws is made once (it has %d)" % _overlays(m.view_of(first)))
	m._step_dish(1)
	TestUtil.check(m.dish == other, "the next-dish step goes to the second dish")
	TestUtil.check(_overlays(m.view_of(other)) == 1, "a parked dish makes what it draws once, when it is first shown (it has %d overlays)" % _overlays(m.view_of(other)))
	m._step_dish(1)
	TestUtil.check(m.dish == first, "the next-dish step wraps to the first")
	m._step_dish(-1)
	TestUtil.check(m.dish == other, "the previous-dish step wraps to the last")
	m.set_main_dish(first)
	await process_frame
	var t0 := other.time
	var t1 := first.time
	for i in 30:
		await process_frame
	TestUtil.check(other.time > t0 and first.time > t1, "both dishes run (%.2f and %.2f s)" % [other.time - t0, first.time - t1])
	TestUtil.check(other.population() == 40, "the other dish has its bups (%d)" % other.population())
	TestUtil.check(other.time == first.time, "the dishes keep one clock (%.2f and %.2f s)" % [other.time, first.time])
	m.set_main_dish(other)
	TestUtil.check(m.dish == other and m.graph.dish == other and m.game.dishes.has(other), "a choice brings the other dish into the main view, with the graph and the watch list")
	TestUtil.check(m.camera.position.distance_to(m.view_of(other).global_position) <= other.radius, "the camera is on it")
	m.dish_strip.dish_chosen.emit(first)
	TestUtil.check(m.dish == first and m.camera.position.distance_to(m.view_of(first).global_position) <= first.radius, "the strip's click brings the first back")
	m.set_main_dish(other)
	await process_frame
	m.set_main_dish(first)
	await process_frame
	var views := fake.calls_of(SimCommand.SetView)
	TestUtil.check(not views.is_empty() and int(views[-1].view.dish) == first.handle, "a dish back in view tells the world afresh what it shows (the last view asked is of it)")

	# A dish that dies out: the game pauses on it and says so; resuming deletes it and goes to the dish before it.
	var third: Dish = m.game.add_dish(chosen)
	await process_frame
	TestUtil.check(m.game.dishes.size() == 3 and m.dish == first, "three dishes before one dies out")
	var signals := [0]
	other.extinct.connect(func(_d: Dish) -> void: signals[0] += 1)
	var other_handle: int = other.handle
	var other_view: DishView = m.view_of(other)
	fake.kill(other_handle)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.paused and m.dish == other and m.banner.text == Strings.t(EXTINCT_BANNER, [2]), "a dish that dies out out of view: the game pauses, shows it and says which (%s)" % m.banner.text)
	TestUtil.check(m.game.dishes.size() == 3 and not m.toolbar.resume_locked, "...and it stays until play is resumed")
	TestUtil.check(signals[0] == 1, "it says so once, though every snapshot since has it extinct (%d)" % signals[0])
	var removes_before := fake.calls_of(SimCommand.RemoveDish).size()
	m.toolbar.set_paused(false)
	TestUtil.check(m.game.dishes.has(other), "(resuming deletes it a moment later)")
	for i in 3:
		await process_frame
	var removed := fake.calls_of(SimCommand.RemoveDish).slice(removes_before)
	TestUtil.check(m.game.dishes.size() == 2 and not m.game.dishes.has(other) and not is_instance_valid(other_view), "resuming deletes the dish")
	TestUtil.check(removed.size() == 1 and removed[0].dish == other_handle and not fake.handles().has(other_handle), "...and takes it out of the world: one RemoveDish for it")
	TestUtil.check(m.dish == first and m.banner.text == "" and not m.game.paused, "the view goes to the dish before it, the banner clears and play goes on")
	TestUtil.check(m.dish_strip.count() == 2 and m.game.labels.values().has(3) and not m.game.labels.values().has(2), "its number is not shown, nor reused before every number has been handed out")
	fake.means[first.handle] = 7.0
	m.readout.forget(m.vitals)
	for i in 3:
		await process_frame
	TestUtil.check(m.vitals.get_parsed_text().begins_with("40 /") and m.colony._rows["speed"].value_text == TraitRows.format("speed", 7.0), "the top bar shows the dish's bups and averages before it dies out (%s)" % m.vitals.get_parsed_text())
	fake.means[first.handle] = 0.0
	fake.kill(first.handle)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.paused and m.dish == first and m.banner.text == Strings.t(EXTINCT_BANNER, [1]), "the first dish dies out: it is shown")
	m.readout.forget(m.vitals)
	await process_frame
	TestUtil.check(m.vitals.get_parsed_text().contains("0 bups") and not m.vitals.get_parsed_text().begins_with("40 /") and m.colony._rows["speed"].value_text == TraitRows.format("speed", 0.0), "the top bar shows no bups and no averages beside it, not the figures it had (%s)" % m.vitals.get_parsed_text())
	m.toolbar.set_paused(false)
	for i in 3:
		await process_frame
	TestUtil.check(m.game.dishes.size() == 1 and m.dish == third and not m.dish_strip.visible, "when the first of several goes, the next one comes into view")

	# The last dish dying out ends the game: nothing but starting again or quitting resumes.
	fake.kill(third.handle)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.holds.has(&"end") and m.game.paused and m.toolbar.resume_locked and m.end_dialog.visible, "the last dish dying out ends the game with the window up")
	m.toolbar.set_paused(false)
	m.toolbar._shortcut_input(TestUtil.key_event(KEY_SPACE))
	TestUtil.check(m.game.paused, "...and neither the pause button nor Space resumes it")
	m.end_dialog.confirmed.emit()
	await process_frame
	await process_frame
	TestUtil.check(not m.game.holds.has(&"end") and not m.toolbar.resume_locked and m.dish.population() > 0 and m.game.dishes.size() == 1, "starting again begins the dish afresh")

	# A dish that dies out while another is being looked at: afterwards the view goes back to what was being looked at, not to the dish before the dead one.
	var base: Dish = m.dish
	var dying: Dish = m.game.add_dish(chosen)
	var watched: Dish = m.game.add_dish(chosen)
	await process_frame
	m.set_main_dish(watched)
	m.toolbar.set_paused(false)
	fake.kill(dying.handle)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.paused and m.dish == dying, "a dish that dies out while another is in view is shown, as before")
	m.toolbar.set_paused(false)
	for i in 3:
		await process_frame
	TestUtil.check(m.game.dishes.size() == 3 - 1 and m.dish == watched and not m.game.dishes.has(dying), "after it goes, the view is back on the dish that was being looked at, not the one before the dead dish")
	dying = m.game.add_dish(chosen)
	await process_frame
	fake.kill(dying.handle)
	for i in 5:
		await process_frame
	m.set_main_dish(base)  # (the player looks at another dish while the news is up)
	m.toolbar.set_paused(false)
	for i in 3:
		await process_frame
	TestUtil.check(m.dish == base, "if the player moved to another dish while it was shown, they stay where they went")
	m.queue_free()
	await process_frame
	m = load(Scenes.GAME).instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	first = m.dish
	TestUtil.check(m.game.dishes.size() == 1 and not m.dish_strip.visible, "a new game screen has one dish and no strip")
	await _pipette(m, fake, chosen)
	m.queue_free()
	await process_frame
	await _left_waiting(fake, chosen)
	await _all_dishes_and_source(fake)
	await _limit(fake, chosen)
	await _game_settings_once(fake, chosen)
	await _switching(fake, chosen)
	_graph_times()
	_failed_pin()
	TestUtil.finish(self, "DISHES TESTS OK")


## The game holds its settings once: every dish holds that object, a change of the upkeep reaches every running dish at once, and a dish added later runs
## with it. A dish's settings are sent to its world (SetParams) and the fake keeps the spec it was last given.
func _game_settings_once(fake: FakeWorld, chosen: StartConditions) -> void:
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	await process_frame
	var first: Dish = m.dish
	var other: Dish = m.game.add_dish(chosen)
	TestUtil.check(first.game_settings == m.game.settings and other.game_settings == m.game.settings, "every dish holds the game's settings, the same object (not a copy)")
	m.game.settings.upkeep_factor = 2.5
	TestUtil.check(is_equal_approx(fake._dishes[first.handle]["spec"].upkeep_factor, 2.5) == false and is_equal_approx(fake._dishes[other.handle]["spec"].upkeep_factor, 2.5) == false, "a game setting changed on its own object reaches no world until it is sent")
	m.game.apply_costs()
	TestUtil.check(is_equal_approx(fake._dishes[first.handle]["spec"].upkeep_factor, 2.5) and is_equal_approx(fake._dishes[other.handle]["spec"].upkeep_factor, 2.5), "the upkeep reaches every running dish's world (x%s and x%s)" % [fake._dishes[first.handle]["spec"].upkeep_factor, fake._dishes[other.handle]["spec"].upkeep_factor])
	var later: Dish = m.game.add_dish(chosen)
	TestUtil.check(later.game_settings == m.game.settings and is_equal_approx(fake._dishes[later.handle]["spec"].upkeep_factor, 2.5), "a dish added later runs with the game's upkeep")
	var shared := fake.calls.filter(func(c: SimCommand) -> bool: return c.get_property_list().any(func(p: Dictionary) -> bool:
		var v: Variant = c.get(p["name"])
		return v is Object and (v == m.game.settings or v == first or v == later)))
	TestUtil.check(shared.is_empty() and not fake.calls.is_empty(), "no command to the world holds the game's settings (or a dish): what it is sent is built for it (%d of %d do)" % [shared.size(), fake.calls.size()])
	m.queue_free()
	await process_frame


## The overlays among a dish view's children.
func _overlays(d: DishView) -> int:
	return d.get_children().filter(func(c: Node) -> bool: return c is DishOverlay).size()


## The all-dishes figures are every bup of every dish averaged (a dish counts by its bups), read from the snapshot. And the source tool
## selects the source it placed once the world's copy has it (not before the copy has come).
func _all_dishes_and_source(fake: FakeWorld) -> void:
	var start := TestUtil.small_start()
	start.bups = 100
	var m: Node = TestUtil.game_screen(self, start)
	await process_frame
	var more := TestUtil.small_start()
	more.bups = 300
	var second: Dish = m.game.add_dish(more)
	fake.means[m.dish.handle] = 10.0
	fake.means[second.handle] = 20.0
	m.all_details.open = true
	m.toolbar.set_paused(false)
	for i in 3:
		await process_frame
	m.readout.forget(m.vitals)
	m._update_hud()
	var totals := WorldClient.shared().latest().totals
	TestUtil.check(m.dish.population() == 100 and second.population() == 300 and is_equal_approx(float(totals.stats["speed"]), 17.5), "dishes of 100 and 300 bups with speeds 10 and 20 make a mean of 17.5 over every bup (%s)" % str(totals.stats["speed"]))
	TestUtil.check(m.all_rows._rows["speed"].value_text == TraitRows.format("speed", 17.5) and m.all_rows._rows["bups"].value_text == "400" and m.all_rows._rows["dishes"].value_text == "2", "the all-dishes section shows it, with 2 dishes and 400 bups")
	m.toolbar.select_tool(Toolbar.Tool.SOURCE)
	var at := Vector2(40.0, 30.0)
	m._click(at)
	TestUtil.check(m.view.selected.source == null, "a placed source is not selected before the world's copy has it (and nothing breaks)")
	for i in 3:
		await process_frame
	var placed: NutrientSource = m.view.selected.source
	TestUtil.check(placed != null and m.dish.sources.has(placed) and placed.pos.distance_to(at) < 0.01, "once the copy has it, the source placed is selected")
	fake.means.clear()
	m.queue_free()
	await process_frame


## Dish numbers and the limit (Game.MAX_DISHES numbers, held by the running and the frozen dishes together): with every number held, adding a dish
## and a pipette are refused with the banner and a warning under the dish actions, and change nothing (no dish, no world number used, no command
## to the world); an unfreeze is not (its dish has its number). Once all have been handed out a new dish takes the lowest free number (never a
## frozen dish's), a pipette's new dish too, and no bup of it has an id another bup has had.
func _limit(fake: FakeWorld, chosen: StartConditions) -> void:
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	while m.game.dishes.size() < m.game.MAX_DISHES:
		m.game.add_dish(chosen)
	await process_frame
	var labels: Array = m.game.labels.values()
	labels.sort()
	TestUtil.check(labels == range(1, m.game.MAX_DISHES + 1), "%d dishes run, shown by the numbers 1 to %d in turn" % [m.game.dishes.size(), m.game.MAX_DISHES])
	var frozen_label: int = m.game.labels[m.game.dishes[6]]
	m.freeze_dish(m.game.dishes[6])
	for i in 3:
		await process_frame
	m.toolbar.set_paused(false)
	await process_frame
	TestUtil.check(m.game.dishes.size() == m.game.MAX_DISHES - 1 and m.game.frozen.size() == 1 and m.game.frozen[0].label == frozen_label, "%d dishes run and dish %d is frozen, keeping its number" % [m.game.dishes.size(), frozen_label])
	TestUtil.check(m.card_actions.limit_row.visible and m.freezer_shelf.actions.limit_row.visible, "the dish actions warn that every number is in use")
	var number_before: int = m.game.next_number
	var adds := fake.calls_of(SimCommand.AddDish).size()
	var pipettes := fake.calls_of(SimCommand.Pipette).size()
	m.banner.text = ""
	TestUtil.check(m.game.add_dish(chosen) == null and m.banner.text == Strings.t("banner.dish_limit"), "adding a dish is refused with the banner (%s)" % m.banner.text)
	m.banner.text = ""
	m.game.pipette(m.dish, Vector2.ZERO, 50.0)
	TestUtil.check(m.game.pipetting.is_empty() and m.banner.text == Strings.t("banner.dish_limit"), "a pipette is refused with the banner")
	for i in 2:
		await process_frame
	TestUtil.check(m.game.dishes.size() == m.game.MAX_DISHES - 1 and m.game.next_number == number_before and fake.calls_of(SimCommand.AddDish).size() == adds and fake.calls_of(SimCommand.Pipette).size() == pipettes, "...and neither changed anything")
	m.game.next_number = GpuLayout.EV_DISH_MASK + 1
	m.banner.text = ""
	TestUtil.check(m.game.add_dish(chosen) == null and m.banner.text == Strings.t("banner.dish_numbers"), "a dish number past what an event holds is refused with its own banner (%s)" % m.banner.text)
	m.game.next_number = number_before
	# A middle dish trashed: the next dish takes its number (the frozen dish's lower one stays held), and none of its bups has an id another has had.
	var gone: Dish = m.game.dishes[6]
	var freed: int = m.game.labels[gone]
	TestUtil.check(freed == frozen_label + 1, "(the dish after the frozen one is dish %d)" % freed)
	var ids_before := {}
	for handle: int in fake.handles():
		for id in fake.ids_in(handle):
			ids_before[id] = true
	var gone_world: int = gone.number
	var frozen_world: int = int(m.game.frozen[0].number)
	TestUtil.check(m.game.label_for(gone_world) == freed and m.game.label_for(frozen_world) == frozen_label, "a bup moved to a running or a frozen dish names it by its shown number")
	m.game.trash(gone)
	await process_frame
	TestUtil.check(m.game.label_for(gone_world) == 0, "a bup moved to a trashed dish names no number (its number may go to another dish)")
	TestUtil.check(PanelText.deceased({"born": 0.0, "died": 60.0, "divisions": 1, "moved_to": 0}, 1).contains("gone"), "a dead bup's panel says its dish is gone")
	TestUtil.check(not m.card_actions.limit_row.visible, "with a number free the warning goes")
	var again: Dish = m.game.add_dish(chosen)
	await process_frame
	TestUtil.check(again != null and m.game.labels[again] == freed, "a dish added then takes the freed number %d, not the frozen dish's %d (%d)" % [freed, frozen_label, m.game.labels.get(again, -1)])
	var clashes := 0
	for id in fake.ids_in(again.handle):
		if ids_before.has(id):
			clashes += 1
	TestUtil.check(clashes == 0 and not fake.ids_in(again.handle).is_empty(), "no bup of it has an id a bup of the trashed dish (or any other) had (%d of %d)" % [clashes, fake.ids_in(again.handle).size()])
	TestUtil.check(m.game.dishes.all(func(d: Dish) -> bool: return d == again or d.number != again.number), "its world number is its own (%d)" % again.number)
	TestUtil.check(m.game.labels.values().all(func(n: int) -> bool: return n >= 1 and n <= m.game.MAX_DISHES), "no dish is shown by a number above %d" % m.game.MAX_DISHES)
	m.game.thaw(m.game.frozen[0])
	for i in 3:
		await process_frame
	TestUtil.check(m.game.frozen.is_empty() and m.game.dishes.size() == m.game.MAX_DISHES and m.game.labels.values().count(frozen_label) == 1, "with every number in use a frozen dish still unfreezes, under its number")
	# A pipette's new dish takes a freed number too; while its answer is awaited, its number is held.
	var freed_too: int = m.game.labels[m.game.dishes[500]]
	m.game.trash(m.game.dishes[500])
	await process_frame
	var bups_at: Vector2 = fake.place_of(m.dish.handle, fake.ids_in(m.dish.handle)[0])
	m.game.pipette(m.dish, bups_at, 30.0)
	TestUtil.check(fake.calls_of(SimCommand.Pipette).size() == pipettes + 1 and m.game.add_dish(chosen) == null, "a pipette is sent, and while it is awaited no dish can take its number")
	for i in 3:
		await process_frame
	TestUtil.check(m.game.dishes.size() == m.game.MAX_DISHES and m.game.old_dish != null and m.game.labels[m.dish] == freed_too, "...and its dish is shown by the freed number %d (%d)" % [freed_too, m.game.labels.get(m.dish, -1)])
	m._answer_old_dish("keep")
	m.queue_free()
	await process_frame


## The graph's times of a dish's samples, which the world takes at the multiples of DishHistory.INTERVAL of its own clock.
func _graph_times() -> void:
	var d := Dish.new()
	var other := Dish.new()
	for one: Dish in [d, other]:
		one.history.begin(3661.0)
		for t: float in [3720.4, 3840.2, 3960.9, 4080.3]:
			one.history.record(t, FakeScenes.stats(10))
		one.time = 4090.0
	var graph := HistoryGraph.new()
	graph.dish = d
	var xs := func(points: PackedVector2Array) -> Array: return Array(points).map(func(p: Vector2) -> float: return snappedf(p.x, 0.01))
	var fine: Array = xs.call(graph._series("pop", 0.0, HistoryGraph.Span.LAST_24))
	var whole: Array = xs.call(graph._series("pop", 0.0, HistoryGraph.Span.ALL))
	TestUtil.check(fine == [59.0, 179.0, 299.0, 419.0] and whole == fine, "the graph puts a dish's samples at the world's multiples, on the dish's own clock (%s, whole run %s)" % [fine, whole])
	graph.game = Game.new(true, StartConditions.new())
	graph.game.dishes = [d, other]
	graph.all_dishes = true
	graph.game.began = 3000.0
	var together: Array = xs.call(graph._series("pop", 0.0, HistoryGraph.Span.LAST_24))
	var counts: Array = Array(graph._series("pop", 0.0, HistoryGraph.Span.LAST_24)).map(func(p: Vector2) -> float: return p.y)
	TestUtil.check(together == [720.0, 840.0, 960.0, 1080.0] and counts == [20.0, 20.0, 20.0, 20.0], "with every dish together they are on the game's clock, and summed (%s, %s)" % [together, counts])
	# A dish that began first, its whole run thinned to samples of 8, beside a younger one with more points: the sum starts where the older one's does.
	for one: Dish in [d, other]:
		one.history.reset()
	d.history.whole_factor = 8
	for k in range(1, 81):
		d.history.record(k * DishHistory.INTERVAL, FakeScenes.stats(10))
	other.history.begin(40 * DishHistory.INTERVAL)
	for k in range(41, 81):
		other.history.record(k * DishHistory.INTERVAL, FakeScenes.stats(10))
	graph.game.began = 0.0
	var run := graph._series("pop", 0.0, HistoryGraph.Span.ALL)
	TestUtil.check(run.size() == 10 and run[0] == Vector2(960.0, 10.0) and run[-1] == Vector2(9600.0, 20.0), "every dish together goes along the longest history, not the one with the most points (%s)" % [run])
	graph.game.leave()
	graph.free()


## A dish whose family tree has not reached a bup until `known`: a pin before that fails.
class LateTree extends Dish:
	var known := false
	var pins := 0
	func pin_bup(_id: int) -> bool:
		pins += int(known)
		return known
	func unpin_bup(_id: int) -> void:
		pins -= 1


## A step whose pin failed lets go of none, so another's pin (the watch list's) stays.
func _failed_pin() -> void:
	var view := LineageView.new()
	var late := LateTree.new()
	view.view = DishView.new(late)
	view.set_stack([{"view": "info", "id": 5}])
	late.known = true
	late.pin_bup(5)  # (the watch list's)
	view.clear()
	TestUtil.check(late.pins == 1, "a step whose pin failed leaves the watch list's pin alone (%d)" % late.pins)
	view.set_stack([{"view": "info", "id": 5}])
	view.clear()
	TestUtil.check(late.pins == 1, "...and one whose pin was taken gives it back (%d)" % late.pins)
	view.view.free()


## What belongs to the dish being left stays with it: a number being typed, a selected source, the graph's picture. And the end's own button ends the end.
func _switching(fake: FakeWorld, chosen: StartConditions) -> void:
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	await process_frame
	var first: Dish = m.dish
	var other: Dish = m.game.add_dish(chosen)
	await process_frame
	m.feed_row.value_field.grab_focus()
	m.feed_row.value_field.text = "7"
	var before := other.feed_density
	m.set_main_dish(other)
	TestUtil.check(is_equal_approx(first.feed_density, 7.0) and is_equal_approx(other.feed_density, before), "a number being typed goes to the dish it was typed for (%s, %s)" % [first.feed_density, other.feed_density])
	first.history.reset()
	other.history.reset()
	first.history.version = other.history.version
	m.graph._checked_msec = 0
	m.graph.refresh()
	var drawn: Array = m.graph._drawn_key
	m.set_main_dish(first)
	m.graph.refresh()
	TestUtil.check(not drawn.is_empty() and m.graph._drawn_key != drawn, "the graph is drawn again for another dish with as many samples")
	m.view.selected.source = NutrientSource.new(Vector2.ZERO, 1.0)
	m._open_watched(first, first.bup_ids()[0])
	TestUtil.check(m.view.selected.bup >= 0 and m.view.selected.source == null, "opening a watched bup lets go of the source that was selected")
	m.queue_free()
	await process_frame
	m = TestUtil.game_screen(self, chosen)
	await process_frame
	await process_frame
	fake.kill(m.dish.handle)
	for i in 5:
		await process_frame
	TestUtil.check(m.end_dialog.visible, "(the game has ended)")
	m.end_dialog.get_ok_button().pressed.emit()
	for i in 4:
		await process_frame
	TestUtil.check(not m.game.holds.has(&"end") and not m.end_dialog.visible, "the end's button starts again, and the window does not come back")
	m.queue_free()
	await process_frame


## The screen is left while a pipette's answer is awaited.
func _left_waiting(fake: FakeWorld, chosen: StartConditions) -> void:
	var m: Node = TestUtil.game_screen(self, chosen)
	for i in 3:
		await process_frame
	m.game.pipette(m.dish, Vector2.ZERO, 1e5)
	TestUtil.check(not m.game.pipetting.is_empty() and fake.handles().size() == 2, "the world has made the pipette's new dish and the screen has not taken it yet (%s)" % [fake.handles()])
	m.queue_free()
	for i in 3:
		await process_frame
	TestUtil.check(fake.handles().is_empty() and WorldClient.shared().handles().is_empty(), "a game left while its pipette is awaited leaves no dish in the world (%s, %s)" % [fake.handles(), WorldClient.shared().handles()])


## The pipette, its timer, and what follows.
func _pipette(m: Node, fake: FakeWorld, chosen: StartConditions) -> void:
	var first: Dish = m.dish
	var handle: int = first.handle
	fake.kill(handle)  # (and new bups at once: no snapshot sees the dish empty)
	var at: Array = []
	for i in 10:
		at.append(Vector2(i * 4.0, 0.0))
	for i in 5:
		at.append(Vector2(200.0 + i, 100.0))
	fake.add_bups(handle, at)
	var parent: int = fake.add_bups(handle, [Vector2(300.0, 0.0)])[0]  # (a bup with a parent, a name and a place on the watch list: all must go with it)
	var child: int = fake.add_bups(handle, [Vector2(12.0, 0.0)], parent)[0]
	first.rename_bup(child, "Zed")
	first.watch_bup(child)
	await process_frame
	await process_frame
	var before := first.population()
	var was_paused: bool = m.game.paused
	first.bloom_density = 0.25
	first.feed_density = 7.0
	m.game.pipette(m.dish, Vector2(18.0, 0.0), 30.0)
	TestUtil.check(m.game.holds.stills_world() and m.game.dishes.size() == 1 and m.hud_layer.process_mode == Node.PROCESS_MODE_DISABLED and m.game.paused == was_paused, "the pipette's answer comes later: meanwhile the game waits quietly (the pause button as it was)")
	TestUtil.check(fake.calls_of(SimCommand.Pipette).size() == 1 and fake.calls_of(SimCommand.Pipette)[0].centre == Vector2(18.0, 0.0), "the simulation is asked to move the bups within the circle (dish-local)")
	var early: Dish = m.game.add_dish(chosen)  # (a dish added before the answer: it must not take the new dish's number)
	await process_frame
	TestUtil.check(fake.calls_of(SimCommand.SetTime)[-1].paused, "the world stands still while the pipette's answer is awaited")
	await process_frame
	var made: Dish = m.dish
	var sent := fake.calls_of(SimCommand.SetParams).filter(func(c: SimCommand) -> bool: return c.dish == made.handle)
	TestUtil.check(sent.size() == 1 and sent[0].spec.bloom_density == 0.25 and sent[0].spec.feed_density == 7.0 and sent[0].spec.bup_limit == first.bup_limit, "the new dish is sent its source's settings once, and never others (a bloom sent as off and on again would start anew): %d sent" % sent.size())
	TestUtil.check(made.game_settings == m.game.settings, "the dish a pipette makes holds the game's settings, the same object (not a copy)")
	TestUtil.check(made != first and made != early and m.game.dishes.size() == 3 and made.number == fake.store.info(child)["home"] and early.number != made.number and m.game.labels[early] != m.game.labels[made], "the pipette makes a dish of the world number the simulation answers, and the dish added meanwhile another, each shown by its own number (%d, %d)" % [m.game.labels.get(made, -1), m.game.labels.get(early, -1)])
	var later: Dish = m.game.add_dish(chosen)
	TestUtil.check(later.number != early.number and later.number != made.number, "a dish added after the answer takes a number of its own (%d; %d, %d)" % [later.number, early.number, made.number])
	m.game.trash(later)
	m.game.trash(early)
	TestUtil.check(made.has_bup(child) and made.bup_name(child) == "Zed" and made.lineage_chain(child) == PackedInt64Array([parent, child]), "a moved bup is the same bup: its id, its name and its family line come with it")
	TestUtil.check(made.is_watched(child) and not first.is_watched(child) and m.game.dishes.has(made), "...and so does its place on the watch list")
	TestUtil.check(m.dish == made, "the main view moves to the new dish")
	TestUtil.check(made.time == first.time, "the new dish is at the world's time (%.1f and %.1f s)" % [made.time, first.time])
	TestUtil.check(made.history.origin == first.time, "the new dish's history begins at the world's time (%.1f s)" % made.history.origin)
	m.graph.dish = made

	m.graph.all_dishes = false
	TestUtil.check(m.graph._now() < 1.0 and m.graph._series("pop", 0.0, HistoryGraph.Span.ALL).size() <= 1, "the graph of the new dish counts its own time, not the world's (%.1f s)" % m.graph._now())
	await process_frame
	TestUtil.check(made.population() == 11 and first.population() == 6 and before == 17, "the bups in the circle moved (%d in the new dish, %d left of %d)" % [made.population(), first.population(), before])
	TestUtil.check(m.old_dish_dialog.visible and m.game.old_dish == first and m.game.paused, "the pipette asks what to do with the old dish, and the game holds until it is answered")
	m._answer_old_dish("keep")
	TestUtil.check(not m.old_dish_dialog.visible and m.game.dishes.has(first) and m.game.paused, "keeping it leaves both dishes there, and the game as paused as it was")
	var moved_id: int = made.bup_ids()[0]
	m.view_of(made).selected.bup = moved_id
	for i in 3:  # (the dish asks after the frame's snapshot was published: the answer comes in the one after)
		await process_frame
	TestUtil.check(not made.bup_info(moved_id).is_empty() and PanelText.bup(made.bup_info(moved_id), m.game.labels[made]).contains("dish %d" % m.game.labels[made]), "a bup's panel says which dish it is in now (dish %d)" % m.game.labels[made])
	m.view_of(made).selected.bup = -1
	var seen_from: float = m.view_of(made).view_zoom
	m.camera.zoom = Vector2.ONE * 0.37
	m.camera.position = m.view_of(made).global_position + Vector2(40.0, -25.0)
	m.set_main_dish(first)
	m.camera.zoom = Vector2.ONE * 0.9
	m.camera.position = m.view_of(first).global_position + Vector2(-70.0, 15.0)
	m.set_main_dish(made)
	TestUtil.check(is_equal_approx(m.camera.zoom.x, 0.37) and m.camera.position.is_equal_approx(m.view_of(made).global_position + Vector2(40.0, -25.0)), "switching back to a dish returns to where and how close it was looked at (zoom %.2f, was %.2f)" % [m.camera.zoom.x, seen_from])
	m.layers_panel.layer_toggled.emit(DishView.Layer.BUPS, false)
	var third_dish: Dish = m.game.add_dish(chosen)
	TestUtil.check(not m.view_of(first).layer_shown(DishView.Layer.BUPS) and not m.view_of(made).layer_shown(DishView.Layer.BUPS) and not m.view_of(third_dish).layer_shown(DishView.Layer.BUPS), "what is shown is one choice for every dish, new ones too")
	m.layers_panel.layer_toggled.emit(DishView.Layer.BUPS, true)
	m.stage_input.zoom_by(1.1)  # (by hand: this dish keeps its view when the window changes size)
	var held_zoom: float = m.camera.zoom.x
	m.set_main_dish(third_dish)  # (never looked at: framed, not moved by hand)
	m.set_main_dish(made)
	m.stage_input.on_stage_resized()
	TestUtil.check(is_equal_approx(m.camera.zoom.x, held_zoom), "a dish zoomed by hand is not framed again by a change of size after the view has been on another dish (zoom %.3f, was %.3f)" % [m.camera.zoom.x, held_zoom])
	await process_frame
	await process_frame
	TestUtil.check(m.dish_strip.get_global_rect().position.y >= m.get_node("%TopBar").get_global_rect().position.y and m.get_node("%TopBar").get_global_rect().encloses(m.dish_strip.get_global_rect()), "the tabs of the dishes sit inside the top bar (%s in %s)" % [m.dish_strip.get_global_rect(), m.get_node("%TopBar").get_global_rect()])
	m.set_main_dish(first)
	var elsewhere: Dictionary = m.lineage.alive_elsewhere(first.lineage_chain(parent))
	TestUtil.check(elsewhere.get(parent, []) == [[1, m.game.labels[made]]], "a lineage entry says how many bups of that line are alive in another dish (%s)" % [elsewhere])
	var removes_before := fake.calls_of(SimCommand.RemoveDish).size()
	m.game.pipette(m.dish, Vector2(5000.0, 5000.0), 30.0)
	await process_frame
	await process_frame
	var removed := fake.calls_of(SimCommand.RemoveDish).slice(removes_before)
	TestUtil.check(m.game.dishes.size() == 3 and removed.size() == 1 and m.banner.text == Strings.t("hud.banner_pipette_empty"), "a circle with no bups makes no dish (its empty new dish leaves the world)")
	fake.refuse_next(SimCommand.Pipette)
	m.game.pipette(m.dish, Vector2.ZERO, 250.0)
	for i in 3:
		await process_frame
	TestUtil.check(m.game.dishes.size() == 3 and m.banner.text == Strings.t("banner.memory_budget") and not m.game.holds.stills_world(), "a pipette the graphics memory has no room for makes no dish and says why (%s)" % m.banner.text)

	# The pipette timer: the game pauses for the pipette after the set hours, Space cannot resume, and a pipette that moves something does.
	m.game.set_pipette_timer(1.0)
	m.toolbar.set_paused(false)
	m.game._pipette_clock = 3599.0
	fake.add_bups(first.handle, [Vector2.ZERO])
	m.game.speed = 100.0
	for i in 20:
		await process_frame
	TestUtil.check(m.game.holds.has(&"pipette") and m.game.paused and m.toolbar.resume_locked, "after the hours the game pauses, held for the pipette, with resume locked")
	m.toolbar._shortcut_input(TestUtil.key_event(KEY_SPACE))
	m.toolbar.speed_1000_button.button_pressed = true
	TestUtil.check(m.game.paused, "neither Space nor a speed button resumes while it waits")
	m.game.pipette(m.dish, Vector2(5000.0, 5000.0), 30.0)
	for i in 2:
		await process_frame
	TestUtil.check(m.game.holds.has(&"pipette") and m.game.paused, "a pipette that moves nothing does not resume it")
	TestUtil.check(m.dish == first, "an empty pipette leaves the view where it is")
	m.game.pipette(m.dish, Vector2.ZERO, 250.0)
	for i in 2:
		await process_frame
	var again: Dish = m.dish
	TestUtil.check(again != first and m.game.paused and m.game.holds.has(&"pipette") and m.old_dish_dialog.visible, "a pipette that moves bups holds the game until its question is answered")
	m._answer_old_dish("keep")
	TestUtil.check(m.dish == again and not m.game.holds.has(&"pipette") and not m.game.paused and not m.toolbar.resume_locked, "...and the answer resumes play (waiting %s, paused %s, locked %s)" % [m.game.holds.has(&"pipette"), m.game.paused, m.toolbar.resume_locked])
	m.game.set_pipette_timer(0.0)
	m.game.speed = 1.0

	# A size chosen for a dish goes to that dish, whichever is in view when it arrives.
	var sized: Dish = m.game.dishes[0]
	var viewed: Dish = m.game.dishes[1]
	m.set_main_dish(viewed)
	var viewed_radius: float = viewed.radius
	m._resize_dish(sized, 2000.0)
	TestUtil.check(sized.radius == 2000.0 and viewed.radius == viewed_radius, "a size chosen for one dish does not resize the one in view")
	# A layer's key flips it with the layer buttons hidden (a shortcut does not reach a hidden button).
	m.layers_panel.get_parent().get_parent().visible = false
	var key := TestUtil.key_event(KeyBindings.key("layer_medium"))
	var shown: bool = m.view_of(viewed).layer_shown(DishView.Layer.MEDIUM)
	m._on_key(key)
	TestUtil.check(m.view_of(viewed).layer_shown(DishView.Layer.MEDIUM) == not shown, "a layer key works with its buttons hidden")
	m._on_key(key)
	m.layers_panel.get_parent().get_parent().visible = true
	var followed: Dish = m.dish
	var followed_id: int = followed.bup_ids()[0]
	m.view_of(followed).selected.bup = followed_id
	for i in 3:
		await process_frame
	m.stage_input.toggle_follow()
	var cam: Camera2D = m.stage_input.camera
	var on_screen: Vector2 = (m.view_of(followed).bup_world_pos(m.stage_input.following_id) - cam.position) * cam.zoom.x + m.get_viewport().get_visible_rect().size * 0.5
	TestUtil.check(not followed.bup_info(followed_id).is_empty() and m.view_of(followed).bup_world_pos(followed_id) != m.view_of(followed).global_position, "the followed bup's place has come")
	TestUtil.check(m.stage_input.following_id >= 0 and on_screen.distance_to(m.stage.get_global_rect().get_center()) < 1.0, "Follow puts the bup in the middle of the stage the tray leaves clear (%s, %s)" % [on_screen, m.stage.get_global_rect().get_center()])
