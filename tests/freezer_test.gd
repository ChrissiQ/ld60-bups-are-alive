extends SceneTree
## Run: godot --headless --path . -s tests/freezer_test.gd
## The freezer and the save, on the game screen over FakeWorld (a small world kept on the main thread: SimService.use_backend): a dish is frozen
## (the simulation takes it out of the world whole, and answers a frame later), thawed under its own number at the world's time, or trashed; a
## freeze that the family tree's worker is slow to answer; the question after a pipette; the sections of the tray; the save, which holds every
## running and frozen dish; the game that cannot be played while its last dish is empty; its end when the freezer is empty and no running dish has bups;
## and the dialog that takes over when the running world fails.
##
## Expected values are derived from the rules in game.gd and FakeWorld, not read off the result. The fake's clock starts at 3,661 s and each
## frame stands for 1/60 s of real time, times the speed. A frozen blob is handed to the world as it was frozen, and its history is padded from
## the freeze moment: a level sample for each multiple of 120 s crossed, and a whole-run one for each multiple of 240 s.

const SCRATCH := "user://freezer_test_save.json"


func _initialize() -> void:
	root.size = Vector2i(1280, 720)  # (too short for the whole tray: the freezer's section has to be scrolled to)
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
	await process_frame
	TestUtil.check(m.card_actions.freeze_button.tooltip_text == "You can't freeze the last dish" and m.card_actions.trash_button.tooltip_text == "You can't trash the last dish", "the last dish's tips say why the buttons are off")
	TestUtil.check(m.freezer_section.visible and m.freezer_shelf.actions.freeze_button.disabled, "free mode has the freezer section, and the one running dish cannot be frozen")
	TestUtil.check(not m.all_details.visible and not m.graph_controls.scope_switch.visible, "with one dish there is no all-dishes section and no dish switch on the graph")
	m.toolbar.set_paused(false)
	var second: Dish = m.game.add_dish(chosen)
	var third: Dish = m.game.add_dish(chosen)
	m.game.speed = 600.0  # (300 s in 30 frames: the dishes' histories have samples to go on level with)
	for i in 30:
		await process_frame
	m.game.speed = 1.0
	TestUtil.check(not m.freezer_shelf.actions.freeze_button.disabled and m.all_details.visible and m.graph_controls.scope_switch.visible, "with several dishes the button is on, and the all-dishes section and the graph's dish switch show")
	TestUtil.check(m.card_actions.visible and not m.card_actions.trash_button.disabled and m.card_actions.freeze_button.text == "Freeze this dish" and m.card_actions.trash_button.text == "Trash this dish", "the dish card has Freeze and Trash buttons too")
	TestUtil.check(m.card_actions.freeze_button.tooltip_text == "Stash this dish in the freezer for later" and m.card_actions.trash_button.tooltip_text == "Throw this dish out for good", "with several dishes the tips say what the buttons do")
	var extra: Dish = m.game.add_dish(chosen)
	await process_frame
	var extra_handle: int = extra.handle
	m.set_main_dish(extra)
	m.card_actions.trash_button.pressed.emit()
	TestUtil.check(m.trash_dialog.visible and m.trash_dialog.title == "Trash dish %d?" % m.game.labels[extra] and m.game.dishes.has(extra), "Trash asks first, and nothing is deleted yet")
	m.trash_dialog.get_cancel_button().pressed.emit()
	TestUtil.check(m.game.dishes.has(extra), "keeping it leaves it running")
	m.freezer_shelf.trash_requested.emit()
	m.trash_dialog.confirmed.emit()
	TestUtil.check(not m.game.dishes.has(extra) and m.game.dishes.size() == 3, "confirming trashes the dish in the main view, from the freezer's button too")
	await process_frame
	TestUtil.check(fake.calls_of(SimCommand.RemoveDish).filter(func(c: SimCommand) -> bool: return c.dish == extra_handle).size() == 1 and not fake.handles().has(extra_handle), "a trash takes the dish out of the world: one RemoveDish for it")
	m.set_main_dish(first)

	# Freeze: out of the world at once, the blob a frame later; the game waits quietly meanwhile.
	var number: int = m.game.labels[second]
	var world_number: int = second.number
	var bups := second.population()
	var second_handle: int = second.handle
	var founders: PackedInt64Array = fake.ids_in(second_handle)
	var history_before: int = second.history.fine["pop"].size()
	var game_time: float = m.game.world_time() - m.game.began
	m.freeze_dish(second)
	TestUtil.check(m.game.dishes.size() == 2 and not m.game.dishes.has(second) and m.game.frozen.size() == 1, "a frozen dish leaves the running dishes and is in the freezer")
	TestUtil.check(fake.calls_of(SimCommand.Freeze).size() == 1 and fake.calls_of(SimCommand.Freeze)[0].dish == second_handle and not fake.handles().has(second_handle), "one Freeze for it, and the world has it no longer")
	TestUtil.check(m.game.frozen[0].label == number and m.game.frozen[0].number == world_number and m.game.frozen[0].bups == bups and bups == 40, "the freezer keeps its number and its count (%d)" % bups)
	TestUtil.check(not m.game.holds.stills_world() and not m.game.paused and m.hud_layer.process_mode == Node.PROCESS_MODE_INHERIT, "nothing waits for the answer: the world runs and the tray takes input")
	var pending_row: Control = m.freezer_shelf.row_for(m.game.frozen[0])
	TestUtil.check(m.game.frozen[0].is_freezing() and pending_row.get_node("Details").visible and pending_row.get_node("Details").text == Strings.t("hud.frozen_pending") and pending_row.get_node("Row/Unfreeze").disabled and pending_row.get_node("Row/Info").disabled and not pending_row.get_node("Row/Trash").disabled, "until the answer comes its row says it is freezing: Unfreeze and Info are off, Trash is not")
	var clock_then := fake.clock
	await process_frame
	TestUtil.check(fake.clock > clock_then and not fake.calls_of(SimCommand.SetTime)[-1].paused, "the frame it waits for the answer the world runs on")
	await process_frame
	TestUtil.check(not m.game.frozen[0].is_freezing() and m.game._freezing.is_empty(), "the answer has come")
	var row: Control = m.freezer_shelf.row_for(m.game.frozen[0])
	TestUtil.check(not row.get_node("Row/Unfreeze").disabled and not row.get_node("Row/Info").disabled, "and the row's Unfreeze and Info are on")
	TestUtil.check(row != null and m.freezer_shelf.rows_made() == 1 and not m.freezer_shelf.empty_note.visible, "its row is in the freezer")
	TestUtil.check(row.get_node("Row/Unfreeze").tooltip_text == "Unfreeze" and row.get_node("Row/Info").tooltip_text == "Info" and row.get_node("Row/Trash").tooltip_text == "Trash", "the row has unfreeze, info and trash buttons")
	TestUtil.check(not row.get_node("Details").visible, "the details are closed")
	row.get_node("Row/Info").pressed.emit()
	var details: Label = m.freezer_shelf.row_for(m.game.frozen[0]).get_node("Details")
	TestUtil.check(details.visible and details.text.contains("%s bups" % UiText.thousands(bups)), "the info button opens the details")
	TestUtil.check(details.text.contains(SimClock.format(game_time)) and not details.text.contains(SimClock.format(game_time + m.game.began)), "...which say when it was frozen on the game's clock (%s), not the world's" % details.text)
	TestUtil.check(history_before >= 2, "it had history samples when it was frozen (%d)" % history_before)
	m.game.speed = 600.0
	for i in 40:
		await process_frame
	TestUtil.check(first.time == third.time, "the running dishes keep one clock without it")
	var frozen_at: float = m.game.frozen[0].reply.value().world["time"]
	var world: float = m.game.world_time()
	TestUtil.check(world > frozen_at + 300.0, "the world went on while it was frozen (%.1f > %.1f)" % [world, frozen_at])
	m.game.speed = 1.0

	# Unfreeze: a thaw the memory budget refuses leaves the entry as it was; the next one brings it back under its number.
	fake.refuse_next(SimCommand.Thaw)
	m.game.thaw(m.game.frozen[0])
	for i in 3:
		await process_frame
	TestUtil.check(m.game.dishes.size() == 2 and m.game.frozen.size() == 1 and not m.game.frozen[0].thawing and m.banner.text == Strings.t("banner.memory_budget"), "a refused unfreeze leaves it in the freezer and says why (%s)" % m.banner.text)
	m.game.thaw(m.game.frozen[0])
	var abandoned: Dish = m.game.dishes.back()
	TestUtil.check(m.game.thawing.size() == 1 and m.game.frozen[0].thawing, "an unfreeze waits for the world to show the dish")
	m.game.remove(abandoned)
	TestUtil.check(m.game.thawing.is_empty() and not m.game.frozen[0].thawing, "a dish removed before the world showed it leaves no unfreeze waiting")
	for i in 3:
		await process_frame
	m.game.settings.upkeep_factor = 2.0  # (the game's upkeep changed while the dish was frozen: it comes back into the game as it is now)
	m.game.thaw(m.game.frozen[0])
	TestUtil.check(m.game.frozen.size() == 1 and m.game.holds.stills_world(), "an unfrozen dish stays in the freezer until the world shows it")
	await process_frame
	await process_frame
	var back: Dish = m.game.dishes.back()
	TestUtil.check(m.game.dishes.size() == 3 and m.game.frozen.is_empty() and m.game.labels[back] == number, "thawing puts it among the running dishes under its old number")
	TestUtil.check(back.time == first.time, "it is at the world's time, not the time it was frozen at (%.1f, world %.1f)" % [back.time, first.time])
	var handed_over: DishBlob = fake.calls_of(SimCommand.Thaw)[-1].blob
	TestUtil.check(back.game_settings == m.game.settings and handed_over.spec["upkeep_factor"] == 2.0 and is_equal_approx(fake._dishes[back.handle]["spec"].upkeep_factor, 2.0), "it runs with the game's settings as they are now, not as they were when it was frozen")
	m.game.settings.upkeep_factor = 1.0
	TestUtil.check(back.population() == bups, "it has the bups it was frozen with (%d, was %d)" % [back.population(), bups])
	var padded := int((m.game.world_time() - frozen_at) / DishHistory.INTERVAL)
	TestUtil.check(padded == 3 and back.history.fine["pop"].size() == history_before + padded, "its history goes level for the time it was away (%d samples, %d before, %d padded)" % [back.history.fine["pop"].size(), history_before, padded])
	var alive := Array(founders).all(func(id: int) -> bool: return back.has_bup(id))
	TestUtil.check(founders.size() == 40 and alive, "its bups' family records are alive again, in this dish")
	var saved := DishWorld.new(1000.0, 1)
	saved.time = 100.0
	saved.set_bloom(0.08)
	saved.apply({"op": "add_plankton", "pos": Vector2(10.0, 0.0)})
	var kept := saved.save()
	kept["bloom_due"] = 150.0
	var burst: float = kept["plankton"][0]["burst_at"]
	var moved := DishWorld.new()
	var of_the_dish := DishSpec.new()
	of_the_dish.radius = 1000.0
	of_the_dish.bloom_density = 0.08
	moved.load_blob(kept, 700.0, of_the_dish)
	var now := moved.save()
	TestUtil.check(now["time"] == 700.0 and now["bloom_due"] == 750.0 and now["plankton"][0]["born_at"] == 700.0 and now["plankton"][0]["burst_at"] == burst + 600.0, "what was due at a time moves on with the dish: nothing is overdue when it runs again, and a thaw does not restart the bloom's clock")
	TestUtil.check(is_equal_approx(moved.bloom_density, 0.08) and is_equal_approx(moved.radius, 1000.0) and not kept.has("bloom_density") and not kept.has("radius"), "the world takes its size and bloom from the dish's spec, and its saved block holds neither")
	var ids := DishWorld.new(1000.0, 1)
	for x in [10.0, 20.0, 30.0]:
		ids.apply({"op": "add_plankton", "pos": Vector2(x, 0.0)})
	var three := ids.save()
	ids.apply({"op": "remove_plankton", "pos": Vector2(10.0, 0.0), "radius": 1.0})  # (as one that burst: the ids left are 2 and 3)
	var two := ids.save()
	var loaded := DishWorld.new()
	loaded.load_blob(two, 0.0, of_the_dish)
	var again := loaded.save()
	loaded.apply({"op": "add_plankton", "pos": Vector2(40.0, 0.0)})
	var ids_now: Array = loaded.save()["plankton"].map(func(p: Dictionary) -> int: return p["id"])
	ids_now.sort()
	TestUtil.check(three["next_plankton"] == 4 and again["plankton"] == two["plankton"] and again["next_plankton"] == 4 and ids_now == [2, 3, 4], "a loaded world's plankton keep their ids and a new one takes the next (%s)" % [ids_now])
	var history := {"history": {"pop": [1.0, 2.0, 3.0]}, "history_all": {"pop": [5.0]}, "history_all_factor": 2}
	DishHistory.pad(history, 100.0, 700.0)
	TestUtil.check(history["history"]["pop"].size() == 3 + 5 and history["history"]["pop"][-1] == 3.0 and history["history_all"]["pop"].size() == 1 + 2, "its history goes level over the time it was away (5 samples of 120 s, and 2 of 240 s)")
	var t0 := back.time
	m.toolbar.set_paused(false)
	for i in 20:
		await process_frame
	TestUtil.check(back.time > t0, "and it runs again")

	# Trash and the limit.
	var trashed_number: int = m.game.labels[third]
	m.game.trash(third)
	TestUtil.check(m.game.dishes.size() == 2 and not m.game.labels.has(third) and not m.game.frozen.any(func(e: FrozenDish) -> bool: return e.label == trashed_number), "a trashed dish is gone, and not in the freezer")
	m.freeze_dish(back)
	m.freeze_dish(m.dish)
	TestUtil.check(m.game.dishes.size() == 1 and m.game.frozen.size() == 1, "dishes freeze down to one running dish")
	await process_frame
	await process_frame
	var kept_count: int = m.game.frozen.size()
	var shelved := FrozenDish.new()
	shelved.number = 99
	shelved.label = 99
	shelved.bups = 5
	m.game.frozen.append(shelved)
	m.game.freezer_changed.emit()
	m.freezer_shelf.row_for(m.game.frozen[kept_count]).get_node("Row/Trash").pressed.emit()
	TestUtil.check(m.trash_dialog.visible and m.game.frozen.size() == kept_count + 1, "trashing a frozen dish asks first")
	m.trash_dialog.canceled.emit()
	m.trash_dialog.hide()
	TestUtil.check(m.game.frozen.size() == kept_count + 1, "keeping it leaves it frozen")
	m.freezer_shelf.row_for(m.game.frozen[kept_count]).get_node("Row/Trash").pressed.emit()
	m.trash_dialog.confirmed.emit()
	m.trash_dialog.hide()
	TestUtil.check(m.game.frozen.size() == kept_count, "confirming trashes the frozen dish for good")
	m.freeze_dish(m.dish)
	m.game.trash(m.dish)
	TestUtil.check(m.game.dishes.size() == 1, "the last running dish can be neither frozen nor trashed")

	# Trashing a frozen dish lets go of its claims on the family tree, also when its freeze has not answered yet.
	var claims_before: int = fake.store.claim_count()
	var spare: Dish = m.game.add_dish(chosen)
	await process_frame
	m.freeze_dish(spare)
	var spare_entry: FrozenDish = m.game.frozen.back()
	TestUtil.check(fake.store.claim_count() > claims_before, "a frozen dish holds claims on the family tree (%d, were %d)" % [fake.store.claim_count(), claims_before])
	m.game.trash_frozen(spare_entry)
	TestUtil.check(not m.game.frozen.has(spare_entry) and m.game._freezing.is_empty() and fake.calls_of(SimCommand.DiscardFrozen).size() >= 1 and fake.store.claim_count() == claims_before, "trashing it, though its freeze has not answered, lets go of its claims at once (%d)" % fake.store.claim_count())
	await process_frame
	await process_frame

	# The question after a pipette: nothing else goes on until it is answered.
	var other: Dish = m.game.add_dish(chosen)
	await process_frame
	m.game.old_dish = first
	m.game.holds.hold(&"old_dish")
	m.game.pipette_answered.emit(first, other, 3, 0)
	TestUtil.check(m.old_dish_dialog.visible and m.game.paused and m.toolbar.resume_locked, "the question is up and the game holds")
	m.old_dish_dialog.get_ok_button().pressed.emit()  # (the real button: OK hides the dialog before it answers, and the dialog must stay closed)
	for i in 3:
		await process_frame
	TestUtil.check(not m.old_dish_dialog.visible and m.game.frozen.size() == 2 and m.game.dishes.size() == 1 and not m.toolbar.resume_locked and not m.game.paused, "freezing is an answer, and play goes on")
	TestUtil.check(m.all_details != null and m.graph_section != null and m.graph_section.is_ancestor_of(m.graph) and m.graph_section.body.is_ancestor_of(m.graph), "the graph is in the tray, under its section")

	# The last running dish dies out while dishes are frozen: it stays, empty, and the game stays paused, until one is thawed, which takes its place.
	var emptied: Dish = m.dish
	m.freezer_section.open = false
	m.toolbar.set_paused(false)
	fake.kill(emptied.handle)
	for i in 10:
		await process_frame
	TestUtil.check(m.game.dishes == [emptied] and not m.game.holds.has(&"end"), "the last running dish dying out with dishes frozen stays where it is")
	await _cannot_play(fake, m, "the last running dish died out")
	m.game.thaw(m.game.frozen[0])
	for i in 3:
		await process_frame
	TestUtil.check(m.game.dishes.size() == 1 and m.game.dishes[0] != emptied and m.dish == m.game.dishes[0], "thawing replaces the empty dish and brings the thawed one into view")
	await _can_play(m, "a dish was thawed")
	fake.kill(m.dish.handle)
	for i in 10:
		await process_frame
	TestUtil.check(m.game.frozen.size() == 1 and m.game.left_empty == m.dish, "the thawed dish dying out is noticed")
	m.queue_free()
	await process_frame
	await _slow_freeze(chosen)
	await _save(fake)
	await _refused_thaw()
	await _game_ends()
	await _empty_last_dish()
	await _refused_continue()
	await _left_empty_banner_style()
	await _world_stopped()
	await _world_stopped_dialogs()
	await _world_stopped_close_setting()
	TestUtil.finish(self, "FREEZER TESTS OK")


