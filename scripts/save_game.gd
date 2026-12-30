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
## - `settings`: the game's settings (the `StartConditions` keys of the game scope, `StartConditions.game_dict`), held here once: a dish's spec holds none of them,
##   and `settings_of` reads them as strictly as the codec reads a spec;
## - `goals` (`GoalTracker.to_dict`).
## The functions take a path so that a test can use a scratch file.

const PATH := "user://save.json"
const SETTINGS_REFUSED := ["nutrient_resolution"]  ## the game keys a saved game is refused for when out of their run range, not clamped: the saved grids are built for them
const VERSION := 6  ## a save of another version is taken for no save at all (it is never read, and the next one overwrites it)


static func has_save(path := PATH) -> bool:
	return not read(path).is_empty()


## Writes `data` to `path` whole: to the temporary file beside it (`_tmp`), closed, and renamed over `path` only once the file holds every byte. False,
## with a warning, when any step fails, and the last save is kept: at `path`, or in the temporary file when `path` is gone. Windows takes the old file away
## before it puts the new one in its place (DirAccess.rename), so a rename that fails or is cut short can leave the temporary file as the only save.
static func write(data: Dictionary, path := PATH) -> bool:
	var tmp := _tmp(path)
	if not FileAccess.file_exists(path) and FileAccess.file_exists(tmp) and not _rename(tmp, path):
		return false  # (the temporary file is the only save, and writing would begin by emptying it)
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		push_warning("Could not write save: %s" % error_string(FileAccess.get_open_error()))
		return false
	var bytes := JSON.stringify(data.merged({"version": VERSION})).to_utf8_buffer()  # without altering the caller's dictionary
	file.store_buffer(bytes)
	file.close()
	if not _is_whole(tmp, bytes.size()):
		push_warning("Could not write save: the file was cut short")
		_remove(tmp)
		return false
	if not _rename(tmp, path):
		if FileAccess.file_exists(path):
			_remove(tmp)
		return false
	return true


## The temporary file a save at `path` is written to first.
static func _tmp(path: String) -> String:
	return path + ".tmp"


## Whether the closed file at `path` holds `length` bytes. What is still buffered reaches the disk as the file closes, and FileAccess reports no error
## when that fails (a full disk), so only the file's length tells.
static func _is_whole(path: String, length: int) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	return file != null and file.get_length() == length


static func _rename(from: String, to: String) -> bool:
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))
	if err != OK:
		push_warning("Could not write save: %s" % error_string(err))
	return err == OK


