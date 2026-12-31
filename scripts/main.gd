extends Node2D

const BANNER_SECONDS := 7.0
const BANNER_BRIEF_SECONDS := 1.5  ## how long a short banner stays up
const PULSE_SECONDS := 0.5  ## a fade each way of the button the game waits for (`_pulse`), and the banner's fade back in when it blinks
const PULSE_LOW := 0.35  ## the opacity they fade to or from
const PIPETTE_STILL_ALPHA := 0.5  ## the pipette button's opacity under reduced motion (lit, not pulsing)
const TUTORIAL_ZOOM := 6.0  ## how close the tutorial brings the camera to a bup it asks the player to click
const TUTORIAL_BUP_PIXELS := 18.0  ## the lit square round that bup is this far out on each side
const LONGEST_CLOCK_HOURS := 999999  ## the top bar keeps room for the clock up to this many hours: about 114 years of simulated time, 100 hours of play at x10,000

@onready var camera: Camera2D = $Camera
@onready var vitals: RichTextLabel = %Readout  ## the top bar: how many bups, the time and the playback speed
@onready var placed_row: StatRow = %PlacedRow  ## the dish card's details: how many nutrient doses you placed
@onready var dish_details: TraySection = %DishDetails  ## the dish in the main view: what was placed, and the colony's averages (the details key opens and closes it)
@onready var colony: TraitRows = %Colony  ## the details: the placed row, then the colony's average traits, one row each (made as they are first shown)
@onready var goal_card: PanelContainer = %GoalCard  ## top of the side column: what the current experiment asks, and how far along it is
@onready var goal_kicker: Label = %GoalKicker
@onready var goal_title: Label = %GoalTitle
@onready var goal_text: RichTextLabel = %GoalText
@onready var goal_bar: ProgressBar = %GoalBar
@onready var goal_status: Label = %GoalStatus
@onready var banner: Label = %Banner
@onready var graph: Control = %Graph
@onready var graph_section: TraySection = %GraphSection  ## the graph's section of the tray (Y opens and closes it)
@onready var all_details: TraySection = %AllDetails  ## the figures of every dish together
@onready var all_rows: TraitRows = %AllRows
@onready var freezer_section: TraySection = %FreezerSection  ## the frozen dishes (hidden while there are none)
@onready var freezer_shelf: FreezerShelf = %FreezerShelf  ## the freezer's content: the frozen dishes and the button that freezes the one in view
@onready var old_dish_dialog: AcceptDialog = $MenuLayer/OldDishDialog
@onready var trash_dialog: ConfirmationDialog = $MenuLayer/TrashDishDialog  ## asks before a dish is trashed from its card or the freezer
@onready var card_actions: DishActions = %CardActions  ## freeze or trash, on the dish card
@onready var graph_controls: GraphControls = %GraphControls  ## the graph's switches and trait drop-down
@onready var playback_panel: Control = %Playback  ## the pause and speed buttons in the top bar
@onready var views: Control = %Views  ## the graph and layer toggles in the top bar
@onready var top_bar_row: HBoxContainer = %TopBar.get_node("Rows/Bar")  ## the top bar's first row: readout, dish tabs, toggles, playback, menu
@onready var speed_readout: RichTextLabel = %SpeedReadout  ## the playback speed, in the second row (instead of the readout's end) while there is one
@onready var top_bar_more_row: HBoxContainer = %MoreRow  ## its second row, there while the toggles do not fit in the first (the playback and the dish tabs join them in it)
@onready var menu_button: Button = %MenuButton
@onready var side: ScrollContainer = %Side  ## the side column: the goal, what is picked or the dish, the watch list (it scrolls when the window is too short for all of it)
@onready var stage: Control = %Stage  ## the free middle of the screen, between the rail, the side column, the top bar and the bottom bar: the dish is framed in it
@onready var timing_overlay: TimingOverlay = %TimingOverlay  ## the debug overlay of the picture rate (F3, `DebugHotkey`): in the stage's bottom left corner, off at start
@onready var toolbar: Toolbar = %Toolbar
@onready var tool_options: ToolOptions = %ToolOptions
@onready var feed_row: SettingRow = %FeedRow
@onready var bloom_row: SettingRow = %BloomRow  ## how often plankton appear
@onready var watch_section: TraySection = %WatchSection  ## the tray's "Watching" section: a plain tray section like the rest, holding the list
@onready var watch_list: WatchList = %WatchList
@onready var tutorial: Tutorial = $TutorialLayer/Tutorial  ## the guided tour, when it is wanted (see Session.tutorial_wanted)
@onready var layers_panel: LayersPanel = %LayersPanel  ## what the dish shows: each kind of thing can be hidden
@onready var dish_strip: DishStrip = %DishStrip  ## a thumbnail of every dish when there are several
@onready var hud_layer: CanvasLayer = $HUD
@onready var pause_menu: PauseMenu = $MenuLayer/PauseMenu
@onready var end_dialog: ConfirmationDialog = $MenuLayer/EndDialog
@onready var memory_notice: AcceptDialog = $MenuLayer/MemoryNoticeDialog  ## says what the computer's memory means for this game (`MemoryMode.start_notices`)
@onready var save_failed_dialog: AcceptDialog = $MenuLayer/SaveFailedDialog  ## a save could not be written; try again, leave without saving, or stay
@onready var world_stopped_dialog: AcceptDialog = $MenuLayer/WorldStoppedDialog  ## the simulation has stopped; its last save is kept
@onready var pause_ring: Panel = %PauseRing

var save_path := SaveGame.PATH  ## where the game is saved and loaded from (a test sets a scratch file before the screen is in the tree)
var leave_request: Callable  ## the one leave route for the menu and the window; a screen test can replace it before `_ready`
var _leave_then: Callable  ## the action waiting for a save answer while `save_failed_dialog` is open
var _save_failed_open := false  ## the failed-save dialog owns the leave request until one of its three buttons answers
var _save_stay_button: Button  ## Stay, the cancel button of `save_failed_dialog`
## The game being played: its dishes, their numbers, its clock and limits (free mode differs from goal mode in having no goals and no saving, and goal mode
## has the mechanics of several dishes locked until `Game.all_unlocked`). This screen shows it, and hands it what the player does.
var game: Game = null
var dish: Dish = null  ## the dish in the main view, one of the game's (`set_main_dish`; `Game.in_view` is told)
var view: DishView = null  ## and its view: the only one shown, the others are parked (DishView.park: see the strip). Every view sits at the screen's origin, so what is drawn is in the main dish's own coordinates
var _views := {}  ## Dish -> its DishView, for every running dish
var _view_before_extinct: Dish = null  ## the dish that was in the main view when the first dish in `Game.extinct` was brought into view: the view goes back to it afterwards
var _pipette_pulse: Tween
var _unfreeze_pulse: Tween
var stage_input := StageInput.new()  ## the camera and the pointer on the stage
var tool: Toolbar.Tool:  ## the selected tool (kept in step with the toolbar's selection: see _on_tool_selected)
	get:
		return stage_input.tool
var _entry_to_trash: FrozenDish = null  ## the frozen dish the trash question is about (null: it is about `_to_trash`)
var _to_trash: Dish  ## the dish the trash question (from its card or the freezer) is about
var _banner_flash: Tween
var _vitals_full_width := 0.0  ## the width the top bar's readout keeps in one row: its longest possible text with the playback speed at its end (see _measure_readouts)
var _vitals_short_width := 0.0  ## and with the speed in the second row
var _speed_width := 0.0  ## the width the speed readout keeps in the second row: its longest possible text
var _readout_height := 0.0  ## a line of the readouts
var _readouts_measured_for := []  ## what those widths were measured for: [the readout's font size, free mode, the digits of the bup limit]
var _limit_digits_for := []  ## [running dishes, the main dish's bup limit] when `_limit_digits` was worked out
var _limit_digits := 0  ## the most digits any running dish's bup limit has
var menu_open: bool:  ## the Escape menu is up: the game is frozen behind it and takes no input
	get:
		return pause_menu.visible