## The last dish is empty and a dish is frozen: the game is paused, nothing the player can press plays it, its clock stands still, and the screen says why:
## the banner, which comes back after another one and gives way to no memory warning, the speed buttons, which are off, and the freezer's section, open and scrolled into view with its Unfreeze buttons pulsing.
func _cannot_play(fake: FakeWorld, m: Node, when: String) -> void:
	var why := Strings.t("hud.banner_dish_extinct", [m.game.labels[m.dish]])
	TestUtil.check(m.game.paused and m.pause_ring.visible and m.toolbar.resume_locked, "%s: the game is paused and locked" % when)
	TestUtil.check(m.banner.text == why and m.banner.theme_type_variation == &"Banner", "%s: the banner says the dish is extinct (%s)" % [when, m.banner.text])
	var speeds: Array[Button] = [m.toolbar.speed_1_button, m.toolbar.speed_100_button, m.toolbar.speed_1000_button, m.toolbar.speed_ultra_button]
	TestUtil.check(speeds.all(func(b: Button) -> bool: return b.disabled and b.tooltip_text.contains(Strings.t("toolbar.speed_locked_reason"))), "%s: the speed buttons are off and say why" % when)
	TestUtil.check(_freezer_in_view(m), "%s: the freezer's section is open and in view" % when)
	var unfreeze: Button = m.freezer_shelf.row_for(m.game.frozen[0]).get_node("Row/Unfreeze")
	for i in 3:
		await process_frame
	TestUtil.check(m._unfreeze_pulse != null and m._unfreeze_pulse.is_running() and unfreeze.modulate.a < 1.0 and is_equal_approx(unfreeze.modulate.a, m.freezer_shelf.unfreeze_alpha), "%s: the Unfreeze buttons pulse (%.2f)" % [when, unfreeze.modulate.a])
	m.side.scroll_vertical = 0
	await process_frame
	TestUtil.check(not _freezer_in_view(m), "%s: the window is too short to show the section without scrolling" % when)
	m.freezer_section.open = false
	var clock: float = m.game.world_time()
	for action: String in ["pause", "speed_1", "speed_4", "slower", "faster"]:
		m._show_banner("another banner", 1000.0)
		m.banner.modulate.a = 1.0
		for pressed: bool in [true, false]:
			Input.parse_input_event(TestUtil.key_event(KeyBindings.key(action), pressed))
			await process_frame
		TestUtil.check(m.game.paused and m.toolbar.is_paused(), "%s: the key for %s does not play it" % [when, action])
		TestUtil.check(m.banner.text == why and m.banner.modulate.a < 1.0, "%s: the key for %s brings the banner back, and it blinks" % [when, action])
	TestUtil.check(_freezer_in_view(m), "%s: the keys bring the freezer's section back" % when)
	m._show_banner("another banner", 0.001)
	for i in 3:
		await process_frame
	TestUtil.check(m.banner.text == why, "%s: the banner comes back once another has had its time" % when)
	fake.need_fraction = 0.95  # (graphics memory is nearly full, so its warning is due)
	for i in 3:
		await process_frame
	TestUtil.check(m.banner.text == why, "%s: the memory warning does not replace the banner" % when)
	fake.need_fraction = 0.0
	var motion := UserSettings.reduce_motion_choice
	UserSettings.reduce_motion_choice = "on"
	m.banner.modulate.a = 1.0
	m.toolbar.resume_refused.emit()
	TestUtil.check(m.banner.modulate.a == 1.0, "%s: with reduced motion the banner does not blink" % when)
	UserSettings.reduce_motion_choice = motion
	TestUtil.check(m.game.world_time() == clock, "%s: the clock stands still" % when)