static func _remove(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## A running dish's part of a save.
static func dish_entry(label: int, blob: DishBlob) -> Dictionary:
	return {"label": label, "dish": DishCodec.write_blob(blob)}


## A frozen dish's part of a save, from the dish and its blob: `time` when it was frozen on the game's clock, `frozen_at` the moment its blob was taken at
## on the same clock (`FrozenDish.taken_at`), `bups` its count, `picture` its picture in the freezer.
static func frozen_entry(entry: FrozenDish, blob: DishBlob, game_began: float) -> Dictionary:
	var png := entry.picture.get_image().save_png_to_buffer() if entry.picture != null else PackedByteArray()
	return {"label": entry.label, "time": entry.time, "frozen_at": entry.taken_at(game_began), "bups": entry.bups,
			"picture": DishCodec.pack_bytes(png), "dish": DishCodec.write_blob(blob)}


## The frozen dish of a save's frozen entry and the blob it holds. Its host is a shallow copy of the blob's, its own dictionary, so a thaw writing the
## padded history into the blob's host leaves the frozen dish's as it was; its reply holds the blob.
static func shelf_entry(saved: Dictionary, blob: DishBlob) -> FrozenDish:
	var image := picture_of(saved)
	var out := FrozenDish.new()
	out.number = blob.number()
	out.label = int(saved["label"])
	out.time = float(saved["time"])
	out.saved_at = float(saved["frozen_at"])
	out.host = blob.host.duplicate()
	out.bups = int(saved["bups"])
	out.picture = ImageTexture.create_from_image(image) if image != null else null
	out.reply = SimReply.new()
	out.reply.complete(blob)
	return out


## The frozen dish a save's running dish is until the simulation has shown it: frozen at the save's `clock`, with no picture. Made before anything of the
## blob is moved to this run's clock: its history is a copy, as saved.
static func running_entry(saved: Dictionary, blob: DishBlob, clock: float) -> FrozenDish:
	var out := shelf_entry({"label": saved["label"], "time": clock, "frozen_at": clock, "bups": blob.count()}, blob)
	out.host = blob.host.duplicate(true)
	out.thawing = true
	return out


## The image of a `frozen_entry` (null: it had none, or it is not a picture).
static func picture_of(entry: Dictionary) -> Image:
	var bytes: Variant = DishCodec.unpack_bytes(entry.get("picture"))
	if bytes == null or (bytes as PackedByteArray).is_empty():
		return null
	var image := Image.new()
	return image if image.load_png_from_buffer(bytes) == OK else null


## A save of the parts a game has: `running` (`dish_entry`s) with `main` the index of the one in view, `frozen` (`frozen_entry`s), the game's clock
## (`clock`: the world's less the world time the game began at), the game's numbering (`label_of`: world number -> the number it was shown by), its
## goals and its settings (`game`).
static func make(running: Array, main: int, frozen: Array, clock: float, next_dish_number: int, labels_given: int, label_of: Dictionary, goals: Dictionary, game: StartConditions) -> Dictionary:
	var pairs := []
	for world_number: int in label_of:
		pairs.append([world_number, label_of[world_number]])
	return {"dishes": running, "main": main, "frozen": frozen, "clock": clock, "next_dish_number": next_dish_number,
			"labels_given": labels_given, "label_of": pairs, "goals": goals, "settings": game.game_dict()}


## The `label_of` of a save read, as the dictionary it was made from.
static func label_of(save: Dictionary) -> Dictionary:
	var labels := {}
	for pair: Array in save["label_of"]:
		labels[int(pair[0])] = int(pair[1])
	return labels


## The game's settings of a save read (`settings`): null when it is not a dictionary, lacks a game key or holds one of the wrong kind or not finite, or
## holds a `SETTINGS_REFUSED` key out of its run range; any other number out of its run range is made safe (clamped). Only the game's keys are read.
static func read_settings(saved: Variant) -> StartConditions:
	if not (saved is Dictionary):
		return null
	var game := StartConditions.new()
	for key: String in StartConditions.keys_of("game"):
		var value: Variant = saved.get(key)
		if game.get(key) is bool:
			if not (value is bool):
				return null
			game.set(key, value)
			continue
		if not (value is int or value is float) or not is_finite(float(value)):
			return null
		var run: Array = StartConditions.SETTINGS[key]["run"]
		var number := float(value)
		if key in SETTINGS_REFUSED and (number < float(run[0]) or number > float(run[1])):
			return null
		game.set(key, clampi(int(number), int(run[0]), int(run[1])) if game.get(key) is int else clampf(number, float(run[0]), float(run[1])))
	return game


## The game's settings of a save `read` gave (null: it holds none it can read, which `read` never gives).
static func settings_of(save: Dictionary) -> StartConditions:
	return read_settings(save.get("settings"))


## Returns {} when there is no usable save. With no file at `path`, the temporary one is read: it is the save when a rename left only it (`write`).
static func read(path := PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		path = _tmp(path)
		if not FileAccess.file_exists(path):
			return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or parsed.get("version") != VERSION:
		return {}
	return parsed if _shaped(parsed) else {}


## Deletes the save, the temporary file too (`read` would take it for the save).
static func delete(path := PATH) -> void:
	_remove(path)
	_remove(_tmp(path))


## Whether a save has every part of the layout, of the right kind (a dish blob only by its format: `DishCodec.read_blob` checks the blob itself; the game's
## settings as `read_settings` reads them).
static func _shaped(save: Dictionary) -> bool:
	if not (save.get("goals") is Dictionary) or settings_of(save) == null:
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