var readout := Readout.new()  ## how the readouts are rewritten (see Readout)
var inspector := Inspector.new()  ## the panels about what is picked, and the hover card
var lineage := LineageView.new()  ## the views opened on bups (info, lineage) and the lineage list
var _tutorial_bup := -1  ## the bup the tour asked the player to pick, once it has set the view up for that (-1: it has not)
var _tutorial_look_pending := false  ## the camera waits for the world to say where the tour's bup is
var _tutorial_watched_before: Array[int] = []  ## who was on the watch list when the tour began, so it takes off only whom it put there
var _banner_left := 0.0

# Left/middle-button press tracking, to tell a click from a drag.


func _ready() -> void:
	if not leave_request.is_valid():
		leave_request = _leave
	UserSettings.ensure_applied()
	var free_mode := Session.mode == Session.Mode.FREE
	get_tree().auto_accept_quit = free_mode
	game = Game.new(free_mode, Session.free_start if free_mode else StartConditions.new(), save_path)
	game.dish_added.connect(_on_dish_added)
	game.dish_leaving.connect(_on_dish_leaving)
	game.notice.connect(_on_notice)
	game.play_changed.connect(_on_play_changed)
	game.pipette_wait.connect(_on_pipette_wait)
	game.pipette_answered.connect(_on_pipette_answered)
	game.place_taken.connect(set_main_dish)
	game.died_out.connect(_on_died_out)
	game.retiring.connect(_on_retiring)
	game.ended.connect(_on_ended)
	game.begun_again.connect(_on_begun_again)
	game.goal_completed.connect(func(_goal: Goal) -> void: _sync_unlocks())
	game.left_empty_changed.connect(_on_left_empty_changed)
	game.freezer_changed.connect(_sync_unlocks)
	game.world_stopped.connect(_on_world_stopped)
	stage_input.host = self
	stage_input.blocked = func() -> bool: return menu_open or game.holds.stills_world() or get_node("/root/DialogStyle").is_open()
	stage_input.camera = camera
	stage_input.stage = stage
	stage_input.tool_options = tool_options
	stage_input.banner = banner
	stage_input.clicked.connect(_click)
	lineage.game = game
	readout.is_live = func() -> bool: return not game.paused and game.speed >= Readout.LIVE_TEXT_FROM_SPEED
	inspector.game = game
	inspector.bind(self, lineage, readout)
	inspector.follow_pressed.connect(stage_input.toggle_follow)
	inspector.close_pressed.connect(_clear_selection)
	inspector.info_genome.entry_requested.connect(_open_encyclopedia)
	lineage.info_opened.connect(stage_input.stop_following)
	dish_strip.dish_chosen.connect(set_main_dish)
	_apply_tray_order()
	UserSettings.listen_tray(_apply_tray_order)
	toolbar.tool_selected.connect(_on_tool_selected)
	toolbar.zoom_in_requested.connect(stage_input.zoom_by.bind(StageInput.ZOOM_BUTTON_STEP))
	toolbar.zoom_out_requested.connect(stage_input.zoom_by.bind(1.0 / StageInput.ZOOM_BUTTON_STEP))
	tool_options.pick_mode_selected.connect(_on_pick_mode_selected)
	tool_options.pipette_timer_changed.connect(game.set_pipette_timer)
	toolbar.speed_selected.connect(game.play_at)
	toolbar.pause_selected.connect(game.set_paused.bind(true))
	toolbar.resume_refused.connect(_on_resume_refused)
	end_dialog.confirmed.connect(game.start_again)
	end_dialog.get_cancel_button().pressed.connect(_quit_to_menu)  # (only the button leaves: the window's cross and Escape do not, so the choice is always a deliberate one)
	end_dialog.visibility_changed.connect(func() -> void:
		if game.holds.has(&"end") and not game.stopped and not end_dialog.visible:
			(func() -> void:  # (the button hides the dialog before `confirmed` answers it: look again once the answer has been given)
				if game.holds.has(&"end") and not game.stopped and not end_dialog.visible:
					end_dialog.popup_centered()).call_deferred())
	world_stopped_dialog.confirmed.connect(func() -> void: get_tree().quit())
	world_stopped_dialog.visibility_changed.connect(func() -> void:
		if game.stopped and not world_stopped_dialog.visible:
			(func() -> void:
				if game.stopped and not world_stopped_dialog.visible:
					world_stopped_dialog.popup_centered()).call_deferred())
	pause_menu.resume_requested.connect(_close_menu)
	pause_menu.quit_requested.connect(_quit_to_menu)
	pause_menu.tour_requested.connect(_replay_tour)
	pause_menu.dish_radius_chosen.connect(_resize_dish)
	pause_menu.bup_limit_chosen.connect(func(limit: int) -> void: dish.change_limit(limit))
	graph.game = game
	freezer_shelf.game = game
	banner.text = ""
	feed_row.configure(0.0, StartConditions.MAX_FEED_DENSITY, 0.1, 0.0, Strings.t("hud.rate_unit_feed"))
	feed_row.value_changed.connect(func(v: float) -> void: dish.feed_density = v)
	bloom_row.configure(0.0, StartConditions.MAX_BLOOM_DENSITY, Dish.BLOOM_DENSITY_STEP, 0.0, Strings.t("hud.rate_unit_bloom"))
	bloom_row.disabled_reason = Strings.t("hud.rate_bloom_locked")
	bloom_row.value_changed.connect(func(v: float) -> void: dish.bloom_density = v)
	watch_list.game = game
	layers_panel.layer_toggled.connect(func(layer: DishView.Layer, shown: bool) -> void:  # (what is shown is one choice for every dish)
		for each: DishView in _views.values():
			each.show_layer(layer, shown))
	watch_list.bup_chosen.connect(_open_watched)
	stage.resized.connect(stage_input.on_stage_resized)
	get_viewport().size_changed.connect(_adapt_layout)
	graph_controls.setup(graph)
	all_rows.set_lead("dishes", Strings.t("hud.all_dishes"))
	all_rows.set_lead("bups", Strings.t("hud.all_bups"))
	_setup_old_dish_dialog()
	freezer_shelf.freeze_requested.connect(func() -> void: freeze_dish(dish))
	freezer_shelf.trash_requested.connect(_ask_to_trash)
	card_actions.freeze_requested.connect(func() -> void: freeze_dish(dish))
	card_actions.trash_requested.connect(_ask_to_trash)
	trash_dialog.confirmed.connect(func() -> void:
		if _entry_to_trash != null:
			game.trash_frozen(_entry_to_trash)
		elif _to_trash != null:
			game.trash(_to_trash)
		_entry_to_trash = null)
	trash_dialog.canceled.connect(func() -> void: _entry_to_trash = null)
	freezer_shelf.trash_entry_requested.connect(_ask_to_trash_frozen)
	freezer_shelf.thaw_requested.connect(game.thaw)
	menu_button.pressed.connect(_open_menu)
	menu_button.tooltip_text = Strings.t("hud.menu_tip")
	goal_card.visible = not game.free_mode  # (free mode has no goals; how its dish began is on the Escape menu)
	game.begin(Session.load_requested)
	Session.load_requested = false
	stage_input.fit_camera()
	_on_tool_selected(toolbar.current_tool())  # the toolbar decides the starting tool
	_on_pick_mode_selected(tool_options.pick_mode())  # and its tray the starting mode
	_adapt_layout()
	_sync_unlocks()
	_setup_save_failed_dialog()
	layers_panel.sync_from(view)
	tool_options.set_husks_available(dish.has_husks())
	stage_input.refit_when_laid_out.call_deferred()
	tutorial.closed.connect(_on_tutorial_closed)
	if Session.tutorial_wanted:
		Session.tutorial_wanted = false
		_start_tutorial.call_deferred()  # (once the screen has been laid out, so the tour can point at it)
	else:
		_show_memory_notices.call_deferred()