func _freezer_in_view(m: Node) -> bool:
	return m.freezer_section.is_visible_in_tree() and m.freezer_section.open and m.side.get_global_rect().grow(1.0).encloses(m.freezer_section.get_global_rect())


## The game that could not be played can be again: still paused, with nothing on the screen against playing, and a key plays it.
func _can_play(m: Node, when: String) -> void:
	TestUtil.check(m.game.paused and not m.toolbar.resume_locked and m.banner.text == "", "%s: the game is paused, not locked, and the banner is gone" % when)
	TestUtil.check(not m._unfreeze_pulse.is_running() and m.freezer_shelf.unfreeze_alpha == 1.0, "%s: the Unfreeze buttons no longer pulse" % when)
	TestUtil.check(not m.toolbar.speed_1_button.disabled and not m.toolbar.speed_ultra_button.disabled and not m.toolbar.speed_1_button.tooltip_text.contains(Strings.t("toolbar.speed_locked_reason")), "%s: the speed buttons are on" % when)
	var clock: float = m.game.world_time()
	Input.parse_input_event(TestUtil.key_event(KeyBindings.key("pause")))
	for i in 5:
		await process_frame
	TestUtil.check(not m.game.paused and m.game.world_time() > clock, "%s: the key for pause plays it" % when)


