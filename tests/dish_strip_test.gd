extends SceneTree
## Run: godot --headless --path . -s tests/dish_strip_test.gd
## The strip and the tray's sections at Game.MAX_DISHES (999) dishes, over FakeWorld.
##
## Expected values:
##  - The strip is hidden with one dish and has k entries for k dishes; its count reads "..k". Every tab has one width, at least what "999"
##    and "888" need, already with three one-digit dishes.
##  - At 999 dishes it makes at most 40 tabs at every scroll position [derived: a strip of at most 1,199 px of tabs about 64 px apart
##    is 19 in view, plus one cut at each end and OVERSCAN (4) each side: 19 + 1 + 8 = 28 here, 40 the bound]; each tab made shows the
##    dish its place stands for.
##  - Bringing dish 700 into view scrolls its tab into view, lit, and no other made tab is lit; a click on a made tab brings its dish in.
##  - The strip's main-thread cost a frame (`refresh`) at 999 dishes is at most GROWTH_BOUND x its cost at 20, both measured in the same
##    run, so the bound holds on any machine.
##  - The all-dishes section reads the snapshot's totals: its update at 999 dishes costs at most GROWTH_BOUND x its cost at 20 dishes.
##  - The top bar's fit (Main._fit_top_bar, every frame) at 999 dishes costs at most 50 us [placeholder: it reads a few sizes and lays nothing
##    out again while nothing changed].
##  - The freezer at 1,000 frozen entries makes at most its rows in view and OVERSCAN (3) each side [derived from its row height], at the
##    top and in the middle of its list.

const GROWTH_BOUND := 1.5  ## [placeholder] the most the strip's refresh and the all-dishes update may cost at 999 dishes against 20
const MOST_TABS := 40
const FIT_BOUND_US := 50.0  ## [placeholder] the top bar's fit runs every frame: a few size reads and nothing laid out again when nothing changed


func _initialize() -> void:
	_run()


## The width a tab like `tab` needs for the caption `text`.
func _caption_width(tab: Button, text: String) -> float:
	var probe := tab.duplicate() as Button
	probe.custom_minimum_size = Vector2.ZERO
	probe.text = text
	tab.get_parent().add_child(probe)
	var width := probe.get_combined_minimum_size().x
	probe.free()
	return width


## The cost of one call, in us: the least of three runs of `n` calls (what the machine's other work adds is noise, not the call's cost).
func _time(call: Callable, n: int) -> float:
	var best := INF
	for run in 3:
		var t := Time.get_ticks_usec()
		for i in n:
			call.call()
		best = minf(best, float(Time.get_ticks_usec() - t) / n)
	return best