## Tells what low-memory mode is, once per notice text (a new game on the same computer does not repeat it). The notices are one dialog the
## player closes; they wait for the tutorial when it runs.
func _show_memory_notices() -> void:
	var notices := MemoryMode.start_notices()
	var text := "\n\n".join(notices)
	if text.is_empty() or text == MemoryMode.last_notice:
		return
	MemoryMode.last_notice = text
	memory_notice.dialog_text = text
	memory_notice.popup_centered()


## A dish runs in the game: it gets its view, parked unless it is the one the game begins with, showing the layers the main view shows (what is shown is
## one choice for every dish), and its tab in the strip. A new dish flashes when it is first seen.
func _on_dish_added(d: Dish, struck: bool) -> void:
	var made := DishView.new(d)
	if struck:
		made.flash = 1.0
	made.visible = view == null and d == game.in_view  # (what a parked dish draws is made when it is first shown)
	add_child(made)
	_views[d] = made
	if view != null:
		for layer: int in DishView.Layer.values():
			made.show_layer(layer, view.layer_shown(layer))
	made.selection_changed.connect(func() -> void:
		if made == view:
			lineage.on_selection_changed())
	if made.visible:
		_look_at(d)
	else:
		made.park()
	dish_strip.add(d, game.label(d))
	dish_strip.light(dish)
	dish_strip.reveal_newest()


## A dish is about to go from the game: the main view goes to its neighbour if it was the one in it, the strip and the lists forget it, and its view is freed.
func _on_dish_leaving(d: Dish) -> void:
	if d == dish:
		set_main_dish(game.neighbour(d))
	dish_strip.remove(d)
	dish_strip.light(dish)
	view_of(d).queue_free()
	_views.erase(d)
	if d == _view_before_extinct or game.extinct.all(func(other: Dish) -> bool: return other == d):  # (`d` is still in `extinct` here: no other dead dish waits)
		_view_before_extinct = null
	lineage.forget_elsewhere()


## The dish in the main view is `d`: the panels, the pointer and the graph take it and its view.
func _look_at(d: Dish) -> void:
	dish = d
	view = view_of(d)
	game.in_view = d
	stage_input.dish_view = view
	lineage.view = view
	inspector.view = view
	graph.dish = d


## The view of a running dish.
func view_of(d: Dish) -> DishView:
	return _views.get(d)


## The screen goes, and the game with it (every view has left the tree by now, and its dish the world).
func _exit_tree() -> void:
	if is_inside_tree():
		get_tree().auto_accept_quit = true
	if game != null:
		game.leave()
	UserSettings.unlisten_tray(_apply_tray_order)
	Encyclopedia.set_fact("husks", false)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## Puts the tray's sections in the order the player chose (Options' reset puts them back as the scene has them).
func _apply_tray_order() -> void:
	TraySection.apply_order(graph_section.get_parent())


## What is locked or hidden follows the experiments done: the tools, and the freezer's section and the dish card's freeze and trash buttons.
func _sync_unlocks() -> void:
	var locked := not game.tools_unlocked()
	for locked_tool in [Toolbar.Tool.NUTRIENT, Toolbar.Tool.SOURCE, Toolbar.Tool.ERASE, Toolbar.Tool.PLANKTON]:
		toolbar.set_tool_locked(locked_tool, locked, Strings.t("toolbar.locked_reason"))
	toolbar.set_tool_locked(Toolbar.Tool.PIPETTE, not game.all_unlocked(), Strings.t("toolbar.pipette_locked_reason"))
	freezer_section.available = game.all_unlocked() or not game.frozen.is_empty()
	card_actions.visible = game.all_unlocked()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if game == null or game.free_mode or game.stopped or _save_failed_open:
			return
		leave_request.call(func() -> void: get_tree().quit())


func _process(delta: float) -> void:
	var began := Time.get_ticks_usec()
	if not tutorial.active:
		stage_input.pan_with_keys(delta)
	game.frame(delta, menu_open)
	view.take_picture()  # (before the camera follows a bup: it follows the place this frame draws)
	_show_memory_warning()
	_banner_left = maxf(0.0, _banner_left - delta)
	if _banner_left == 0.0:
		if game.left_empty != null:
			_show_left_empty()
		else:
			banner.text = ""
	stage_input.update_pointer()
	_tutorial_look()
	_update_info_panel()
	inspector.place_hover_card()
	stage_input.follow_selected()
	view.refresh_drawing()
	graph.refresh()
	_show_graph_choices()
	watch_list.refresh()
	view.want_thumbnails = dish_strip.visible
	dish_strip.refresh(delta)
	_update_hud()
	_sync_bloom_panel()
	FrameRecord.note_main(began, _frame_flags())


## What the frame record notes of this frame besides its times: where the pointer is and what the screen shows of what is picked.
func _frame_flags() -> int:
	var mouse := stage.get_viewport().get_mouse_position()
	var flags := 0
	if stage.get_global_rect().has_point(mouse):
		flags |= FrameRecord.POINTER_STAGE
		if view.contains(get_global_mouse_position()):
			flags |= FrameRecord.POINTER_DISH
	if inspector.hover_card.visible:
		flags |= FrameRecord.HOVER_CARD
	if not view.selected.is_empty():
		flags |= FrameRecord.SELECTION
	return flags


## The panels about what is picked, brought up to date.
func _update_info_panel() -> void:
	inspector.update(stage_input.following_id >= 0, stage_input.hover_point if stage_input.hovering_point else null)


## An entry of the watch list was clicked: that bup (living or not), in whichever dish it is in, in the inspect panel.
func _open_watched(watched_in: Dish, id: int) -> void:
	set_main_dish(watched_in)  # (the bup may be in another dish: the view goes there)
	if not dish.has_record(id) and dish.lineage_has(dish.lineage_ticket()):
		return  # (its record is gone; one the family tree has not reached yet, as a thawed dish's, is selected and shown once it comes)
	view.selected.source = null  # (what was selected is no longer shown: Delete must not remove it)
	view.selected.plankton = null
	view.selected.husk = DishPick.NO_HUSK
	view.selected.bup = id
	stage_input.stop_following()


## The select tool now looks at something else: what it can pick changes, what is selected (and followed) does not.
func _on_pick_mode_selected(mode: DishView.PickMode) -> void:
	view.pick_mode = mode


func _on_tool_selected(new_tool: Toolbar.Tool) -> void:
	stage_input.tool = new_tool
	tool_options.show_for(tool)
	match tool:
		Toolbar.Tool.PAN:
			Input.set_default_cursor_shape(Input.CURSOR_DRAG)
		Toolbar.Tool.NUTRIENT, Toolbar.Tool.SOURCE, Toolbar.Tool.ERASE, Toolbar.Tool.PLANKTON, Toolbar.Tool.PIPETTE:
			Input.set_default_cursor_shape(Input.CURSOR_CROSS)
		_:
			Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## What only this screen knows, for the log.
func debug_state() -> Dictionary:
	return game.debug_state().merged({
		"menu_open": menu_open,
		"tutorial_step": tutorial.index if tutorial.active else -1,
		"tool": Toolbar.Tool.keys()[tool],
		"zoom": camera.zoom.x,
		"following": stage_input.following_id,
		"views_open": lineage.depth(),
		"camera_position": [camera.position.x, camera.position.y],
		"stage_size": [stage.size.x, stage.size.y],
		"ui_scale": UserSettings.ui_scale,
		"graph": {
			"scope_all": graph.all_dishes,
			"combined": graph.combined(),
			"span": HistoryGraph.Span.keys()[graph.shown_span()],
			"span_chosen": graph.chosen,
			"trait": HistoryGraph.TRAITS[graph.trait_index],
			"shown_time_s": graph._now(),
		},
		"tray_open": {"dish": inspector.dish_card.open, "graph": graph_section.open, "dish_details": dish_details.open, "all_details": all_details.open},
		"dish_strip": {"visible": dish_strip.visible, "tabs_made": dish_strip.tabs_made()},
	})


