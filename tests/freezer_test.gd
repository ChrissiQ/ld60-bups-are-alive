extends SceneTree
## Run: godot --headless --path . -s tests/freezer_test.gd
## The freezer, on the game screen over FakeWorld (a small world kept on the main thread: SimService.use_backend):
## a dish is frozen (the simulation takes it out of the world whole, and answers a frame later), thawed under its own number at the world's
## time, or trashed; a freeze that the family tree's worker is slow to answer (the interface goes on: nothing is held, the row says freezing);
## the question after a pipette; the sections of the tray; the save, which has no freezer.
##
## Expected values [derived from the rules in main.gd and FakeWorld; the fake's clock starts at 3,661 s and
## each frame stands for 1/60 s of real time, times the speed]:
##  - The last dish's buttons say why they are off; with 3 dishes the freeze and trash buttons are on. A freeze sends one FREEZE for
##    the dish's row; the dish leaves the running set and the world's rows at once, its entry keeps its number and its count, and its row
##    is in the freezer. Until the answer comes (one frame) its row says it is freezing (details line shown, Unfreeze and Info off) and the
##    game goes on as it was: the world's next set_time is not paused and the tray takes input.
##  - The freezer's details line gives the time it was frozen at on the game's clock (the world's less the game's beginning: about 300 s
##    after 30 frames at x600), not the world's (3,661 s and more); the dish had at least 2 history samples then (300 s crosses 2 or 3
##    multiples of 120 s).
##  - Thawed 40 frames later at x600 (10 s a frame: 400 s away), it is among the running dishes under its old number once a
##    snapshot shows it, at the world's time, with the bups it was frozen with; its history gains int(400 / 120) = 3 level samples; its
##    founders' family records are alive again with the dish as their home. A thaw the memory budget refuses leaves the entry in the freezer as it was and shows banner.memory_budget; the next one
##    works. DishWorld.load_blob moves what was due on by the time away (100 s saved, loaded at 700 s: bloom due 150 -> 750, a plankton born
##    at 100 and bursting at t -> 700 and t + 600); DishHistory.pad from 100 s to 700 s adds a fine sample for each multiple of 120 s
##    crossed (120 to 600: 5) and a whole-run one for each multiple of 240 s (240, 480: 2).
##  - A trash removes the dish and sends one REMOVE_DISH for its row; trashing a frozen dish asks first, and confirmed, sends one
##    DISCARD_FROZEN, which lets go of its claims on the family tree (LineageStore.claim_count back to what it was), after its freeze's
##    claims are made when the freeze has not answered yet.
##  - With the family tree's worker held (FakeWorld.hold_worker), a freeze stays unanswered: a second freeze is allowed, a trash is done at
##    once, the claims of a trashed dish never outlive it, nor those of a dish left behind with the game. A pipette is answered (its bup moves
##    to the new dish, which is its home there and not the old one's, before and after the family tree's retarget), and an unfreeze of another
##    dish is shown, its bups' records coming once the worker is let go. A bup whose birth the worker has not applied has no record: it stays
##    selected with nothing shown of it, and is shown once the record comes; a selected bup whose record is gone with the worker caught up is
##    let go.
##  - The last running dish dying out with dishes frozen pauses on it and stays, empty, after resuming; an unfreeze takes its place
##    and comes into view; that one dying out is noticed.
##  - A goal-mode save written to a scratch file has only the keys dish, goals and version (no freezer); loaded, the shelf is empty,
##    the dish has the bups it was saved with, and the game's clock carries on from what it was (|shown - saved| < 1e-6 s), though the
##    world's clock moved on; a save whose dish is of another format is no save.
##  - The question after a pipette holds the game until a button answers; Freeze is an answer, and play goes on.

const SCRATCH := "user://freezer_test_save.json"