func _run() -> void:
	SimConstants.apply()
	TestUtil.use_fake_world(self)
	var chosen := TestUtil.small_start()
	chosen.bups = 10
	var m: Node = TestUtil.game_screen(self, chosen)
	await process_frame
	var strip: DishStrip = m.dish_strip
	TestUtil.check(not strip.visible and strip.count() == 1, "one dish: no strip")
	m.game.add_dish(chosen)
	m.game.add_dish(chosen)
	await process_frame
	TestUtil.check(strip.visible and strip.count() == 3 and strip.count_label.text == "..3" and not strip.count_label.visible, "three dishes: three entries, and no count while every tab is in view (%s)" % strip.count_label.text)
	var three_digits: float = strip._tab_width
	TestUtil.check(strip._tabs.all(func(t: Button) -> bool: return t.size.x == three_digits) and three_digits >= _caption_width(strip._tabs[0], "999") and three_digits >= _caption_width(strip._tabs[0], "888"), "with one-digit numbers every tab already has room for three digits (%.0f)" % three_digits)
	while m.game.dishes.size() < 20:
		m.game.add_dish(chosen)
	for i in 3:
		await process_frame
	var strip_20_us := _time(func() -> void: strip.refresh(1.0 / 60.0), 4000)
	m.all_details.open = true
	var all_20_us := _time(func() -> void: m._update_all_details(), 2000)
	m.all_details.open = false
	while m.game.dishes.size() < m.game.MAX_DISHES:
		m.game.add_dish(chosen)
	for i in 3:
		await process_frame
	TestUtil.check(strip.count() == 999 and strip.count_label.text == "..999", "999 entries, counted as '..999' (%s)" % strip.count_label.text)
	for i in 3:
		await process_frame
	var bar_end := strip.scroll.get_h_scroll_bar()
	TestUtil.check(strip.scroll.scroll_horizontal >= bar_end.max_value - bar_end.page - 0.5 and not strip.count_label.visible, "999 dishes just made: the strip is scrolled to the newest tab, and shows no count as there is nothing past it (%d)" % strip.scroll.scroll_horizontal)
	strip.scroll.scroll_horizontal = 0
	await process_frame
	TestUtil.check(strip.count_label.visible, "scrolled to the start, where the tabs do not all show, the more-marker is shown")
	var widths := {}
	for tab: Button in strip._tabs:
		widths[tab.size.x] = true
	TestUtil.check(widths.size() == 1, "every tab is one width (%s)" % [widths.keys()])
	var most := 0
	var wrong := 0
	var bar := strip.scroll.get_h_scroll_bar()
	for share in [0.0, 0.25, 0.5, 0.75, 1.0]:
		strip.scroll.scroll_horizontal = int(share * (bar.max_value - bar.page))
		await process_frame
		most = maxi(most, strip.tabs_made())
		for k in strip.tabs_made():
			var tab: Button = strip._tabs[k]
			if tab.text != Strings.t("dishes.caption", [m.game.labels[m.game.dishes[strip._first + k]]]):
				wrong += 1
	for i in 30:
		strip._step(7)
		most = maxi(most, strip.tabs_made())
	TestUtil.check(most <= MOST_TABS and most > 0, "at most %d tabs are made at any scroll position (%d)" % [MOST_TABS, most])
	TestUtil.check(wrong == 0, "each tab made shows the dish its place stands for (%d wrong)" % wrong)
	strip.next_button.button_down.emit()  # (held at the right end, where the arrow is disabled under the pointer: no button_up comes)
	await process_frame
	await process_frame
	TestUtil.check(strip.next_button.disabled and strip._held == 0, "an arrow that is disabled while it is held is let go")
	var far: Dish = m.game.dishes[700]
	m.set_main_dish(far)
	await process_frame
	await process_frame
	var lit := strip._tabs.filter(func(t: Button) -> bool: return t.button_pressed)
	TestUtil.check(lit.size() == 1 and int(lit[0].get_meta(&"entry")) == 700, "dish 700 in view: its tab is scrolled into view and lit, and no other")
	var other_tab: Button = strip._tabs[0] if int(strip._tabs[0].get_meta(&"entry")) != 700 else strip._tabs[1]
	var other_dish: Dish = m.game.dishes[int(other_tab.get_meta(&"entry"))]
	other_tab.pressed.emit()
	await process_frame
	TestUtil.check(m.dish == other_dish, "a click on a made tab brings its dish into view")
	var strip_us := _time(func() -> void: strip.refresh(1.0 / 60.0), 4000)
	TestUtil.check(strip_us <= GROWTH_BOUND * strip_20_us, "the strip's refresh at 999 dishes costs %.2f us a frame, %.2f at 20 (bound %.1f x)" % [strip_us, strip_20_us, GROWTH_BOUND])
	m.all_details.open = true
	var all_us := _time(func() -> void: m._update_all_details(), 2000)
	TestUtil.check(all_us <= GROWTH_BOUND * all_20_us, "the all-dishes section's update at 999 dishes costs %.1f us, %.1f at 20 (bound %.1f x)" % [all_us, all_20_us, GROWTH_BOUND])
	var fit_us := _time(func() -> void: m._fit_top_bar(), 2000)
	TestUtil.check(fit_us <= FIT_BOUND_US, "the top bar's fit, every frame, costs %.1f us at 999 dishes (bound %.0f)" % [fit_us, FIT_BOUND_US])
	print("DISH STRIP figures: strip refresh %.2f us (%.2f at 20), all-dishes update %.1f us (%.1f at 20), top bar fit %.1f us, tabs made at most %d" % [strip_us, strip_20_us, all_us, all_20_us, fit_us, most])

	var shelf: FreezerShelf = m.freezer_shelf
	m.freezer_section.open = true
	for i in 1000:
		var frozen := FrozenDish.new()
		frozen.number = 2000 + i
		frozen.label = i % 999 + 1
		frozen.time = 60.0 * i
		frozen.bups = i
		m.game.frozen.append(frozen)
	shelf.refresh()
	await process_frame
	await process_frame
	var in_view := ceili(FreezerShelf.SCROLL_MAX_HEIGHT / shelf._row_height) + 1
	var bound := in_view + 2 * FreezerShelf.OVERSCAN
	TestUtil.check(shelf.rows_made() <= bound and shelf.row_for(m.game.frozen[0]) != null, "the freezer makes at most its rows in view and %d either side at the top (%d of %d, bound %d)" % [FreezerShelf.OVERSCAN, shelf.rows_made(), m.game.frozen.size(), bound])
	shelf.scroll.scroll_vertical = int(500.0 * (shelf._row_height + float(shelf.list.get_theme_constant("separation"))))
	await process_frame
	await process_frame
	var middle := shelf.row_for(m.game.frozen[500])
	TestUtil.check(shelf.rows_made() <= bound and middle != null and (middle.get_node("Row/Caption") as Label).text == Strings.t("hud.frozen_row", [501, "500"]), "...and in the middle, where the rows show the entries there (%d made)" % shelf.rows_made())
	m.queue_free()
	await process_frame
	TestUtil.finish(self, "DISH STRIP TESTS OK")