## Only input the GUI didn't consume arrives here, so clicks on the toolbar never reach the dish.
func _unhandled_input(event: InputEvent) -> void:
	if game.old_dish != null:
		return  # (a question about the old dish is up: nothing else is done until it is answered)
	if game.holds.stills_world():
		return  # (the simulation has not answered yet: a frame or a few)
	if menu_open:  # only Escape reaches the game while the menu is up, and it closes the menu
		if UiInput.is_escape_press(event) and not pause_menu.close_panel():
			_close_menu()
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			_on_key(event)
	else:
		stage_input.handle(event)


## A band of the genome map was clicked: the game holds and the encyclopedia opens on the entry of its gene.
func _open_encyclopedia(entry: String) -> void:
	_open_menu()
	pause_menu.show_encyclopedia(entry)


func _on_key(event: InputEventKey) -> void:
	if event.keycode == KEY_ESCAPE:
		_escape()
	elif event.keycode == KEY_F1:
		_open_menu()
		pause_menu.show_controls()
	elif event.keycode in [KEY_DELETE, KEY_BACKSPACE]:
		if game.tools_unlocked():
			inspector.delete_selected_source()
	elif KeyBindings.matches("details", event):
		_toggle_colony()
	elif KeyBindings.matches("graph_trait", event):
		graph.cycle_trait()
	elif KeyBindings.matches("graph_span", event):
		graph.cycle_span()
	elif KeyBindings.matches("graph_show", event):
		graph_section.open = not graph_section.open
	elif KeyBindings.matches("frame", event):
		stage_input.fit_camera()
	elif KeyBindings.matches("follow", event):
		if view.selected.bup >= 0 and dish.has_bup(view.selected.bup):
			stage_input.toggle_follow()
	elif KeyBindings.matches("watch", event):
		if view.selected.bup >= 0 and dish.has_record(view.selected.bup):
			inspector.toggle_watch()
	elif KeyBindings.matches("lineage", event):
		lineage.open_lineage()
	elif layers_panel.toggle_for_key(event):
		pass
	elif KeyBindings.matches("dish_prev", event):
		_step_dish(-1)
	elif KeyBindings.matches("dish_next", event):
		_step_dish(1)
	elif KeyBindings.matches("slower", event):
		toolbar.step_speed(-1)
	elif KeyBindings.matches("faster", event):
		toolbar.step_speed(1)


## Escape lets go of a selection first, and only with nothing selected opens the menu.
func _escape() -> void:
	if lineage.depth() > 1:  # a lineage (or a bup reached through one) is open: back one step
		lineage.step_back()
	elif view.has_selection():
		_clear_selection()
	else:
		_open_menu()


## Lets go of everything selected: the bup (with whatever views were opened on it) and any source.
func _clear_selection() -> void:
	lineage.clear()
	view.clear_selection()
	stage_input.stop_following()


func _open_menu() -> void:
	hud_layer.process_mode = Node.PROCESS_MODE_DISABLED  # no toolbar shortcuts or clicks behind the menu
	view.clear_hover()
	Encyclopedia.set_fact("husks", game.dishes.any(func(d: Dish) -> bool: return d.has_husks()))  # (the game's husk options: any running dish having one)
	pause_menu.open(dish, game.free_mode, game.all_unlocked(), game.settings)


func _close_menu() -> void:
	pause_menu.close()
	_sync_hud_input()


## The game was paused or resumed, plays at another speed, or began or stopped waiting for the simulation. A red ring around the window while it is
## paused, so it's never unclear why nothing is moving (not at its end: the dialog says what happened).
func _on_play_changed() -> void:
	toolbar.show_play(game.paused, game.speed, game.resume_locked)
	pause_ring.visible = game.paused and not game.holds.has(&"end")
	_sync_hud_input()


## The game waits for the pipette (its button pulses; tools can still be changed), or no longer does.
func _on_pipette_wait(on: bool) -> void:
	if _pipette_pulse != null:
		_pipette_pulse.kill()
	var button := toolbar.button_for(Toolbar.Tool.PIPETTE)
	button.modulate.a = PIPETTE_STILL_ALPHA if on and UserSettings.reduce_motion else 1.0
	if on and not UserSettings.reduce_motion:
		_pipette_pulse = _pulse(button, ^"modulate:a")


## The pipette's new dish runs: the view follows the bups there, unless the player chose another dish while the answer was awaited, and the player is asked
## about the old one. Nothing else can be done until they have answered.
func _on_pipette_answered(source: Dish, receiver: Dish, moved: int, left: int) -> void:
	if dish == source:
		set_main_dish(receiver)
	toolbar.select_tool(Toolbar.Tool.SELECT)  # (the pipette is done: the next click inspects)
	old_dish_dialog.title = Strings.t("hud.old_title", [game.label(source)])
	old_dish_dialog.dialog_text = Strings.t("hud.old_text", [UiText.thousands(moved), game.label(receiver), UiText.thousands(left)])
	old_dish_dialog.popup_centered()


## The top bar, the tools and the tray take input unless the menu is up or the game waits for the simulation's answer.
func _sync_hud_input() -> void:
	hud_layer.process_mode = Node.PROCESS_MODE_DISABLED if menu_open or game.holds.stills_world() else Node.PROCESS_MODE_INHERIT


## Fades the opacity at `property` of `target` down and back until the tween is killed: how the screen shows the button it waits for.
func _pulse(target: Object, property: NodePath) -> Tween:
	var tween := create_tween().set_loops()
	tween.tween_property(target, property, PULSE_LOW, PULSE_SECONDS).set_trans(Tween.TRANS_SINE)
	tween.tween_property(target, property, 1.0, PULSE_SECONDS).set_trans(Tween.TRANS_SINE)
	return tween


## Puts a dish in the freezer, with the picture the strip has of it.
func freeze_dish(d: Dish) -> void:
	game.freeze(d, _picture_of(d))


## The strip's picture of a dish, to keep (null: it has none).
func _picture_of(d: Dish) -> Texture2D:
	var picture := dish_strip.picture_of(d)
	return ImageTexture.create_from_image(picture) if picture != null else null


## Asks before a frozen dish is trashed.
func _ask_to_trash_frozen(entry: FrozenDish) -> void:
	_entry_to_trash = entry
	trash_dialog.title = Strings.t("hud.trash_title", [entry.label])
	trash_dialog.dialog_text = Strings.t("hud.trash_text_frozen", [UiText.thousands(entry.bups)])
	trash_dialog.popup_centered()


## Asks before the dish in the main view is trashed (it cannot be got back).
func _ask_to_trash() -> void:
	if game.dishes.size() < 2:
		return
	_entry_to_trash = null
	_to_trash = dish
	trash_dialog.title = Strings.t("hud.trash_title", [game.label(dish)])
	trash_dialog.dialog_text = Strings.t("hud.trash_text", [UiText.thousands(dish.population())])
	trash_dialog.popup_centered()


func _setup_save_failed_dialog() -> void:
	save_failed_dialog.add_button(Strings.t("hud.save_leave_without_saving"), false, &"leave")
	_save_stay_button = save_failed_dialog.add_cancel_button(Strings.t("hud.save_stay"))
	save_failed_dialog.canceled.connect(_stay_after_save_failure)
	save_failed_dialog.confirmed.connect(_retry_save_leave)
	save_failed_dialog.custom_action.connect(_on_save_failed_action)


func _setup_old_dish_dialog() -> void:
	old_dish_dialog.ok_button_text = Strings.t("hud.old_freeze")  # (the main answer: freezing is safe and spares the computer)
	old_dish_dialog.add_button(Strings.t("hud.old_keep"), false, "keep")
	var trash := old_dish_dialog.add_button(Strings.t("hud.old_trash"), false, "trash")
	trash.theme_type_variation = DialogStyle.DANGER_VARIATION  # (the choice that cannot be undone)
	old_dish_dialog.confirmed.connect(_answer_old_dish.bind("freeze"))
	old_dish_dialog.custom_action.connect(func(action: StringName) -> void: _answer_old_dish(String(action)))
	old_dish_dialog.visibility_changed.connect(func() -> void:  # (only a button answers: nothing else closes it, as with the end of the game)
		if game.old_dish != null and not game.stopped and not _save_failed_open and not old_dish_dialog.visible:
			(func() -> void:  # (OK hides the dialog before `confirmed` answers it: look again once the answer has been given)
				if game.old_dish != null and not game.stopped and not _save_failed_open and not old_dish_dialog.visible:
					old_dish_dialog.popup_centered()).call_deferred())


