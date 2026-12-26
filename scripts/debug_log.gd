class_name DebugLog
extends RefCounted
## The F12 debug log: a snapshot of the run (settings, state, the nutrient profile, the selected bup, the constants) written
## to a timestamped file with a screenshot beside it, so a problem seen in play can be diagnosed afterwards. It holds nothing
## personal (no user name, no paths). Every write prunes the folder: only recent logs are kept.

const MAX_KEPT := 20  ## the newest this many logs (each with its screenshot) are kept
const MAX_AGE_DAYS := 14  ## and none older than this
const PREFIX := "bups-"
const RIM_FRACTIONS := [0.0, 0.3, 0.6, 0.9, 0.95, 0.97, 0.985, 0.995]  ## the distances from the centre (of the radius) the nutrient is read at
const RIM_DIRECTIONS := 24  ## how many directions around the dish each is averaged over
const MEDIUM_WAIT_FRAMES := 120  ## the most frames `read_medium` waits for the simulation's answers; a log written without them says the nutrient was not read

static var directory := "user://logs"  ## (the tests use another)


## The display's frame as the game paces by it (`WorldClient.display_ms`, read once at start-up) beside what the screen reports now, the window's mode, and the smoothing preference.
static func _display() -> Dictionary:
	var world := WorldClient.shared()
	return {
		"assumed_frame_ms": world.display_ms if world != null else 0.0,
		"refresh_hz_now": DisplayServer.screen_get_refresh_rate(),
		"window_mode": DisplayServer.window_get_mode(),
		"vsync_mode": DisplayServer.window_get_vsync_mode(),
		"smoothing": UserSettings.smoothing,
	}


## Everything worth knowing about the screen, the run and its dish (when there is one), as text. `extra` is what only the screen knows (speed, tour, goals).
## `key_usec` is when F12 was pressed (`Time.get_ticks_usec`; 0: now), where the recent frames and iterations end.
## `medium` is `read_medium`'s answer ({}: the nutrient is reported as not read).
static func report(dish: Dish, scene: Node, extra: Dictionary, key_usec := 0, medium := {}) -> String:
	var data := {
		"written": Time.get_datetime_string_from_system(false, true),
		"godot": Engine.get_version_info()["string"],
		"platform": OS.get_name(),
		"fps": Engine.get_frames_per_second(),
		"window": _window_size(),
		"display": _display(),
		"recent_frames": FrameRecord.recent_frames(WorldClient.shared().display_ms if WorldClient.shared() != null else 0.0, key_usec),
		"recent_iterations": FrameRecord.recent_iterations(key_usec),
		"scene": scene.scene_file_path if scene != null else "",
		"session": {
			"mode": Session.Mode.keys()[Session.mode],
			"load_requested": Session.load_requested,
			"tutorial_wanted": Session.tutorial_wanted,
			"free_start": Session.free_start.to_dict(),  # (the setup screens' last choices, not necessarily this game's)
		},
		"screen": extra,
	}
	if dish != null:
		var game: StartConditions = dish.game_settings if dish.game_settings != null else StartConditions.new()
		var squares := DishGrid.squares_across(dish.radius, game.nutrient_resolution)
		data["dish"] = {
			"radius_um": dish.radius,
			"time_s": dish.time,
			"population": dish.population(),
			"bup_limit": dish.bup_limit,
			"stats": dish.population_stats(),
			"feed_density": dish.feed_density,
			"bloom_density": dish.bloom_density,
			"medium_thickness": game.medium_thickness,
			"upkeep_factor": game.upkeep_factor,
			"death_husks": game.death_husks,
			"plankton_husks": game.plankton_husks,
			"stationary_phase": game.stationary_phase,
			"husks": _husks(dish),
			"global_position": [dish.global_position.x, dish.global_position.y],
			"history": _history(dish),
			"patch_seed": dish.patch_seed,
			"nutrients_placed": dish.nutrients_placed,
			"sources": dish.sources.size(),
			"plankton": dish.plankton.size(),
			"watched": dish.watched,
			"layers_hidden": _layers_hidden(dish),
			"pick_mode": Dish.PickMode.keys()[dish.pick_mode],
			"births_refused": _births_refused(dish),
		}
		data["backend"] = backend(dish)
		data["nutrient"] = {
			"squares_across": squares,
			"max_across": game.nutrient_resolution,
			"square_um": 2.0 * dish.radius / squares,
			"diffusion": Biology.WATER_DIFFUSION / game.medium_thickness,
			"by_distance_from_centre": medium.get("by_distance", "not read"),
		}
		data["selected"] = _selected(dish, medium)
	data["constants"] = _constants()
	return JSON.stringify(data, "\t", false, true)  # (in the order written here: what is looked at first comes first)


