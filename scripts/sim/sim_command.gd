class_name SimCommand
extends RefCounted
## One request to the simulation, as the queue carries it: an object of one of the classes below, with its arguments as typed fields, and the
## reply to complete when it is done (null for a command nobody waits on). Commands carry no time: an edit lands at the sim clock when it is
## drained. Who takes them (SimThread._handle, a test's FakeWorld) asks `cmd is SimCommand.AddDish` and so on, with `cmd` typed SimCommand:
## of a variable inferred as one inner class, `is` another is a parse error. A dish is named by its handle (WorldClient).

var reply: SimReply = null


## Whether it may give a world over the memory budget room: fewer bups or dishes, a lower limit, a smaller dish; a test's budget.
func may_make_room() -> bool:
	return false


## The name of `cmd`'s class, for a message ("a command" for this one).
static func name_of(cmd: SimCommand) -> String:
	var classes := (SimCommand as GDScript).get_script_constant_map()
	for key: String in classes:
		if classes[key] == cmd.get_script():
			return key
	return "a command"


## A dish is added under the handle `dish`. Its founders, seed and world are in `spec`.
class AddDish:
	extends SimCommand
	var dish: int
	var spec: DishSpec

	func _init(p_dish: int, p_spec: DishSpec) -> void:
		dish = p_dish
		spec = p_spec


## Trash.
class RemoveDish:
	extends SimCommand
	var dish: int

	func _init(p_dish: int) -> void:
		dish = p_dish

	func may_make_room() -> bool:
		return true


## The dish leaves the world; the reply's value is its DishBlob.
class Freeze:
	extends SimCommand
	var dish: int

	func _init(p_dish: int, p_reply: SimReply = null) -> void:
		dish = p_dish
		reply = p_reply

	func may_make_room() -> bool:
		return true


## A frozen or saved dish comes back under the handle `dish`.
class Thaw:
	extends SimCommand
	var dish: int
	var blob: DishBlob

	func _init(p_dish: int, p_blob: DishBlob) -> void:
		dish = p_dish
		blob = p_blob


## The bups of `dish` within `radius` µm of `centre` (dish-local) move into a new dish under the handle `new_dish`; the reply's value is a PipetteResult.
class Pipette:
	extends SimCommand
	var dish: int
	var centre: Vector2
	var radius: float
	var new_dish: int

	func _init(p_dish: int, p_centre: Vector2, p_radius: float, p_new_dish: int, p_reply: SimReply = null) -> void:
		dish = p_dish
		centre = p_centre
		radius = p_radius
		new_dish = p_new_dish
		reply = p_reply


## The dish's new radius (µm) and, over 0, its grid's most squares across; the reply's value is how many bups the edge passed.
class Resize:
	extends SimCommand
	var dish: int
	var radius: float
	var resolution: int

	func _init(p_dish: int, p_radius: float, p_resolution: int = -1, p_reply: SimReply = null) -> void:
		dish = p_dish
		radius = p_radius
		resolution = p_resolution
		reply = p_reply

	func may_make_room() -> bool:
		return true


## A running dish's live settings (DishSpec.take_live).
class SetParams:
	extends SimCommand
	var dish: int
	var spec: DishSpec

	func _init(p_dish: int, p_spec: DishSpec) -> void:
		dish = p_dish
		spec = p_spec

	func may_make_room() -> bool:
		return true


## A source, plankton, a drop or an erasing disc.
class EditWorld:
	extends SimCommand
	var dish: int
	var edit: WorldEdit

	func _init(p_dish: int, p_edit: WorldEdit) -> void:
		dish = p_dish
		edit = p_edit


## Once a frame: the playback speed, whether the game is paused, the frame's real length (s) and the display's frame (ms; 0: not known).
class SetTime:
	extends SimCommand
	var speed: float
	var paused: bool
	var real_dt: float
	var display_ms: float

	func _init(p_speed: float, p_paused: bool, p_real_dt: float, p_display_ms: float = 0.0) -> void:
		speed = p_speed
		paused = p_paused
		real_dt = p_real_dt
		display_ms = p_display_ms


## What the main view wants published.
class SetView:
	extends SimCommand
	var view: ViewRequest

	func _init(p_view: ViewRequest) -> void:
		view = p_view


## The questions about a dish, kept until asked again.
class Ask:
	extends SimCommand
	var dish: int
	var questions: DishQuestions

	func _init(p_dish: int, p_questions: DishQuestions) -> void:
		dish = p_dish
		questions = p_questions


## Every running dish read whole; the reply's value is an Array of DishBlobs in the order of their handles.
class SaveAll:
	extends SimCommand
	func _init(p_reply: SimReply = null) -> void:
		reply = p_reply


## Tests and tools: `call(core: SimCore, rows: Dictionary handle -> core row)`; the reply's value is what it returns.
class Inspect:
	extends SimCommand
	var call: Callable

	func _init(p_call: Callable, p_reply: SimReply = null) -> void:
		call = p_call
		reply = p_reply

	func may_make_room() -> bool:
		return true


## The world's seed: new dishes' seeds are drawn from it and their number.
class WorldSeed:
	extends SimCommand
	var seed_value: int

	func _init(p_seed_value: int) -> void:
		seed_value = p_seed_value


## The medium at up to GpuLayout.PROBES_MOST points of a dish, once (WorldClient.probe); the reply's value is a PackedFloat32Array, GpuLayout.PROBE_FLOATS a point (empty for a dish that is not running).
class Probe:
	extends SimCommand
	var dish: int
	var points: PackedFloat32Array

	func _init(p_dish: int, p_points: PackedFloat32Array, p_reply: SimReply = null) -> void:
		dish = p_dish
		points = p_points
		reply = p_reply


## The ids of the bups at those texels of payload number `seq` (WorldClient.ids_at); the reply's value is a PackedInt64Array, -1 where unknown.
class IdsAt:
	extends SimCommand
	var seq: int
	var indices: PackedInt32Array

	func _init(p_seq: int, p_indices: PackedInt32Array, p_reply: SimReply = null) -> void:
		seq = p_seq
		indices = p_indices
		reply = p_reply


## A frozen dish is trashed or left behind: the family tree lets go of its claims, after any freeze of it still in the lineage worker's queue.
class DiscardFrozen:
	extends SimCommand
	var number: int

	func _init(p_number: int) -> void:
		number = p_number


## A new game: the dishes' numbers start again, the family tree's times count from `game_began`.
class BeginGame:
	extends SimCommand
	var game_began: float
	var first_number: int

	func _init(p_game_began: float, p_first_number: int = 1) -> void:
		game_began = p_game_began
		first_number = p_first_number