## A goal game's mechanics are locked until `Game.all_unlocked`; its save holds every running and frozen dish, and a load puts them back:
## the labels, the main dish, a freezer entry that unfreezes (as a freeze and unfreeze without a save would), the game's clock, and a numbering
## that goes on past every dish the game has had.
func _save(fake: FakeWorld) -> void:
	SaveGame.delete(SCRATCH)
	var chosen := TestUtil.small_start()
	chosen.bups = 20
	chosen.nutrient_density = 40

	# A game whose dishes are all empty is not saved.
	fake = TestUtil.use_fake_world(self)
	var empty: Node = TestUtil.goal_game(self, SCRATCH)
	for i in 3:
		await process_frame
	for handle: int in fake.handles():
		fake.kill(handle)
	for i in 3:
		await process_frame
	empty.game.save()
	TestUtil.check(empty.dish.population() == 0 and not FileAccess.file_exists(SCRATCH) and fake.calls_of(SimCommand.SaveAll).is_empty(), "a game with no bup alive is not saved, and the world is not asked to gather one")
	empty.queue_free()
	await process_frame

	fake = TestUtil.use_fake_world(self)
	var m: Node = TestUtil.goal_game(self, SCRATCH)
	m.toolbar.set_paused(false)
	for i in 30:
		await process_frame
	TestUtil.check(m.toolbar.button_for(Toolbar.Tool.PIPETTE).disabled and m.toolbar.button_for(Toolbar.Tool.PIPETTE).tooltip_text.contains(Strings.t("toolbar.pipette_locked_reason")) and not m.freezer_section.visible and not m.card_actions.visible, "before the last experiment is complete the pipette is locked, with its own reason, and the freezer and the dish card's freeze and trash are hidden")
	m.game.tracker.index = 1
	m._sync_unlocks()
	TestUtil.check(not m.toolbar.button_for(Toolbar.Tool.PLANKTON).disabled and m.toolbar.button_for(Toolbar.Tool.PIPETTE).disabled and not m.freezer_section.visible, "experiment 2 opens the nutrient tools and nothing more")
	m.game.tracker.index = m.game.tracker.goals.size()
	m.game._on_goal_completed(m.game.tracker.goals[-1])
	for i in 4:
		await process_frame
	TestUtil.check(m.banner.text == Strings.t("hud.banner_complete", [m.game.tracker.goals[-1].title]) and m.goal_text.text.contains(Strings.t("hud.goal_all_done_text")) and not m.toolbar.button_for(Toolbar.Tool.PIPETTE).disabled and m.freezer_section.visible and m.card_actions.visible, "the last experiment's banner says it is complete, the goal card what is new, and the pipette, the freezer and the card's buttons open")
	m.toolbar.set_paused(false)

	# Three dishes, the last one frozen; the first one in the main view.
	var first: Dish = m.dish
	var second: Dish = m.game.add_dish(chosen)
	var third: Dish = m.game.add_dish(chosen)
	for i in 3:
		await process_frame
	m.game.speed = 600.0  # (300 s in 30 frames: the dishes' histories have samples to go on level with)
	for i in 30:
		await process_frame
	m.game.speed = 1.0
	var n_first := first.number
	var n_second := second.number
	var n_third := third.number
	var labels := {n_first: m.game.labels[first], n_second: m.game.labels[second], n_third: m.game.labels[third]}
	var third_world := fake.world_of(third.handle)
	third.bloom_density = 0.08  # (the dish's own setting: its spec holds it, and its world is told)
	third_world.apply({"op": "add_plankton", "pos": Vector2(10.0, 0.0)})
	fake.reply_frames = 30  # (the freeze has not answered when the save is asked)
	m.freeze_dish(third)
	await process_frame
	m.set_main_dish(second)
	await process_frame
	var most_number := maxi(n_first, maxi(n_second, n_third))
	var bups := {m.game.labels[first]: first.population(), m.game.labels[second]: second.population()}
	var entry: FrozenDish = m.game.frozen[0]
	var frozen_clock: float = entry.time
	var origin_before: float = float(entry.host["history"].get("history_origin", 0.0))
	var samples_before: int = (entry.host["history"]["history"]["pop"] as Array).size()
	TestUtil.check(samples_before >= 2, "the frozen dish had history samples (%d)" % samples_before)
	TestUtil.check(m.game.dishes.size() == 2 and m.game.frozen.size() == 1 and n_third > n_first and n_third > n_second, "two dishes run and one is frozen, the frozen one with the highest number")
	TestUtil.check(entry.is_freezing(), "the frozen dish's freeze has not answered when the save is asked")
	var shown: float = m.game.world_time() - m.game.began
	var world_at_save: float = m.game.world_time()
	var game_began_first: float = m.game.began
	m.game.save()
	fake.reply_frames = 1
	var frozen_blob: DishBlob = (entry.reply as SimReply).value()
	var frozen_world_time: float = float(frozen_blob.world["time"]) if frozen_blob != null else -1.0
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCRATCH))
	var keys: Array = (written as Dictionary).keys() if written is Dictionary else []
	keys.sort()
	TestUtil.check(keys == ["clock", "dishes", "frozen", "goals", "label_of", "labels_given", "main", "next_dish_number", "settings", "version"], "a save holds the dishes, the frozen dishes, the clock, the numbering, the goals and the game's settings (%s)" % [keys])
	var saved := SaveGame.read(SCRATCH)
	TestUtil.check(not saved.is_empty() and saved["dishes"].size() == 2 and saved["frozen"].size() == 1 and int(saved["label_of"].size()) == 3, "it holds both running dishes, the frozen one (its freeze answered by the time the save did) and the three labels")
	TestUtil.check(frozen_blob != null and not frozen_blob.world["plankton"].is_empty() and frozen_blob.spec["bloom_density"] > 0.0 and is_finite(float(frozen_blob.world["bloom_due"])) and frozen_world_time > 1000.0, "the frozen dish's world block has a plankton and a bloom due, its spec the bloom, at a time that is not 0")
	TestUtil.check(saved.get("frozen", []).size() == 1 and absf(float(saved["frozen"][0]["frozen_at"]) - (frozen_world_time - game_began_first)) < 1e-6, "its save has the moment the dish was frozen at, on the game's clock (%s, the blob's time %.3f less the game's %.3f)" % [saved["frozen"][0].get("frozen_at"), frozen_world_time, game_began_first])
	TestUtil.check(saved.get("frozen", []).size() == 1 and (SaveGame.picture_of(saved["frozen"][0]) == null) == (entry.picture == null), "the frozen dish's picture is in it when the shelf has one")
	m.queue_free()
	await process_frame

	# Loaded after the world has gone on.
	fake.jump_clock(5000.0)
	m = TestUtil.goal_game(self, SCRATCH, true)
	var carried: float = m.game.world_time() - m.game.began
	var gap: float = m.game.world_time() - world_at_save
	TestUtil.check(gap > 4999.0, "the world's clock has moved on since the save (%.1f s)" % gap)
	TestUtil.check(absf(carried - shown) < 1e-6 and shown > 0.0, "the game's clock carries on from the save (%.3f, saved at %.3f), not from the world's (%.1f)" % [carried, shown, m.game.world_time()])
	for i in 4:
		await process_frame
	var loaded_labels := {}
	for d: Dish in m.game.dishes:
		loaded_labels[d.number] = m.game.labels[d]
	TestUtil.check(m.game.dishes.size() == 2 and m.game.frozen.size() == 1, "a loaded game has both running dishes and the frozen one on the shelf")
	TestUtil.check(loaded_labels.size() == 2 and loaded_labels[n_first] == labels[n_first] and loaded_labels[n_second] == labels[n_second], "the dishes keep their world numbers and the numbers they are shown by (%s)" % [loaded_labels])
	TestUtil.check(m.game.labels[m.dish] == labels[n_second] and m.dish.number == n_second, "the dish that was in the main view is in it")
	var counts_ok := true
	for d: Dish in m.game.dishes:
		counts_ok = counts_ok and d.population() == bups[m.game.labels[d]] and d.population() > 0
	TestUtil.check(counts_ok, "each running dish has the bups it was saved with")
	TestUtil.check(m.game.next_number > most_number and m.game.labels_given == 3 and m.game.tracker.all_done() and not m.toolbar.button_for(Toolbar.Tool.PIPETTE).disabled and m.freezer_section.visible, "the numbering and the goals are back, and the mechanics stay open")
	var loaded_entry: FrozenDish = m.game.frozen[0]
	TestUtil.check(loaded_entry.label == labels[n_third] and loaded_entry.number == n_third and absf(float(loaded_entry.time) - frozen_clock) < 1e-6 and loaded_entry.bups == 20, "the frozen dish keeps its number, its label, its count and the time it was frozen on the game's clock")

	# A new dish is numbered past every dish the saved game had.
	m.game.pipette(m.dish, Vector2.ZERO, 250.0)
	for i in 4:
		await process_frame
	var made: Dish = m.dish
	TestUtil.check(made.number > most_number and m.game.dishes.size() == 3, "a pipette after the load takes a world number past every saved dish's (%d, the highest saved %d)" % [made.number, most_number])

	# Saved again with the dish still frozen: the freeze moment is the same on the game's clock, its blob's world block and history origin as first saved (a load leaves a frozen blob as it was).
	var frozen_at_first := frozen_world_time + gap  # (the freeze moment on the clock this load's world is on: the pad's control below)
	var frozen_at_game := frozen_world_time - game_began_first  # (the freeze moment on the game's clock, the same in every save)
	var world_at_second_save: float = m.game.world_time()
	m.game.save()
	var saved_again := SaveGame.read(SCRATCH)
	var again_blob: DishBlob = DishCodec.read_blob(saved_again["frozen"][0]["dish"], SaveGame.settings_of(saved_again)) if not saved_again.is_empty() and saved_again["frozen"].size() == 1 else null
	TestUtil.check(again_blob != null and absf(float(saved_again["frozen"][0]["frozen_at"]) - frozen_at_game) < 1e-6, "a second save writes the same freeze moment on the game's clock (%s, expected %.3f)" % [saved_again["frozen"][0].get("frozen_at") if again_blob != null else "none", frozen_at_game])
	TestUtil.check(again_blob != null and again_blob.world == frozen_blob.world, "...and the blob's world block as first saved")
	TestUtil.check(again_blob != null and absf(float(again_blob.host["history"]["history_origin"]) - origin_before) < 1e-6, "...and the history origin as first saved")

	# The unfreeze hands the world the blob as it was frozen: the simulation moves what was due on from the blob's own time (DishWorld.load_blob), as for a freeze and
	# an unfreeze without a save. The history goes level from the moment it was frozen at, on this clock, to now.
	await _thaw_and_check(m, fake, loaded_entry, frozen_blob, origin_before, gap, frozen_at_first, frozen_world_time, samples_before, "the dish loaded after the world has gone on")
	TestUtil.check(m.game.frozen.is_empty() and m.game.dishes.size() == 4 and m.game.dishes.any(func(d: Dish) -> bool: return d.number == n_third and m.game.labels[d] == labels[n_third] and d.population() == 20), "the unfrozen dish runs again under its number and label")
	m.queue_free()
	await process_frame

	# The second save, loaded in a world whose clock is behind (a new program run): a negative gap, and the same checks. The world has gone on a while before the unfreeze.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.goal_game(self, SCRATCH, true)
	var gap_back: float = m.game.world_time() - world_at_second_save
	TestUtil.check(gap_back < -4000.0, "the new world's clock is behind the save's (%.1f s)" % gap_back)
	m.toolbar.set_paused(false)
	m.game.speed = 600.0
	for i in 30:
		await process_frame
	m.game.speed = 1.0
	var back_entry: FrozenDish = m.game.frozen[0] if m.game.frozen.size() == 1 else null
	var frozen_world_back := frozen_at_first + gap_back  # (the freeze moment on this world's clock)
	TestUtil.check(back_entry != null and absf(float(back_entry.saved_at) - frozen_at_game) < 1e-6 and m.game.world_time() > frozen_world_back + 200.0, "the loaded dish's freeze moment is on the game's clock, and the world has gone on since (%.1f, now %.1f)" % [frozen_world_back, m.game.world_time()])
	await _thaw_and_check(m, fake, back_entry, frozen_blob, origin_before, gap + gap_back, frozen_world_back, frozen_at_first, samples_before, "the dish loaded in a world whose clock is behind")

	m.queue_free()
	await process_frame
	SaveGame.delete(SCRATCH)