func _answer_old_dish(choice: String) -> void:
	var picture := _picture_of(game.old_dish)
	game.answer_old_dish({"freeze": Game.OldDish.FREEZE, "trash": Game.OldDish.TRASH}.get(choice, Game.OldDish.KEEP), picture)
	old_dish_dialog.hide()


## The rect of something in the tray, scrolled into view first (the tray scrolls when its sections are taller than the window).
func _in_tray(item: Control) -> Rect2:
	side.ensure_control_visible(item)
	return item.get_global_rect()


## Opens a section of the tray and scrolls it into view.
func _show_section(section: TraySection) -> void:
	section.open = true
	await get_tree().process_frame  # (the tray is laid out with it open by then)
	side.ensure_control_visible(section)


## What the graph's controls show follows the graph (they are one choice whichever way it is made), and what depends on how many dishes run.
func _show_graph_choices() -> void:
	graph_controls.show_choices(graph, game.dishes.size(), game.label(dish))
	all_details.available = game.dishes.size() > 1  # (with one dish there is no "all")
	freezer_shelf.actions.set_available(game.dishes.size() > 1)  # (the last running dish stays)
	card_actions.set_available(game.dishes.size() > 1)
	var full := game.labels_full()
	var low_text := Strings.t("banner.low_dish_limit", [MemoryMode.max_dishes()]) if game.running_full() and not full else ""
	freezer_shelf.actions.set_at_limit(full or low_text != "", low_text)
	card_actions.set_at_limit(full or low_text != "", low_text)


## Brings the dish `by` places along the tabs (wrapping round) into the main view.
func _step_dish(by: int) -> void:
	if game.dishes.size() > 1:
		set_main_dish(game.dishes[posmod(game.dishes.find(dish) + by, game.dishes.size())])


## Brings another dish into the main view. The rule for who calls it: the player's own choice (a tab, a key, an entry of the watch list, a pipette
## answered while they are still on the dish it was made in) moves the view. The game moves it by itself only when the dish in view goes
## (`Game.remove`: frozen, trashed or died out, and an unfrozen dish taking the place of the last one that died out), so that something is on
## screen, and when a dish dies out, which the player did not ask for: the view goes to it wherever it was and back once play resumes
## (`_on_died_out`, `_on_retiring`). An answer from the simulation that arrives later never moves the view off a dish the player chose.
## The panels and the graph follow it, and the camera goes back to where (and how close) it last looked at that dish, or frames the dish if it has not looked yet; what was open on the old dish (a selection, a lineage) is closed.
func set_main_dish(d: Dish) -> void:
	if d == dish or not game.dishes.has(d):
		return
	var typing := get_viewport().gui_get_focus_owner() as LineEdit
	if typing != null:
		typing.release_focus()  # (what is being typed belongs to this dish: it is taken before the view leaves it)
	_clear_selection()
	stage_input.remember_view()
	var old := view
	_look_at(d)
	old.clear_hover()
	old.park()
	view.unpark()
	view.clear_hover()  # (what it was hovering when last in view is stale)
	view.pick_mode = tool_options.pick_mode()
	layers_panel.sync_from(view)
	tool_options.set_husks_available(d.has_husks())
	dish_strip.light(d)
	stage_input.restore_view()


## The player chose another size for a dish (in the pause menu): the view stays inside it.
func _resize_dish(target: Dish, new_radius: float) -> void:
	if not game.dishes.has(target):  # (frozen or gone since the menu was opened)
		return
	target.resize_to(new_radius)
	if target == dish:
		stage_input.keep_on_dish()


## Leaves through `then` after saving. A failed save keeps the game here and opens the three-answer dialog; a stopped world keeps its own dialog.
func _leave(then: Callable) -> void:
	if game == null or game.stopped or _save_failed_open:
		return
	_leave_then = then
	var result := game.save()
	if game.stopped:
		_leave_then = Callable()
		return
	if result == Game.Saved.FAILED:
		_show_save_failed()
		return
	_leave_then = Callable()
	if then.is_valid():
		then.call()


func _show_save_failed() -> void:
	if game.stopped:
		return
	_save_failed_open = true
	for dialog: AcceptDialog in [old_dish_dialog, trash_dialog, memory_notice]:
		dialog.hide()
	_entry_to_trash = null
	_to_trash = null
	save_failed_dialog.dialog_text = Strings.t("hud.save_failed_text")
	save_failed_dialog.popup_centered()


func _retry_save_leave() -> void:
	var then := _leave_then
	_save_failed_open = false
	_leave_then = Callable()
	save_failed_dialog.hide()
	if then.is_valid():
		_leave(then)


func _on_save_failed_action(action: StringName) -> void:
	if action == &"leave":
		_leave_without_saving()


func _leave_without_saving() -> void:
	var then := _leave_then
	_save_failed_open = false
	_leave_then = Callable()
	save_failed_dialog.hide()
	if then.is_valid():
		then.call()


func _stay_after_save_failure() -> void:
	if not _save_failed_open:
		return
	_save_failed_open = false
	_leave_then = Callable()
	save_failed_dialog.hide()
	if game.old_dish != null and not game.stopped and not old_dish_dialog.visible:
		old_dish_dialog.popup_centered()


## A goal game is saved on the way out (every dish of it); free mode is not saved.
func _quit_to_menu() -> void:
	leave_request.call(func() -> void: get_tree().change_scene_to_file(Scenes.MENU))


# Click vs. drag: remember where the button went down. If the pointer travels past the
# engine's drag threshold the gesture is a pan; if the button comes back up first it is a
# click. The middle button, and the left button with the pan tool, always pan.
func _click(world: Vector2) -> void:
	var at := view.to_dish(world)
	match tool:
		Toolbar.Tool.SELECT:
			view.select_at(world, stage_input.pick_slack())
		Toolbar.Tool.NUTRIENT:
			dish.drop_nutrients(at, tool_options.nutrient_count())
		Toolbar.Tool.SOURCE:
			if dish.place_source(at, tool_options.source_rate(), true):
				# The new source is what you will want to look at or adjust next: it is selected when the world's copy has it (its panel opens); the tool stays.
				tool_options.show_all()  # (a mode that skips sources would hide the one just placed)
			elif view.contains(world):
				if dish.sources.size() >= Dish.MAX_SOURCES:
					_show_banner(Strings.t("hud.banner_source_limit"), BANNER_BRIEF_SECONDS)
				else:
					_show_banner(Strings.t("hud.banner_edge"), BANNER_BRIEF_SECONDS)
		Toolbar.Tool.PLANKTON:
			if not dish.place_plankton(at) and view.contains(world):
				_show_banner(Strings.t("hud.banner_plankton_limit" if dish.plankton.size() >= Plankton.MAX_FLOATING else "hud.banner_edge"), BANNER_BRIEF_SECONDS)
		Toolbar.Tool.ERASE:
			if view.contains(world):
				dish.erase_nutrient(at, tool_options.brush_radius())
		Toolbar.Tool.PIPETTE:
			if view.contains(world):
				game.pipette(dish, at, tool_options.pipette_radius())


## The memory warning (PoolLimits.warning_state) as the banner while it holds, kept up a moment at a time; it never replaces a banner
## about something else (the player's action, a goal, the last dish left empty), which comes first and leaves it to return.
func _show_memory_warning() -> void:
	var state := PoolLimits.warning_state(WorldClient.shared().latest().timing)
	if state == "" or game.left_empty != null:
		return
	var text := Strings.t("banner.memory_stalled" if state == PoolLimits.WARN_STALLED else "banner.memory_near")
	var ours := banner.text == Strings.t("banner.memory_stalled") or banner.text == Strings.t("banner.memory_near")
	if _banner_left <= 0.0 or ours:
		_show_banner(text, BANNER_BRIEF_SECONDS, true)


