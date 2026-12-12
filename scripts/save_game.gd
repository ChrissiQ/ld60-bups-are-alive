class_name SaveGame
extends RefCounted
## One save slot, stored as JSON in user://. Its layout (every key is required):
## - `version`;
## - `dishes`: the running dishes in the order of the tabs, each a `dish_entry` ({label: the number it is shown by, dish: a dish blob as `DishCodec.write_blob`
##   makes it, which carries the dish's family records, history and watch list}); `main`: the index in `dishes` of the dish in the main view;
## - `frozen`: the freezer's dishes in its order, each a `frozen_entry` ({label, time: when it was frozen on the game's clock, frozen_at: the world time its blob was taken at, on the game's clock, bups, picture: the shelf row's PNG as
##   `DishCodec.pack_bytes` makes it, dish: its blob});
## - `clock`: the game's clock the dishes were saved at (the world's less the world time the game began at);
## - the numbering of the game's dishes: `next_dish_number` (the world number the next dish takes), `labels_given` (the shown numbers handed out so far) and `label_of`
##   (pairs of a dish's world number and the number it was shown by, for every dish the game has had);
## - `goals` (`GoalTracker.to_dict`).
## A save holds one running dish and no frozen one until the player has used the pipette. The functions take a path so that a test can use a scratch file.

const PATH := "user://save.json"
const VERSION := 5  ## a save of another version is taken for no save at all (it is never read, and the next one overwrites it)


static func has_save(path := PATH) -> bool:
	return not read(path).is_empty()


## Writes `data` to `path` whole: to a temporary file beside it, closed, and renamed over `path` only once every write has succeeded (so a
## failed write leaves the old save as it was). False, with a warning and the temporary file gone, when any step fails.
static func write(data: Dictionary, path := PATH) -> bool:
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.store_string(JSON.stringify(data.merged({"version": VERSION})))  # without altering the caller's dictionary
	var err := file.get_error()
	file.close()
	if err != OK:
		push_warning("Could not write save: %s" % error_string(err))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return false
	err = DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err != OK:
		push_warning("Could not write save: %s" % error_string(err))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return false
	return true


## A running dish's part of a save.
static func dish_entry(label: int, blob: DishBlob) -> Dictionary:
	return {"label": label, "dish": DishCodec.write_blob(blob)}


## A frozen dish's part of a save, from its freezer shelf entry and its blob: `time` when it was frozen on the game's clock, `frozen_at` the world
## time its blob was taken at, on the game's clock (the entry's, else the blob's world time less the game's), `bups` its count, `picture` its shelf
## row's image.
static func frozen_entry(entry: Dictionary, blob: DishBlob, game_began: float) -> Dictionary:
	var picture: Texture2D = entry.get("picture")
	var png := picture.get_image().save_png_to_buffer() if picture != null else PackedByteArray()
	var frozen_at: float = float(entry.get("frozen_at", float(blob.world.get("time", 0.0)) - game_began))
	return {"label": int(entry["label"]), "time": float(entry["data"]["time"]), "frozen_at": frozen_at, "bups": int(entry["bups"]),
			"picture": DishCodec.pack_bytes(png), "dish": DishCodec.write_blob(blob)}


## The freezer shelf entry of a save's frozen entry and the blob it holds: the dish's world number, its label, the time it was frozen on the game's
## clock and its `frozen_at` (as saved, on the game's clock), its count, its picture, its host (a shallow copy of the blob's, its own dictionary, so
## a thaw writing the padded history into the blob's host leaves the entry's as it was) and a reply that holds the blob.
static func shelf_entry(saved: Dictionary, blob: DishBlob) -> Dictionary:
	var picture := picture_of(saved)
	var reply := SimReply.new()
	reply.complete(blob)
	return {
		"number": blob.number(),
		"label": int(saved["label"]),
		"data": {"time": float(saved["time"])},
		"frozen_at": float(saved["frozen_at"]),
		"host": blob.host.duplicate(),
		"bups": int(saved["bups"]),
		"picture": ImageTexture.create_from_image(picture) if picture != null else null,
		"reply": reply,
	}


## The image of a `frozen_entry` (null: it had none, or it is not a picture).
static func picture_of(entry: Dictionary) -> Image:
	var bytes: Variant = DishCodec.unpack_bytes(entry.get("picture"))
	if bytes == null or (bytes as PackedByteArray).is_empty():
		return null
	var image := Image.new()
	return image if image.load_png_from_buffer(bytes) == OK else null


## A save of the parts a game has: `running` (`dish_entry`s) with `main` the index of the one in view, `frozen` (`frozen_entry`s), the game's clock
## (`clock`: the world's less the world time the game began at), the game's numbering (`label_of`: world number -> the number it was shown by) and its
## goals.
static func make(running: Array, main: int, frozen: Array, clock: float, next_dish_number: int, labels_given: int, label_of: Dictionary, goals: Dictionary) -> Dictionary:
	var pairs := []
	for world_number: int in label_of:
		pairs.append([world_number, label_of[world_number]])
	return {"dishes": running, "main": main, "frozen": frozen, "clock": clock, "next_dish_number": next_dish_number,
			"labels_given": labels_given, "label_of": pairs, "goals": goals}


## The `label_of` of a save read, as the dictionary it was made from.
static func label_of(save: Dictionary) -> Dictionary:
	var labels := {}
	for pair: Array in save["label_of"]:
		labels[int(pair[0])] = int(pair[1])
	return labels


## Returns {} when there is no usable save.
static func read(path := PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or parsed.get("version") != VERSION:
		return {}
	return parsed if _shaped(parsed) else {}


static func delete(path := PATH) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## Whether a save has every part of the layout, of the right kind (a dish blob only by its format: `DishCodec.read_blob` checks the blob itself).
static func _shaped(save: Dictionary) -> bool:
	if not (save.get("goals") is Dictionary):
		return false
	for key: String in ["main", "clock", "next_dish_number", "labels_given"]:
		if not Validate.is_number(save.get(key)):
			return false
	var running: Variant = save.get("dishes")
	if not (running is Array) or running.is_empty() or int(save["main"]) < 0 or int(save["main"]) >= running.size():
		return false
	for entry: Variant in running:
		if not _entry_shaped(entry):
			return false
	var frozen: Variant = save.get("frozen")
	if not (frozen is Array):
		return false
	for entry: Variant in frozen:
		if not _entry_shaped(entry) or not Validate.is_number(entry.get("time")) or not Validate.is_number(entry.get("frozen_at")) or not Validate.is_number(entry.get("bups")) or not (entry.get("picture") is Dictionary):
			return false
	var labels: Variant = save.get("label_of")
	if not (labels is Array):
		return false
	for pair: Variant in labels:
		if not (pair is Array) or pair.size() != 2 or not Validate.is_number(pair[0]) or not Validate.is_number(pair[1]):
			return false
	return true


static func _entry_shaped(entry: Variant) -> bool:
	if not (entry is Dictionary) or not Validate.is_number(entry.get("label")):
		return false
	return DishCodec.has_format(entry.get("dish"))