## Where the bups are simulated: the setting (a hidden field the world ignores), where they run (the pooled GPU world, or the stub,
## which runs nothing), whether this machine can use the GPU at all, both devices' names, the governor's figures (the steps of the last
## iteration, `k`, the world step's length, `step_s`, and the world time the iteration covered) and the pool's (its capacities, and
## what of them is in use, which is what a step's cost follows), the syncs found unfinished (`syncs_unfinished`: submits the device
## returned from before it had finished, whose read back was waited for and read again), the
## payload's age behind the clock, and the pick latency.
static func backend(dish: Dish) -> Dictionary:
	var world := WorldClient.shared()
	var snap: Snapshot = world.latest() if world != null else Snapshot.new()
	var timing: Dictionary = snap.timing
	var shown: PayloadInfo = world.shown_payload() if world != null else null
	return {
		"running": "gpu" if world != null and world.can_simulate() else "cpu",
		"gpu_available": GpuSimBackend.available(),
		"gpu_device": world.device_name() if world != null else "",
		"main_device": RenderingServer.get_video_adapter_name(),
		"governor": {
			"k": timing.get("steps", 0),
			"step_s": timing.get("delta", 0.0),
			"iteration_world_s": float(timing.get("steps", 0)) * float(timing.get("delta", 0.0)),
			"duty": timing.get("duty", 0.0),
			"T_ITER_ms": Governor.T_ITER_MS,
			"step_ms_ema": timing.get("step_ms_ema", 0.0),
			"stretch": timing.get("stretch", 1.0),
			"step_cost_ms": timing.get("step_cost_ms", 0.0),
			"iteration_ms": timing.get("iteration_ms", 0.0),
			"rest_ms": timing.get("rest_ms", 0.0),
			"sync_ms": timing.get("sync_ms", 0.0),
			"record_ms": timing.get("record_ms", 0.0),
			"readback_ms": timing.get("readback_ms", 0.0),
			"answer_ms": timing.get("answer_ms", 0.0),
			"publish_ms": timing.get("publish_ms", 0.0),
			"lineage_ms": timing.get("lineage_ms", 0.0),
			"owed_s": timing.get("owed_s", 0.0),
			"dropped_s": timing.get("dropped_s", 0.0),
			"iterations": timing.get("iterations", 0),
			"refused_iteration": timing.get("refused_iteration", ""),
			"worker_queue": timing.get("worker_queue", 0),
			"lineage_queue": timing.get("lineage_queue", 0),
			"lineage_queue_bytes": timing.get("lineage_queue_bytes", 0),
			"lineage_behind_s": timing.get("lineage_behind_s", 0.0),
		},
		"memory": {
			"fraction": timing.get("memory_fraction", 0.0),
			"need_fraction": timing.get("memory_need_fraction", 0.0),
			"next_growth_bytes": timing.get("next_growth_bytes", 0),
			"warn_fraction": PoolLimits.WARN_FRACTION,
			"warning": PoolLimits.warning_state(timing),
			"machine": timing.get("machine", {}),
		},
		"pool": timing.get("pool", {}),
		"pool_in_use": timing.get("pool_in_use", {}),
		"pool_overflow": timing.get("overflow", 0),
		"syncs_unfinished": timing.get("syncs_unfinished", 0),
		"payload_behind_sim_s": snap.sim_time - shown.sim_time if shown != null else -1.0,
		"pick_latency_frames": world.pick_latency() if world != null else {"last": 0, "max": 0, "last_ms": 0.0},
		"pictures_last_second": world.picture_rate() if world != null else {},
		"time_process": Performance.get_monitor(Performance.TIME_PROCESS),
		"draw_slots": _draw_slots(dish),
	}