## The game has something to say.
func _on_notice(text: String, kind: Game.Notice) -> void:
	match kind:
		Game.Notice.BRIEF:
			_show_banner(text, BANNER_BRIEF_SECONDS)
		Game.Notice.LONG:
			_show_banner(text, BANNER_SECONDS)
		Game.Notice.ADVICE:
			_show_banner(text, BANNER_SECONDS, true)
		Game.Notice.HELD:
			_show_banner(text, 1e9)
		Game.Notice.CLEARED:
			_show_banner("", 0.0)


## `note`: a sentence of advice, set in the smaller `BannerNote` (the usual banner is a few words).
func _show_banner(text: String, seconds: float, note := false) -> void:
	banner.theme_type_variation = &"BannerNote" if note else &"Banner"
	banner.text = text
	_banner_left = seconds


## A dish has died out, and the game is about to pause on it: it comes into view, over whatever the banner said.
func _on_died_out(d: Dish) -> void:
	if d != dish:
		if _view_before_extinct == null:
			_view_before_extinct = dish
		set_main_dish(d)
	_banner_left = 0.0


## Play was resumed and a dish that died out is about to be deleted: the view goes back to what was being looked at before, if this dish is the one in it
## (else to the dish's neighbour, as with any dish that goes).
func _on_retiring(d: Dish) -> void:
	if d == dish and _view_before_extinct != null and game.dishes.has(_view_before_extinct) and _view_before_extinct != d and not game.extinct.has(_view_before_extinct):
		set_main_dish(_view_before_extinct)
	if game.extinct.is_empty():
		_view_before_extinct = null


## The simulation has stopped. This dialog takes the place of any other one and stays until its button quits.
func _on_world_stopped() -> void:
	_save_failed_open = false
	_leave_then = Callable()
	_entry_to_trash = null
	_to_trash = null
	if is_inside_tree():
		get_tree().auto_accept_quit = true
	for dialog: AcceptDialog in [old_dish_dialog, trash_dialog, end_dialog, memory_notice, save_failed_dialog, pause_menu.confirm]:
		dialog.hide()
	world_stopped_dialog.dialog_text = Strings.t("hud.world_stopped_text")
	world_stopped_dialog.popup_centered()


## The game is over: only starting again or quitting to the menu go on.
func _on_ended(survived: float) -> void:
	_view_before_extinct = null
	pause_ring.visible = false  # (the game is over, not paused: the dialog says what happened)
	end_dialog.dialog_text = Strings.t("hud.end_text") + "\n" + Strings.t("hud.end_survived", [SimClock.format(survived)]) if game.in_view.handle >= 0 else Strings.t("hud.end_memory")
	end_dialog.popup_centered()


## The game began again with its one dish: nothing shown of the one before stays.
func _on_begun_again() -> void:
	lineage.reset()
	view.selected.bup = -1
	dish_strip.remove(dish)
	dish_strip.add(dish, game.label(dish))
	dish_strip.light(dish)
	stage_input.fit_camera()


## The last dish was left empty, or something took its place. While it is, the freezer's section is in view and its Unfreeze buttons pulse, and the
## speed buttons are off. Once it is not, play can go on if anything else lets it; the game stays paused until the player resumes it.
func _on_left_empty_changed() -> void:
	_stop_unfreeze_pulse()
	if game.left_empty == null:
		toolbar.set_speeds_locked("")
		return
	_view_before_extinct = null
	toolbar.set_speeds_locked(Strings.t("toolbar.speed_locked_reason"))
	_show_section(freezer_section)
	if not UserSettings.reduce_motion:
		_unfreeze_pulse = _pulse(freezer_shelf, ^"unfreeze_alpha")


func _stop_unfreeze_pulse() -> void:
	if _unfreeze_pulse != null:
		_unfreeze_pulse.kill()
	freezer_shelf.unfreeze_alpha = 1.0


## The banner while the last dish is left empty. Another banner can replace it for its time.
func _show_left_empty() -> void:
	_show_banner(Strings.t("hud.banner_dish_extinct" if game.left_empty.handle >= 0 else "banner.memory_freezer", [game.label(game.left_empty)]), 0.0, game.left_empty.handle < 0)


## A key asked for play, which the empty last dish does not allow: its banner is brought back if another is up, and blinks, and the freezer's
## section is scrolled back into view.
func _on_resume_refused() -> void:
	if game.left_empty == null:
		return
	_show_left_empty()
	_show_section(freezer_section)
	if UserSettings.reduce_motion:
		return
	if _banner_flash != null:
		_banner_flash.kill()
	banner.modulate.a = PULSE_LOW
	_banner_flash = create_tween()
	_banner_flash.tween_property(banner, "modulate:a", 1.0, PULSE_SECONDS).set_trans(Tween.TRANS_SINE)


## The rate box sits just under the readout. The feed is always there; the bloom comes with plankton. Both follow the dish.
func _sync_bloom_panel() -> void:
	var plankton_unlocked := game.tools_unlocked()
	if plankton_unlocked != bloom_row.slider.editable:  # (the bloom stays in the box, faint, until plankton unlock)
		bloom_row.set_enabled(plankton_unlocked)
	if not feed_row.is_dragging() and not is_equal_approx(feed_row.value, snappedf(dish.feed_density, 0.1)):  # (a row being dragged reports nothing until it is let go: the dish's value would pull the handle back)
		feed_row.set_value_silently(dish.feed_density)
	if not bloom_row.is_dragging() and not is_equal_approx(bloom_row.value, snappedf(dish.bloom_density, Dish.BLOOM_DENSITY_STEP)):
		bloom_row.set_value_silently(dish.bloom_density)


func _update_hud() -> void:
	if not game.free_mode:
		_update_goal_card()
	_fit_top_bar()
	if dish.population() == 0 and not dish.is_empty():
		return  # (no snapshot has shown the dish yet; one that shows it with no bups is read like any other)
	var about := "hud %s" % game.speed
	if not readout.due(vitals, about) and not (top_bar_more_row.visible and readout.due(speed_readout, about)):
		return  # (nothing below is worth working out: the text would not be shown yet; the speed in the second row keeps its own time)
	if top_bar_more_row.visible:
		readout.set_text(vitals, Strings.t("hud.vitals_short", [_dish_lines(), SimClock.format(dish.time - game.began)]), about)
		readout.set_text(speed_readout, _playback_text(), about)
	else:
		readout.set_text(vitals, Strings.t("hud.vitals", [_dish_lines(), SimClock.format(dish.time - game.began), _playback_text()]), about)
	placed_row.value_text = UiText.thousands(dish.nutrients_placed)
	colony.show_stats(dish.population_stats())
	_update_all_details()


## The all-dishes section: how many dishes run and how many bups they hold, and the traits averaged over every bup of every dish (each dish counts by its
## bups), as the newest snapshot has them together (Snapshot.totals, worked out where the snapshot is made: nothing here looks at each dish).
func _update_all_details() -> void:
	if not all_details.open:
		return
	var totals := WorldClient.shared().latest().totals
	if totals.stats.is_empty():
		return
	all_rows.show_stats(totals.stats)
	all_rows.set_lead_text("dishes", UiText.thousands(game.dishes.size()))
	all_rows.set_lead_text("bups", UiText.thousands(totals.count))


## The details key: the dish's details section opens or closes.
func _toggle_colony() -> void:
	dish_details.open = not dish_details.open


## The pause menu's "Replay tutorial": back to the game, and the tutorial begins.
func _replay_tour() -> void:
	_close_menu()
	_start_tutorial.call_deferred()


