class_name DishView
extends Node2D
## A dish on the screen: its node (`dish` is the Dish itself). It shows what the dish knows and the picture the simulation publishes for the main
## view (DishDrawing), and keeps what is the screen's own: selection and hover, layers, the placement preview, where the camera last looked at it.
## What it takes from the screen is a world position (`to_dish`); what the dish takes and gives is relative to its centre.

enum PickMode { ALL, BACKGROUND, BUPS, SOURCES, PLANKTON, HUSKS }  ## what the select tool looks at: everything (a source over a bup), only the medium, only bups, only sources, only plankton or only husks

signal selection_changed  ## the selected bup is now another (or none)

## The kinds of thing the dish draws, each of which can be hidden (a view choice only: nothing here touches the simulation).
## A hidden layer cannot be hovered or picked, but what is already selected stays selected (hiding the bups to see the steering map of the selected one, say).
enum Layer { MEDIUM, SOURCES, PLANKTON, BUPS, STEERING, HUSKS }  ## the nutrient haze, the feeders, the plankton, the bups, the steering map and arc of the selected bup, and the husks

const PLANKTON_MIN_PIXELS := 3.0  ## drawn at least this many screen pixels in radius
const PLANKTON_DETAIL_PIXELS := 8.0  ## plankton smaller than this on screen (radius, in pixels) are drawn from a small picture of one, all in a single draw: drawing thousands of outlines one by one is too slow
const PLANKTON_PICTURE_SIZE := 64  ## pixels across that picture
const PLANKTON_PICTURE_REACH := 1.3  ## how far from its centre, in plankton radii, the picture extends (the outline wobbles out to 1.26)
const PLANKTON_PICTURE_REFRESH_MSEC := 100  ## the placing of the pictures is rebuilt at most this often (plankton appear and burst all the time, and are not missed for a moment)
const SOURCE_DRAW_RADIUS := 3.0  ## the size a source is drawn at, in µm: about a bup's, so the same selection ring fits both
const SOURCE_MIN_PIXELS := 3.0  ## a source is drawn at least this many screen pixels in radius
const HOVER_CLICK_PIXELS := 3.0  ## a click this close to where the hover was picked selects what the hover outlines
const DISC_SIDES := 720  ## sides of the dish's disc
const SOURCE_PICK_PIXELS := 9.0  ## and can be picked from at least this many pixels away
const SOURCE_PICK_RADIUS := 18.0  ## how close (in µm) a click must be to pick a source: generous, since it is small and often under bups
const HUSK_PIXELS := 3.0  ## a husk's dot on screen
const HUSK_REFRESH_MSEC := 100  ## how often the husks' picture is rebuilt while time moves
const HUSK_MIN_CAPACITY := 1024  ## the husk picture holds room for at least this many (it grows by doubling)
const HUSK_COLOR := Color(0.4, 0.29, 0.19, 0.75)
const RING_PIXELS := 12.0  ## the radius of a selection or hover ring, in screen pixels
const RING_GROW_ABOVE := 0.5  ## the ring only grows once its subject is more than this share of the ring's diameter ...
const RING_GROW_TO := 0.25  ## ... and then to the size where the subject is this share of it
const TRAIL_FADE_PIXELS := 10.0  ## a trail is a third as bright this many screen pixels behind the bup, however fast it went
const HAZE_REFRESH_MSEC := 100  ## how often the picture of the dissolved nutrient is rebuilt
const STEER_ALPHA := 0.35 * 255.0  ## the most opaque the steering map gets (where a bup is sure to end up further up the slope)
const MIN_STEER_ARC := deg_to_rad(15.0)  ## the narrowest arc on the selection ring: how reliably its drift tends one way
const ARC_SHOWN_ABOVE := 0.54  ## the chance that it ends up further up the slope after a minute (0.5 a coin toss, 1 sure) above which the arc shows

var dish: Dish  ## the dish shown
var drawing: DishDrawing  ## how the dish is drawn: the simulation's picture of its bups, the dish, the rings above the bups
var flash := 0.0  ## lightning flash intensity, decays to 0
var want_thumbnails := false  ## the screen shows every dish's small picture (the strip): the world is asked for the thumbnails' atlas with the main view
var _layers_hidden := {}  ## Layer -> true for each one hidden