## The births this dish has had refused at the pool's edge, as the newest snapshot counts them (-1: the dish is not in the world).
static func _births_refused(dish: Dish) -> int:
	var world := WorldClient.shared()
	if world == null or dish.handle < 0:
		return -1
	var state: DishState = world.latest().dishes.get(dish.handle)
	return state.overflow if state != null else -1


## The bups' picture's instance slots: drawn (visible), capacity (allocated), and the bups alive.
static func _draw_slots(dish: Dish) -> Dictionary:
	var mesh := dish.drawing.bups_mesh
	if mesh == null or mesh.multimesh == null:
		return {"drawn": 0, "capacity": 0, "live": dish.population()}
	return {"drawn": mesh.multimesh.visible_instance_count, "capacity": mesh.multimesh.instance_count, "live": dish.population()}


## The nutrient as the simulation reads it now, for `report`: {"by_distance": the mean concentration at each of RIM_FRACTIONS of the
## radius, averaged over RIM_DIRECTIONS directions (where a ring or a step shows up), "at_selected": the concentration where the selected
## bup is}. Asked once of the world and waited for (MEDIUM_WAIT_FRAMES at most: {} if it does not answer); the screen's own reading
## (`Dish.nutrient_reading`) follows one point and answers a frame later, so it cannot read many points at once.
static func read_medium(dish: Dish, tree: SceneTree) -> Dictionary:
	var world := WorldClient.shared()
	if dish == null or dish.handle < 0 or world == null:
		return {}
	var points := PackedVector2Array()
	for fraction: float in RIM_FRACTIONS:
		for k in RIM_DIRECTIONS:
			points.append(Vector2.from_angle(TAU * k / RIM_DIRECTIONS) * dish.radius * fraction)
	var info := dish.bup_info(dish.selected.bup) if dish.has_bup(dish.selected.bup) else {}
	if info.has("pos"):
		points.append(info["pos"])
	var replies: Array[SimReply] = []
	for first in range(0, points.size(), GpuLayout.PROBES_MOST):
		var asked := PackedFloat32Array()
		for p in points.slice(first, first + GpuLayout.PROBES_MOST):
			asked.append_array([p.x, p.y, Dish.PROBE_SPEED, Dish.PROBE_SENSE])
		replies.append(world.probe(dish.handle, asked))
	for i in MEDIUM_WAIT_FRAMES:
		if replies.all(func(r: SimReply) -> bool: return r.is_done()):
			break
		await tree.process_frame
	var conc := PackedFloat32Array()
	for r in replies:
		var v: Variant = r.value()
		if not (r.is_done() and v is PackedFloat32Array):
			return {}
		for j in range(0, (v as PackedFloat32Array).size(), GpuLayout.PROBE_FLOATS):
			conc.append(v[j + 3])  # (a point's answer: the way up, x and y, the chance of steering up it, the concentration, the gradient's size)
	if conc.size() != points.size():
		return {}
	var by_distance := {}
	for f in RIM_FRACTIONS.size():
		var total := 0.0
		for k in RIM_DIRECTIONS:
			total += conc[f * RIM_DIRECTIONS + k]
		by_distance["%.3f" % RIM_FRACTIONS[f]] = total / RIM_DIRECTIONS
	var out := {"by_distance": by_distance}
	if info.has("pos"):
		out["at_selected"] = conc[conc.size() - 1]
	return out


## Writes the log (and the screenshot, when there is one) and prunes the folder. Returns the log's path, or "" if it could
## not be written.
static func write(text: String, screenshot: Image = null) -> String:
	if DirAccess.make_dir_recursive_absolute(directory) != OK:
		return ""
	var stem := _free_stem()
	var path := "%s/%s.log" % [directory, stem]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(text)
	file.close()
	if screenshot != null and not screenshot.is_empty():
		screenshot.save_png("%s/%s.png" % [directory, stem])
	prune()
	return path