## Thaw `entry` and check the dish is handed to the world as it was frozen: with the world block it was frozen with, its history origin moved on by
## `gap` seconds, and its history padded from the freeze moment on this world's clock (`frozen_here`), not the one it was saved on (`frozen_there`).
func _thaw_and_check(m: Node, fake: FakeWorld, entry: FrozenDish, frozen_blob: DishBlob, origin_before: float, gap: float, frozen_here: float, frozen_there: float, samples_before: int, what: String) -> void:
	var unfrozen_at: float = m.game.world_time()
	m.game.thaw(entry)
	for i in 4:
		await process_frame
	var thaws := fake.calls_of(SimCommand.Thaw)
	var handed: DishBlob = thaws[-1].blob if not thaws.is_empty() else null
	TestUtil.check(handed != null and handed.world == frozen_blob.world, "%s: the dish is handed over with the world block it was frozen with" % what)
	TestUtil.check(handed != null and absf(float(handed.host["history"]["history_origin"]) - (origin_before + gap)) < 1e-6, "%s: its history origin is moved on by the world's clock (%.3f s)" % [what, gap])
	var padded := clampi(DishHistory.boundary_of(unfrozen_at) - DishHistory.boundary_of(frozen_here), 0, DishHistory.LEN)
	var unshifted := clampi(DishHistory.boundary_of(unfrozen_at) - DishHistory.boundary_of(frozen_there), 0, DishHistory.LEN)
	var direction_ok := padded < unshifted if frozen_here > frozen_there else padded > unshifted
	TestUtil.check(handed != null and direction_ok and (handed.host["history"]["history"]["pop"] as Array).size() == samples_before + padded, "%s: its history is padded from the freeze moment on this clock, not the one it was saved on (%d samples, %d padded, not %d)" % [what, (handed.host["history"]["history"]["pop"] as Array).size() if handed != null else -1, padded, unshifted])


## A thaw the memory budget refuses, with the save asked before the screen has seen the refusal: the dish is in the save as frozen, not lost
## between the two lists (its entry still says thawing until the refusal arrives).
func _refused_thaw() -> void:
	SaveGame.delete(SCRATCH)
	var fake := TestUtil.use_fake_world(self)
	var m: Node = TestUtil.goal_game(self, SCRATCH)
	m.toolbar.set_paused(false)
	for i in 30:
		await process_frame
	var second: Dish = m.game.add_dish(TestUtil.small_start())
	for i in 3:
		await process_frame
	m.freeze_dish(second)
	for i in 3:
		await process_frame  # (the freeze answers: the entry has its blob)
	var entry: FrozenDish = m.game.frozen[0]
	var world_number: int = entry.number
	fake.refuse_next(SimCommand.Thaw)
	m.game.thaw(entry)
	m.game.save()  # (no frame between: the refusal has not come, and the entry still says thawing)
	var saved := SaveGame.read(SCRATCH)
	var frozen: Array = saved.get("frozen", [])
	var frozen_blob: DishBlob = DishCodec.read_blob(frozen[0]["dish"], SaveGame.settings_of(saved)) if frozen.size() == 1 else null
	TestUtil.check(frozen_blob != null and frozen_blob.number() == world_number and saved.get("dishes", []).size() == 1, "a thaw the memory budget refuses, with the save asked before the screen has seen it, leaves the dish in the save as frozen")
	m.queue_free()
	await process_frame
	SaveGame.delete(SCRATCH)


## A running world failure puts its dialog over another open one, and the dialog comes back if it is dismissed.
func _world_stopped() -> void:
	var fake := TestUtil.use_fake_world(self)
	var m: Node = TestUtil.game_screen(self, TestUtil.small_start())
	await process_frame
	m.old_dish_dialog.popup_centered()
	TestUtil.check(m.old_dish_dialog.visible, "another dialog is open before the failure")
	fake.fail("the device did not finish")
	for i in 3:
		await process_frame
	TestUtil.check(m.game.stopped and m.world_stopped_dialog.visible and not m.old_dish_dialog.visible, "the stopped world's dialog replaces the open dialog")
	TestUtil.check(m.world_stopped_dialog.dialog_text == Strings.t("hud.world_stopped_text") and m.world_stopped_dialog.ok_button_text == Strings.t("hud.world_stopped_ok"), "the dialog says what happened and what its button does")
	m.world_stopped_dialog.hide()
	await process_frame
	await process_frame
	TestUtil.check(m.world_stopped_dialog.visible, "the stopped world's dialog returns if it is dismissed")
	m.queue_free()
	await process_frame


## The stopped-world dialog also replaces the free-mode quit confirmation and a failed-save dialog, and clears a pending trash entry.
func _world_stopped_dialogs() -> void:
	for kind: String in ["confirm", "save_failed"]:
		var fake := TestUtil.use_fake_world(self)
		var m: Node = TestUtil.game_screen(self, TestUtil.small_start())
		await process_frame
		var dialog: AcceptDialog = m.pause_menu.confirm if kind == "confirm" else m.save_failed_dialog
		dialog.popup_centered()
		m._entry_to_trash = FrozenDish.new()
		fake.fail("the device did not finish")
		for i in 3:
			await process_frame
		TestUtil.check(m.game.stopped and m.world_stopped_dialog.visible and not dialog.visible and m._entry_to_trash == null, "the stopped-world dialog replaces the %s dialog" % kind)
		m.queue_free()
		await process_frame
		await process_frame


## A goal game normally handles close requests itself. Once the world has stopped, the OS close route must be automatic again, as in free mode.
func _world_stopped_close_setting() -> void:
	SaveGame.delete(SCRATCH)
	var fake := TestUtil.use_fake_world(self)
	var m: Node = TestUtil.goal_game(self, SCRATCH)
	await process_frame
	TestUtil.check(not root.get_tree().auto_accept_quit, "a goal game handles its own close request before the failure")
	fake.fail("the device did not finish")
	for i in 3:
		await process_frame
	TestUtil.check(m.game.stopped and root.get_tree().auto_accept_quit, "the stopped goal game lets the OS close it")
	m.queue_free()
	await process_frame
	await process_frame
	SaveGame.delete(SCRATCH)