func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	var fake := FakeWorld.new()
	root.get_node("SimService").use_backend(fake)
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
	var second: Dish = m.add_dish(chosen)
	var third: Dish = m.add_dish(chosen)
	m.sim_speed = 600.0  # (300 s in 30 frames: the dishes' histories have samples to go on level with)
	for i in 30:
		await process_frame
	m.sim_speed = 1.0
	TestUtil.check(not m.freezer_shelf.actions.freeze_button.disabled and m.all_details.visible and m.graph_controls.scope_switch.visible, "with several dishes the button is on, and the all-dishes section and the graph's dish switch show")
	TestUtil.check(m.card_actions.visible and not m.card_actions.trash_button.disabled and m.card_actions.freeze_button.text == "Freeze this dish" and m.card_actions.trash_button.text == "Trash this dish", "the dish card has Freeze and Trash buttons too")
	TestUtil.check(m.card_actions.freeze_button.tooltip_text == "Stash this dish in the freezer for later" and m.card_actions.trash_button.tooltip_text == "Throw this dish out for good", "with several dishes the tips say what the buttons do")
	var extra: Dish = m.add_dish(chosen)
	await process_frame
	var extra_row: int = extra.row
	m.set_main_dish(extra)
	m.card_actions.trash_button.pressed.emit()
	TestUtil.check(m.trash_dialog.visible and m.trash_dialog.title == "Trash dish %d?" % m._dish_numbers[extra] and m.dishes.has(extra), "Trash asks first, and nothing is deleted yet")
	m.trash_dialog.get_cancel_button().pressed.emit()
	TestUtil.check(m.dishes.has(extra), "keeping it leaves it running")
	m.freezer_shelf.trash_requested.emit()
	m.trash_dialog.confirmed.emit()
	TestUtil.check(not m.dishes.has(extra) and m.dishes.size() == 3, "confirming trashes the dish in the main view, from the freezer's button too")
	await process_frame
	TestUtil.check(fake.calls_of(SimCommand.KIND_REMOVE_DISH).filter(func(c: Dictionary) -> bool: return c["args"]["row"] == extra_row).size() == 1 and not fake.rows().has(extra_row), "a trash takes the dish out of the world: one REMOVE_DISH for its row")
	m.set_main_dish(first)

	# Freeze: out of the world at once, the blob a frame later; the game waits quietly meanwhile.
	var number: int = m._dish_numbers[second]
	var world_number: int = second.number
	var bups := second.population()
	var second_row: int = second.row
	var founders: PackedInt64Array = fake.ids_in(second_row)
	var history_before: int = second.history.fine["pop"].size()
	var game_time: float = m.world_time() - m.game_began
	m.freeze_dish(second)
	TestUtil.check(m.dishes.size() == 2 and not m.dishes.has(second) and m.freezer_shelf.entries.size() == 1, "a frozen dish leaves the running dishes and is in the freezer")
	TestUtil.check(fake.calls_of(SimCommand.KIND_FREEZE).size() == 1 and fake.calls_of(SimCommand.KIND_FREEZE)[0]["args"]["row"] == second_row and not fake.rows().has(second_row), "one FREEZE for its row, and the world has it no longer")
	TestUtil.check(m.freezer_shelf.entries[0]["label"] == number and m.freezer_shelf.entries[0]["number"] == world_number and m.freezer_shelf.entries[0]["bups"] == bups and bups == 40, "the freezer keeps its number and its count (%d)" % bups)
	TestUtil.check(not m.holds.stills_world() and not m.paused and m.hud_layer.process_mode == Node.PROCESS_MODE_INHERIT, "nothing waits for the answer: the world runs and the tray takes input")
	var pending_row: Control = m.freezer_shelf.row_for(m.freezer_shelf.entries[0])
	TestUtil.check(FreezerShelf.is_freezing(m.freezer_shelf.entries[0]) and pending_row.get_node("Details").visible and pending_row.get_node("Details").text == Strings.t("hud.frozen_pending") and pending_row.get_node("Row/Unfreeze").disabled and pending_row.get_node("Row/Info").disabled and not pending_row.get_node("Row/Trash").disabled, "until the answer comes its row says it is freezing: Unfreeze and Info are off, Trash is not")
	var clock_then := fake.clock
	await process_frame
	TestUtil.check(fake.clock > clock_then and not fake.calls_of(SimCommand.KIND_SET_TIME)[-1]["args"]["paused"], "the frame it waits for the answer the world runs on")
	await process_frame
	TestUtil.check(not FreezerShelf.is_freezing(m.freezer_shelf.entries[0]) and m._freezing.is_empty(), "the answer has come")
	var row: Control = m.freezer_shelf.row_for(m.freezer_shelf.entries[0])
	TestUtil.check(not row.get_node("Row/Unfreeze").disabled and not row.get_node("Row/Info").disabled, "and the row's Unfreeze and Info are on")
	TestUtil.check(row != null and m.freezer_shelf.rows_made() == 1 and not m.freezer_shelf.empty_note.visible, "its row is in the freezer")
	TestUtil.check(row.get_node("Row/Unfreeze").tooltip_text == "Unfreeze" and row.get_node("Row/Info").tooltip_text == "Info" and row.get_node("Row/Trash").tooltip_text == "Trash", "the row has unfreeze, info and trash buttons")
	TestUtil.check(not row.get_node("Details").visible, "the details are closed")
	row.get_node("Row/Info").pressed.emit()
	var details: Label = m.freezer_shelf.row_for(m.freezer_shelf.entries[0]).get_node("Details")
	TestUtil.check(details.visible and details.text.contains("%s bups" % UiText.thousands(bups)), "the info button opens the details")
	TestUtil.check(details.text.contains(SimClock.format(game_time)) and not details.text.contains(SimClock.format(game_time + m.game_began)), "...which say when it was frozen on the game's clock (%s), not the world's" % details.text)
	TestUtil.check(history_before >= 2, "it had history samples when it was frozen (%d)" % history_before)
	m.sim_speed = 600.0
	for i in 40:
		await process_frame
	TestUtil.check(first.time == third.time, "the running dishes keep one clock without it")
	var frozen_at: float = m.freezer_shelf.entries[0]["reply"].value().world["time"]
	var world: float = m.world_time()
	TestUtil.check(world > frozen_at + 300.0, "the world went on while it was frozen (%.1f > %.1f)" % [world, frozen_at])
	m.sim_speed = 1.0

	# Unfreeze: a thaw the memory budget refuses leaves the entry as it was; the next one brings it back under its number.
	fake.refuse_next(SimCommand.KIND_THAW)
	m.thaw(m.freezer_shelf.entries[0])
	for i in 3:
		await process_frame
	TestUtil.check(m.dishes.size() == 2 and m.freezer_shelf.entries.size() == 1 and not m.freezer_shelf.entries[0].has("thawing") and m.banner.text == Strings.t("banner.memory_budget"), "a refused unfreeze leaves it in the freezer and says why (%s)" % m.banner.text)
	m.thaw(m.freezer_shelf.entries[0])
	var abandoned: Dish = m.dishes.back()
	TestUtil.check(m._thawing.size() == 1 and m.freezer_shelf.entries[0].get("thawing", false), "an unfreeze waits for the world to show the dish")
	m._remove_dish(abandoned)
	TestUtil.check(m._thawing.is_empty() and not m.freezer_shelf.entries[0].has("thawing"), "a dish removed before the world showed it leaves no unfreeze waiting")
	for i in 3:
		await process_frame
	m.thaw(m.freezer_shelf.entries[0])
	TestUtil.check(m.freezer_shelf.entries.size() == 1 and m.holds.stills_world(), "an unfrozen dish stays in the freezer until the world shows it")
	await process_frame
	await process_frame
	var back: Dish = m.dishes.back()
	TestUtil.check(m.dishes.size() == 3 and m.freezer_shelf.entries.is_empty() and m._dish_numbers[back] == number, "thawing puts it among the running dishes under its old number")
	TestUtil.check(back.time == first.time, "it is at the world's time, not the time it was frozen at (%.1f, world %.1f)" % [back.time, first.time])
	TestUtil.check(back.population() == bups, "it has the bups it was frozen with (%d, was %d)" % [back.population(), bups])
	var padded := int((m.world_time() - frozen_at) / DishHistory.INTERVAL)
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
	moved.load_blob(kept, 700.0)
	var now := moved.save()
	TestUtil.check(now["time"] == 700.0 and now["bloom_due"] == 750.0 and now["plankton"][0]["born_at"] == 700.0 and now["plankton"][0]["burst_at"] == burst + 600.0, "what was due at a time moves on with the dish: nothing is overdue when it runs again")
	var ids := DishWorld.new(1000.0, 1)
	for x in [10.0, 20.0, 30.0]:
		ids.apply({"op": "add_plankton", "pos": Vector2(x, 0.0)})
	var three := ids.save()
	ids.apply({"op": "remove_plankton", "pos": Vector2(10.0, 0.0), "radius": 1.0})  # (as one that burst: the ids left are 2 and 3)
	var two := ids.save()
	var loaded := DishWorld.new()
	loaded.load_blob(two, 0.0)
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
	var trashed_number: int = m._dish_numbers[third]
	m.trash_dish(third)
	TestUtil.check(m.dishes.size() == 2 and not m._dish_numbers.has(third) and not m.freezer_shelf.entries.any(func(e: Dictionary) -> bool: return e["label"] == trashed_number), "a trashed dish is gone, and not in the freezer")
	m.freeze_dish(back)
	m.freeze_dish(m.dish)
	TestUtil.check(m.dishes.size() == 1 and m.freezer_shelf.entries.size() == 1, "dishes freeze down to one running dish")
	await process_frame
	await process_frame
	var kept_count: int = m.freezer_shelf.entries.size()
	m.freezer_shelf.add({"number": 99, "label": 99, "data": {"time": 0.0}, "bups": 5, "picture": null})
	m.freezer_shelf.row_for(m.freezer_shelf.entries[kept_count]).get_node("Row/Trash").pressed.emit()
	TestUtil.check(m.trash_dialog.visible and m.freezer_shelf.entries.size() == kept_count + 1, "trashing a frozen dish asks first")
	m.trash_dialog.canceled.emit()
	m.trash_dialog.hide()
	TestUtil.check(m.freezer_shelf.entries.size() == kept_count + 1, "keeping it leaves it frozen")
	m.freezer_shelf.row_for(m.freezer_shelf.entries[kept_count]).get_node("Row/Trash").pressed.emit()
	m.trash_dialog.confirmed.emit()
	m.trash_dialog.hide()
	TestUtil.check(m.freezer_shelf.entries.size() == kept_count, "confirming trashes the frozen dish for good")
	m.freeze_dish(m.dish)
	m.trash_dish(m.dish)
	TestUtil.check(m.dishes.size() == 1, "the last running dish can be neither frozen nor trashed")

	# Trashing a frozen dish lets go of its claims on the family tree, also when its freeze has not answered yet.
	var claims_before: int = fake.store.claim_count()
	var spare: Dish = m.add_dish(chosen)
	await process_frame
	m.freeze_dish(spare)
	var spare_entry: Dictionary = m.freezer_shelf.entries.back()
	TestUtil.check(fake.store.claim_count() > claims_before, "a frozen dish holds claims on the family tree (%d, were %d)" % [fake.store.claim_count(), claims_before])
	m._trash_frozen(spare_entry)
	TestUtil.check(not m.freezer_shelf.entries.has(spare_entry) and m._freezing.is_empty() and fake.calls_of(SimThread.KIND_DISCARD_FROZEN).size() >= 1 and fake.store.claim_count() == claims_before, "trashing it, though its freeze has not answered, lets go of its claims at once (%d)" % fake.store.claim_count())
	await process_frame
	await process_frame

	# The question after a pipette: nothing else goes on until it is answered.
	var other: Dish = m.add_dish(chosen)
	await process_frame
	m._ask_about_old_dish(first, 3, other)
	TestUtil.check(m.old_dish_dialog.visible and m.paused and m.toolbar.resume_locked, "the question is up and the game holds")
	m.old_dish_dialog.get_ok_button().pressed.emit()  # (the real button: OK hides the dialog before it answers, and the dialog must stay closed)
	for i in 3:
		await process_frame
	TestUtil.check(not m.old_dish_dialog.visible and m.freezer_shelf.entries.size() == 2 and m.dishes.size() == 1 and not m.toolbar.resume_locked and not m.paused, "freezing is an answer, and play goes on")
	TestUtil.check(m.all_details != null and m.graph_section != null and m.graph_section.is_ancestor_of(m.graph) and m.graph_section.body.is_ancestor_of(m.graph), "the graph is in the tray, under its section")

	# The last running dish dies out while dishes are frozen: it stays, empty, until one is thawed, which takes its place; that one dying out ends the game.
	var emptied: Dish = m.dish
	m.toolbar.set_paused(false)
	fake.kill(emptied.row)
	for i in 10:
		await process_frame
	TestUtil.check(m._extinct_queue.has(emptied) and m.paused, "the last running dish dying out pauses on it")
	m.toolbar.set_paused(false)
	for i in 3:
		await process_frame
	TestUtil.check(m.dishes == [emptied] and m._extinct_queue.is_empty() and not m.holds.has(&"end"), "resuming with dishes frozen leaves the empty dish where it is")
	m.thaw(m.freezer_shelf.entries[0])
	for i in 3:
		await process_frame
	TestUtil.check(m.dishes.size() == 1 and m.dishes[0] != emptied and m.dish == m.dishes[0], "thawing replaces the empty dish and brings the thawed one into view")
	m.toolbar.set_paused(false)
	fake.kill(m.dish.row)
	for i in 10:
		await process_frame
	TestUtil.check(m._extinct_queue.has(m.dish) or m.holds.has(&"end"), "the thawed dish dying out is noticed")
	m.queue_free()
	await process_frame
	await _slow_freeze(chosen)
	await _save(fake)
	TestUtil.finish(self, "FREEZER TESTS OK")