## Removes the logs beyond the newest MAX_KEPT and those older than MAX_AGE_DAYS (their screenshots with them). Only files
## this made are looked at.
static func prune(now := Time.get_unix_time_from_system()) -> void:
	var stems := {}
	for name in DirAccess.get_files_at(directory):
		if name.begins_with(PREFIX) and (name.ends_with(".log") or name.ends_with(".png")):
			stems[name.get_basename()] = true
	var newest_first: Array = stems.keys()
	newest_first.sort()  # (the stamp in the name sorts by time)
	newest_first.reverse()
	var oldest_allowed := now - MAX_AGE_DAYS * 86400.0
	for i in newest_first.size():
		var stem: String = newest_first[i]
		var log_path := "%s/%s.log" % [directory, stem]
		var stamped := FileAccess.get_modified_time(log_path) if FileAccess.file_exists(log_path) else 0
		if i >= MAX_KEPT or stamped < oldest_allowed:
			for extension in [".log", ".png"]:
				DirAccess.remove_absolute("%s/%s%s" % [directory, stem, extension])


static func _window_size() -> Array:
	var size := DisplayServer.window_get_size()
	return [size.x, size.y]


## The log's name: the local date and time of `now` (Unix seconds) to the millisecond, so a later log's name sorts after an earlier one's.
## Second and millisecond come from the one reading: read apart, they can disagree as a second turns, and a log named with the second
## it left sorts as the oldest, which the next prune removes.
static func _free_stem(now := Time.get_unix_time_from_system()) -> String:
	var second := floori(now)
	var local := second + int(Time.get_time_zone_from_system()["bias"]) * 60
	var stamp := Time.get_datetime_string_from_unix_time(local, true).replace(":", "-").replace(" ", "_")
	return "%s%s-%03d" % [PREFIX, stamp, floori((now - second) * 1000.0)]


## The simulation's constants, with the long measured tables (the motion table) left as their length.
static func _constants() -> Dictionary:
	var out := {}
	var all := SimConstants.build()
	for key: String in all:
		var value: Variant = all[key]
		out[key] = "(%d numbers)" % value.size() if value is Array and value.size() > 12 else value
	return out


## The husks: how many the newest snapshot counts, and how many the layer draws (none: the pooled world publishes no picture of them).
static func _husks(dish: Dish) -> Dictionary:
	return {"count": dish.husk_count(), "drawn": 0}


## The dish's graph history: where it began, how many samples each part holds, and the newest figures.
static func _history(dish: Dish) -> Dictionary:
	var newest := {}
	for series: String in dish.history.fine:
		if not (dish.history.fine[series] as Array).is_empty():
			newest[series] = dish.history.fine[series][-1]
	return {
		"origin_s": dish.history.origin,
		"samples": dish.history.fine["pop"].size(),
		"whole_run_samples": dish.history.whole["pop"].size(),
		"whole_run_factor": dish.history.whole_factor,
		"version": dish.history.version,
		"newest": newest,
	}


static func _layers_hidden(dish: Dish) -> Array:
	var hidden := []
	for layer: String in Dish.Layer.keys():
		if not dish.layer_shown(Dish.Layer[layer]):
			hidden.append(layer)
	return hidden


static func _selected(dish: Dish, medium: Dictionary) -> Dictionary:
	var info := dish.bup_info(dish.selected.bup) if dish.has_bup(dish.selected.bup) else {}
	if not info.is_empty():  # (on the GPU path a bup's info comes a few frames after it is chosen, and goes as it dies)
		info["steering_reading"] = dish.bup_steering(dish.selected.bup)
		info["nutrient_here"] = medium.get("at_selected", "not read")
		return {"bup": info}
	if dish.selected.source != null:
		return {"source": dish.source_details(dish.selected.source)}
	if dish.selected.plankton != null:
		return {"plankton": dish.plankton_details(dish.selected.plankton)}
	if dish.selected.husk != Dish.NO_HUSK:
		return {"husk": dish.husk_details(dish.selected.husk)}
	return {}