## The end of the game: it comes whenever the freezer is empty and no running dish has bups, however it came to that — the last running dish
## dying out and the only frozen dish trashed (its freeze answered or still freezing), a freeze the simulation could not do, the last living dish
## trashed while a dead one waits, a dish frozen with no bups unfrozen as the last one, the only frozen dish trashed while a pipette in the empty last dish
## is unanswered, the last living dish retired beside one or two unfrozen empty ones. Each ends with the end dialog up and the `end` hold on.
## The game does not end while another dish is frozen, while a living dish runs, or between an unfreeze and the snapshot that shows its dish.
## A refused unfreeze that leaves one empty dish has it wait for the next unfreeze. After such an end, starting again and then freezing and unfreezing a
## dish leaves the new game's first dish there.
func _game_ends() -> void:
	var chosen := TestUtil.small_start()
	chosen.bups = 40
	chosen.nutrient_density = 40

	# The last running dish dies out and the only frozen dish is trashed, its freeze answered.
	var fake := TestUtil.use_fake_world(self)
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	var a: Dish = m.dish
	var b: Dish = m.game.add_dish(chosen)
	await process_frame
	TestUtil.check(not m.game.holds.has(&"end"), "the game does not end while a living dish runs")
	m.freeze_dish(b)
	for i in 3:
		await process_frame  # (the freeze answers: the entry has its blob)
	var frozen: FrozenDish = m.game.frozen[0]
	fake.kill(a.handle)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.left_empty == a and not m.game.holds.has(&"end") and not m.end_dialog.visible, "the last dish dying out with a dish frozen waits, and the game does not end while another dish is frozen")
	var lasted := Strings.t("hud.end_survived", [SimClock.format(a.time - m.game.began)])
	m.toolbar.set_paused(false)
	m.game.speed = 10000.0
	for i in 30:
		await process_frame
	m.game.trash_frozen(frozen)
	for i in 2:
		await process_frame
	TestUtil.check(m.game.holds.has(&"end") and m.end_dialog.visible and m.game.left_empty == null, "trashing the only frozen dish ends the game")
	TestUtil.check(m.end_dialog.dialog_text.split("\n").has(lasted), "the end says how long the colony lived, however long after it the freezer was emptied (%s)" % m.end_dialog.dialog_text)
	m.end_dialog.confirmed.emit()  # (start again)
	for i in 3:
		await process_frame
	m.toolbar.set_paused(false)
	TestUtil.check(not m.game.paused and not m.toolbar.speed_1_button.disabled, "a game started again can be played")
	m.queue_free()
	await process_frame

	# The same, with the frozen dish's freeze still unanswered (the family tree's worker held).
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	await process_frame
	fake.hold_worker = true
	m.freeze_dish(b)
	for i in 3:
		await process_frame  # (the freeze has not answered: the worker is held)
	frozen = m.game.frozen[0]
	TestUtil.check(frozen.is_freezing(), "the dish is still freezing")
	fake.kill(a.handle)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.left_empty == a and not m.game.holds.has(&"end"), "the last dish dying out with a dish still freezing waits")
	m.game.trash_frozen(frozen)
	for i in 2:
		await process_frame
	TestUtil.check(m.game.holds.has(&"end") and m.end_dialog.visible, "trashing a dish still freezing ends the game")
	m.queue_free()
	await process_frame

	# A freeze that answers nothing while the last dish is empty: the entry leaves the freezer, and the game ends.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	await process_frame
	fake.kill(a.handle)
	for i in 5:
		await process_frame  # (a has died out and waits, with b still running)
	TestUtil.check(m.game.extinct.has(a) and m.game.dishes.size() == 2 and not m.game.holds.has(&"end"), "a dish dying out with another running waits, and the game does not end")
	fake.refuse_next(SimCommand.Freeze)
	m.freeze_dish(b)
	for i in 3:
		await process_frame  # (the freeze answers nothing: the entry leaves the freezer)
	TestUtil.check(m.game.frozen.is_empty() and m.game.holds.has(&"end") and m.end_dialog.visible, "a freeze that answers nothing while the last dish is empty ends the game")
	m.queue_free()
	await process_frame

	# The last living dish is trashed while a dead one waits to be retired.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	await process_frame
	fake.kill(a.handle)
	for i in 5:
		await process_frame  # (a has died out and waits, with b still running)
	TestUtil.check(m.game.extinct.has(a) and m.game.dishes.size() == 2 and not m.game.holds.has(&"end"), "a dead dish waits to be retired, and the game does not end")
	m.game.trash(b)
	for i in 2:
		await process_frame
	TestUtil.check(m.game.holds.has(&"end") and m.end_dialog.visible, "trashing the last living dish while a dead one waits ends the game")
	m.queue_free()
	await process_frame

	# A dish frozen with no bups is unfrozen as the last one: it is not called extinct, but it is empty, and the game ends.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	await process_frame
	fake.kill(b.handle)
	m.freeze_dish(b)  # (no frame between: b is frozen with no bups, before any snapshot has shown it extinct)
	for i in 3:
		await process_frame  # (the freeze answers: the entry has its blob, with no bups)
	frozen = m.game.frozen[0]
	fake.kill(a.handle)
	for i in 5:
		await process_frame  # (a has died out: the last dish, empty, waiting for the freezer)
	TestUtil.check(m.game.left_empty == a and not m.game.holds.has(&"end"), "the last dish dying out with a dish frozen waits")
	m.game.thaw(frozen)
	TestUtil.check(not m.game.holds.has(&"end"), "the game does not end between an unfreeze and the snapshot that shows its dish")
	for i in 5:
		await process_frame  # (the snapshot shows the thawed dish, with no bups)
	TestUtil.check(m.game.holds.has(&"end") and m.end_dialog.visible, "a dish frozen with no bups, unfrozen as the last one, ends the game")
	m.queue_free()
	await process_frame

	# The only frozen dish is trashed while a pipette in the empty last dish is unanswered.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	await process_frame
	m.freeze_dish(b)
	for i in 3:
		await process_frame
	fake.kill(a.handle)
	for i in 5:
		await process_frame
	m.game.pipette(m.dish, Vector2.ZERO, 50.0)
	m.game.trash_frozen(m.game.frozen[0])
	TestUtil.check(not m.game.pipetting.is_empty() and not m.game.holds.has(&"end"), "the game does not end while a pipette is unanswered")
	for i in 5:
		await process_frame  # (the pipette answers: it moved nothing)
	TestUtil.check(m.game.holds.has(&"end") and m.end_dialog.visible, "the last frozen dish trashed before a pipette answers ends the game")
	m.queue_free()
	await process_frame

	# The last living dish dies out beside unfrozen empty ones (one, then two), and is retired.
	for empties: int in [1, 2]:
		fake = TestUtil.use_fake_world(self)
		m = TestUtil.game_screen(self, chosen)
		await process_frame
		m.toolbar.set_paused(false)
		a = m.dish
		for i in empties:
			b = m.game.add_dish(chosen)
			await process_frame
			fake.kill(b.handle)
			m.freeze_dish(b)  # (no frame between: it is frozen with no bups, and is never called extinct)
			for k in 3:
				await process_frame
		for entry: FrozenDish in m.game.frozen.duplicate():
			m.game.thaw(entry)
			for k in 4:
				await process_frame
		TestUtil.check(m.game.dishes.size() == 1 + empties and m.game.frozen.is_empty() and not m.game.holds.has(&"end"), "%d empty dishes run beside a living one, and the game goes on" % empties)
		fake.kill(a.handle)
		for i in 5:
			await process_frame
		TestUtil.check(m.game.extinct.size() == 1 and m.game.dishes.size() == 1 + empties and not m.game.holds.has(&"end"), "the dish that died out beside %d empty ones waits to be retired" % empties)
		m.toolbar.set_paused(false)
		for i in 3:
			await process_frame
		TestUtil.check(m.game.holds.has(&"end") and m.end_dialog.visible and m.game.dishes.size() == 1, "retiring the last living dish beside %d unfrozen empty ones ends the game, with one dish left" % empties)
		m.queue_free()
		await process_frame

	# An unfreeze is refused after the last living dish was trashed: the dead dish left is the last one, and the next unfrozen dish takes its place.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	var c: Dish = m.game.add_dish(chosen)
	await process_frame
	m.freeze_dish(c)
	for i in 3:
		await process_frame
	fake.kill(a.handle)
	for i in 5:
		await process_frame
	fake.refuse_next(SimCommand.Thaw)
	m.game.thaw(m.game.frozen[0])
	m.game.trash(b)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.dishes.size() == 1 and m.dish == a and m.game.left_empty == a and m.game.frozen.size() == 1 and not m.game.holds.has(&"end"), "a refused unfreeze that leaves one empty dish has it wait for the next one")
	for i in 5:
		await process_frame
	TestUtil.check(m.banner.text == Strings.t("banner.memory_budget") and m.game.paused and m.toolbar.resume_locked, "the banner about the refusal has its time, and the game cannot be played meanwhile")
	m.game.thaw(m.game.frozen[0])
	for i in 5:
		await process_frame
	TestUtil.check(m.game.dishes.size() == 1 and m.dish.population() == 40, "and the next unfrozen dish takes its place")
	m.queue_free()
	await process_frame

	# After such an end, starting again and then freezing and unfreezing a dish leaves the new game's first dish there.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.game_screen(self, chosen)
	await process_frame
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	await process_frame
	fake.kill(a.handle)
	for i in 5:
		await process_frame
	m.game.trash(b)
	for i in 2:
		await process_frame
	TestUtil.check(m.game.holds.has(&"end"), "the game is over")
	m.end_dialog.confirmed.emit()  # (start again)
	for i in 3:
		await process_frame
	m.toolbar.set_paused(false)
	var first_again: Dish = m.dish
	TestUtil.check(not m.game.holds.has(&"end") and m.game.dishes.size() == 1 and m.dish == first_again and first_again.population() > 0, "starting again gives a new first dish with bups")
	var second_again: Dish = m.game.add_dish(chosen)
	await process_frame
	m.freeze_dish(second_again)
	for i in 3:
		await process_frame
	var frozen_again: FrozenDish = m.game.frozen[0]
	m.game.thaw(frozen_again)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.dishes.has(first_again) and first_again.population() > 0 and m.game.dishes.size() == 2, "after starting again, freezing and unfreezing a dish leaves the new first dish there")
	m.queue_free()
	await process_frame