## The tour of the screen: what each part does, in the order a first-time player needs it, asking for a click now and then so
## that what only shows while it is in use (the info panel, the watch list, the lineage) is there to be explained.
func _start_tutorial() -> void:
	_tutorial_watched_before = dish.watched.duplicate()
	game.holds.hold(&"tour", false)
	var steps: Array[Dictionary] = []
	steps.append(_tour("welcome"))
	if not game.free_mode:
		steps.append(_tour("goal", func() -> Rect2: return goal_card.get_global_rect()))
	steps.append(_tour("dish", func() -> Rect2: return view.get_global_transform_with_canvas() * Rect2(-dish.radius, -dish.radius, 2.0 * dish.radius, 2.0 * dish.radius)))
	steps.append(_tour("readout", func() -> Rect2: return vitals.get_global_rect().grow(8.0)))
	steps.append(_tour("rates", func() -> Rect2: return _in_tray(inspector.dish_card), Callable(), Callable(), "tutorial.rates_locked"))
	steps.append(_tour("graph", func() -> Rect2: return _in_tray(graph_section), Callable(), _show_section.bind(graph_section)))
	steps.append(_tour("tools", func() -> Rect2: return toolbar.select_button.get_global_rect().merge(toolbar.plankton_button.get_global_rect()), Callable(), Callable(), "tutorial.tools_locked"))
	steps.append(_tour("tray", func() -> Rect2: return tool_options.get_global_rect()))
	steps.append(_tour("sections", func() -> Rect2: return _in_tray(graph_section), Callable(), Callable(), "tutorial.sections_locked"))
	steps.append(_tour("time", func() -> Rect2: return toolbar.pause_button.get_global_rect().merge(toolbar.speed_ultra_button.get_global_rect()).grow(4.0)))
	if dish_strip.visible:  # (the tabs are there only while several dishes run)
		steps.append(_tour("dishes", func() -> Rect2: return dish_strip.get_global_rect().grow(4.0)))
	steps.append(_tour("layers", func() -> Rect2: return layers_panel.get_global_rect().grow(4.0)))
	steps.append(_needs_a_bup(_tour("pick_bup", _tutorial_bup_rect, func() -> bool: return view.selected.bup >= 0, _tutorial_show_bup)))
	steps.append(_needs_a_bup(_tour("info", func() -> Rect2: return _in_tray(inspector.info_panel))))
	steps.append(_needs_a_bup(_tour("genome", func() -> Rect2: return _in_tray(inspector.info_genome))))
	steps.append(_needs_a_bup(_tour("watch", func() -> Rect2: return _in_tray(inspector.watch_button), func() -> bool: return dish.is_watched(view.selected.bup))))
	steps.append(_needs_a_bup(_tour("watched", func() -> Rect2: return _in_tray(watch_section))))
	steps.append(_needs_a_bup(_tour("lineage_open", func() -> Rect2: return _in_tray(inspector.lineage_button), lineage.is_open, _tutorial_close_lineage)))
	steps.append(_needs_a_bup(_tour("lineage", func() -> Rect2: return inspector.lineage_panel.get_global_rect(), func() -> bool: return not lineage.is_open(), _tutorial_open_lineage)))
	steps.back()["escape_passes"] = true  # (Escape closes a lineage, which is what that step asks for)
	steps.append(_tour("finish"))
	tutorial.start(steps)


## One step of the tour (see Tutorial): its text by key (with the note of `locked`, a strings key, while the mechanic is locked), what it
## lights, what it waits for, what it does first.
func _tour(key: String, target := Callable(), wait := Callable(), enter := Callable(), locked := "") -> Dictionary:
	var note := "" if locked.is_empty() or game.all_unlocked() else Strings.t(locked)
	return {"title": Strings.t("tutorial.title_" + key), "text": Strings.t("tutorial." + key) + note, "target": target, "wait": wait, "enter": enter}


## `step` of the tour as one that is shown only while the dish has a bup to explain.
func _needs_a_bup(step: Dictionary) -> Dictionary:
	step["needs"] = func() -> bool: return not dish.is_empty()  # (asked every frame: the snapshot's count, not a walk through the family tree)
	return step


## Brings the camera close to a bup and makes sure a click on it would select it: the step that asks for that click.
func _tutorial_show_bup() -> void:
	toolbar.select_tool(Toolbar.Tool.SELECT)
	tool_options.show_all()
	var ids := dish.bup_ids()
	if ids.is_empty():
		return
	_tutorial_bup = view.selected.bup if dish.has_bup(view.selected.bup) else ids[0]  # (coming back to the step keeps the bup already chosen)
	view.pointed_bup = _tutorial_bup  # (asked after, so the world says where it is)
	stage_input.look_at_world(view.bup_world_pos(_tutorial_bup), TUTORIAL_ZOOM)
	_tutorial_look_pending = not view.bup_place_known(_tutorial_bup)


## The tour's bup's place once the world has answered where it is: the camera goes there (it went to the dish's middle meanwhile).
func _tutorial_look() -> void:
	if _tutorial_look_pending and view.bup_place_known(_tutorial_bup):
		_tutorial_look_pending = false
		stage_input.look_at_world(view.bup_world_pos(_tutorial_bup), TUTORIAL_ZOOM)


## The lineage step comes with the lineage open, and the step that asks for it with it shut, whichever way they are reached.
func _tutorial_open_lineage() -> void:
	if not lineage.is_open():
		lineage.open_lineage()


func _tutorial_close_lineage() -> void:
	if lineage.is_open():
		lineage.step_back()


func _tutorial_bup_rect() -> Rect2:
	if not dish.has_bup(_tutorial_bup) or not view.bup_place_known(_tutorial_bup):
		return Rect2()
	var at := get_viewport().get_canvas_transform() * view.bup_world_pos(_tutorial_bup)
	return Rect2(at - Vector2.ONE * TUTORIAL_BUP_PIXELS, Vector2.ONE * 2.0 * TUTORIAL_BUP_PIXELS)


## The tour ended, finished or skipped: whatever it set up goes back, so the screen looks as it did before it.
func _on_tutorial_closed(_completed: bool) -> void:
	_show_memory_notices.call_deferred()
	if _tutorial_bup >= 0:
		for id in dish.watched.duplicate():
			if not id in _tutorial_watched_before:
				dish.unwatch_bup(id)
		_tutorial_bup = -1
		_tutorial_look_pending = false
		view.pointed_bup = -1
		_clear_selection()
		stage_input.fit_camera()
	game.holds.release(&"tour")


## A narrow window gives the side column less width; the graph, in the column, is as tall as the window allows.
func _adapt_layout() -> void:
	var window := get_viewport_rect().size
	side.custom_minimum_size.x = clampf(window.x * 0.34, 316.0, 336.0 * UserSettings.text_factor())  # (its cards need more room as the text grows)
	graph.custom_minimum_size.y = clampf(window.y * 0.22, 170.0, 260.0)  # (it grows with the window: it is one of the things worth reading)
	_fit_top_bar()  # (a narrow top bar keeps its room for the vitals and the playback)


## The most width the readout may take: what the playback and the menu leave in the bar's row (it is never cut short for any other reason).
func _vitals_room() -> float:
	return _bar_room() - playback_panel.get_combined_minimum_size().x - menu_button.get_combined_minimum_size().x - 4.0 * _bar_gap()  # (four gaps: the readout, the two spacers, the playback and the menu)


## The width a row of the top bar has: the window less the screen's margins and the bar's padding.
func _bar_room() -> float:
	var frame: Control = $HUD/Frame
	var panel := (%TopBar as Control).get_theme_stylebox("panel")
	return get_viewport_rect().size.x - frame.get_theme_constant("margin_left") - frame.get_theme_constant("margin_right") - panel.get_minimum_size().x


## The gap between the parts of a row of the top bar.
func _bar_gap() -> float:
	return float(top_bar_row.get_theme_constant("separation"))


