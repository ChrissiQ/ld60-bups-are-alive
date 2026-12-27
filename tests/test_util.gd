class_name TestUtil
extends RefCounted
## What the test scripts share.

static var failures: Array = []  ## what has gone wrong so far in this run (a test script's `check` adds to it)
static var checks := 0  ## how many checks have been made so far in this run


static func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures.append(what)


## `check`, and the line a windowed tool prints for it: "ok   " or "FAIL " and what it checked.
static func show(ok: bool, what: String) -> void:
	check(ok, what)
	print(("ok   " if ok else "FAIL ") + what)


## Ends a test script: prints `ok_text` if nothing failed, or each failure if something did, and quits with the result.
static func finish(tree: SceneTree, ok_text: String, failed_title := "FAILED:") -> void:
	if failures.is_empty():
		print(ok_text)
	else:
		print(failed_title)
		for f in failures:
			print("  - ", f)
	tree.quit(0 if failures.is_empty() else 1)


## The files in `dirs` (a list of folders) with one of the extensions `exts`, as paths.
static func files(dirs: Array, exts: Array) -> Array:
	var out := []
	for dir in dirs:
		for f in DirAccess.get_files_at(dir):
			if f.get_extension() in exts:
				out.append(dir.path_join(f))
	return out


## A FakeWorld installed as the simulation the game screens and dishes talk to (SimService.use_backend); the tests that read a dish's bups start with it.
static func use_fake_world(tree: SceneTree) -> FakeWorld:
	var fake := FakeWorld.new()
	tree.root.get_node("SimService").use_backend(fake)
	return fake


## A dish of 300 µm radius: tests that place things by hand count on a small, fine grid.
static func small_start() -> StartConditions:
	var start := StartConditions.new()
	start.radius = 300.0
	start.bup_limit = Dish.cap_for(300.0)
	start.stationary_phase = false  # (the tests that use this dish pin the model's other rules, among them that a bup with no energy dies at once)
	return start


## The game screen in free mode with `start`, as Main starts from the setup screen: not yet in the tree, so its _ready has not run.
static func free_game(start: StartConditions) -> Node:
	Session.free_start = start
	Session.mode = Session.Mode.FREE
	Session.load_requested = false
	return load(Scenes.GAME).instantiate()


## The game screen of `free_game(start)`, added to the tree (so its _ready runs on the next frame).
static func game_screen(tree: SceneTree, start: StartConditions) -> Node:
	var screen := free_game(start)
	tree.root.add_child(screen)
	return screen


## The game screen of a goal game, added to the tree, with its save at `path` — set before the screen enters the tree, so its _ready reads it;
## `load_save` asks for that save in _ready. Goal mode strikes its first dish with the defaults.
static func goal_game(tree: SceneTree, path: String, load_save := false) -> Node:
	Session.mode = Session.Mode.GOALS
	Session.load_requested = load_save
	var screen: Node = load(Scenes.GAME).instantiate()
	screen.save_path = path
	tree.root.add_child(screen)
	return screen


## A dish struck with `start`, added to the tree first; `seed_value` seeds it when it is not negative.
static func dish_from(tree: SceneTree, start: StartConditions, seed_value := -1) -> DishView:
	var d := DishView.new()
	tree.root.add_child(d)
	if seed_value >= 0:
		d.dish.set_seed(seed_value)
	d.dish.strike(start)
	return d


## Units of nutrient dissolved in the dish.
static func units(dish: DishView) -> float:
	return dish.field.total() / Medium.NUTRIENT_ENERGY


## The nutrient in a dish as a density, in units per mm² (what the player chooses), from the total in the field.
static func density(dish: DishView) -> float:
	return units(dish) / (PI * pow(dish.dish.radius / StartConditions.UM_PER_MM, 2))


## A save of one running dish and nothing else, as `SaveGame.make` makes it: what a test or a tool writes when it needs a save file.
static func single(blob: DishBlob, goals: Dictionary, game := StartConditions.new()) -> Dictionary:
	return SaveGame.make([SaveGame.dish_entry(1, blob)], 0, [], 0.0, blob.number() + 1, 1, {blob.number(): 1}, goals, game)


## A key press (or its release, repeat or shift) as an event to hand to a node's `_input` or to `Input.parse_input_event`.
static func key_event(code: Key, pressed := true, echo := false, shift := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = pressed
	e.echo = echo
	e.shift_pressed = shift
	return e


## The simulation constants with diffusion and uptake switched off, so a bup's motion is all that moves: tests that pin the motion count on it.
## `structure` sets `motion_structure` too when it is a number.
static func frozen_constants(structure := NAN) -> Dictionary:
	var consts := SimConstants.build()
	consts["diffusion"] = 0.0
	consts["uptake_per_mass"] = 0.0
	if not is_nan(structure):
		consts["motion_structure"] = structure
	return consts