## The empty last dish in a save: the last running dish dies out with a dish frozen, the game is left, and the load has the frozen dish on the shelf
## and the empty dish in view, with no end dialog and not extinct again, and cannot be played; the unfrozen dish then takes its place. The same with several running dishes,
## all dead and not yet retired. After such a load, trashing the frozen dish ends the game. With nothing frozen, nothing is written and the old save
## stays. A save made by hand with an empty dish and nothing frozen is refused.
func _empty_last_dish() -> void:
	SaveGame.delete(SCRATCH)
	var chosen := TestUtil.small_start()
	chosen.bups = 40
	chosen.nutrient_density = 40

	# The last running dish dies out with a dish frozen; the game is left and loaded.
	var fake := TestUtil.use_fake_world(self)
	var m: Node = TestUtil.goal_game(self, SCRATCH)
	m.game.tracker.index = m.game.tracker.goals.size()  # (every mechanic is open, the freezer among them)
	m._sync_unlocks()
	m.toolbar.set_paused(false)
	var a: Dish = m.dish
	var b: Dish = m.game.add_dish(chosen)
	await process_frame
	m.freeze_dish(b)
	for i in 3:
		await process_frame  # (the freeze answers: the entry has its blob)
	TestUtil.check(m.game.frozen.size() == 1 and m.game.dishes.size() == 1, "the dish is frozen and one dish runs")
	fake.kill(a.handle)
	for i in 5:
		await process_frame  # (a has died out: the last dish, empty, waiting for the freezer)
	TestUtil.check(m.game.left_empty == a and not m.game.holds.has(&"end"), "the last dish dying out with a dish frozen waits")
	m.game.save()  # (the game is left: it is saved with the empty dish and the frozen one)
	var saved := SaveGame.read(SCRATCH)
	TestUtil.check(not saved.is_empty() and saved["dishes"].size() == 1 and saved["frozen"].size() == 1, "the save holds the empty running dish and the frozen one")
	m.queue_free()
	await process_frame

	# Loaded: the frozen dish is on the shelf, the empty dish in view, no end of the game, and it is not extinct again.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.goal_game(self, SCRATCH, true)
	await process_frame
	var empty_loaded: Dish = m.dish
	TestUtil.check(m.game.dishes.size() == 1 and m.game.frozen.size() == 1, "the loaded game has the empty dish and the frozen one on the shelf")
	TestUtil.check(m.game.left_empty == empty_loaded and not m.game.holds.has(&"end") and not m.end_dialog.visible and m.game.extinct.is_empty(), "the empty dish is the last one, not extinct again, with no end of the game")
	for i in 5:
		await process_frame  # (a snapshot shows the empty dish with no bups)
	TestUtil.check(m.dish == empty_loaded and not m.game.holds.has(&"end") and not m.end_dialog.visible and m.game.extinct.is_empty(), "the empty dish is still not extinct again and the game goes on once a snapshot has shown it")
	await _cannot_play(fake, m, "loaded with the last dish empty")
	if not m.game.frozen.is_empty():
		m.game.thaw(m.game.frozen[0])
	for i in 5:
		await process_frame  # (the unfrozen dish comes back under its own number)
	TestUtil.check(m.game.dishes.size() == 1 and m.dish != empty_loaded and m.game.dishes.has(m.dish), "the unfrozen dish takes the empty dish's place")
	await _can_play(m, "unfrozen after such a load")
	m.queue_free()
	await process_frame

	# The same with several running dishes, all dead and not yet retired: one empty dish is saved, not all of them.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.goal_game(self, SCRATCH)
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	var c: Dish = m.game.add_dish(chosen)
	await process_frame
	m.freeze_dish(c)
	for i in 3:
		await process_frame
	fake.kill(a.handle)
	fake.kill(b.handle)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.extinct.size() == 2 and m.game.frozen.size() == 1, "two dishes are dead and wait to be retired, and one is frozen")
	m.game.save()
	saved = SaveGame.read(SCRATCH)
	TestUtil.check(not saved.is_empty() and saved["dishes"].size() == 1 and saved["frozen"].size() == 1, "the save holds one empty running dish, not the dead ones, and the frozen one")
	m.queue_free()
	await process_frame

	# Loaded: the empty dish in view and the frozen one on the shelf, no end of the game, nothing extinct again, and a thaw puts the unfrozen dish in its place.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.goal_game(self, SCRATCH, true)
	await process_frame
	var several_loaded: Dish = m.dish
	TestUtil.check(m.game.dishes.size() == 1 and m.game.dishes.has(several_loaded) and m.game.frozen.size() == 1, "after several dead dishes, the loaded game has the empty dish in view and the frozen one on the shelf")
	TestUtil.check(m.game.left_empty == several_loaded and not m.game.holds.has(&"end") and not m.end_dialog.visible and m.game.extinct.is_empty(), "after several dead dishes, the empty dish is the last one, not extinct again, with no end of the game")
	for i in 5:
		await process_frame  # (a snapshot shows the empty dish with no bups)
	TestUtil.check(m.dish == several_loaded and not m.game.holds.has(&"end") and not m.end_dialog.visible and m.game.extinct.is_empty(), "after several dead dishes, the empty dish is still not extinct again and the game goes on once a snapshot has shown it")
	if not m.game.frozen.is_empty():
		m.game.thaw(m.game.frozen[0])
	for i in 5:
		await process_frame  # (the unfrozen dish comes back under its own number)
	TestUtil.check(m.game.dishes.size() == 1 and m.dish != several_loaded and m.game.dishes.has(m.dish), "after several dead dishes, the unfrozen dish takes the empty dish's place")
	m.queue_free()
	await process_frame

	# After such a load, trashing the frozen dish ends the game.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.goal_game(self, SCRATCH)
	m.toolbar.set_paused(false)
	a = m.dish
	b = m.game.add_dish(chosen)
	await process_frame
	m.freeze_dish(b)
	for i in 3:
		await process_frame
	fake.kill(a.handle)
	for i in 5:
		await process_frame
	m.game.save()
	m.queue_free()
	await process_frame
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.goal_game(self, SCRATCH, true)
	for i in 5:
		await process_frame  # (a snapshot shows the empty dish with no bups)
	TestUtil.check(m.game.dishes.size() == 1 and m.game.frozen.size() == 1, "the loaded game has the empty dish and the frozen one")
	if not m.game.frozen.is_empty():
		m.game.trash_frozen(m.game.frozen[0])
	for i in 2:
		await process_frame
	TestUtil.check(m.game.holds.has(&"end") and m.end_dialog.visible, "trashing the frozen dish after such a load ends the game")
	m.queue_free()
	await process_frame

	# With nothing frozen, nothing is written and the old save stays.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.goal_game(self, SCRATCH)
	m.toolbar.set_paused(false)
	a = m.dish
	for i in 3:
		await process_frame
	m.game.save()
	var old_save := FileAccess.get_file_as_string(SCRATCH)
	TestUtil.check(not old_save.is_empty(), "a game with a living dish is saved")
	fake.kill(a.handle)
	for i in 5:
		await process_frame
	m.game.save()
	TestUtil.check(FileAccess.get_file_as_string(SCRATCH) == old_save, "with nothing frozen, nothing is written and the old save stays")
	m.queue_free()
	await process_frame

	# A save made by hand with an empty running dish and nothing frozen is refused: the load returns false and the save is deleted.
	fake = TestUtil.use_fake_world(self)
	m = TestUtil.goal_game(self, SCRATCH)
	m.toolbar.set_paused(false)
	a = m.dish
	await process_frame
	m.game.save()
	var hand := SaveGame.read(SCRATCH)
	TestUtil.check(not hand.is_empty() and hand["dishes"].size() == 1, "a game with a living dish is saved for the hand-made save")
	var blob: Dictionary = hand["dishes"][0]["dish"]
	var records: PackedByteArray = DishCodec.unpack_bytes(blob["records"])
	records.resize(0)
	blob["records"] = DishCodec.pack_bytes(records)
	var dstate: PackedByteArray = DishCodec.unpack_bytes(blob["dstate"])
	dstate.encode_u32(GpuLayout.DS_COUNT * 4, 0)
	blob["dstate"] = DishCodec.pack_bytes(dstate)
	hand["frozen"] = []
	SaveGame.write(hand, SCRATCH)
	m.queue_free()
	await process_frame
	m = TestUtil.goal_game(self, SCRATCH, true)
	for i in 2:
		await process_frame  # (the dish in view has its count once its snapshot handler has run)
	TestUtil.check(SaveGame.read(SCRATCH).is_empty(), "a save with an empty running dish and nothing frozen is refused and deleted")
	TestUtil.check(m.game.dishes.size() == 1 and m.dish.population() > 0, "the refused load starts a new game")
	m.queue_free()
	await process_frame


## A saved game continued with one of its running dishes refused: even with every goal still locked, the freezer section shows the dish and the
## banner names it. The save is made with two running dishes so the refused one is not the last running dish.
func _refused_continue() -> void:
	SaveGame.delete(SCRATCH)
	var fake := TestUtil.use_fake_world(self)
	var m: Node = TestUtil.goal_game(self, SCRATCH)
	for i in 3:
		await process_frame
	var second: Dish = m.game.add_dish(TestUtil.small_start())
	for i in 3:
		await process_frame
	m.game.save()
	var saved := SaveGame.read(SCRATCH)
	TestUtil.check(not saved.is_empty() and saved["dishes"].size() == 2 and saved["frozen"].is_empty(), "the Continue refusal screen has a save with two running dishes")
	m.queue_free()
	await process_frame

	fake = TestUtil.use_fake_world(self)
	fake.refuse_next(SimCommand.Thaw)
	m = TestUtil.goal_game(self, SCRATCH, true)
	for i in 5:
		await process_frame
	TestUtil.check(not m.game.all_unlocked() and m.freezer_section.visible, "a refused saved dish shows the freezer section while every goal is still locked")
	TestUtil.check(m.game.frozen.size() == 1 and m.game.frozen[0].label == 1, "the refused saved dish is in the freezer under its shown number")
	TestUtil.check(m.banner.text == Strings.t("banner.memory_freezer", [str(m.game.frozen[0].label)]), "the banner names the dish in the freezer (%s)" % m.banner.text)
	m.queue_free()
	await process_frame
	SaveGame.delete(SCRATCH)