## The top bar never needs more than the window has, and never changes as the game runs. The readout keeps the width of its longest possible text
## (`_measure_readouts`), and the controls come first; the dish tabs take everything that is left (they scroll when there are more than fit), and when
## not even two tabs and the strip's arrows fit beside the layer toggles, the playback speed (the readout's end), the tabs and the toggles move to a
## second row (never away): the speed at its left, the tabs centred in what is between, the toggles at its right. So which it is depends on the window,
## the interface size, the bup limit's digits and whether the tabs are there (and how many digits their count has), never on the speed, a pause or
## how many bups there are.
func _fit_top_bar() -> void:
	_measure_readouts()
	var room := _bar_room()
	var gap := _bar_gap()
	var fixed := playback_panel.get_combined_minimum_size().x + menu_button.get_combined_minimum_size().x
	var tabs_shown := dish_strip.visible
	dish_strip.tab_height = layers_panel.husks_button.get_combined_minimum_size().y
	var strip_frame := dish_strip.get_theme_stylebox("panel").get_minimum_size().x  # (max_width is what is inside it)
	var views_w := views.get_combined_minimum_size().x
	var husks := layers_panel.husks_button
	if not husks.visible:  # (room is kept for the husks' button, which comes with a dish that has husks)
		views_w += husks.get_combined_minimum_size().x + float(husks.get_parent().get_theme_constant("separation"))
	var gaps := gap * (6.0 if tabs_shown else 5.0)  # (between the readout, the spacer, the tabs, the spacer, the toggles, the playback and the menu)
	var left_with_views := room - _vitals_full_width - fixed - views_w - gaps - (strip_frame if tabs_shown else 0.0)
	var tabs_least := dish_strip.shortest_width() if tabs_shown else 0.0
	var beside := left_with_views >= tabs_least
	if tabs_shown:
		var second_row_room := room - _speed_width - views.get_combined_minimum_size().x - strip_frame - gap * 4.0  # (the speed, the spacer, the tabs, the spacer, the toggles: no room kept for the husks' button, the tabs take what the toggles leave)
		dish_strip.max_width = maxf(left_with_views if beside else second_row_room, dish_strip.narrowest_width())
	var centred := not beside and dish_strip.full_width() <= dish_strip.max_width  # (when the tabs fill the row they are against the toggles whatever)
	top_bar_more_row.get_node("MoreSpacer").size_flags_horizontal = Control.SIZE_EXPAND_FILL if centred else Control.SIZE_FILL
	if beside:
		_move_to(views, top_bar_row, top_bar_row.get_node("Spacer").get_index() + 1)
		_move_to(dish_strip, top_bar_row, top_bar_row.get_node("LeadSpacer").get_index() + 1)
	else:
		_move_to(dish_strip, top_bar_more_row, top_bar_more_row.get_node("MoreLead").get_index() + 1)
		_move_to(views, top_bar_more_row, -1)
	if top_bar_more_row.visible == beside:  # (the readout's text changes with where the speed is: it is written afresh)
		top_bar_more_row.visible = not beside
		readout.forget(vitals)
		readout.forget(speed_readout)
	speed_readout.visible = not beside
	vitals.custom_minimum_size = Vector2(minf(_vitals_full_width if beside else _vitals_short_width, _vitals_room()), _readout_height)
	speed_readout.custom_minimum_size = Vector2(_speed_width, _readout_height)


## The readouts keep the width of their longest possible text, so nothing in the top bar moves as the figures change: the speed at its highest,
## running slower; as many bups as the bup limit has digits (the most digits of any running dish's limit, and the
## limit beside them once the limit can be changed, `Game.all_unlocked`); the clock at LONGEST_CLOCK_HOURS. Measured again when the readout's font size changes (the label's own size, not the
## setting: the setting changes a moment before the theme does), or the limit's digits.
func _measure_readouts() -> void:
	var key := [speed_readout.get_theme_font_size("normal_font_size"), game.all_unlocked(), _bup_limit_digits()]
	if key == _readouts_measured_for:
		return
	_readouts_measured_for = key
	var bups := int("9".repeat(_limit_digits))
	var lines := Strings.t("hud.readout_bups_limit", [bups, bups]) if game.all_unlocked() else Strings.t("hud.readout_bups", [bups])
	var clock := SimClock.format(LONGEST_CLOCK_HOURS * 3600.0 + 3599.0)
	_speed_width = 0.0
	var speeds := [Strings.t("hud.playback_slow", [10000, 8499])]  # (the achieved part shows only below 85% of the speed asked)
	for text: String in speeds:
		_speed_width = maxf(_speed_width, _readout_width(text))
	_vitals_short_width = _readout_width(Strings.t("hud.vitals_short", [lines, clock]))
	_vitals_full_width = 0.0
	for text: String in speeds:
		_vitals_full_width = maxf(_vitals_full_width, _readout_width(Strings.t("hud.vitals", [lines, clock, text])))
	_readout_height = speed_readout.get_content_height()
	readout.forget(vitals)
	readout.forget(speed_readout)


## How wide `text` is in the readouts (measured on the speed readout: both are the one theme type).
func _readout_width(text: String) -> float:
	speed_readout.text = UiText.numbers(text, "")
	return speed_readout.get_content_width()


## The most digits a running dish's bup limit has (worked out again when a dish comes or goes, or the main dish's limit changes).
func _bup_limit_digits() -> int:
	var now := [game.dishes.size(), dish.bup_limit]
	if now != _limit_digits_for:
		_limit_digits_for = now
		var most := 1
		for d in game.dishes:
			most = maxi(most, d.bup_limit)
		_limit_digits = str(most).length()
	return _limit_digits


## A top bar part sits in the bar's row or in the second row under it.
func _move_to(node: Control, row: Control, index: int) -> void:
	if node.get_parent() == row:
		return
	var scene_owner := node.owner
	var owned := [node] + node.find_children("*", "", true, true).filter(func(n: Node) -> bool: return n.owner == scene_owner)
	node.get_parent().remove_child(node)
	row.add_child(node)
	row.move_child(node, index)
	for n: Node in owned:
		n.owner = scene_owner  # (taking a node out of the tree lets go of its owner: the scene's % names need it)


## The top bar's bups: how many there are, and (once it can be changed, `Game.all_unlocked`) the dish's bup limit.
func _dish_lines() -> String:
	if not game.all_unlocked():
		return Strings.t("hud.readout_bups", [dish.population()])
	return Strings.t("hud.readout_bups_limit", [dish.population(), dish.bup_limit])


## The playback speed, and the speed actually achieved when the simulation can't keep up with it.
func _playback_text() -> String:
	var slow := game.speed > 1.0 and game.achieved_speed < 0.85 * game.speed  # (while paused the speed it reached stays what it was: nothing updates it)
	if slow:
		return Strings.t("hud.playback_slow", [int(game.speed), int(game.achieved_speed)])
	return Strings.t("hud.playback_speed", [int(game.speed)])


## The goal card: which experiment, its title and text, a bar of how near it is to being met, and the progress line.
## Its text only changes with the goal, and the figures only at the rate the readouts use.
func _update_goal_card() -> void:
	var goal := game.tracker.current()
	if goal == null:
		goal_kicker.text = ""
		goal_title.text = Strings.t("hud.goal_all_done_title")
		readout.set_text(goal_text, Strings.t("hud.goal_all_done_text"), "goal")
		goal_bar.value = 1.0
		goal_status.text = ""
		return
	if goal_title.text != goal.title:
		goal_kicker.text = Strings.t("hud.goal_kicker", [game.tracker.index + 1, game.tracker.goals.size()])
		goal_title.text = goal.title
		readout.forget(goal_text)  # (the text is for another goal)
		readout.set_text(goal_text, goal.text, "goal text")
	if not readout.due(goal_status, "goal"):
		return
	readout.stamp(goal_status, "goal")
	goal_bar.value = goal.progress.call(dish)
	var line: String = goal.status.call(dish)
	if goal.hold_time > 0.0 and game.tracker.held > 0.0:
		line += Strings.t("hud.goal_holding", [SimClock.format(game.tracker.held), SimClock.format(goal.hold_time)])
	goal_status.text = line