## A goal-mode save has no freezer, and a load shows an empty one; the game's clock carries on across it.
func _save(fake: FakeWorld) -> void:
	SaveGame.delete(SCRATCH)
	Session.mode = Session.Mode.GOALS
	Session.load_requested = false
	var m: Node = load(Scenes.GAME).instantiate()
	m.save_path = SCRATCH
	root.add_child(m)
	m.toolbar.set_paused(false)
	for i in 30:
		await process_frame
	var bups: int = m.dish.population()
	var shown: float = m.world_time() - m.game_began
	m.save_game()
	var written: Variant = JSON.parse_string(FileAccess.get_file_as_string(SCRATCH))
	var keys: Array = (written as Dictionary).keys() if written is Dictionary else []
	keys.sort()
	TestUtil.check(keys == ["dish", "goals", "version"], "a save holds the dish and the goals, and no freezer (%s)" % [keys])
	m.queue_free()
	await process_frame
	fake.clock += 5000.0  # (the world runs on before the save is loaded)
	Session.mode = Session.Mode.GOALS
	Session.load_requested = true
	m = load(Scenes.GAME).instantiate()
	m.save_path = SCRATCH
	root.add_child(m)
	var carried: float = m.world_time() - m.game_began
	TestUtil.check(absf(carried - shown) < 1e-6 and shown > 0.0, "the game's clock carries on from the save (%.3f, saved at %.3f), not from the world's (%.1f)" % [carried, shown, m.world_time()])
	for i in 3:
		await process_frame
	TestUtil.check(m.freezer_shelf.entries.is_empty() and m.dish.population() == bups and bups > 0, "a loaded game has an empty freezer and the dish it saved (%d bups, saved %d)" % [m.dish.population(), bups])
	m.queue_free()
	await process_frame
	(written as Dictionary)["dish"]["format"] = DishCodec.FORMAT - 1
	var file := FileAccess.open(SCRATCH, FileAccess.WRITE)
	file.store_string(JSON.stringify(written))
	file.close()
	TestUtil.check(SaveGame.read(SCRATCH).is_empty() and not SaveGame.has_save(SCRATCH), "a save whose dish is of another format is no save")
	SaveGame.delete(SCRATCH)


