extends SceneTree
## Run: godot --headless --path . -s tests/toolbar_test.gd
## Drives the game screen with synthetic input: click vs drag, tools, zoom, shortcuts.
## Uses free mode so nothing can touch the real save file. The simulation is a FakeWorld: what the screen asks of it is read from its log,
## and the bups, sources and plankton it serves come back in the snapshots a frame or two later.

const KEEPER_Y := 280.0  ## µm: where the bup that keeps a cleared dish alive lies
const SCRATCH := "user://toolbar_test_save.json"  ## where the goal-mode quit below saves, so the real save is never touched

var fake: FakeWorld


func _button(m: Node, index: MouseButton, pressed: bool, pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = index
	e.pressed = pressed
	e.position = pos
	m._unhandled_input(e)


func _motion(m: Node, pos: Vector2, rel: Vector2, mask: int = MOUSE_BUTTON_MASK_LEFT) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.relative = rel
	e.button_mask = mask  # the button state a real motion event reports
	m._unhandled_input(e)


func _click(m: Node, pos: Vector2) -> void:
	_button(m, MOUSE_BUTTON_LEFT, true, pos)
	_button(m, MOUSE_BUTTON_LEFT, false, pos)


func _drag(m: Node, from: Vector2, delta: Vector2, button: MouseButton = MOUSE_BUTTON_LEFT) -> void:
	var mask := MOUSE_BUTTON_MASK_MIDDLE if button == MOUSE_BUTTON_MIDDLE else MOUSE_BUTTON_MASK_LEFT
	_button(m, button, true, from)
	_motion(m, from + delta * 0.5, delta * 0.5, mask)
	_motion(m, from + delta, delta * 0.5, mask)
	_button(m, button, false, from + delta)


## Puts the pointer over a point of the dish, as far as the select tool's readout is concerned.
func _hover_over(m: Node, world: Vector2) -> void:
	m.view.clear_hover()
	m.stage_input.hover_at(world)
	var id := _bup_at(m, world)
	if id >= 0 and m.view.hovered.source == null:
		m.view.hovered.bup = id
		m.view.hovered.plankton = null  # (no frame passes before the panel is looked at: the next one's pointer pass would let the hover go again)
	m._update_info_panel()


func _screen(m: Node, world: Vector2) -> Vector2:
	return m.get_viewport_rect().size * 0.5 + (world - m.camera.position) * m.camera.zoom.x


## What the top bar's readouts say: the first row's, and the speed in the second row when the bar has one.
func _top_text(m: Node) -> String:
	return m.vitals.get_parsed_text() + (" · " + m.speed_readout.get_parsed_text() if m.top_bar_more_row.visible else "")


func _world(m: Node, screen: Vector2) -> Vector2:
	return m.camera.position + (screen - m.get_viewport_rect().size * 0.5) / m.camera.zoom.x


func _key(code: Key, shift: bool = false) -> void:
	for pressed in [true, false]:
		Input.parse_input_event(TestUtil.key_event(code, pressed, false, shift))
		await process_frame


## The world's replies reach the dish a few frames after the command (the command, the snapshot that carries its answer, the poll that hands it on).
func _settle() -> void:
	for i in 3:
		await process_frame


## A bup the fake world serves at a world position of the dish the screen shows (a child of `parent`, or a founder); its id.
func _put(m: Node, world: Vector2, parent := -1) -> int:
	return fake.add_bups(m.dish.handle, [world - m.view.global_position], parent)[0]


func _kill(m: Node, id: int) -> void:
	fake.kill_ids(m.dish.handle, PackedInt64Array([id]))


## Every bup dies but one far from the middle (a dish with no bup while the game runs is over: it would end the game).
func _clear(m: Node) -> void:
	fake.kill_ids(m.dish.handle, fake.ids_in(m.dish.handle))
	_put(m, m.view.global_position + Vector2(0.0, KEEPER_Y))


## A click of the source tool at a world point. Main._click selects `dish.sources[-1]` the moment the place is asked, before the world's copy of
## the dish has the source, so a stand-in is there for that line to find; after the copy arrives the source is selected by its place, as the
## click means to.
func _place_source_click(m: Node, world: Vector2) -> void:
	m.dish.sources.append(NutrientSource.new(world - m.view.global_position, 0.0))
	_click(m, _screen(m, world))
	await _settle()
	var best: NutrientSource = null
	for source in m.dish.sources:
		if best == null or source.pos.distance_to(world - m.view.global_position) < best.pos.distance_to(world - m.view.global_position):
			best = source
	m.view.selected.source = best


func _clear_sources(m: Node) -> void:
	for source in m.dish.sources.duplicate():
		m.dish.remove_source(source)
	await _settle()


func _clear_plankton(m: Node) -> void:
	fake.world_of(m.dish.handle).apply({"op": "remove_plankton", "pos": Vector2.ZERO, "radius": 1.0e9})
	fake.touch_world(m.dish.handle)
	await _settle()


## The edits of one kind the screen has asked of the world, oldest first.
func _edits(kind: WorldEdit.Kind) -> Array[WorldEdit]:
	var out: Array[WorldEdit] = []
	for c in fake.calls_of(SimCommand.EditWorld):
		var e: WorldEdit = c.edit
		if e.kind == kind:
			out.append(e)
	return out


## The units of nutrient the drops asked of the world add up to.
func _units_dropped() -> float:
	var total := 0.0
	for e in _edits(WorldEdit.Kind.DROP):
		total += e.amount / Medium.NUTRIENT_ENERGY
	return total


## The bup the picture's pick would find at a world point (a headless run has no picture, so the dish's pick finds none): the nearest the
## fake serves within a few µm, where no source is picked first and the pick mode looks at bups. -1 for none.
func _bup_at(m: Node, world: Vector2) -> int:
	if not m.view.looks_at_bups() or (m.view.looks_at_sources() and m.view.source_at(world) != null):
		return -1
	var best := -1
	var best_d := 6.0
	for id in fake.ids_in(m.dish.handle):
		var d: float = (fake.place_of(m.dish.handle, id) + m.view.global_position).distance_to(world)
		if d < best_d:
			best = id
			best_d = d
	return best


## Select tool's click at a world point, with the picture's pick stood in for.
func _select_at(m: Node, world: Vector2) -> void:
	m.view.select_at(world)
	if m.view.selected.source == null and m.view.selected.bup < 0:
		var id := _bup_at(m, world)
		if id >= 0:
			m.view.selected.bup = id
			m.view.selected.plankton = null
	await _settle()


func _initialize() -> void:
	fake = TestUtil.use_fake_world(self)
	var start := StartConditions.new()
	start.radius = 300.0  # the tests place things by hand and count on a small dish
	start.nutrient_density = 0
	start.feed_density = 0.0
	var m: Node = TestUtil.game_screen(self, start)
	await process_frame
	await process_frame
	var view: Vector2 = m.get_viewport_rect().size
	var centre := view * 0.5

	var dish_at: Vector2 = m.get_viewport().get_canvas_transform() * m.view.global_position
	var dish_reach: float = m.dish.radius * m.camera.zoom.x
	var dish_rect := Rect2(dish_at - Vector2.ONE * dish_reach, Vector2.ONE * dish_reach * 2.0)
	var stage_rect: Rect2 = m.stage.get_global_rect()
	TestUtil.check(m.camera.zoom.x <= 1.0 and stage_rect.grow(1.0).encloses(dish_rect), "the dish is framed inside the free stage (dish %s, stage %s, zoom %.2f)" % [dish_rect, stage_rect, m.camera.zoom.x])
	for panel: Control in [m.side, m.get_node("%Rail"), m.get_node("%TopBar")]:
		TestUtil.check(not panel.get_global_rect().intersects(dish_rect.grow(-1.0)), "%s does not overlap the dish" % panel.name)
	for panel: Control in [m.side, m.get_node("%Rail"), m.get_node("%TopBar")]:
		TestUtil.check(Rect2(Vector2.ZERO, view).grow(1.0).encloses(panel.get_global_rect()), "%s is inside the window (%s)" % [panel.name, panel.get_global_rect()])
	m.camera.position = m.view.global_position  # (the checks below click at the window's centre, at 1:1)
	m.camera.zoom = Vector2.ONE
	TestUtil.check(m.tool == Toolbar.Tool.SELECT, "default tool is select")
	TestUtil.check(m.tool == m.toolbar.current_tool(), "the screen's tool and the toolbar's selection agree from the start")
	for t in Toolbar.Tool.values():
		TestUtil.check(m.toolbar.button_for(t) != null, "the toolbar has a button for tool %d" % t)
	TestUtil.check(m.tool_options.toolbar == m.toolbar, "the options tray is wired to its toolbar by export, not by a hard-coded path")
	var husk_pick: Button = m.tool_options.pick_buttons[DishView.PickMode.HUSKS]
	m.game.settings.death_husks = false
	m.game.settings.plankton_husks = false
	m.layers_panel.sync_from(m.view)
	m.tool_options.set_husks_available(m.dish.has_husks())
	TestUtil.check(not m.dish.has_husks() and not husk_pick.visible and not m.layers_panel.husks_button.visible, "a dish without husks has no Husks layer button and no Husks mode")
	m.game.settings.death_husks = true
	m.layers_panel.sync_from(m.view)
	m.tool_options.set_husks_available(m.dish.has_husks())
	husk_pick.button_pressed = true
	TestUtil.check(husk_pick.visible and m.layers_panel.husks_button.visible and m.view.pick_mode == DishView.PickMode.HUSKS, "with husks on both are there, and the mode can be picked")
	m.game.settings.death_husks = false
	m.tool_options.set_husks_available(m.dish.has_husks())
	TestUtil.check(not husk_pick.visible and m.tool_options.pick_mode() == DishView.PickMode.ALL and m.view.pick_mode == DishView.PickMode.ALL, "when they go the mode falls back to All")
	m.toolbar.select_tool(Toolbar.Tool.PAN)
	TestUtil.check(m.toolbar.current_tool() == Toolbar.Tool.PAN and m.tool == Toolbar.Tool.PAN, "current_tool() follows the selection")
	m.toolbar.select_tool(Toolbar.Tool.SELECT)
	TestUtil.check(m.game.paused and m.pause_ring.visible and m.toolbar.pause_button.button_pressed, "free mode starts paused with the ring")
	await process_frame
	TestUtil.check(m.pause_ring.visible and m.pause_ring.mouse_filter == Control.MOUSE_FILTER_IGNORE, "a ring shows while paused and does not swallow clicks")
	TestUtil.check(_top_text(m).contains("x1") and not _top_text(m).contains("paused"), "while paused the top bar keeps the speed and has no word for the pause ('%s')" % _top_text(m))
	TestUtil.check(_exclusive(m.toolbar) and not m.toolbar.speed_1_button.button_pressed, "free mode start: only Pause is lit")
	var t0: float = m.dish.time
	await create_timer(1.2).timeout
	TestUtil.check(m.dish.time == t0, "paused: the sim doesn't advance")
	TestUtil.check(m.view.flash == 0.0, "paused: the opening lightning flash still fades (flash=%.2f)" % m.view.flash)
	m.toolbar.set_paused(false)
	TestUtil.check(not m.game.paused and not m.pause_ring.visible, "resuming removes the ring")
	await create_timer(0.2).timeout
	TestUtil.check(m.dish.time > t0, "resumed: the sim advances")
	m.toolbar.set_paused(true)
	m.toolbar.set_paused(false)

	# --- Nutrient tool: click drops a dose, drag drops one at intervals along the path (and does not pan).
	m.toolbar.set_paused(true)  # the medium then changes only by what the clicks do
	m.toolbar.select_tool(Toolbar.Tool.NUTRIENT)
	TestUtil.check(m.tool == Toolbar.Tool.NUTRIENT, "toolbar selects nutrient tool")
	TestUtil.check(m.tool_options.visible and m.tool_options.nutrient_count_box.is_visible_in_tree(), "nutrient tool shows its options")
	await process_frame
	await process_frame
	TestUtil.check(stage_rect.grow(1.0).encloses(m.tool_options.get_global_rect()) and m.tool_options.get_global_rect().position.distance_to(stage_rect.position) < 1.0, "the options open at the top left of the stage, beside the tool rail")
	TestUtil.check(m.tool_options.get_global_rect().end.y <= dish_rect.position.y + 1.0, "the dish clears the options (dish top %.0f, options bottom %.0f)" % [dish_rect.position.y, m.tool_options.get_global_rect().end.y])
	TestUtil.check(m.tool_options.nutrient_count_box.value == 300.0, "count defaults to 300, about what a plankton releases")
	var count_field: LineEdit = m.tool_options.nutrient_count_box.get_line_edit()
	TestUtil.check(count_field.get_tooltip(Vector2.ZERO) == "Nutrients per click", "hovering the number says 'Nutrients per click' (got '%s')" % count_field.get_tooltip(Vector2.ZERO))
	TestUtil.check(m.tool_options.nutrient_count_box.get_tooltip(Vector2.ZERO) == "Nutrients per click", "...and so does the box's arrow area")
	TestUtil.check(m.tool_options.get_node_or_null("NutrientOptions/Label") == null, "no caption in the tray")
	m.tool_options.nutrient_count_box.value = 99999
	TestUtil.check(m.tool_options.nutrient_count() == 9999, "nutrient count caps at 9999, got %d" % m.tool_options.nutrient_count())
	var box: SpinBox = m.tool_options.nutrient_count_box
	var field := box.get_line_edit()
	await process_frame
	var digits_w := field.get_theme_font("font").get_string_size("9999", HORIZONTAL_ALIGNMENT_LEFT, -1, field.get_theme_font_size("font_size")).x
	TestUtil.check(box.size.x <= 80.0, "nutrient box is compact (%.0fpx)" % box.size.x)
	TestUtil.check(digits_w + 8.0 <= field.size.x, "four digits still fit the field (%.0f + padding in %.0fpx)" % [digits_w, field.size.x])
	m.tool_options.nutrient_count_box.value = 1
	var p := centre + Vector2(50, 30)
	_click(m, p)
	TestUtil.check(absf(_units_dropped() - 1.0) < 0.01, "a click drops one unit of nutrient, got %.2f" % _units_dropped())
	var dropped_at: Vector2 = _world(m, p) - m.view.global_position
	var last_drop: WorldEdit = _edits(WorldEdit.Kind.DROP).back()
	TestUtil.check(last_drop.position.distance_to(dropped_at) < 0.01, "...where it was clicked (%s asked, %s clicked)" % [last_drop.position, dropped_at])
	_click(m, centre + Vector2(900, 0))
	TestUtil.check(absf(_units_dropped() - 1.0) < 0.01, "a click outside the dish drops nothing")
	m.tool_options.nutrient_count_box.value = 30
	_click(m, p)
	TestUtil.check(absf(_units_dropped() - 31.0) < 0.01, "a dose of 30 adds 30 more, got %.2f" % _units_dropped())
	await process_frame
	await process_frame
	TestUtil.check(m.dish.nutrients_placed == 31, "dish counted 31 placed, got %d" % m.dish.nutrients_placed)
	TestUtil.check(m.placed_row.value_label.text == "31" and m.placed_row.name_label.text == "Nutrient placed", "the dish card shows the placed count as a label and a value ('%s')" % m.placed_row.value_label.text)
	TestUtil.check(m.colony.get_child_count() == Genome.LABELED.size() + 6, "what was placed and the colony's averages are rows of the dish card's details (%d)" % m.colony.get_child_count())
	TestUtil.check(m.vitals.get_theme_font("normal_font") is FontFile and m.vitals.get_theme_font("normal_font").resource_path.begins_with("res://fonts/"), "HUD text uses the bundled font")
	for node in [m.vitals, m.goal_text, m.inspector.info_text]:
		TestUtil.check(node.mouse_filter == Control.MOUSE_FILTER_IGNORE, "%s doesn't swallow clicks" % node.name)

	var before: float = _units_dropped()
	var cam_before: Vector2 = m.camera.position
	_drag(m, centre, Vector2(60, 0))
	var spacing: float = m.stage_input.paint_spacing()
	var places := 1 + int(floor(60.0 / m.camera.zoom.x / spacing))  # (where the button went down, and every spacing along the way)
	var dropped_doses := roundi((_units_dropped() - before) / 30.0)
	TestUtil.check(absi(dropped_doses - places) <= 1 and dropped_doses >= 2, "a drag drops a dose every %.0f µm along its path: %d doses (about %d expected)" % [spacing, dropped_doses, places])
	TestUtil.check(m.camera.position.is_equal_approx(cam_before), "a drag with the nutrient tool does not pan the camera")
	before = _units_dropped()
	_drag(m, centre, Vector2(60, 0), MOUSE_BUTTON_MIDDLE)
	TestUtil.check(is_equal_approx(_units_dropped(), before) and not m.camera.position.is_equal_approx(cam_before), "the middle button still pans, and drops nothing")
	cam_before = m.camera.position
	cam_before = m.camera.position
	_button(m, MOUSE_BUTTON_LEFT, true, centre)
	_motion(m, centre + Vector2(3, 0), Vector2(3, 0))  # under the drag threshold
	_button(m, MOUSE_BUTTON_LEFT, false, centre + Vector2(3, 0))
	TestUtil.check(_units_dropped() > before + 29.0, "a tiny wobble is still a click")
	TestUtil.check(m.camera.position.is_equal_approx(cam_before), "...and doesn't pan")

	# --- Pan tool: dragging pans, clicking does nothing.
	m.toolbar.select_tool(Toolbar.Tool.PAN)
	TestUtil.check(not m.tool_options.visible and not m.tool_options.nutrient_count_box.is_visible_in_tree(), "pan tool has no options, so no number box")
	before = _units_dropped()
	_click(m, centre)
	TestUtil.check(is_equal_approx(_units_dropped(), before), "click with pan tool does nothing")
	cam_before = m.camera.position
	_drag(m, centre, Vector2(0, 40))
	TestUtil.check(is_equal_approx(m.camera.position.y, cam_before.y - 40.0 / m.camera.zoom.x), "pan tool drag pans")
	_drag(m, centre, Vector2(5000, 5000))
	TestUtil.check(m.camera.position.length() <= m.dish.radius + 0.01, "panning can't leave the dish behind (%.0f)" % m.camera.position.length())
	m.camera.position = m.view.global_position

	# --- A drag whose release the GUI ate (e.g. released over the toolbar) must not stick.
	m.toolbar.select_tool(Toolbar.Tool.PAN)
	cam_before = m.camera.position
	_button(m, MOUSE_BUTTON_LEFT, true, centre)
	_motion(m, centre + Vector2(30, 0), Vector2(30, 0))
	TestUtil.check(m.stage_input.is_dragging() and m.camera.position.x < cam_before.x, "a held drag pans")
	var cam_dragged: Vector2 = m.camera.position
	_motion(m, centre + Vector2(60, 0), Vector2(30, 0), 0)  # the button is no longer down, but no release reached us
	TestUtil.check(m.stage_input._press_button == MOUSE_BUTTON_NONE and not m.stage_input.is_dragging(), "motion with no button held cancels a stuck drag")
	_motion(m, centre + Vector2(90, 0), Vector2(30, 0), 0)
	TestUtil.check(m.camera.position.is_equal_approx(cam_dragged), "...and the camera stops following the cursor")
	m.camera.position = m.view.global_position
	m.toolbar.select_tool(Toolbar.Tool.SELECT)

	# --- Select tool: click selects, empty click deselects, middle button pans.
	var picks: Dictionary = m.tool_options.pick_buttons
	var pick_names := ["Inspect all", "Background", "Bups", "Nutrient sources", "Plankton", "Husks"]
	var picks_ok: bool = m.tool_options.visible and picks.size() == 6 and picks[0].button_pressed
	for i in picks.size():
		picks_ok = picks_ok and picks[i].icon != null and picks[i].text == "" and picks[i].tooltip_text == pick_names[i]
	TestUtil.check(picks_ok, "the select tool has a tray of six icon buttons (no text) named on hover, with Inspect all chosen")
	var bup: int = m.dish.bup_ids()[0]
	fake.move_bup(m.dish.handle, bup, Vector2(20, 10))
	m.view.selected.bup = bup  # (a click on a bup needs the picture the GPU draws: a headless run has none, so the bup is selected by its id)
	await _settle()
	TestUtil.check(m.inspector.name_row.swatch.visible and m.inspector.name_row.swatch.color.is_equal_approx(Genome.color_of(m.dish.lineage_info(bup))), "a living bup has its picture, in its colour, by its name")
	var flash_hex := UiText.flash_color().to_html(false)
	var plain_hex := UiText.number_color().to_html(false)
	TestUtil.check(flash_hex != plain_hex and UiText.numbers("born 7\ndivisions 4", "divisions").contains("divisions [code][color=#%s]4" % flash_hex) and UiText.numbers("born 7\ndivisions 4", "divisions").contains("[color=#%s]7" % plain_hex), "a figure that has just changed is shown in the flash colour, and only the first number after its word")
	m.inspector._divisions_of = -1
	m.inspector.note_divisions(bup, {"divisions": 5})
	TestUtil.check(not m.inspector.note_divisions(bup, {"divisions": 5}), "a bup that has not divided does not flash")
	TestUtil.check(m.inspector.note_divisions(bup, {"divisions": 6}) and m.inspector.note_divisions(bup, {"divisions": 6}), "a bup that has just divided flashes, and goes on for a moment")
	m.inspector._flash_until = 0
	TestUtil.check(not m.inspector.note_divisions(bup, {"divisions": 6}), "...and the flash ends")
	TestUtil.check(not m.inspector.note_divisions(bup + 1, {"divisions": 9}), "another bup shown does not flash")
	TestUtil.check(m.inspector.info_panel.visible and m.inspector.name_row.visible and m.inspector.name_row.name_label.text.contains("bup #") and m.inspector.info_text.get_parsed_text().contains("divisions"), "info panel shows the selected bup, named with its number ('%s')" % m.inspector.name_row.name_label.text)
	m.stage_input.toggle_follow()
	var waiting_at: Vector2 = m.view.global_position + Vector2(m.dish.radius * 1.5, 0.0)
	m.view.hover_at(waiting_at, 0.0)
	m.view._hover_waiting = true
	m.view._click_at = waiting_at
	m.camera.position += Vector2(5.0, 0.0)
	m.stage_input.update_pointer()
	TestUtil.check(m.view.click_pending() and m.view._hover_waiting and m.view._hover_pos == waiting_at, "a click outside the dish waiting for its answer keeps the hover on its point while the view moves")
	m.camera.position -= Vector2(5.0, 0.0)
	m.view._click_at = Vector2.INF
	m.view.clear_hover()
	_click(m, centre + Vector2(-250, -250))
	await process_frame
	TestUtil.check(m.view.selected.bup == -1 and m.stage_input.following_id == -1, "clicking empty space deselects and ends the follow")
	m.view.selected.bup = bup
	cam_before = m.camera.position
	_drag(m, centre, Vector2(30, 0), MOUSE_BUTTON_MIDDLE)
	TestUtil.check(not m.camera.position.is_equal_approx(cam_before), "middle-button drag pans in any tool")
	TestUtil.check(m.view.selected.bup == bup, "...without changing the selection")
	_kill(m, bup)
	await _settle()
	TestUtil.check(m.view.selected.bup == bup and m.inspector.info_panel.visible and m.inspector.info_panel.theme_type_variation == &"DeceasedPanel" and m.inspector.info_text.get_parsed_text().contains("DECEASED") and m.inspector.info_text.get_parsed_text().contains("died") and not m.inspector.follow_button.visible, "when the selected bup dies its panel stays, as a deceased one (grey, status, time of death)")
	TestUtil.check(m.inspector.name_row.swatch.visible and m.inspector.name_row.swatch.color.is_equal_approx(Genome.color_of(m.dish.lineage_info(bup))) and is_equal_approx(m.inspector.name_row.swatch.length_um, BupPicture.body_length(m.dish.lineage_info(bup))), "a deceased bup keeps the picture it had in life, in its colour and its shape")
	await _key(KEY_ESCAPE)
	TestUtil.check(m.view.selected.bup == -1 and not m.inspector.info_panel.visible and not m.dish.has_record(bup), "Escape closes it, and the dead bup's record is dropped with nothing left to need it")
	m.camera.position = m.view.global_position

	# --- A long frame can't snowball: the sim catches up on at most MAX_FRAME_SECONDS.
	m.toolbar.speed_1000_button.button_pressed = true
	fake.frame_seconds = -1.0  # (the fake's frame is the real one this frame reports, which the world then caps)
	var sim_before: float = WorldClient.shared().latest().sim_time
	m._process(5.0)
	var caught_up: float = WorldClient.shared().latest().sim_time - sim_before
	fake.frame_seconds = 1.0 / 60.0
	TestUtil.check(caught_up <= Governor.MAX_FRAME_SECONDS * 1000.0 + 0.05 and caught_up > 0.5, "a 5s hitch at x1000 advances the sim by at most %.0fs, not 5000s" % caught_up)
	m.toolbar.speed_1_button.button_pressed = true

	# --- Readout: playback speed is its own labelled line, not a suffix on the time.
	m.toolbar.set_paused(false)
	m.toolbar.speed_1_button.button_pressed = true
	await process_frame
	await process_frame
	var readout: String = _top_text(m)
	TestUtil.check(readout.contains("x1") and not readout.contains("paused"), "the top bar shows the speed ('%s')" % readout)
	m.toolbar.speed_1000_button.button_pressed = true
	await process_frame
	await process_frame
	TestUtil.check(_top_text(m).contains("x1,000"), "speed 1000 reads 'x1,000' ('%s')" % _top_text(m))
	m.toolbar.set_paused(true)
	await process_frame
	await process_frame
	TestUtil.check(_top_text(m).contains("x1,000") and m.pause_ring.visible, "paused keeps the speed it will go back to, and the ring shows")
	m.toolbar.speed_1_button.button_pressed = true  # resume at normal speed

	# --- Select tool: the panel follows the pointer until a bup or source is clicked.
	m.toolbar.select_tool(Toolbar.Tool.SELECT)
	_clear(m)
	await _clear_sources(m)
	m.toolbar.set_paused(true)  # keep everything still so the readings are exact
	var spot: Vector2 = m.view.global_position + Vector2(-70, 40)
	await _settle()
	await _hover_over(m, spot)
	var point_text: String = m.inspector.hover_text.get_parsed_text()
	TestUtil.check(m.inspector.hover_card.visible and point_text.begins_with("NUTRIENT\nconcentration"), "hovering ground shows the nutrient there: '%s'" % point_text.replace("\n", " | "))
	TestUtil.check(point_text.contains("position  -70, 40") and point_text.contains("nearest source  none"), "...with its position and what is near: '%s'" % point_text.replace("\n", " | "))
	TestUtil.check(not m.inspector.source_rate_row.visible and not m.inspector.delete_source_button.visible, "...and no source controls")
	var near_pos := spot + Vector2(20, 0)
	var near_bup: int = _put(m, near_pos)
	m.dish.place_source(spot + Vector2(0, 60), 2.0)
	await _settle()
	await _hover_over(m, spot)
	TestUtil.check(m.inspector.hover_text.get_parsed_text().contains("nearest source  60 away"), "the readout shows what is near: '%s'" % m.inspector.hover_text.get_parsed_text().replace("\n", " | "))
	# Hovering a bup or a source shows that instead; clicking pins it.
	await _hover_over(m, near_pos)
	TestUtil.check(m.inspector.hover_card.visible and m.inspector.hover_text.get_parsed_text().contains("divisions") and not m.inspector.info_panel.visible, "hovering a bup shows the bup, but can't rename it")
	await _hover_over(m, m.dish.sources[0].pos)
	TestUtil.check(m.inspector.hover_text.get_parsed_text().begins_with("NUTRIENT SOURCE") and not m.inspector.source_rate_row.visible, "hovering a source shows it, read-only")
	await _select_at(m, near_pos)
	await _hover_over(m, m.dish.sources[0].pos)
	TestUtil.check(m.inspector.info_panel.visible and m.inspector.hover_card.visible and m.inspector.hover_text.get_parsed_text().begins_with("NUTRIENT SOURCE"), "with a bup pinned the select tool's hover card still shows what the pointer is over")
	await _hover_over(m, near_pos)
	TestUtil.check(m.inspector.info_panel.visible and not m.inspector.hover_card.visible, "...but not over the pinned bup itself")
	await _hover_over(m, spot)
	TestUtil.check(m.inspector.name_row.visible and m.inspector.info_text.get_parsed_text().contains("divisions") and not m.inspector.info_text.get_parsed_text().contains("NUTRIENT") and m.inspector.name_row.rename_button.visible, "a clicked bup stays on the panel while the pointer moves away, and can be renamed")
	await _select_at(m, m.view.global_position + Vector2(-200, -200))
	await _hover_over(m, spot)
	TestUtil.check(m.view.selected.bup == -1 and m.inspector.hover_text.get_parsed_text().begins_with("NUTRIENT\nconcentration"), "clicking empty ground lets go, and the panel follows the pointer again")
	_kill(m, near_bup)
	await _select_at(m, m.view.global_position + Vector2(-200, -200))
	await _clear_sources(m)
	m.toolbar.select_tool(Toolbar.Tool.NUTRIENT)
	_click(m, _screen(m, spot))
	TestUtil.check(m.view.selected.bup == -1 and m.view.selected.source == null, "the nutrient tool drops nutrient; it doesn't select")
	m.toolbar.select_tool(Toolbar.Tool.SELECT)
	m.toolbar.set_paused(false)
	_clear(m)
	for i in 4:
		_put(m, m.view.global_position + Vector2(100 + i * 10, 100))

	# --- Zoom.
	m.camera.zoom = Vector2.ONE
	_button(m, MOUSE_BUTTON_WHEEL_UP, true, centre)
	TestUtil.check(m.camera.zoom.x > 1.0, "wheel up zooms in")
	_button(m, MOUSE_BUTTON_WHEEL_DOWN, true, centre)
	TestUtil.check(is_equal_approx(m.camera.zoom.x, 1.0), "wheel down zooms back out")
	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = 1.2
	m._unhandled_input(pinch)
	TestUtil.check(m.camera.zoom.x > 1.1, "a trackpad pinch apart zooms in (%.2f)" % m.camera.zoom.x)
	pinch.factor = 1.0 / 1.2
	m._unhandled_input(pinch)
	TestUtil.check(is_equal_approx(m.camera.zoom.x, 1.0), "...and together zooms back out")
	var scroll := InputEventPanGesture.new()
	scroll.delta = Vector2(0.0, -10.0)
	m._unhandled_input(scroll)
	TestUtil.check(m.camera.zoom.x > 1.0, "a trackpad two-finger scroll up zooms in, like the wheel (%.2f)" % m.camera.zoom.x)
	scroll.delta = Vector2(0.0, 10.0)
	m._unhandled_input(scroll)
	TestUtil.check(is_equal_approx(m.camera.zoom.x, 1.0), "...and down zooms back out")
	m.camera.zoom = Vector2.ONE
	m.toolbar.zoom_in_button.pressed.emit()
	TestUtil.check(is_equal_approx(m.camera.zoom.x, StageInput.ZOOM_BUTTON_STEP), "zoom-in button steps zoom")
	for i in 100:
		_button(m, MOUSE_BUTTON_WHEEL_UP, true, centre)
	TestUtil.check(is_equal_approx(m.camera.zoom.x, StageInput.ZOOM_MAX), "zoom clamps at max")
	for i in 200:
		_button(m, MOUSE_BUTTON_WHEEL_DOWN, true, centre)
	TestUtil.check(is_equal_approx(m.camera.zoom.x, StageInput.ZOOM_MIN), "zoom clamps at min")
	m.camera.zoom = Vector2.ONE
	# Zooming keeps a selected bup or source where it is on the screen; with nothing selected it zooms about the middle.
	m.view.selected.bup = -1
	m.view.selected.source = null
	m.camera.position = m.view.global_position
	var cam_unselected: Vector2 = m.camera.position
	m.toolbar.zoom_in_button.pressed.emit()
	TestUtil.check(m.camera.position.is_equal_approx(cam_unselected), "with nothing selected, zooming leaves the camera on the middle")
	m.camera.zoom = Vector2.ONE
	var pinned_id: int = _put(m, m.view.global_position + Vector2(60, -40))
	m.view.selected.bup = pinned_id
	await _settle()
	var pinned_at: Vector2 = _screen(m, m.view.bup_world_pos(pinned_id))
	m.toolbar.zoom_in_button.pressed.emit()
	TestUtil.check(_screen(m, m.view.bup_world_pos(pinned_id)).is_equal_approx(pinned_at) and m.camera.zoom.x > 1.0, "zooming in keeps the selected bup at the same place on the screen")
	m.toolbar.zoom_out_button.pressed.emit()
	TestUtil.check(_screen(m, m.view.bup_world_pos(pinned_id)).is_equal_approx(pinned_at), "...and zooming out does too")
	# A selection scrolled out of view anchors nothing: zooming goes back to being about the middle.
	m.camera.zoom = Vector2.ONE
	m.camera.position = m.view.bup_world_pos(pinned_id) + Vector2(3000.0, 0.0)
	var panned_away: Vector2 = m.camera.position
	m.toolbar.zoom_in_button.pressed.emit()
	TestUtil.check(m.camera.zoom.x > 1.0 and m.camera.position.is_equal_approx(panned_away), "with the selection off the screen, zooming stays about the middle of the view")
	m.camera.zoom = Vector2.ONE
	m.camera.position = m.view.global_position
	_kill(m, pinned_id)
	m.view.selected.bup = -1
	m.dish.place_source(Vector2(-70, 30), 2.0)
	await _settle()
	m.view.selected.source = m.dish.sources[0]
	pinned_at = _screen(m, m.view.selected.source.pos)
	m.toolbar.zoom_in_button.pressed.emit()
	TestUtil.check(_screen(m, m.view.selected.source.pos).is_equal_approx(pinned_at), "a selected source stays put when zooming too")
	m.dish.remove_source(m.dish.sources[0])
	await _settle()
	m.camera.zoom = Vector2.ONE
	m.camera.position = m.view.global_position

	# --- Follow: the info panel's button keeps the selected bup in the middle of the view.
	m.toolbar.set_paused(true)  # nothing moves unless the test moves it
	var tracked: int = _put(m, m.view.global_position + Vector2(90, 50))
	m.view.selected.bup = tracked
	await _settle()
	TestUtil.check(m.inspector.follow_button.visible and m.inspector.follow_button.text == "Follow", "a selected bup offers a Follow button")
	m.inspector.follow_button.pressed.emit()
	TestUtil.check(_in_stage_middle(m, tracked), "Follow centres the view on the bup at once")
	fake.move_bup(m.dish.handle, tracked, Vector2(-120, 80))
	await _settle()
	TestUtil.check(_in_stage_middle(m, tracked) and m.inspector.follow_button.text == "Stop following", "...and the view stays on it as it moves")
	m.toolbar.zoom_in_button.pressed.emit()
	TestUtil.check(_in_stage_middle(m, tracked), "...also when zooming")
	_drag(m, centre, Vector2(30, 0), MOUSE_BUTTON_MIDDLE)
	fake.move_bup(m.dish.handle, tracked, Vector2(100, 100))
	await _settle()
	TestUtil.check(m.stage_input.following_id == -1 and not m.camera.position.is_equal_approx(m.view.bup_world_pos(tracked)), "panning by hand stops following")
	m.inspector.follow_button.pressed.emit()
	m.inspector.follow_button.pressed.emit()
	TestUtil.check(m.stage_input.following_id == -1 and m.inspector.follow_button.text == "Follow", "the button toggles following off")
	m.inspector.follow_button.pressed.emit()
	var other: int = _put(m, m.view.global_position + Vector2(-50, -50))
	m.view.selected.bup = other
	await _settle()
	TestUtil.check(m.stage_input.following_id == -1, "selecting another bup stops following the first")
	m.view.selected.bup = tracked
	m.inspector.follow_button.pressed.emit()
	_kill(m, tracked)
	await _settle()
	TestUtil.check(m.stage_input.following_id == -1 and not m.inspector.follow_button.visible, "following ends when the bup dies")
	_kill(m, other)
	m.view.selected.bup = -1
	m.toolbar.set_paused(false)
	m.camera.zoom = Vector2.ONE
	m.camera.position = m.view.global_position

	# --- Renaming: a pencil by the name; Enter keeps the new name, Escape cancels it (and only that).
	var named_id: int = _put(m, m.view.global_position + Vector2(-30, 50))
	m.view.selected.bup = named_id
	await _settle()
	var default_label: String = m.inspector.name_row.name_label.text
	TestUtil.check(default_label == m.dish.bup_default_name(named_id) and default_label.contains("#"), "an unnamed bup shows its default name ('%s')" % default_label)
	m.inspector.name_row.rename_button.pressed.emit()
	TestUtil.check(m.inspector.name_row.editing and m.inspector.name_row.edit.visible and not m.inspector.name_row.name_label.visible and m.inspector.name_row.edit.placeholder_text == default_label, "the pencil opens a box to type a name, hinting the default")
	await _key(KEY_ESCAPE)
	TestUtil.check(not m.inspector.name_row.editing and m.view.selected.bup == named_id and not m.menu_open, "Escape while typing cancels only the typing")
	m.inspector.name_row.rename_button.pressed.emit()
	m.inspector.name_row.edit.text = "Finnigan"
	m.inspector.name_row.edit.text_submitted.emit("Finnigan")
	await process_frame
	TestUtil.check(m.dish.bup_name(named_id) == "Finnigan" and m.inspector.name_row.name_label.text == "Finnigan" and not m.inspector.name_row.editing, "Enter gives the bup the name ('%s')" % m.inspector.name_row.name_label.text)
	m.inspector.name_row.rename_button.pressed.emit()
	m.inspector.name_row.edit.text = "   "
	m.inspector.name_row.edit.text_submitted.emit("   ")
	TestUtil.check(m.dish.bup_name(named_id) == default_label, "an empty name goes back to the number")
	# The name is a field made to look like a label: a click puts a caret in it, the keys that move it work, none changes the text, and
	# leaving it puts the name back at its start.
	var name_field: LineEdit = m.inspector.name_row.name_label
	TestUtil.check(name_field.theme_type_variation == &"BupNameField" and name_field.focus_mode == Control.FOCUS_ALL, "the name is a field that can take focus, drawn like a label")
	var letter := InputEventKey.new()
	letter.keycode = KEY_X
	letter.unicode = 120
	var arrow := InputEventKey.new()
	arrow.keycode = KEY_LEFT
	var select_all := InputEventKey.new()
	select_all.keycode = KEY_A
	select_all.ctrl_pressed = true
	var backspace := InputEventKey.new()
	backspace.keycode = KEY_BACKSPACE
	TestUtil.check(BupNameRow.lets_through(arrow) and BupNameRow.lets_through(select_all) and not BupNameRow.lets_through(letter) and not BupNameRow.lets_through(backspace), "the name takes the arrow keys and select all, and no key that would change it")
	name_field.grab_focus()
	name_field.caret_column = name_field.text.length()
	name_field.release_focus()
	TestUtil.check(name_field.caret_column == 0, "leaving the name puts it back at its start")
	name_field.grab_focus()
	name_field.caret_column = 3
	m.inspector.name_row.show_bup(m.dish, named_id, true)  # (the panel does this every frame)
	TestUtil.check(name_field.caret_column == 3, "the name keeps its caret while the panel refreshes it every frame")
	name_field.release_focus()
	_kill(m, named_id)
	m.view.selected.bup = -1
	await process_frame

	# --- The select tool's modes: each looks only at what it is named for and ignores the rest.
	_clear(m)
	await _clear_sources(m)
	m.camera.zoom = Vector2.ONE
	m.camera.position = m.view.global_position
	var mode_spot: Vector2 = m.view.global_position + Vector2(-70, 40)
	var mode_bup: int = _put(m, mode_spot)
	m.dish.place_source(mode_spot, 2.0)
	await _settle()
	var heading := func() -> String: return m.inspector.hover_text.get_parsed_text().get_slice("\n", 0)
	await _hover_over(m, mode_spot)
	TestUtil.check(heading.call() == "NUTRIENT SOURCE", "Select all: a source over a bup shows the source ('%s')" % heading.call())
	picks[3].button_pressed = true
	await _hover_over(m, mode_spot)
	TestUtil.check(m.view.pick_mode == DishView.PickMode.SOURCES and heading.call() == "NUTRIENT SOURCE", "Nutrient sources: shows the source")
	await _hover_over(m, m.view.global_position + Vector2(120, -90))
	TestUtil.check(not m.inspector.hover_card.visible, "...and nothing over empty ground or a bup")
	picks[2].button_pressed = true
	await _hover_over(m, mode_spot)
	TestUtil.check(m.inspector.hover_card.visible and m.inspector.hover_text.get_parsed_text().contains("divisions") and m.view.hovered.source == null, "Bups: shows the bup, not the source on top of it")
	await _hover_over(m, m.view.global_position + Vector2(120, -90))
	TestUtil.check(not m.inspector.hover_card.visible, "...and nothing over empty ground")
	picks[1].button_pressed = true
	await _hover_over(m, mode_spot)
	TestUtil.check(heading.call() == "NUTRIENT" and m.view.hovered.bup == -1 and m.view.hovered.source == null, "Background: the medium's readout even over a bup and a source ('%s')" % heading.call())
	await _select_at(m, mode_spot)
	TestUtil.check(m.view.selected.bup == -1 and m.view.selected.source == null, "...and clicking picks nothing")
	picks[2].button_pressed = true
	await _select_at(m, mode_spot)
	TestUtil.check(m.view.selected.bup == mode_bup and m.view.selected.source == null, "a click in Bups mode picks the bup")
	m.inspector.follow_button.pressed.emit()
	picks[3].button_pressed = true
	await process_frame
	TestUtil.check(m.view.selected.bup == mode_bup and m.stage_input.following_id == mode_bup, "changing to a mode that doesn't look at bups keeps the selected bup and the follow")
	await _select_at(m, mode_spot)
	TestUtil.check(m.view.selected.source != null and m.view.selected.bup == -1 and m.stage_input.following_id == -1, "a click in Nutrient sources mode picks the source, which ends the follow")
	picks[1].button_pressed = true
	TestUtil.check(m.view.selected.source != null, "...and changing to Background keeps it")
	picks[0].button_pressed = true
	await _clear_sources(m)
	await process_frame

	# --- Plankton can be picked: by Select all (under bups and sources) and by its own mode; the readout says what it holds.
	_clear(m)
	await _clear_sources(m)
	await _clear_plankton(m)
	var float_spot: Vector2 = m.view.global_position + Vector2(60, -50)
	m.dish.place_plankton(float_spot)
	await _settle()
	var floater: Plankton = m.dish.plankton[0]
	await _hover_over(m, float_spot)
	TestUtil.check(heading.call() == "PLANKTON" and m.inspector.hover_text.get_parsed_text().contains("holds"), "Select all: hovering a plankton shows what it holds ('%s')" % heading.call())
	TestUtil.check(not m.inspector.hover_text.get_parsed_text().contains("burst"), "...and doesn't give away when it will burst")
	var over_floater: int = _put(m, float_spot)
	await _hover_over(m, float_spot)
	TestUtil.check(m.inspector.hover_text.get_parsed_text().contains("divisions") and m.view.hovered.plankton == null, "a bup over a plankton is picked first")
	_kill(m, over_floater)
	picks[DishView.PickMode.PLANKTON].button_pressed = true
	await _hover_over(m, float_spot)
	TestUtil.check(m.view.pick_mode == DishView.PickMode.PLANKTON and heading.call() == "PLANKTON", "Plankton mode: shows the plankton")
	await _hover_over(m, m.view.global_position + Vector2(-150, 120))
	TestUtil.check(not m.inspector.hover_card.visible, "...and nothing over empty ground")
	await _select_at(m, float_spot)
	TestUtil.check(m.view.selected.plankton == floater and m.view.selected.bup == -1 and m.view.selected.source == null, "a click in Plankton mode picks it")
	picks[DishView.PickMode.BUPS].button_pressed = true
	TestUtil.check(m.view.selected.plankton == floater, "changing to a mode that doesn't look at plankton keeps it")
	picks[DishView.PickMode.PLANKTON].button_pressed = true
	await _select_at(m, float_spot)
	m.toolbar.select_tool(Toolbar.Tool.PAN)
	TestUtil.check(m.view.selected.plankton == floater, "using another tool keeps a selected plankton")
	m._clear_selection()
	m.toolbar.select_tool(Toolbar.Tool.SELECT)
	await _select_at(m, float_spot)
	await _clear_plankton(m)  # (it bursts: the world's copy of the dish has no plankton any more)
	TestUtil.check(m.view.selected.plankton == null and m.dish.plankton.is_empty(), "a selected plankton that bursts is let go")
	picks[DishView.PickMode.ALL].button_pressed = true
	await process_frame

	# --- At high playback speed a readout's figures change at most a few times a second, but a new subject shows at once.
	m.toolbar.set_paused(false)
	m.toolbar.speed_1000_button.button_pressed = true
	var live_bup: int = _put(m, mode_spot)
	m.dish.place_source(Vector2(80, 60), 2.0)
	await _settle()
	var live_source: NutrientSource = m.dish.sources.back()
	var bare: Vector2 = m.view.global_position + Vector2(-120, 90)
	await _hover_over(m, bare)
	TestUtil.check(heading.call() == "NUTRIENT", "running at x1000, the medium's readout shows ('%s')" % heading.call())
	await _hover_over(m, live_source.pos)
	TestUtil.check(heading.call() == "NUTRIENT SOURCE", "...and hovering a source switches the readout to it at once ('%s')" % heading.call())
	m.inspector.hover_text.set_meta("set_at", Time.get_ticks_msec())
	var source_text: String = m.inspector.hover_text.get_parsed_text()
	live_source.emitted += 500.0
	m._update_info_panel()
	TestUtil.check(m.inspector.hover_text.get_parsed_text() == source_text, "...but the same source's figures don't rewrite within the live interval")
	m.inspector.hover_text.set_meta("set_at", 0)
	m._update_info_panel()
	TestUtil.check(m.inspector.hover_text.get_parsed_text() != source_text, "...and do once it has passed")
	await _hover_over(m, mode_spot)
	TestUtil.check(m.inspector.hover_card.visible and m.inspector.hover_text.get_parsed_text().contains("divisions"), "hovering a bup switches the readout to it at once")
	m.toolbar.set_paused(true)
	_clear(m)
	await _clear_sources(m)
	await process_frame

	# --- Lineage: a stack of views over the info. Escape goes back one step; anything else closes them all.
	_clear(m)
	var grandmother: int = _put(m, m.view.global_position + Vector2(10, 10))
	var mother: int = _put(m, m.view.global_position + Vector2(12, 10), grandmother)  # (she divided: a mother)
	m.view.selected.bup = mother
	await _settle()
	TestUtil.check(m.inspector.lineage_button.visible and m.inspector.lineage_button.tooltip_text == "Lineage (L)" and not m.inspector.lineage_panel.visible, "the info panel has a Lineage button; the lineage is not open yet")
	m.inspector.lineage_button.pressed.emit()
	await process_frame
	await process_frame
	TestUtil.check(m.lineage.entries.get_child(0).get_child(1).text.contains("\nborn"), "each lineage entry has its name on one row and its times below, so nothing is cut off")
	TestUtil.check(PanelText.concentration(0.002) == "125/mm²" and PanelText.concentration(0.0000001) == "0.0/mm²" and PanelText.concentration(0.00005) == "3.1/mm²", "concentration is shown in units per mm² (%s, %s)" % [PanelText.concentration(0.002), PanelText.concentration(0.00005)])
	TestUtil.check(m.inspector.lineage_panel.visible and not m.inspector.info_panel.visible and m.lineage.entries.get_child_count() == 2, "the lineage covers the info and lists the family line (%d entries)" % m.lineage.entries.get_child_count())
	TestUtil.check(m.lineage.entries.get_child(1).get_child(1).disabled and not m.lineage.entries.get_child(0).get_child(1).disabled, "the bup itself is marked, its ancestors can be clicked")
	TestUtil.check(m.inspector.lineage_back_button.visible and m.inspector.lineage_back_button.tooltip_text == "Back", "the lineage panel has a back icon")
	var stack_before: int = m.lineage.depth()
	m.lineage.open_lineage()
	TestUtil.check(m.lineage.depth() == stack_before, "asking for the lineage on show adds no step to go back through")
	m.inspector.lineage_back_button.pressed.emit()
	await process_frame
	TestUtil.check(m.lineage.depth() == stack_before - 1 and not m.inspector.lineage_panel.visible and m.inspector.info_panel.visible, "the back icon closes the lineage, like Escape, back to the bup's info")
	m.inspector.lineage_button.pressed.emit()
	await process_frame
	await process_frame
	var swatch_mother: BupPicture = m.lineage.entries.get_child(1).get_child(0)
	var swatch_grandmother: BupPicture = m.lineage.entries.get_child(0).get_child(0)
	TestUtil.check(swatch_mother.color.is_equal_approx(Genome.color_of(m.dish.lineage_info(mother))) and swatch_grandmother.color.is_equal_approx(Genome.color_of(m.dish.lineage_info(grandmother))), "each line of the lineage has a small square in that bup's colour")
	var small := BupPicture.new()
	small.size = Vector2(14.0, 14.0)
	small.length_um = 2.0
	var tall := BupPicture.new()
	tall.size = Vector2(14.0, 14.0)
	tall.length_um = 8.0
	var take_up := func(shape: Vector2) -> float: return (shape.x - shape.y) / sqrt(2.0) + shape.y
	TestUtil.check(absf(take_up.call(small.shape_pixels()) - 14.0) < 0.01 and absf(take_up.call(tall.shape_pixels()) - 14.0) < 0.01 and tall.shape_pixels().y < small.shape_pixels().y and tall.shape_pixels().y >= BupPicture.MIN_WIDTH_PIXELS, "a bup's picture lies on the diagonal and fills its square, and a longer bup is drawn thinner (%s and %s)" % [small.shape_pixels(), tall.shape_pixels()])
	small.free()
	tall.free()
	TestUtil.check(BupPicture.body_length({"max_energy": 0.0, "size_gene": 4.0}) == 4.0 and BupPicture.body_length({"max_energy": 80.0}) == 2.5, "a record without a reserve takes the length its size gene divides at; one with a reserve, its own")
	TestUtil.check(m.lineage.entries.get_child(0).get_child(1).text.begins_with(m.dish.bup_name(grandmother)), "entries use the bups' names ('%s')" % m.lineage.entries.get_child(0).get_child(1).text)
	await _drag(m, centre, Vector2(30, 0), MOUSE_BUTTON_MIDDLE)
	TestUtil.check(m.inspector.lineage_panel.visible and m.lineage.depth() == 2, "panning leaves the lineage as it is")
	m.lineage.entries.get_child(0).get_child(1).pressed.emit()
	await process_frame
	await process_frame
	TestUtil.check(m.view.selected.bup == grandmother and m.inspector.info_panel.visible and not m.inspector.lineage_panel.visible and m.lineage.depth() == 3, "clicking an ancestor shows her info (and selects her), not her lineage")
	m.inspector.lineage_button.pressed.emit()
	await process_frame
	TestUtil.check(m.inspector.lineage_panel.visible and m.lineage.depth() == 4, "her lineage can be opened in turn: the views nest")
	_kill(m, grandmother)  # she dies while all this is open
	_kill(m, mother)
	TestUtil.check(m.dish.has_record(grandmother) and m.dish.has_record(mother), "the bups on the stack are kept when they die")
	await _key(KEY_ESCAPE)
	await process_frame
	TestUtil.check(m.inspector.info_panel.visible and m.view.selected.bup == grandmother and m.inspector.info_text.get_parsed_text().contains("DECEASED") and m.lineage.depth() == 3, "Escape goes back one step: to her info, now showing she has died")
	await _key(KEY_ESCAPE)
	await process_frame
	TestUtil.check(m.inspector.lineage_panel.visible and m.view.selected.bup == mother and m.lineage.depth() == 2, "...then to the first lineage")
	await _key(KEY_ESCAPE)
	await process_frame
	TestUtil.check(m.inspector.info_panel.visible and m.view.selected.bup == mother and m.lineage.depth() == 1, "...then to the first info")
	await _key(KEY_ESCAPE)
	await process_frame
	TestUtil.check(m.view.selected.bup == -1 and m.lineage.is_empty() and not m.inspector.info_panel.visible and not m.menu_open and not m.dish.has_record(grandmother) and not m.dish.has_record(mother), "the next Escape closes it all; nothing is kept now nothing needs it")
	# Anything outside the stack closes the lot, however deep.
	var kin_a: int = _put(m, m.view.global_position + Vector2(10, 10))
	var kin_b: int = _put(m, m.view.global_position + Vector2(12, 10), kin_a)
	m.view.selected.bup = kin_b
	await _settle()
	m.inspector.lineage_button.pressed.emit()
	await process_frame
	await process_frame
	m.lineage.entries.get_child(0).get_child(1).pressed.emit()
	await process_frame
	TestUtil.check(m.lineage.depth() == 3, "(three steps deep)")
	m.toolbar.select_tool(Toolbar.Tool.NUTRIENT)
	await process_frame
	await process_frame
	TestUtil.check(m.lineage.depth() == 3 and m.view.selected.bup != -1, "choosing another tool keeps every step and the info open")
	m.inspector.close_button.pressed.emit()
	await process_frame
	TestUtil.check(m.lineage.is_empty() and m.view.selected.bup == -1 and not m.inspector.lineage_panel.visible and not m.inspector.info_panel.visible, "closing (as Escape does) lets go of every step and the info")
	m.toolbar.select_tool(Toolbar.Tool.SELECT)
	m.view.selected.bup = kin_b
	await process_frame
	m.inspector.lineage_button.pressed.emit()
	await process_frame
	var stranger: int = _put(m, m.view.global_position + Vector2(-90, 10))
	m.view.selected.bup = stranger  # a different bup selected from outside the stack
	await process_frame
	await process_frame
	TestUtil.check(m.lineage.depth() == 1 and m.view.selected.bup == stranger and not m.inspector.lineage_panel.visible, "selecting another bup starts afresh on that bup")
	m.view.selected.bup = -1
	await process_frame
	TestUtil.check(m.lineage.is_empty(), "no selection, no stack")
	_clear(m)

	# --- Watching: a Watch button in the inspect panel, a list above the graph, a click on an entry opens the bup.
	var watched_one: int = _put(m, m.view.global_position + Vector2(20, 20))
	TestUtil.check(m.watch_section.visible and m.watch_list.empty_note.visible and m.watch_list.empty_note.text == "Nothing yet" and not m.watch_list.scroll.visible, "the watch list is always there, and says so while nothing is watched")
	m.view.selected.bup = watched_one
	await process_frame
	await process_frame
	TestUtil.check(m.inspector.watch_button.visible and m.inspector.watch_button.tooltip_text == "Watch (O)" and m.inspector.watch_button.icon == Inspector.WATCH_ICON, "a selected bup has a Watch icon, an eye")
	m.inspector.watch_button.pressed.emit()
	m._process(0.0)
	TestUtil.check(m.dish.is_watched(watched_one) and m.watch_list.scroll.visible and not m.watch_list.empty_note.visible and m.inspector.watch_button.tooltip_text == "Stop watching (O)" and m.watch_section.header.text == "Watching" and m.inspector.watch_button.icon == Inspector.UNWATCH_ICON, "pressing it puts the bup on the list, which appears, and the eye is crossed out to offer taking it off again")
	TestUtil.check(m.inspector.close_button.visible and m.inspector.close_button.tooltip_text == "Close (Esc)", "the info panel of a selected bup has a close button")
	m.inspector.close_button.pressed.emit()
	TestUtil.check(not m.view.has_selection(), "pressing it lets go of the selection, as Escape does")
	m.view.selected.bup = watched_one
	m.view.selected.bup = -1
	_kill(m, watched_one)
	await process_frame
	m._process(0.0)
	await create_timer(0.6).timeout
	m._process(0.0)
	TestUtil.check(m.dish.has_record(watched_one) and m.watch_list._buttons[[m.dish, watched_one]].theme_type_variation == &"DeceasedListButton" and m.watch_list._buttons[[m.dish, watched_one]].text == m.dish.bup_name(watched_one), "a watched bup that dies stays on the list, its name in grey with no extra text ('%s')" % m.watch_list._buttons[[m.dish, watched_one]].text)
	m.watch_list._buttons[[m.dish, watched_one]].pressed.emit()
	await process_frame
	await process_frame
	TestUtil.check(m.view.selected.bup == watched_one and m.inspector.info_panel.visible and m.inspector.info_panel.theme_type_variation == &"DeceasedPanel", "clicking its entry opens it in the inspect panel, as a deceased bup")
	m.inspector.watch_button.pressed.emit()
	m._process(0.0)
	TestUtil.check(not m.dish.is_watched(watched_one) and m.watch_list.empty_note.visible, "pressing the button again takes it off the list, which goes away when empty")
	var older: int = _put(m, m.view.global_position + Vector2(30, 20))
	var younger: int = _put(m, m.view.global_position + Vector2(40, 20))
	m.dish.watch_bup(younger)
	m.dish.watch_bup(older)  # (watched last, so the newest on the list, but the older bup)
	m._process(0.0)
	var listed: Array = m.watch_list.entries.get_children().map(func(row: Node) -> String: return row.get_child(1).text)
	TestUtil.check(listed == [m.dish.bup_name(younger), m.dish.bup_name(older)], "the watch list runs from the youngest bup at the top to the oldest at the bottom, whatever order they were watched in (%s)" % [listed])
	m.dish.unwatch_bup(older)
	m.dish.unwatch_bup(younger)
	m._process(0.0)
	m.view.selected.bup = -1
	await process_frame
	_clear(m)

	# --- Escape: lets go of a selection first, then opens the menu, then closes it again.
	var picked: int = _put(m, m.view.global_position + Vector2(40, 40))
	m.view.selected.bup = picked
	m.stage_input.following_id = picked
	await _key(KEY_ESCAPE)
	TestUtil.check(m.view.selected.bup == -1 and m.stage_input.following_id == -1 and not m.menu_open and not m.pause_menu.visible, "Escape with something selected lets go of it and does not open the menu")
	m.dish.place_source(Vector2(-60, 20), 2.0)
	await _settle()
	m.view.selected.source = m.dish.sources[0]
	await _key(KEY_ESCAPE)
	TestUtil.check(m.view.selected.source == null and not m.menu_open, "...also for a selected source")
	await _key(KEY_ESCAPE)
	TestUtil.check(m.menu_open and m.pause_menu.visible, "with nothing selected, Escape opens the menu")
	var time_open: float = m.dish.time
	m.toolbar.set_paused(false)
	m._process(0.1)
	TestUtil.check(m.dish.time == time_open, "the game is frozen behind the menu")
	var trait_before: int = m.graph.trait_index
	await _key(KEY_T)
	TestUtil.check(m.graph.trait_index == trait_before, "keys don't reach the game behind the menu")
	await _key(KEY_ESCAPE)
	TestUtil.check(not m.menu_open and not m.pause_menu.visible, "a third Escape closes the menu")
	m._process(0.1)
	await process_frame
	TestUtil.check(m.dish.time > time_open, "...and the game runs again")

	# --- The free-mode menu: resize the dish and change the bup limit (never below the bups there are).
	await _key(KEY_ESCAPE)
	TestUtil.check(m.pause_menu.settings.visible, "free mode's menu shows the dish settings")
	TestUtil.check(is_equal_approx(m.pause_menu.dish_row.slider.min_value, StartConditions.MIN_DISH_RADIUS / StartConditions.UM_PER_MM) and m.pause_menu.dish_row.slider.max_value == StartConditions.MAX_DISH_RADIUS / StartConditions.UM_PER_MM, "the dish radius can be any size from the smallest to the largest")
	TestUtil.check(m.pause_menu.limit_row.slider.min_value >= m.dish.population() and m.pause_menu.limit_row.slider.max_value == StartConditions.MAX_BUP_LIMIT, "the bup limit can't go below the bups there are")
	var bups_then: int = m.dish.population()
	var radius_then: float = m.dish.radius
	m.pause_menu.dish_row.slider.value = 2.0
	TestUtil.check(is_equal_approx(m.dish.radius, radius_then), "a size is taken only once the slider has been still for a moment")
	await create_timer(m.pause_menu.DISH_SETTLE_SECONDS + 0.2).timeout
	TestUtil.check(is_equal_approx(m.dish.radius, 2000.0) and m.dish.population() == bups_then, "choosing a larger dish enlarges it and keeps every bup (radius %.0f from %.0f, %d bups from %d)" % [m.dish.radius, radius_then, m.dish.population(), bups_then])
	var resizes := fake.calls_of(SimCommand.Resize)
	TestUtil.check(resizes.size() == 1 and is_equal_approx(float(resizes[0].radius), 2000.0) and _edits(WorldEdit.Kind.ERASE).is_empty(), "...by one resize of the world to 2000 µm, which takes no nutrient out")
	m.pause_menu.limit_row.slider.value = m.pause_menu.limit_row.slider.min_value + 500.0
	TestUtil.check(m.dish.bup_limit == int(m.pause_menu.limit_row.slider.min_value) + 500, "choosing a limit changes it")
	await _key(KEY_ESCAPE)
	TestUtil.check(not m.menu_open, "Escape closes the free-mode menu too")
	m.dish.resize_to(StartConditions.MIN_DISH_RADIUS)  # (the smallest a dish can be: 300 µm, the radius the tests use, is below the smallest size a menu or a resize gives)
	await _settle()
	m.camera.zoom = Vector2.ONE
	m.camera.position = m.view.global_position

	# --- Tooltips, shortcuts, focus.
	var expected := {
		m.toolbar.select_button: "(I)", m.toolbar.pan_button: "(H)", m.toolbar.nutrient_button: "(N)",
		m.toolbar.zoom_in_button: "(+)", m.toolbar.zoom_out_button: "(-)", m.toolbar.pause_button: "(Space)",
		m.toolbar.speed_1_button: "(1)", m.toolbar.speed_100_button: "(2)", m.toolbar.speed_1000_button: "(3)",
	}
	for b in expected:
		TestUtil.check(b.tooltip_text.ends_with(expected[b]), "%s tooltip ends with %s, is '%s'" % [b.name, expected[b], b.tooltip_text])
		TestUtil.check(b.get_tooltip(Vector2.ZERO) == b.tooltip_text, "%s tooltip is shown as written" % b.name)
		TestUtil.check(b.focus_mode == Control.FOCUS_NONE, "%s doesn't take focus" % b.name)
		TestUtil.check(b.icon != null, "%s has an icon" % b.name)
	await _key(KEY_N)
	TestUtil.check(m.tool == Toolbar.Tool.NUTRIENT, "N key selects the nutrient tool")
	await _key(KEY_H)
	TestUtil.check(m.tool == Toolbar.Tool.PAN, "H key selects the pan tool")
	await _key(KEY_I)
	TestUtil.check(m.tool == Toolbar.Tool.SELECT, "I key selects the select tool")
	# W, A, S and D pan the view while held (and S does not pick a tool).
	var pan_before: Vector2 = m.camera.position
	m.camera.zoom = Vector2.ONE
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_D
		e.keycode = KEY_D
		e.pressed = pressed
		Input.parse_input_event(e)
		for i in 10:
			await process_frame
	TestUtil.check(m.camera.position.x > pan_before.x + 5.0 and absf(m.camera.position.y - pan_before.y) < 0.01, "holding D pans the view to the right (%s to %s)" % [pan_before, m.camera.position])
	TestUtil.check(m.tool == Toolbar.Tool.SELECT, "S, A, D and W are not tool shortcuts")
	m.camera.position = pan_before
	TestUtil.check(_exclusive(m.toolbar), "exactly one playback button is selected at the start")
	await _key(KEY_SPACE)
	TestUtil.check(m.game.paused and m.pause_ring.visible and _exclusive(m.toolbar) and m.toolbar.pause_button.button_pressed, "Space pauses, shows the ring, and only Pause is lit")
	await _key(KEY_SPACE)
	TestUtil.check(not m.game.paused and not m.pause_ring.visible and _exclusive(m.toolbar) and not m.toolbar.pause_button.button_pressed, "Space resumes, hides the ring, and Pause is not lit")
	m.toolbar.speed_100_button.button_pressed = true
	TestUtil.check(m.game.speed == 100.0 and not m.game.paused and _exclusive(m.toolbar), "x100 plays at 100x")
	m.toolbar.pause_button.button_pressed = true
	TestUtil.check(m.game.paused and not m.toolbar.speed_100_button.button_pressed and _exclusive(m.toolbar), "clicking Pause deselects the speed button")
	m.toolbar.speed_100_button.button_pressed = true
	m.toolbar.pause_button.button_pressed = true
	await _key(KEY_SPACE)
	TestUtil.check(not m.game.paused and m.game.speed == 100.0 and m.toolbar.speed_100_button.button_pressed and _exclusive(m.toolbar), "Space resumes at the last speed (x100)")
	m.toolbar.speed_1_button.button_pressed = true
	TestUtil.check(m.game.speed == 1.0 and not m.game.paused and _exclusive(m.toolbar), "back to normal speed")
	m.toolbar.pause_button.button_pressed = true
	await _key(KEY_2)
	TestUtil.check(not m.game.paused and m.game.speed == 100.0 and not m.pause_ring.visible and _exclusive(m.toolbar), "a speed key while paused resumes")
	m.toolbar.speed_1_button.button_pressed = true
	await _key(KEY_3)
	TestUtil.check(m.game.speed == 1000.0, "3 key sets x1000")
	await _key(KEY_2)
	TestUtil.check(m.game.speed == 100.0, "2 key sets x100")
	await _key(KEY_1)
	TestUtil.check(m.game.speed == 1.0, "1 key sets x1")
	await _key(KEY_4)
	TestUtil.check(m.game.speed == 10000.0 and _exclusive(m.toolbar) and m.toolbar.speed_ultra_button.button_pressed, "4 key sets the ultra speed, x10000")
	TestUtil.check(m.game.achieved_speed == 10000.0 and not m._playback_text().contains("running"), "a speed just chosen reads as itself, not as 'running slower'")
	m.game.achieved_speed = 4000.0
	TestUtil.check(m._playback_text() == "x10000 (x4000)", "when the sim can't keep up the readout says what it achieves: '%s'" % m._playback_text())
	m.game.achieved_speed = 10000.0
	await _key(KEY_1)
	await _key(KEY_EQUAL)
	TestUtil.check(m.camera.zoom.x > 1.0, "= key zooms in")
	m.camera.zoom = Vector2.ONE
	await _key(KEY_EQUAL, true)
	TestUtil.check(m.camera.zoom.x > 1.0, "+ (shift+=) zooms in")
	await _key(KEY_MINUS)
	TestUtil.check(m.camera.zoom.x < 1.3, "- key zooms out")

	# --- Nutrient sources: place, select, edit the rate, erase, delete.
	await _clear_sources(m)
	_clear(m)
	m.camera.zoom = Vector2.ONE
	m.camera.position = m.view.global_position
	await _settle()
	m.toolbar.select_tool(Toolbar.Tool.SOURCE)
	TestUtil.check(m.tool == Toolbar.Tool.SOURCE and m.tool_options.visible and m.tool_options.source_rate_box.is_visible_in_tree(), "the source tool shows its rate box")
	TestUtil.check(m.tool_options.source_rate_box.get_line_edit().get_tooltip(Vector2.ZERO) == "Nutrients per minute", "hovering the rate box says what it is")
	m.tool_options.source_rate_box.value = 12.5
	spot = m.view.global_position + Vector2(80, 20)
	await _place_source_click(m, spot)
	TestUtil.check(m.dish.sources.size() == 1 and absf(m.dish.sources[0].rate - 12.5) < 0.01 and m.dish.sources[0].pos.distance_to(spot) < 0.5, "a click places a source with the chosen rate")
	TestUtil.check(m.tool == Toolbar.Tool.SOURCE and m.view.selected.source == m.dish.sources[0] and m.view.selected.bup == -1, "placing a source selects it and keeps the source tool")
	var placed_before := _edits(WorldEdit.Kind.PLACE_SOURCE).size()
	_click(m, _screen(m, m.view.global_position + Vector2(m.dish.radius + 100.0, 0)))
	await _settle()
	TestUtil.check(m.dish.sources.size() == 1 and _edits(WorldEdit.Kind.PLACE_SOURCE).size() == placed_before, "a click outside the dish places no source")
	# A source placed while the select tool is set to look at bups only: the mode goes back to Select all so the new source is really selected.
	m.tool_options.pick_buttons[DishView.PickMode.BUPS].button_pressed = true
	m.toolbar.select_tool(Toolbar.Tool.SOURCE)
	await _place_source_click(m, m.view.global_position + Vector2(-80, -60))
	TestUtil.check(m.dish.sources.size() == 2 and m.view.pick_mode == DishView.PickMode.ALL and m.tool_options.pick_buttons[DishView.PickMode.ALL].button_pressed and m.view.selected.source == m.dish.sources[1], "placing a source from Bups mode switches the mode back to Select all, with the source selected")
	m.toolbar.select_tool(Toolbar.Tool.PAN)
	await process_frame
	m._process(0.0)
	TestUtil.check(m.view.selected.source == m.dish.sources[1] and m.inspector.source_rate_row.is_visible_in_tree(), "using another tool keeps a selected source, as it does a bup")
	m._clear_selection()
	m.dish.remove_source(m.dish.sources[1])
	await _settle()
	m.toolbar.select_tool(Toolbar.Tool.SELECT)
	_click(m, _screen(m, spot + Vector2(3, 2)))
	await _settle()
	TestUtil.check(m.view.selected.source == m.dish.sources[0] and m.inspector.info_panel.visible and m.inspector.info_title.visible and m.inspector.info_title.text == "NUTRIENT SOURCE" and not m.inspector.info_text.get_parsed_text().contains("NUTRIENT SOURCE"), "the select tool selects a source and shows its box, titled beside the close button")
	TestUtil.check(m.inspector.source_rate_row.is_visible_in_tree() and m.inspector.delete_source_button.is_visible_in_tree(), "a selected source has a rate row and a delete button")
	TestUtil.check(is_equal_approx(m.inspector.source_rate_row.value, 12.5), "the rate row shows the source's rate (%.1f)" % m.inspector.source_rate_row.value)
	m.inspector.source_rate_row.value = 20
	await _settle()
	TestUtil.check(is_equal_approx(m.dish.sources[0].rate, 20.0), "changing the row changes the source's rate")
	m.dish.place_source(Vector2(-90, 0), 7.5)
	await _settle()
	_click(m, _screen(m, m.view.global_position + Vector2(-90, 0)))
	await _settle()
	TestUtil.check(is_equal_approx(m.dish.sources[1].rate, 7.5) and is_equal_approx(m.dish.sources[0].rate, 20.0), "selecting another source shows its rate without changing either")
	m.inspector.delete_source_button.pressed.emit()
	await _settle()
	TestUtil.check(m.dish.sources.size() == 1 and m.dish.sources[0].pos.distance_to(spot) < 0.5 and m.view.selected.source == null and not m.inspector.source_rate_row.is_visible_in_tree(), "the delete button removes the selected source")
	m.view.selected.source = m.dish.sources[0]
	await _key(KEY_DELETE)
	await _settle()
	TestUtil.check(m.dish.sources.is_empty(), "the Delete key removes the selected source")
	# The eraser takes nutrient out of the medium under its brush.
	m.toolbar.set_paused(true)
	m.toolbar.select_tool(Toolbar.Tool.ERASE)
	TestUtil.check(m.tool_options.visible and m.tool_options.brush_size_box.is_visible_in_tree(), "the eraser shows its brush size")
	TestUtil.check(m.tool_options.brush_size_box.get_line_edit().get_tooltip(Vector2.ZERO) == "Brush radius (µm)", "hovering the brush size says what it is")
	m.tool_options.brush_size_box.value = 100
	TestUtil.check(m.tool_options.brush_radius() == 100.0, "the brush radius is the box's value")
	var wiped: Vector2 = spot - m.view.global_position
	_click(m, _screen(m, spot))
	var wipes := _edits(WorldEdit.Kind.ERASE)
	TestUtil.check(wipes.size() == 1 and wipes[0].position.distance_to(wiped) < 0.01 and is_equal_approx(wipes[0].radius, 100.0) and is_equal_approx(wipes[0].amount, Dish.ERASE_STRENGTH), "a click asks the world to wipe most of the nutrient under the brush, where it was clicked, as wide as the brush")
	_click(m, _screen(m, m.view.global_position + Vector2(m.dish.radius + 100.0, 0)))
	TestUtil.check(_edits(WorldEdit.Kind.ERASE).size() == 1, "erasing outside the dish asks for nothing")
	m.tool_options.brush_size_box.value = 50
	var cam_erase: Vector2 = m.camera.position
	_drag(m, _screen(m, spot), Vector2(-150.0 * m.camera.zoom.x, 0))  # (150 µm to the left, over three brush radii)
	var swept := false
	for e in _edits(WorldEdit.Kind.ERASE):
		swept = swept or (is_equal_approx(e.radius, 50.0) and e.position.distance_to(wiped + Vector2(-100, 0)) <= 50.0)
	TestUtil.check(swept, "dragging the eraser wipes along its path, not only where it went down")
	TestUtil.check(m.camera.position.is_equal_approx(cam_erase), "...and a drag with the eraser does not pan")
	m.toolbar.set_paused(false)
	for i in Dish.MAX_SOURCES:
		fake.world_of(m.dish.handle).apply({"op": "add_source", "pos": Vector2(i % 50 * 2 - 50, i / 50 * 2 - 20), "rate": 5.0})  # (all within the small dish)
	fake.touch_world(m.dish.handle)
	await _settle()
	TestUtil.check(m.dish.sources.size() == Dish.MAX_SOURCES and not m.dish.place_source(Vector2(5, 5), 5.0), "the dish holds at most %d sources" % Dish.MAX_SOURCES)
	await _clear_sources(m)
	m.toolbar.select_tool(Toolbar.Tool.SELECT)

	# Goal mode starts running, but pausing shows the same ring.
	m.queue_free()
	await process_frame
	fake = TestUtil.use_fake_world(self)  # (a new game is a new world)
	var g: Node = TestUtil.goal_game(self, SCRATCH)
	await _settle()
	TestUtil.check(not g.game.paused and not g.pause_ring.visible, "goal mode starts running, no ring")
	TestUtil.check(_exclusive(g.toolbar) and g.toolbar.speed_1_button.button_pressed, "goal mode start: only Play is lit")
	# Escape in goal mode: the menu has no dish settings, and quitting saves.
	var quits := [0]
	g.pause_menu.quit_requested.disconnect(g._quit_to_menu)  # (so the test isn't taken back to the title screen)
	g.pause_menu.quit_requested.connect(func() -> void: quits[0] += 1)
	await _key(KEY_ESCAPE)
	TestUtil.check(g.menu_open and g.pause_menu.visible and not g.pause_menu.settings.visible, "goal mode's menu opens on Escape without dish settings")
	TestUtil.check(g.pause_menu.quit_button.text == "Save and Quit to Menu", "...and says quitting saves")
	g.pause_menu.quit_button.pressed.emit()
	TestUtil.check(quits[0] == 1, "quitting from goal mode doesn't ask first")
	await _key(KEY_ESCAPE)
	TestUtil.check(not g.menu_open, "Escape closes it")
	g.toolbar.set_paused(true)
	TestUtil.check(g.game.paused and g.pause_ring.visible, "goal mode pause shows the ring too")
	for locked_tool in [Toolbar.Tool.NUTRIENT, Toolbar.Tool.SOURCE, Toolbar.Tool.ERASE, Toolbar.Tool.PLANKTON]:
		TestUtil.check(g.toolbar.button_for(locked_tool).disabled, "goal 1 locks the nutrient tools")
	TestUtil.check(not g.toolbar.button_for(Toolbar.Tool.SELECT).disabled and not g.toolbar.button_for(Toolbar.Tool.PAN).disabled, "...but not select or pan")
	TestUtil.check(g.toolbar.source_button.tooltip_text.contains("unlocks with experiment 2"), "a locked tool says why")
	g.game.tracker.index = 1
	g._sync_unlocks()
	for locked_tool in [Toolbar.Tool.NUTRIENT, Toolbar.Tool.SOURCE, Toolbar.Tool.ERASE, Toolbar.Tool.PLANKTON]:
		TestUtil.check(not g.toolbar.button_for(locked_tool).disabled, "experiment 2 unlocks the nutrient tools")
	TestUtil.check(g.toolbar.button_for(Toolbar.Tool.PIPETTE).disabled and g.toolbar.pipette_button.tooltip_text.contains("unlocks when every experiment is complete") and not g.freezer_section.visible and not g.card_actions.visible, "...but not the pipette, the freezer or the card's freeze and trash")
	TestUtil.check(g._dish_lines() == Strings.t("hud.readout_bups", [g.dish.population()]), "the top bar's bups carry no limit while a mechanic is locked")
	g.game.tracker.index = g.game.tracker.goals.size()
	g._sync_unlocks()
	TestUtil.check(not g.toolbar.button_for(Toolbar.Tool.PIPETTE).disabled and g.freezer_section.visible and g.card_actions.visible and g.game.all_unlocked(), "completing every experiment opens the pipette, the freezer and the card's buttons")
	TestUtil.check(g._dish_lines() == Strings.t("hud.readout_bups_limit", [g.dish.population(), g.dish.bup_limit]), "...and the top bar's bups gain the dish's limit")
	g.game.tracker.index = 0
	g._sync_unlocks()
	# The rate box: the feed is always there; the bloom comes with plankton, at experiment 2, and starts at none.
	await process_frame
	TestUtil.check(g.inspector.dish_card.visible and g.feed_row.visible and g.bloom_row.visible and not g.bloom_row.slider.editable and g.bloom_row.label.tooltip_text == "Unlocks with experiment 2" and g.dish.bloom_density == 0.0, "goal 1 shows the feed control, and the bloom control faint with the reason")
	TestUtil.check(not g.vitals.get_parsed_text().contains("UP/DOWN") and not g.vitals.get_parsed_text().contains("ESC"), "the top bar has no shortcut reminders")
	g.feed_row.slider.value = 4.0
	TestUtil.check(is_equal_approx(g.dish.feed_density, 4.0), "the feed control sets the dish's feed")
	g.dish.feed_density = 0.0
	g.game.tracker.index = 1
	g.toolbar.set_paused(false)
	g.game._on_goal_completed(g.game.tracker.goals[0])
	await process_frame
	TestUtil.check(g.game.paused and g.toolbar.pause_button.button_pressed, "reaching a goal pauses the game")
	TestUtil.check(g.game.settings.upkeep_factor == Dish.GOAL_UPKEEP_FACTOR and g.dish.settings_spec().upkeep_factor == Dish.GOAL_UPKEEP_FACTOR, "experiment 2 makes staying alive cost more, in the game's settings and so in the dish's")
	g.game.settings.upkeep_factor = 1.0
	g.dish.send_settings()
	TestUtil.check(g.bloom_row.slider.editable and g.dish.bloom_density == 0.0, "experiment 2 unlocks the bloom control, at none until the player chooses")
	TestUtil.check(g.bloom_row.global_position.y < g.feed_row.global_position.y, "the bloom control is above the feed control")
	TestUtil.check(g.bloom_row.label.tooltip_text == "Plankton appearing in each mm² of the dish every day" and g.feed_row.label.tooltip_text == "Nutrient added to each mm² of the dish every hour" and g.feed_row.label.mouse_filter != Control.MOUSE_FILTER_IGNORE, "hovering a name says what the rate is")
	g.bloom_row.slider.value = 1.5
	TestUtil.check(is_equal_approx(g.dish.bloom_density, 1.5), "the control sets the dish's bloom density")
	g.dish.bloom_density = 3.5
	g.dish.feed_density = 6.0
	await process_frame
	TestUtil.check(is_equal_approx(g.bloom_row.value, 3.5) and is_equal_approx(g.feed_row.value, 6.0), "the controls follow the dish when it changes some other way")
	g.dish.bloom_density = 0.0
	g.dish.feed_density = 0.0
	TestUtil.check(g.game.tracker.goals[1].text.contains("%.2f per mm² a day" % Dish.SUGGESTED_BLOOM_DENSITY), "the goal text suggests a bloom density")
	g.toolbar.set_paused(true)
	g.toolbar.select_tool(Toolbar.Tool.PLANKTON)
	TestUtil.check(g.tool == Toolbar.Tool.PLANKTON and g.toolbar.plankton_button.tooltip_text.begins_with("Place plankton"), "the plankton tool is selected from the toolbar")
	var plankton_spot: Vector2 = g.view.global_position + Vector2(300, 100)
	for k in 5:
		_click(g, _screen(g, plankton_spot + Vector2(k * 30, 0)))
	await _settle()
	TestUtil.check(g.dish.plankton.size() == 5, "each click places a plankton, as many as the player likes (%d)" % g.dish.plankton.size())
	await _clear_plankton(g)
	g.toolbar.select_tool(Toolbar.Tool.SOURCE)
	g.game.tracker.index = 0
	g._sync_unlocks()
	TestUtil.check(g.tool == Toolbar.Tool.SELECT, "locking the selected tool falls back to select")
	# The layers panel: six toggles, all lit at first; hiding a layer stops it being drawn and pointed at.
	var layers: LayersPanel = g.layers_panel
	TestUtil.check(layers.row.get_child_count() == 6 and layers.medium_button.button_pressed and layers.husks_button.button_pressed and layers.steering_button.button_pressed, "the layers panel has six toggles, all lit at first")
	TestUtil.check(layers.bups_button.tooltip_text == "Bups (V)" and layers.medium_button.tooltip_text == "Nutrient haze (Z)" and layers.husks_button.tooltip_text == "Husks (M)", "each layer's tip names it and its key")
	g.camera.zoom = Vector2.ONE  # (picking a plankton depends on how big it is on the screen)
	g.view.clear_selection()
	g.dish.place_plankton(Vector2(100, 100))
	await _settle()
	g.view.plankton_draw_radius()
	await _select_at(g, g.view.global_position + Vector2(100, 100))
	TestUtil.check(g.view.selected.plankton != null, "a plankton can be selected while its layer shows")
	layers.plankton_button.button_pressed = false
	TestUtil.check(not g.view.layer_shown(DishView.Layer.PLANKTON) and g.view.selected.plankton != null, "hiding the plankton layer keeps a selected plankton selected")
	await _select_at(g, g.view.global_position + Vector2(100, 100))
	TestUtil.check(g.view.selected.plankton == null, "but a hidden layer cannot be picked: a click where one is lets go of the selection")
	var kept: int = g.dish.bup_ids()[0]
	g.view.selected.bup = kept
	layers.bups_button.button_pressed = false
	TestUtil.check(not g.view.drawing.bups_mesh.visible and not g.view.looks_at_bups(), "hiding the bups hides their picture and they can no longer be pointed at")
	TestUtil.check(g.view.selected.bup == kept and g.view.layer_shown(DishView.Layer.STEERING), "but the selected bup stays selected, so its steering map can still be looked at with them hidden")
	layers.bups_button.button_pressed = true
	layers.plankton_button.button_pressed = true
	TestUtil.check(g.view.drawing.bups_mesh.visible and g.view.looks_at_plankton(), "showing them again restores both")
	g.dish.plankton.clear()
	g.queue_free()
	Session.mode = Session.Mode.GOALS

	TestUtil.finish(self, "TOOLBAR TESTS OK")



## True when exactly one of Pause / x1 / x100 / x1,000 / x10,000 is selected.
func _exclusive(toolbar: Toolbar) -> bool:
	var lit := 0
	for b in [toolbar.pause_button, toolbar.speed_1_button, toolbar.speed_100_button, toolbar.speed_1000_button, toolbar.speed_ultra_button]:
		if b.button_pressed:
			lit += 1
	return lit == 1


## Whether a bup is in the middle of the stage (what the tray leaves clear), which is where Follow keeps it.
func _in_stage_middle(m: Node, id: int) -> bool:
	var on_screen: Vector2 = (m.view.bup_world_pos(id) - m.camera.position) * m.camera.zoom.x + m.get_viewport().get_visible_rect().size * 0.5
	return on_screen.distance_to(m.stage.get_global_rect().get_center()) < 1.0