## Presentation state set by the screen that shows this dish (nothing here affects the sim).
var pick_mode := PickMode.ALL  ## the select tool ignores whatever this leaves out; what is selected stays selected when it changes
var _hover_pos := Vector2.ZERO  ## where the pointer was when `hovered` was picked
var _hover_slack := 0.0  ## and the slack it was picked with
var _hover_waiting := false  ## the picture has not yet answered whether a bup is at `_hover_pos`: `hovered` is empty until it does
var _hover_known := false  ## `hovered` is what is at `_hover_pos` (it may be nothing): a click there takes it
var _click_at := Vector2.INF  ## a click made before the hover there was answered: it selects what the hover finds once it does
var selected := DishPick.new()  ## what was clicked (`selection_changed` fires when its bup changes)
var hovered := DishPick.new()  ## what is under the pointer
var pointed_bup := -1  ## a bup the screen points out (the tour's), asked after as the selected and the hovered are, so its place is known
enum Preview { BRUSH, ERASE, MARKER }  ## what the placement preview shows: a circle the size of what a click scatters, the eraser's brush, or a single point (a source about to be placed: drawn as a GUI ring, like a selection)
var place_preview_pos := Vector2.ZERO  ## in the dish
var place_preview_radius := -1.0  ## < 0 hides the placement preview
var place_preview_kind := Preview.BRUSH

var view_zoom := 0.0  ## where the screen was looking at this dish when it last looked away: the camera's zoom (0: never looked yet) ...
var view_position := Vector2.ZERO  ## ... and its position
var view_moved := false  ## the view of this dish was panned or zoomed by hand: a change of the window does not frame it again


## The view of `for_dish`, or of a dish of its own when it is not given one (the title screen's, the setup screen's preview, a test's).
func _init(for_dish: Dish = null) -> void:
	dish = for_dish if for_dish != null else Dish.new()
	drawing = DishDrawing.new(self)
	dish.begun.connect(_on_begun)
	dish.radius_changed.connect(queue_redraw)
	selected.bup_changed.connect(selection_changed.emit)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR  # the haze is a small texture stretched over the dish
	if visible and drawing.bups_mesh == null:  # (a shown dish is told it is visible as it enters the tree, before this, and has made them then)
		drawing.build_children()


## A dish out of the main view is hidden and does nothing a frame (`park`); what it draws is made the first time it is shown.
func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and visible and is_inside_tree() and drawing.bups_mesh == null:
		drawing.build_children()


## The dish leaves the main view: its node is hidden and does nothing a frame, and the dish stops hearing each snapshot and takes its questions
## back (`Dish.park`).
func park() -> void:
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	drawing.forget_view()  # (back in view, it tells the world afresh what it shows: the world has shown another dish meanwhile)
	dish.park()


## The dish comes into the main view: shown and run every frame again, and it hears every snapshot (`Dish.unpark`).
func unpark() -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	visible = true
	dish.unpark()


## A dish whose view leaves the screen leaves the world too, unless it has left it already (`Dish.leave_world`).
func _exit_tree() -> void:
	dish.leave_world()
	drawing.release()


## A run of the dish begins: nothing picked in the one before is picked any more, and a struck dish flashes.
func _on_begun(struck: bool) -> void:
	if struck:
		flash = 1.0
	clear_selection()
	clear_hover()
	_click_at = Vector2.INF
	pointed_bup = -1


## Where a point of the screen's world is in the dish (relative to its centre), as every position the dish takes and gives is.
func to_dish(world_pos: Vector2) -> Vector2:
	return world_pos - global_position


## Where a point of the dish is in the screen's world.
func to_world(local: Vector2) -> Vector2:
	return global_position + local


## Redraws the dish only when something it shows may have changed (DishDrawing.refresh).
func refresh_drawing() -> void:
	drawing.refresh()


## The lightning flash fades in real time, so it still clears while the sim is paused. What is gone from the dish is let go of, a hover the
## picture has not answered yet is asked again until it is (then a click made meanwhile takes what it found), the dish is given its frame
## (`Dish.update`: what is picked is asked after), and the picture is brought up to date (DishDrawing.process), once a frame.
func _process(delta: float) -> void:
	flash = maxf(0.0, flash - delta * 1.5)
	refresh_picks()
	if _hover_waiting:
		hover_at(_hover_pos, _hover_slack)
	if _click_at.is_finite() and not _hover_waiting:
		if _hover_is_at(_click_at):
			selected.set_to(hovered)
		_click_at = Vector2.INF
	dish.update(selected.bup, hovered.bup, pointed_bup, _picked_husks())
	drawing.process()


