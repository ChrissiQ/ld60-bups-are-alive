extends SceneTree
## Run: godot --headless --path . -s tests/tutorial_test.gd
## The guided tour: it starts when asked, holds the game, lights something real at each step, waits for what it asks,
## can be skipped at any time, and leaves the screen as it found it. In a goal game the steps of the dish card, the tools and the side column say
## when the pipette, the freezer and the card's buttons open (three steps, `Game.all_unlocked`). A tour of a dish with no bups leaves out the steps that
## need one (the click on a bup, its panels, the watch list, the lineage), and the last bup dying on the step that asks for the click goes on to the last step.


func _screen(mode: Session.Mode, wanted: bool) -> Node:
	TestUtil.use_fake_world(self)  # each screen is a new game, with a world of its own
	Session.mode = mode
	Session.free_start = TestUtil.small_start()
	Session.tutorial_wanted = wanted
	var m: Node = load(Scenes.GAME).instantiate()
	root.add_child(m)
	await process_frame
	await process_frame
	await process_frame
	return m


func _initialize() -> void:
	# Not asked for: nothing happens.
	var quiet: Node = await _screen(Session.Mode.FREE, false)
	TestUtil.check(not quiet.tutorial.active and not quiet.tutorial.visible, "no tour unless it is asked for")
	quiet.queue_free()

	# Free mode, walked from the first step to the last.
	var m: Node = await _screen(Session.Mode.FREE, true)
	var tour: Tutorial = m.tutorial
	TestUtil.check(tour.active and tour.visible and not Session.tutorial_wanted, "the tour starts when asked, and the request is used up")
	TestUtil.check(m.game.paused and tour.blocking and tour.index == 0, "it holds the game and starts by being read")
	TestUtil.check(tour.skip_button.visible and tour.next_button.visible and tour.next_button.text == "Next", "Skip and Next are there")
	TestUtil.check(m.get_viewport().gui_get_focus_owner() == tour.next_button, "each step starts with the keyboard on Next")
	tour._cycle_focus(false)
	TestUtil.check(m.get_viewport().gui_get_focus_owner() == tour.skip_button, "Tab goes round the card's buttons (Back is hidden on the first step)")
	tour._cycle_focus(true)
	TestUtil.check(m.get_viewport().gui_get_focus_owner() == tour.next_button, "...and Shift+Tab goes back round")
	var view: Vector2 = m.get_viewport_rect().size
	var was_zoom: Vector2 = m.camera.zoom
	var was_position: Vector2 = m.camera.position
	var seen_steps := 0
	var guard := 0
	while tour.active and guard < 40:
		guard += 1
		var step: Dictionary = tour._steps[tour.index]
		var key: String = step["text"]
		await process_frame
		var hole: Rect2 = tour.target_rect()
		var lit := hole.has_area()
		var card_rect := Rect2(tour.card.position, tour.card.size)
		TestUtil.check(Rect2(Vector2.ZERO, view).encloses(card_rect), "step %d: the card is on the screen" % (tour.index + 1))
		TestUtil.check(tour.title_label.text != "" and tour.title_label.text.length() < 20, "step %d: it has a short title (%s)" % [tour.index + 1, tour.title_label.text])
		TestUtil.check(tour.text_label.text == key and key.length() > 10 and key.length() < 260, "step %d: it says something short (%d characters)" % [tour.index + 1, key.length()])
		if lit:
			TestUtil.check(hole.size.x > 10.0 and hole.size.y > 10.0 and Rect2(Vector2.ZERO, view).grow(1.0).intersects(hole), "step %d: it lights a real part of the screen (%s)" % [tour.index + 1, hole])
			TestUtil.check(not card_rect.intersects(hole.grow(Tutorial.SPOT_PAD - 1.0)), "step %d: the card does not cover what it lights" % (tour.index + 1))
		var wait: Callable = step["wait"]
		if wait.is_valid():
			TestUtil.check(not tour.blocking and tour.next_button.visible and tour.next_button.disabled and tour.waiting_label.visible and tour.waiting_label.text == "Try it", "step %d asks for something: Next is there but shut, and it says Try it" % (tour.index + 1))
			TestUtil.check(tour.waiting_label.get_index() < tour.card.get_node("Box/Actions").get_index(), "step %d: Try it is on its own line above the buttons" % (tour.index + 1))
			TestUtil.check(tour.mouse_filter == Control.MOUSE_FILTER_IGNORE and tour.scrims[0].mouse_filter == Control.MOUSE_FILTER_STOP and tour.scrims[3].mouse_filter == Control.MOUSE_FILTER_STOP, "step %d: the dimming takes every click but those on what is lit" % (tour.index + 1))
			TestUtil.check(m.game.paused, "the game stays held on a step that asks for something")
			var before: int = tour.index
			tour.next()
			TestUtil.check(tour.index == before, "Next does nothing while step %d is not done" % (before + 1))
			if tour.index > 0 and "bup" in key and "Click" in key:
				TestUtil.check(m.camera.zoom.x > was_zoom.x, "the step that asks for a click on a bup has the camera close to it (%s, was %s, step %d)" % [m.camera.zoom, was_zoom, tour.index])
				var fake := WorldClient.shared().backend as FakeWorld
				var bup_at: Vector2 = m.view.global_position + fake.place_of(m.dish.handle, m._tutorial_bup)
				for i in 10:
					if m.camera.position.distance_to(bup_at) < 0.5:
						break
					await process_frame
				var asked: Array = fake.calls_of(SimCommand.Ask)[-1].questions.tracked
				TestUtil.check(asked.has(m._tutorial_bup) and m.camera.position.distance_to(bup_at) < 0.5 and m.view.selected.bup < 0, "the bup it asks for is asked after (not selected), and the camera goes to where the world says it is (%s, the bup at %s)" % [m.camera.position, bup_at])
				m.view.selected.bup = m._tutorial_bup  # (a pointer pick needs the picture the GPU draws: a headless run has none)
			elif "eye" in key:
				m.inspector.toggle_watch()
			elif "family tree" in key:
				m.lineage.open_lineage()
			elif "back arrow" in key:
				TestUtil.check(step.get("escape_passes", false), "the lineage step lets Escape through to close it")
				TestUtil.check(m.lineage.is_open(), "the lineage step has the lineage open")
				m.lineage.step_back()
			await process_frame
			await process_frame
			TestUtil.check(tour.index == before + 1, "doing what step %d asks goes straight on to the next" % (before + 1))
		else:
			TestUtil.check(tour.blocking and tour.mouse_filter == Control.MOUSE_FILTER_STOP and tour.next_button.visible, "step %d is read: it holds the clicks and has Next" % (tour.index + 1))
			if tour.index == tour._steps.size() - 1:
				TestUtil.check(tour.next_button.text == "Done", "the last step says Done")
			tour.next()
		seen_steps += 1
	TestUtil.check(not tour.active and not tour.visible, "the tour ends after the last step")
	TestUtil.check(seen_steps == 18, "a free-mode tutorial has 18 steps (%d)" % seen_steps)
	TestUtil.check(m.game.paused and m.view.selected.bup < 0 and not m.dish.is_watched(m._tutorial_bup) and m.camera.zoom.is_equal_approx(was_zoom) and m.camera.position.distance_to(was_position) < 4.0, "afterwards it is paused as before, with nothing selected or watched and the camera where it was (%s %s, was %s %s)" % [m.camera.zoom, m.camera.position, was_zoom, was_position])
	await process_frame
	await process_frame
	TestUtil.check(m.dish.watched.is_empty() and m.lineage.is_empty() and m.watch_list.empty_note.visible and not m.inspector.info_panel.visible, "and the panels the tour opened are shut again")
	m.queue_free()

	# Space, Enter and Back; and what a step asks for cannot be spoiled by clicks or keys elsewhere.
	var n: Node = await _screen(Session.Mode.FREE, true)
	var nt: Tutorial = n.tutorial
	TestUtil.check(not nt.back_button.visible, "there is no Back on the first step")
	for code in [KEY_SPACE, KEY_ENTER, KEY_RIGHT]:
		var before := nt.index
		nt._input(TestUtil.key_event(code))
		TestUtil.check(nt.index == before + 1, "key %s goes on a step" % OS.get_keycode_string(code))
	TestUtil.check(nt.back_button.visible and nt.back_button.text == "Back", "later steps have Back")
	nt.back_button.pressed.emit()
	TestUtil.check(nt.index == 2, "Back goes one step back")
	nt._input(TestUtil.key_event(KEY_LEFT))
	TestUtil.check(nt.index == 1, "so does the left arrow")
	while nt.index < 10:
		nt.next()
	TestUtil.check(not nt.blocking, "on the click step")
	var tool_key := TestUtil.key_event(KEY_H)
	nt._input(tool_key)
	TestUtil.check(n.tool == Toolbar.Tool.SELECT, "a tool key does nothing while the tour waits for a click (the tool stays Inspect)")
	TestUtil.check(nt.index == 10 and nt.next_button.disabled, "Next is shut until the click is made")
	var full := InputEventKey.new()
	full.keycode = KEY_F if OS.get_name() == "macOS" else KEY_F11
	full.ctrl_pressed = OS.get_name() == "macOS"
	full.meta_pressed = OS.get_name() == "macOS"
	full.pressed = true
	TestUtil.check(nt.lets_through(full) and not nt.lets_through(tool_key), "the full screen key passes through the tour to its own handler, a tool key does not")
	n.view.selected.bup = n._tutorial_bup
	await process_frame
	await process_frame
	TestUtil.check(nt.index == 11, "making the click goes straight on")
	nt.next()
	TestUtil.check(nt.index == 12 and nt.text_label.text.begins_with("Its genome"), "after the inspect panel comes the genome step")
	nt.next()
	TestUtil.check(nt.index == 13 and nt.next_button.disabled, "the watch step is shut until the eye is pressed")
	n.inspector.toggle_watch()
	await process_frame
	await process_frame
	TestUtil.check(nt.index == 14, "pressing the eye goes straight on to the watch list")
	nt.back_button.pressed.emit()
	await process_frame
	TestUtil.check(nt.index == 13 and not nt.next_button.disabled and nt.text_label.text.contains("eye"), "Back shows the watch step again, with Next open because the bup is still watched")
	nt.back_button.pressed.emit()
	nt.back_button.pressed.emit()
	nt.back_button.pressed.emit()
	await process_frame
	TestUtil.check(nt.index == 10 and not nt.next_button.disabled, "and the click step too, with Next open because the bup is still selected (it does not go on again by itself)")
	n.view.clear_selection()
	await process_frame
	TestUtil.check(nt.index == 10 and nt.next_button.disabled, "if the bup is let go, Next is shut again")
	nt.skip()
	await process_frame
	TestUtil.check(n.dish.watched.is_empty(), "skipping takes the bup the tour had watched off the list again")
	n.queue_free()

	# Skipped part-way.
	var s: Node = await _screen(Session.Mode.FREE, true)
	s.tutorial.next()
	s.tutorial.next()
	TestUtil.check(s.tutorial.index == 2, "Next goes on one step")
	s.tutorial.skip_button.pressed.emit()
	await process_frame
	TestUtil.check(not s.tutorial.active and not s.tutorial.visible and s.game.paused, "Skip ends the tour at once")
	s.queue_free()

	# Skipped on a step that asked for something, after the view was changed for it.
	var t: Node = await _screen(Session.Mode.FREE, true)
	while t.tutorial.index < 10:
		t.tutorial.next()
	await process_frame
	TestUtil.check(t.camera.zoom.x > was_zoom.x, "on the step that asks for a click the camera is close")
	t.tutorial._input(TestUtil.key_event(KEY_ESCAPE))
	await process_frame
	TestUtil.check(not t.tutorial.active and t.camera.zoom.is_equal_approx(was_zoom) and t.view.selected.bup < 0, "Escape skips it from there, and the camera goes back")
	TestUtil.check(not t.menu_open, "and does not also open the menu")
	t.queue_free()

	# A dish with no bups: the steps that need a bup are left out. The last bup dying on the step that asks for a click on one goes on to the end.
	var bup_steps: Array = ["pick_bup", "info", "genome", "watch", "watched", "lineage_open", "lineage"].map(func(key: String) -> String: return Strings.t("tutorial.title_" + key))
	for dying: bool in [false, true]:
		var bare: Node = await _screen(Session.Mode.FREE, false)
		var fake_world := WorldClient.shared().backend as FakeWorld
		bare.game.add_dish(TestUtil.small_start())
		await process_frame
		if not dying:
			fake_world.kill(bare.dish.handle)
			for i in 4:
				await process_frame
		bare._start_tutorial()
		await process_frame
		var bt: Tutorial = bare.tutorial
		var left := bt._steps.size() - bup_steps.size()
		if dying:
			while bt.index < 11 and bt.active:
				bt.next()
			TestUtil.check(bt.title_label.text == Strings.t("tutorial.title_pick_bup") and bt.next_button.disabled, "the tour is on the step that asks for a click on a bup")
			fake_world.kill(bare.dish.handle)
			for i in 6:
				await process_frame
			TestUtil.check(bt.active and bt.title_label.text == Strings.t("tutorial.title_finish") and not bt.next_button.disabled, "when the last bup dies there, the tour goes on to its last step (%s)" % bt.title_label.text)
			bt.next()
			TestUtil.check(not bt.active, "...and ends")
		else:
			var seen := 0
			var stuck := false
			while bt.active and seen < 40:
				seen += 1
				if bt.title_label.text in bup_steps or bt.next_button.disabled:
					stuck = true
					break
				TestUtil.check(bt.step_label.text == Strings.t("tutorial.step", [seen, left]), "a step is counted among those shown (%s)" % bt.step_label.text)
				bt.next()
			TestUtil.check(not stuck and not bt.active and seen == left, "the tour of a dish with no bups has no step that needs one: %d steps shown of %d, %s" % [seen, left, "stuck on " + bt.title_label.text if stuck else "ended"])
		bare.queue_free()

	# A dish no snapshot has shown and whose bups have no family records yet is not one with no bups: the tour that starts with it counts every step.
	var early: Node = await _screen(Session.Mode.FREE, false)
	(WorldClient.shared().backend as FakeWorld).hold_worker = true
	early.game.add_dish(TestUtil.small_start())
	early.set_main_dish(early.game.dishes[-1])
	early._start_tutorial()
	TestUtil.check(early.tutorial.step_label.text == Strings.t("tutorial.step", [1, early.tutorial._steps.size()]), "a tour that starts with its dish counts the steps about a bup (%s)" % early.tutorial.step_label.text)
	early.queue_free()

	# Goal mode: the goal's own step is there, and a game that was playing plays again afterwards.
	var g: Node = await _screen(Session.Mode.GOALS, true)
	TestUtil.check(g.tutorial.active and g.tutorial._steps.size() == 19, "goal mode's tour has the goal step as well (%d steps)" % g.tutorial._steps.size())
	TestUtil.check(g.tutorial._steps[1]["text"].begins_with("Your experiment") and g.tutorial._steps[6]["text"].contains("experiment 2"), "it explains the goal and that the nutrient tools unlock later")
	var locked_notes: Array = g.tutorial._steps.filter(func(st: Dictionary) -> bool: return st["text"].contains("every experiment is complete"))
	TestUtil.check(locked_notes.size() == 3, "while mechanics are locked the dish card, tools and side column steps say when they open (%d steps)" % locked_notes.size())
	TestUtil.check(g.game.paused, "goal mode is held for the tour")
	g.tutorial.skip()
	await process_frame
	TestUtil.check(not g.game.paused, "a game that was running runs again when the tour ends")
	g.queue_free()
	var done: Node = await _screen(Session.Mode.GOALS, false)
	done.game.tracker.index = done.game.tracker.goals.size()
	done._sync_unlocks()
	done._start_tutorial()
	var notes_left: Array = done.tutorial._steps.filter(func(st: Dictionary) -> bool: return st["text"].contains("every experiment is complete"))
	TestUtil.check(done.tutorial.active and notes_left.is_empty(), "a goal game with every experiment complete has no note on what is locked")
	done.tutorial.skip()
	done.queue_free()

	# With several dishes the tour shows the dish tabs (the step is not there with one dish: the tabs are hidden then).
	var several: Node = await _screen(Session.Mode.FREE, false)
	several.game.add_dish(TestUtil.small_start())
	await process_frame
	several._start_tutorial()
	await process_frame
	var titles: Array = several.tutorial._steps.map(func(s: Dictionary) -> String: return s["title"])
	var at := titles.find(Strings.t("tutorial.title_dishes"))
	TestUtil.check(at >= 0 and several.tutorial._steps.size() == 19 and (several.tutorial._steps[at]["target"] as Callable).call().encloses(several.dish_strip.get_global_rect()), "with two dishes the tour has a step on the dish tabs, which lights them (%d steps)" % several.tutorial._steps.size())
	several.tutorial.skip()
	several.queue_free()

	# The saved start conditions and the setup toggle.
	var c := StartConditions.new()
	c.tutorial = false
	TestUtil.check(not StartConditions.from_dict(c.to_dict()).tutorial and StartConditions.new().tutorial and StartConditions.from_dict({}).tutorial and StartConditions.from_dict({"tutorial": "no"}).tutorial, "the setup's tutorial choice is saved, and it defaults to on")
	Session.free_start = StartConditions.new()
	var setup: Node = load(Scenes.FREE_SETUP).instantiate()
	root.add_child(setup)
	await process_frame
	TestUtil.check(setup.tutorial_toggle.button_pressed and setup._start.tutorial, "free setup starts with the tutorial on")
	setup.tutorial_toggle.button_pressed = false
	TestUtil.check(not setup._start.tutorial and not setup.tutorial_toggle.button_pressed, "its toggle turns the tutorial off")
	setup._reset_to_defaults()
	TestUtil.check(setup._start.tutorial and setup.tutorial_toggle.button_pressed, "and reset turns it back on")
	setup.queue_free()

	Session.mode = Session.Mode.GOALS
	TestUtil.finish(self, "TUTORIAL TESTS OK")