## The persistent banner for a refused last running dish keeps the smaller note style after the temporary advice expires.
func _left_empty_banner_style() -> void:
	SaveGame.delete(SCRATCH)
	var fake := TestUtil.use_fake_world(self)
	var m: Node = TestUtil.goal_game(self, SCRATCH)
	for i in 3:
		await process_frame
	var second: Dish = m.game.add_dish(TestUtil.small_start())
	for i in 3:
		await process_frame
	m.freeze_dish(second)
	for i in 5:
		await process_frame
	m.game.save()
	var saved := SaveGame.read(SCRATCH)
	TestUtil.check(not saved.is_empty() and saved["dishes"].size() == 1 and saved["frozen"].size() == 1, "the banner test save has one running and one frozen dish")
	m.queue_free()
	await process_frame

	fake = TestUtil.use_fake_world(self)
	fake.refuse_next(SimCommand.Thaw)
	m = TestUtil.goal_game(self, SCRATCH, true)
	for i in 5:
		await process_frame
	TestUtil.check(m.game.left_empty != null and m.game.left_empty.handle < 0 and m.game.frozen.size() == 2, "the refused running dish is the empty last dish beside the frozen dishes")
	TestUtil.check(m.banner.text == Strings.t("banner.memory_freezer", [str(m.game.labels[m.game.left_empty])]), "the banner names the refused dish (%s)" % m.banner.text)
	TestUtil.check(m.banner.theme_type_variation == &"BannerNote", "the refused-dish banner starts as a note")
	m._process(m.BANNER_SECONDS + 0.1)
	TestUtil.check(m.banner.theme_type_variation == &"BannerNote", "the persistent refused-dish banner stays a note after the advice expires")
	m.queue_free()
	await process_frame
	SaveGame.delete(SCRATCH)


## A freeze the family tree's worker is slow to answer (FakeWorld.hold_worker): nothing is held, the row says freezing, a second freeze, a pipette
## and an unfreeze of another dish are done without waiting for it, a trash is done at once, and claims never outlive the dish they were made for,
## even when the game is left first.
func _slow_freeze(chosen: StartConditions) -> void:
	var fake := TestUtil.use_fake_world(self)
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	var first: Dish = m.dish
	m.toolbar.set_paused(false)
	var a: Dish = m.game.add_dish(chosen)
	var b: Dish = m.game.add_dish(chosen)
	var c: Dish = m.game.add_dish(chosen)
	for i in 5:
		await process_frame
	var claims_before: int = fake.store.claim_count()
	var moved_id: int = fake.add_bups(first.handle, [Vector2(400.0, 400.0)])[0]  # (out of the founders' way: the pipette below takes it alone)
	fake.hold_worker = true

	m.freeze_dish(a)
	for i in 3:
		await process_frame
	var entry_a: FrozenDish = m.game.frozen[0]
	var row_a: Control = m.freezer_shelf.row_for(entry_a)
	TestUtil.check(entry_a.is_freezing() and not m.game.holds.stills_world() and m.hud_layer.process_mode == Node.PROCESS_MODE_INHERIT and not m.game.paused, "(slow) a freeze that has not answered holds nothing")
	TestUtil.check(row_a.get_node("Details").visible and row_a.get_node("Row/Unfreeze").disabled and row_a.get_node("Row/Info").disabled and fake.worker_backlog() > 0, "(slow) its row says it is freezing, with Unfreeze and Info off")

	# A second freeze while one is pending is allowed.
	var clock_then := fake.clock
	m.freeze_dish(b)
	for i in 3:
		await process_frame
	var entry_b: FrozenDish = m.game.frozen[1]
	TestUtil.check(m.game.frozen.size() == 2 and m.game._freezing.size() == 2 and fake.calls_of(SimCommand.Freeze).size() == 2 and m.game.dishes.size() == 2 and fake.clock > clock_then, "(slow) a second freeze is allowed, and the world runs on")
	TestUtil.check(entry_b.is_freezing() and m.freezer_shelf.row_for(entry_b).get_node("Details").visible, "(slow) both rows say they are freezing")

	# A pipette is answered without waiting for the freeze: its bup is the new dish's at once, though the family tree has not moved it yet.
	var held_ticket: int = fake.lineage_done()
	m.game.pipette(m.dish, Vector2(400.0, 400.0), 20.0)
	TestUtil.check(fake.calls_of(SimCommand.Pipette).size() == 1 and not m.game.pipetting.is_empty(), "(slow) a pipette is sent while a freeze is pending")
	for i in 3:
		await process_frame
	var receiver: Dish = m.dish
	TestUtil.check(m.game.pipetting.is_empty() and receiver != first and receiver.population() == 1 and fake.lineage_done() == held_ticket, "(slow) and answered before the family tree has done the freeze")
	TestUtil.check(receiver.has_bup(moved_id) and not first.has_bup(moved_id) and not receiver.lineage_info(moved_id).has("moved_to") and first.lineage_info(moved_id).get("moved_to", -1) == receiver.number and not receiver.homes_known(), "(slow) the moved bup lives in the new dish though its record still names the old one")
	m._answer_old_dish("keep")
	for i in 3:
		await process_frame

	# A free-mode save is not made (the goal's is the only one), pending freeze or not.
	m.game.save(false)
	TestUtil.check(m.game.saving == null, "(slow) free mode saves nothing, so a save never waits for a freeze")

	# A trash is done at once; its claims are let go of right after they are made.
	m.game.trash_frozen(entry_b)
	TestUtil.check(not m.game.frozen.has(entry_b) and m.game._freezing.size() == 1 and fake.calls_of(SimCommand.DiscardFrozen).size() == 1, "(slow) a dish still freezing can be trashed at once")
	fake.release_worker()
	for i in 3:
		await process_frame
	TestUtil.check(not entry_a.is_freezing() and m.game._freezing.is_empty() and fake.store.claim_count() > claims_before, "(slow) the other freeze answers when the worker gets to it (claims %d, were %d)" % [fake.store.claim_count(), claims_before])
	var row_done: Control = m.freezer_shelf.row_for(entry_a)
	TestUtil.check(not row_done.get_node("Row/Unfreeze").disabled and not row_done.get_node("Row/Info").disabled and not row_done.get_node("Details").visible, "(slow) its row is a frozen dish's then")
	TestUtil.check(receiver.has_bup(moved_id) and not first.has_bup(moved_id) and receiver.homes_known() and int(fake.store.info(moved_id).get("home", -1)) == receiver.number, "(slow) the family tree moves the pipette's bup to the new dish when it gets to it")

	# An unfreeze while another freeze is pending: the dish runs and shows at once, and its bups' records come when the worker gets to them.
	fake.hold_worker = true
	m.freeze_dish(c)
	TestUtil.check(m.game._freezing.size() == 1, "(slow) a freeze is pending as another dish is unfrozen")
	m.banner.text = ""
	m.game.thaw(entry_a)
	for i in 3:
		await process_frame
	var thawed: Dish = null
	for d: Dish in m.game.dishes:
		if d.number == entry_a.number:
			thawed = d
	var thawed_ids: PackedInt64Array = fake.ids_in(thawed.handle) if thawed != null else PackedInt64Array()
	TestUtil.check(thawed != null and m.game.thawing.is_empty() and not m.game.frozen.has(entry_a) and thawed.population() > 0 and m.banner.text == "", "(slow) the unfrozen dish is shown while a freeze is pending, with no banner")
	TestUtil.check(not thawed_ids.is_empty() and not thawed.has_record(thawed_ids[0]), "(slow) its bups have no family records until the worker gets to them")
	var entry_c: FrozenDish = m.game._freezing[0]
	fake.release_worker()
	for i in 3:
		await process_frame
	TestUtil.check(thawed.has_record(thawed_ids[0]) and thawed.has_bup(thawed_ids[0]) and not entry_c.is_freezing(), "(slow) and has them once it has")
	m.game.trash_frozen(entry_c)
	TestUtil.check(fake.store.claim_count() == claims_before, "(slow) no claim outlives the trashed and unfrozen dishes (%d, were %d)" % [fake.store.claim_count(), claims_before])

	# A bup whose birth the worker has not applied has no record yet: it stays selected and nothing is shown of it; it is shown once the worker
	# has applied it. A selected bup with no record once the worker has caught up is gone, and let go.
	m.set_main_dish(first)
	fake.hold_worker = true
	var born: int = fake.add_bups(first.handle, [Vector2(5.0, 5.0)])[0]
	for i in 2:
		await process_frame
	m.view.selected.bup = born
	for i in 3:
		await process_frame
	TestUtil.check(not first.has_record(born) and m.view_of(first).selected.bup == born and not m.inspector.info_panel.visible, "(slow) a bup with no record yet stays selected, and nothing is shown of it")
	fake.release_worker()
	for i in 3:
		await process_frame
	TestUtil.check(first.has_record(born) and m.view_of(first).selected.bup == born and m.inspector.info_panel.visible, "(slow) once its record is made it is shown")
	m.view_of(first).selected.bup = 987654321
	for i in 3:
		await process_frame
	TestUtil.check(m.view_of(first).selected.bup == -1, "(slow) a bup with no record, with the family tree caught up, is let go")

	# Leaving the game with a freeze pending leaves no claim behind.
	fake.hold_worker = true
	m.freeze_dish(thawed)
	TestUtil.check(m.game._freezing.size() == 1, "(slow) a freeze is pending as the game is left")
	m.queue_free()
	await process_frame
	fake.release_worker()
	TestUtil.check(fake.store.claim_count() == claims_before, "(slow) leaving the game lets go of the claims of a freeze still pending (%d, were %d)" % [fake.store.claim_count(), claims_before])