## What is picked follows the newest copy of the dish's world: a source or a plankton that is gone from it is let go of, and a source placed to
## be selected is selected once it is there.
func refresh_picks() -> void:
	for pick: DishPick in [selected, hovered]:
		if pick.source != null and not dish.has_source(pick.source):
			pick.source = null
		if pick.plankton != null and not dish.has_plankton(pick.plankton):
			pick.plankton = null
	var placed := dish.take_placed_source()
	if placed != null:
		selected.bup = -1
		selected.source = placed


## The dish is asked after what is picked, outside a frame of its own (`park`).
func _ask() -> void:
	dish.ask(selected.bup, hovered.bup, pointed_bup, _picked_husks())


func _picked_husks() -> Array[Vector2]:
	var places: Array[Vector2] = []
	for pick: DishPick in [selected, hovered]:
		if pick.husk != DishPick.NO_HUSK:
			places.append(pick.husk)
	return places


## The picture this frame (DishDrawing.take_payload): the screen takes it before it moves the camera, so a followed bup's place is the
## one drawn.
func take_picture() -> void:
	drawing.take_payload()


## The bup's position in the screen's world.
func bup_world_pos(id: int) -> Vector2:
	return to_world(_bup_pos(id))


## Whether the bup's place is known, so it can be drawn round.
func _bup_shown(id: int) -> bool:
	return drawing.ring_of(id) != null


## Whether the bup's place is known (the picture's, or an answer's: a bup asked after), so `bup_world_pos` is where it is.
func bup_place_known(id: int) -> bool:
	return _bup_shown(id) or not dish.bup_info(id).is_empty()


## The bup's position in the dish (relative to its centre): where the picture has it, else its newest answer's place.
func _bup_pos(id: int) -> Vector2:
	var at: Variant = drawing.ring_of(id)
	if at != null:
		return Vector2(at.x, at.y)
	return dish.bup_info(id).get("pos", Vector2.ZERO)


## Half the length the bup is drawn at.
func _bup_radius(id: int, _pixel_um: float) -> float:
	var at: Variant = drawing.ring_of(id)
	return at.z if at != null else 0.0


## The id of the bup under a world position, or -1 (the picture's pick, DishDrawing.pick: the answer to the same question asked a few
## frames before; -1 too until that answer comes). `slack` widens the target (e.g. for small bups).
func square_at(world_pos: Vector2, slack: float = 0.0, hover := false) -> int:
	return maxi(drawing.pick(to_dish(world_pos), slack, hover), -1)


## The distance to the nearest bup (-1 if there is none) and how many lie within Dish.SOURCE_NEARBY of the hovered point (the picture's).
func _nearest_and_count(_local: Vector2, _near: float) -> Vector2:
	return drawing.near_count()


## How big a source is drawn, in µm: its own size, or at least a few pixels, so it shows from far out.
func source_draw_radius() -> float:
	return maxf(SOURCE_DRAW_RADIUS, SOURCE_MIN_PIXELS * pixel())


## The one of `things` (anything with a `pos`) nearest `point` within `reach`, or null.
static func _nearest_within(things: Array, point: Vector2, reach: float) -> Variant:
	var best: Variant = null
	var best_d2 := INF
	for thing in things:
		var d2: float = thing.pos.distance_squared_to(point)
		if d2 <= reach * reach and d2 < best_d2:
			best = thing
			best_d2 = d2
	return best


## The source nearest a world position within reach, or null.
func source_at(world_pos: Vector2, slack: float = 0.0) -> NutrientSource:
	return _nearest_within(dish.sources, to_dish(world_pos), maxf(SOURCE_PICK_RADIUS, SOURCE_PICK_PIXELS * pixel()) + slack)


## Select-tool picking. Where they overlap a source wins over a bup (a source is small and
## usually crowded by bups, so if there is one under the pointer it is what is being aimed at);
## picking empty ground selects nothing, which is how a selection is let go. A click takes what the hover found where it rests (in a crowd
## that moves, a fresh pick would often be another bup); where the hover has no answer yet, the point is hovered, and the click takes what
## that finds once the picture answers (`_process`), unless the pointer has moved on.
func select_at(world_pos: Vector2, slack: float = 0.0) -> void:
	_click_at = Vector2.INF
	if not _hover_is_at(world_pos):
		hover_at(world_pos, slack)
	if _hover_waiting:
		_click_at = world_pos
		return
	selected.set_to(hovered)


## Whether a click waits for the picture to answer what is under it (`select_at`): until it does, the hover stays on the click's point.
func click_pending() -> bool:
	return _click_at.is_finite()