## A freeze the family tree's worker is slow to answer (FakeWorld.hold_worker): nothing is held, the row says freezing, a second freeze, a pipette
## and an unfreeze of another dish are done without waiting for it, a trash is done at once, and claims never outlive the dish they were made for,
## even when the game is left first.
func _slow_freeze(chosen: StartConditions) -> void:
	var fake := FakeWorld.new()
	root.get_node("SimService").use_backend(fake)
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	var first: Dish = m.dish
	m.toolbar.set_paused(false)
	var a: Dish = m.add_dish(chosen)
	var b: Dish = m.add_dish(chosen)
	var c: Dish = m.add_dish(chosen)
	for i in 5:
		await process_frame
	var claims_before: int = fake.store.claim_count()
	var moved_id: int = fake.add_bups(first.row, [Vector2(400.0, 400.0)])[0]  # (out of the founders' way: the pipette below takes it alone)
	fake.hold_worker = true

	m.freeze_dish(a)
	for i in 3:
		await process_frame
	var entry_a: Dictionary = m.freezer_shelf.entries[0]
	var row_a: Control = m.freezer_shelf.row_for(entry_a)
	TestUtil.check(FreezerShelf.is_freezing(entry_a) and not m.holds.stills_world() and m.hud_layer.process_mode == Node.PROCESS_MODE_INHERIT and not m.paused, "(slow) a freeze that has not answered holds nothing")
	TestUtil.check(row_a.get_node("Details").visible and row_a.get_node("Row/Unfreeze").disabled and row_a.get_node("Row/Info").disabled and fake.worker_backlog() > 0, "(slow) its row says it is freezing, with Unfreeze and Info off")

	# A second freeze while one is pending is allowed.
	var clock_then := fake.clock
	m.freeze_dish(b)
	for i in 3:
		await process_frame
	var entry_b: Dictionary = m.freezer_shelf.entries[1]
	TestUtil.check(m.freezer_shelf.entries.size() == 2 and m._freezing.size() == 2 and fake.calls_of(SimCommand.KIND_FREEZE).size() == 2 and m.dishes.size() == 2 and fake.clock > clock_then, "(slow) a second freeze is allowed, and the world runs on")
	TestUtil.check(FreezerShelf.is_freezing(entry_b) and m.freezer_shelf.row_for(entry_b).get_node("Details").visible, "(slow) both rows say they are freezing")

	# A pipette is answered without waiting for the freeze: its bup is the new dish's at once, though the family tree has not moved it yet.
	var held_ticket: int = fake.lineage_done()
	m.pipette(first.global_position + Vector2(400.0, 400.0), 20.0)
	TestUtil.check(fake.calls_of(SimCommand.KIND_PIPETTE).size() == 1 and not m._pipette_pending.is_empty(), "(slow) a pipette is sent while a freeze is pending")
	for i in 3:
		await process_frame
	var receiver: Dish = m.dish
	TestUtil.check(m._pipette_pending.is_empty() and receiver != first and receiver.population() == 1 and fake.lineage_done() == held_ticket, "(slow) and answered before the family tree has done the freeze")
	TestUtil.check(receiver.has_bup(moved_id) and not first.has_bup(moved_id) and not receiver.lineage_info(moved_id).has("moved_to") and first.lineage_info(moved_id).get("moved_to", -1) == receiver.number and not receiver.homes_known(), "(slow) the moved bup lives in the new dish though its record still names the old one")
	m._answer_old_dish("keep")
	for i in 3:
		await process_frame

	# A free-mode save is not made (the goal's is the only one), pending freeze or not.
	m.save_game(false)
	TestUtil.check(m._save_pending == null, "(slow) free mode saves nothing, so a save never waits for a freeze")

	# A trash is done at once; its claims are let go of right after they are made.
	m._trash_frozen(entry_b)
	TestUtil.check(not m.freezer_shelf.entries.has(entry_b) and m._freezing.size() == 1 and fake.calls_of(SimThread.KIND_DISCARD_FROZEN).size() == 1, "(slow) a dish still freezing can be trashed at once")
	fake.release_worker()
	for i in 3:
		await process_frame
	TestUtil.check(not FreezerShelf.is_freezing(entry_a) and m._freezing.is_empty() and fake.store.claim_count() > claims_before, "(slow) the other freeze answers when the worker gets to it (claims %d, were %d)" % [fake.store.claim_count(), claims_before])
	var row_done: Control = m.freezer_shelf.row_for(entry_a)
	TestUtil.check(not row_done.get_node("Row/Unfreeze").disabled and not row_done.get_node("Row/Info").disabled and not row_done.get_node("Details").visible, "(slow) its row is a frozen dish's then")
	TestUtil.check(receiver.has_bup(moved_id) and not first.has_bup(moved_id) and receiver.homes_known() and int(fake.store.info(moved_id).get("home", -1)) == receiver.number, "(slow) the family tree moves the pipette's bup to the new dish when it gets to it")

	# An unfreeze while another freeze is pending: the dish runs and shows at once, and its bups' records come when the worker gets to them.
	fake.hold_worker = true
	m.freeze_dish(c)
	TestUtil.check(m._freezing.size() == 1, "(slow) a freeze is pending as another dish is unfrozen")
	m.banner.text = ""
	m.thaw(entry_a)
	for i in 3:
		await process_frame
	var thawed: Dish = null
	for d: Dish in m.dishes:
		if d.number == entry_a["number"]:
			thawed = d
	var thawed_ids: PackedInt64Array = fake.ids_in(thawed.row) if thawed != null else PackedInt64Array()
	TestUtil.check(thawed != null and m._thawing.is_empty() and not m.freezer_shelf.entries.has(entry_a) and thawed.population() > 0 and m.banner.text == "", "(slow) the unfrozen dish is shown while a freeze is pending, with no banner")
	TestUtil.check(not thawed_ids.is_empty() and not thawed.has_record(thawed_ids[0]), "(slow) its bups have no family records until the worker gets to them")
	var entry_c: Dictionary = m._freezing[0]
	fake.release_worker()
	for i in 3:
		await process_frame
	TestUtil.check(thawed.has_record(thawed_ids[0]) and thawed.has_bup(thawed_ids[0]) and not FreezerShelf.is_freezing(entry_c), "(slow) and has them once it has")
	m._trash_frozen(entry_c)
	TestUtil.check(fake.store.claim_count() == claims_before, "(slow) no claim outlives the trashed and unfrozen dishes (%d, were %d)" % [fake.store.claim_count(), claims_before])

	# A bup whose birth the worker has not applied has no record yet: it stays selected and nothing is shown of it; it is shown once the worker
	# has applied it. A selected bup with no record once the worker has caught up is gone, and let go.
	m.set_main_dish(first)
	fake.hold_worker = true
	var born: int = fake.add_bups(first.row, [Vector2(5.0, 5.0)])[0]
	for i in 2:
		await process_frame
	m.dish.selected.bup = born
	for i in 3:
		await process_frame
	TestUtil.check(not first.has_record(born) and first.selected.bup == born and not m.inspector.info_panel.visible, "(slow) a bup with no record yet stays selected, and nothing is shown of it")
	fake.release_worker()
	for i in 3:
		await process_frame
	TestUtil.check(first.has_record(born) and first.selected.bup == born and m.inspector.info_panel.visible, "(slow) once its record is made it is shown")
	first.selected.bup = 987654321
	for i in 3:
		await process_frame
	TestUtil.check(first.selected.bup == -1, "(slow) a bup with no record, with the family tree caught up, is let go")

	# Leaving the game with a freeze pending leaves no claim behind.
	fake.hold_worker = true
	m.freeze_dish(thawed)
	TestUtil.check(m._freezing.size() == 1, "(slow) a freeze is pending as the game is left")
	m.queue_free()
	await process_frame
	fake.release_worker()
	TestUtil.check(fake.store.claim_count() == claims_before, "(slow) leaving the game lets go of the claims of a freeze still pending (%d, were %d)" % [fake.store.claim_count(), claims_before])