## Whether the hover was answered at (nearly) this point (what it found may be nothing).
func _hover_is_at(world_pos: Vector2) -> bool:
	return _hover_known and _hover_pos.distance_to(world_pos) <= HOVER_CLICK_PIXELS * pixel()


## What is under the pointer at `world_pos`. Until the picture answers whether a bup is there, nothing is outlined, and the dish asks again
## each frame (`_process`).
func hover_at(world_pos: Vector2, slack: float = 0.0) -> void:
	_hover_pos = world_pos
	_hover_slack = slack
	var picked := _pick(world_pos, slack, true)
	_hover_waiting = picked == null
	_hover_known = picked != null
	hovered.set_to(picked if picked != null else DishPick.new())


## What is under a world position, of the kinds the pick mode looks at: only the first of a source, a bup, a plankton and a husk
## (in that order) that is there, the others being none. Null while the picture has not answered whether a bup is there.
func _pick(world_pos: Vector2, slack: float, hover := false) -> DishPick:
	var source: NutrientSource = source_at(world_pos, slack) if looks_at_sources() else null
	var bup := drawing.pick(to_dish(world_pos), slack, hover) if source == null and looks_at_bups() else -1
	if bup == DishDrawing.UNKNOWN:
		return null
	var floating: Plankton = plankton_at(world_pos, slack) if source == null and bup < 0 and looks_at_plankton() else null
	var husk := husk_at(world_pos, slack) if source == null and bup < 0 and floating == null and looks_at_husks() else DishPick.NO_HUSK
	var picked := DishPick.new()
	picked.source = source
	picked.bup = bup
	picked.plankton = floating
	picked.husk = husk
	return picked


## Whether a bup, a source, a plankton or a husk is selected.
func has_selection() -> bool:
	return not selected.is_empty()


## Lets go of everything selected.
func clear_selection() -> void:
	selected.clear()


func looks_at_sources() -> bool:
	return layer_shown(Layer.SOURCES) and (pick_mode == PickMode.ALL or pick_mode == PickMode.SOURCES)


func looks_at_plankton() -> bool:
	return layer_shown(Layer.PLANKTON) and (pick_mode == PickMode.ALL or pick_mode == PickMode.PLANKTON)


func looks_at_husks() -> bool:
	return layer_shown(Layer.HUSKS) and (pick_mode == PickMode.ALL or pick_mode == PickMode.HUSKS) and dish.husk_count() > 0


func looks_at_bups() -> bool:
	return layer_shown(Layer.BUPS) and (pick_mode == PickMode.ALL or pick_mode == PickMode.BUPS)


func layer_shown(layer: Layer) -> bool:
	return not _layers_hidden.has(layer)


## Shows or hides a layer. What it hides can no longer be pointed at (a hover on it is let go), but a selection stays.
func show_layer(layer: Layer, shown: bool) -> void:
	if shown == layer_shown(layer):
		return
	if shown:
		_layers_hidden.erase(layer)
	else:
		_layers_hidden[layer] = true
	match layer:
		Layer.BUPS:
			if not shown:
				hovered.bup = -1
		Layer.SOURCES:
			if not shown:
				hovered.source = null
		Layer.PLANKTON:
			if not shown:
				hovered.plankton = null
		Layer.HUSKS:
			if not shown:
				hovered.husk = DishPick.NO_HUSK
	drawing.layer_changed(layer, shown)


## Whether the readout of the medium under the pointer is wanted: when looking at everything (where nothing else is
## under the pointer) or at the background alone.
func looks_at_medium() -> bool:
	return pick_mode == PickMode.ALL or pick_mode == PickMode.BACKGROUND


## Shows the placement preview at a world position.
func set_place_preview(pos: Vector2, preview_radius: float, kind := Preview.BRUSH) -> void:
	place_preview_pos = to_dish(pos)
	place_preview_radius = preview_radius
	place_preview_kind = kind


func clear_place_preview() -> void:
	place_preview_radius = -1.0
	place_preview_kind = Preview.BRUSH


## Whether a world position is inside the dish.
func contains(world_pos: Vector2) -> bool:
	return to_dish(world_pos).length() <= dish.radius


func clear_hover() -> void:
	hovered.clear()
	_hover_waiting = false
	_hover_known = false
	dish.forget_husk_point()
	place_preview_kind = Preview.BRUSH


## The plankton under a world position (within its drawn size, plus `slack`), or null.
func plankton_at(world_pos: Vector2, slack: float = 0.0) -> Plankton:
	return _nearest_within(dish.plankton, to_dish(world_pos), plankton_draw_radius() + slack)


## What there is to know about a plankton: how long it has floated, what it holds, where it is, and what is near.
## (Not when it will burst: that is not known.)
func plankton_details(cell: Plankton) -> Dictionary:
	var details := _spot_details(cell.pos)
	details["age"] = dish.time - cell.born_at
	details["units"] = cell.units
	return details


## The husk under a world position (within its drawn size, plus `slack`): its place in the dish, or DishPick.NO_HUSK (`Dish.husk_near`, which
## answers a frame or two behind).
func husk_at(world_pos: Vector2, slack: float = 0.0) -> Vector2:
	return dish.husk_near(to_dish(world_pos), husk_draw_size() * 0.5 + slack)


## What there is to know about the husk at a place in the dish (empty once it has leaked away): how long it has lain, the nutrient it
## still holds, where it is, and what is near.
func husk_details(local: Vector2) -> Dictionary:
	var info := dish.husk_info(local)
	return info if info.is_empty() else _spot_details(local).merged(info)


## What there is to know about a spot in the dish, given its place within it: where it is, the concentration there, and how
## many bups are close by and how far the nearest is.
func _spot_details(local: Vector2) -> Dictionary:
	var near := _nearest_and_count(local, Dish.SOURCE_NEARBY)
	return {
		"offset": local,
		"distance": local.length(),
		"concentration": dish.nutrient_reading(local).x,
		"nearest_bup": near.x,
		"nearby": int(near.y),
	}


## What there is to know about a source: its rate and what it has released so far, where it lies, the concentration at it, and how many
## bups are close by.
func source_details(source: NutrientSource) -> Dictionary:
	var details := _spot_details(source.pos)
	details["rate"] = source.rate
	details["emitted"] = dish.source_emitted(source)
	return details


## What there is to know about the medium at a world point: how much nutrient is there, which
## way it rises, and how far the nearest source and bup are.
func nutrient_at(world_pos: Vector2) -> Dictionary:
	var local := to_dish(world_pos)
	var reading := dish.nutrient_reading(local)  # the concentration and its slope together
	var nearest_source := -1.0
	for source in dish.sources:
		var d := source.pos.distance_to(local)
		if nearest_source < 0.0 or d < nearest_source:
			nearest_source = d
	return {
		"offset": local,
		"distance": local.length(),
		"concentration": reading.x,
		"gradient": Vector2(reading.y, reading.z),
		"nearest_bup": _nearest_and_count(local, 0.0).x,
		"nearest_source": nearest_source,
	}


# --- Drawing ---------------------------------------------------------------------------------
# DishDrawing draws; the sizes here are the ones picking shares with it.

func plankton_draw_radius() -> float:
	return maxf(Plankton.DRAW_RADIUS, PLANKTON_MIN_PIXELS * pixel())


## How many screen pixels one µm of this dish covers: the camera's zoom and the dish's own scale (a setup
## preview is a shrunken dish) together.
func screen_scale() -> float:
	return maxf(get_global_transform_with_canvas().get_scale().x, 0.0001)


## The size of one screen pixel in dish units (µm).
func pixel() -> float:
	return 1.0 / screen_scale()


## The radius, in screen pixels, of the ring around something `subject_px` across (radius): always
## RING_PIXELS, except that once the subject is more than half the ring's diameter the ring grows
## until the subject is a quarter of it.
static func ring_radius_pixels(subject_px: float) -> float:
	if subject_px > RING_GROW_ABOVE * RING_PIXELS:
		return subject_px / RING_GROW_TO
	return RING_PIXELS


## How wide a husk is drawn, in µm: a few pixels, never smaller than a bup's body.
func husk_draw_size() -> float:
	return maxf(HUSK_PIXELS * pixel(), 2.0)


## A thin ring marking a bup or source: GUI, so the same size and line at every zoom (see
## ring_radius_pixels for the one case where it grows).
func draw_ring(canvas: CanvasItem, center: Vector2, object_radius: float, color: Color) -> void:
	drawing.draw_ring(canvas, center, object_radius, color)


func _draw() -> void:
	drawing.draw()


## What goes above the bups (called by the overlay child): the selection and hover rings, the
## placement preview, the flash (DishDrawing.draw_overlay).
func draw_overlay(canvas: CanvasItem) -> void:
	drawing.draw_overlay(canvas)
