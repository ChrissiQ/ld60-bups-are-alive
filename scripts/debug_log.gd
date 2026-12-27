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
static func report(view: DishView, scene: Node, extra: Dictionary, key_usec := 0, medium := {}) -> String:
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
	if view != null:
		var game: StartConditions = view.dish.game_settings if view.dish.game_settings != null else StartConditions.new()
		var squares := DishGrid.squares_across(view.dish.radius, game.nutrient_resolution)
		data["dish"] = {
			"radius_um": view.dish.radius,
			"time_s": view.dish.time,
			"population": view.dish.population(),
			"bup_limit": view.dish.bup_limit,
			"stats": view.dish.population_stats(),
			"feed_density": view.dish.feed_density,
			"bloom_density": view.dish.bloom_density,
			"medium_thickness": game.medium_thickness,
			"upkeep_factor": game.upkeep_factor,
			"death_husks": game.death_husks,
			"plankton_husks": game.plankton_husks,
			"stationary_phase": game.stationary_phase,
			"husks": _husks(view),
			"global_position": [view.global_position.x, view.global_position.y],
			"history": _history(view),
			"patch_seed": view.dish.patch_seed,
			"nutrients_placed": view.dish.nutrients_placed,
			"sources": view.dish.sources.size(),
			"plankton": view.dish.plankton.size(),
			"watched": view.dish.watched,
			"layers_hidden": _layers_hidden(view),
			"pick_mode": DishView.PickMode.keys()[view.pick_mode],
			"births_refused": _births_refused(view),
		}
		data["backend"] = backend(view)
		data["nutrient"] = {
			"squares_across": squares,
			"max_across": game.nutrient_resolution,
			"square_um": 2.0 * view.dish.radius / squares,
			"diffusion": Biology.WATER_DIFFUSION / game.medium_thickness,
			"by_distance_from_centre": medium.get("by_distance", "not read"),
		}
		data["selected"] = _selected(view, medium)
	data["constants"] = _constants()
	return JSON.stringify(data, "\t", false, true)  # (in the order written here: what is looked at first comes first)


## Where the bups are simulated: the setting (a hidden field the world ignores), where they run (the pooled GPU world, or the stub,
## which runs nothing), whether this machine can use the GPU at all, both devices' names, the governor's figures (the steps of the last
## iteration, `k`, the world step's length, `step_s`, and the world time the iteration covered) and the pool's (its capacities, and
## what of them is in use, which is what a step's cost follows), the syncs found unfinished (`syncs_unfinished`: submits the device
## returned from before it had finished, whose read back was waited for and read again), the
## payload's age behind the clock, and the pick latency.
static func backend(view: DishView) -> Dictionary:
	var world := WorldClient.shared()
	var snap: Snapshot = world.latest() if world != null else Snapshot.new()
	var timing := snap.timing
	var shown: PayloadInfo = world.shown_payload() if world != null else null
	return {
		"running": "gpu" if world != null and world.can_simulate() else "cpu",
		"gpu_available": GpuSimBackend.available(),
		"gpu_device": world.device_name() if world != null else "",
		"main_device": RenderingServer.get_video_adapter_name(),
		"governor": {
			"k": timing.steps,
			"step_s": timing.delta,
			"iteration_world_s": timing.steps * timing.delta,
			"duty": timing.duty,
			"T_ITER_ms": Governor.T_ITER_MS,
			"step_ms_ema": timing.step_ms_ema,
			"stretch": timing.stretch,
			"step_cost_ms": timing.step_cost_ms,
			"iteration_ms": timing.iteration_ms,
			"rest_ms": timing.rest_ms,
			"sync_ms": timing.sync_ms,
			"record_ms": timing.record_ms,
			"readback_ms": timing.readback_ms,
			"answer_ms": timing.answer_ms,
			"publish_ms": timing.publish_ms,
			"lineage_ms": timing.lineage_ms,
			"owed_s": timing.owed_s,
			"dropped_s": timing.dropped_s,
			"iterations": timing.iterations,
			"refused_iteration": timing.refused_iteration,
			"worker_queue": timing.worker_queue,
			"lineage_queue": timing.lineage_queue,
			"lineage_queue_bytes": timing.lineage_queue_bytes,
			"lineage_behind_s": timing.lineage_behind_s,
		},
		"memory": {
			"fraction": timing.memory_fraction,
			"need_fraction": timing.memory_need_fraction,
			"next_growth_bytes": timing.next_growth_bytes,
			"warn_fraction": PoolLimits.WARN_FRACTION,
			"warning": PoolLimits.warning_state(timing),
			"machine": timing.machine,
		},
		"pool": timing.pool,
		"pool_in_use": timing.pool_in_use,
		"pool_overflow": timing.overflow,
		"syncs_unfinished": timing.syncs_unfinished,
		"payload_behind_sim_s": snap.sim_time - shown.sim_time if shown != null else -1.0,
		"pick_latency_frames": world.pick_latency() if world != null else {"last": 0, "max": 0, "last_ms": 0.0},
		"pictures_last_second": world.picture_rate() if world != null else {},
		"time_process": Performance.get_monitor(Performance.TIME_PROCESS),
		"draw_slots": _draw_slots(view),
	}


## The births this dish has had refused at the pool's edge, as the newest snapshot counts them (-1: the dish is not in the world).
static func _births_refused(view: DishView) -> int:
	var world := WorldClient.shared()
	if world == null or view.dish.handle < 0:
		return -1
	var state: DishState = world.latest().dishes.get(view.dish.handle)
	return state.overflow if state != null else -1


## The bups' picture's instance slots: drawn (visible), capacity (allocated), and the bups alive.
static func _draw_slots(view: DishView) -> Dictionary:
	var mesh := view.drawing.bups_mesh
	if mesh == null or mesh.multimesh == null:
		return {"drawn": 0, "capacity": 0, "live": view.dish.population()}
	return {"drawn": mesh.multimesh.visible_instance_count, "capacity": mesh.multimesh.instance_count, "live": view.dish.population()}


## The nutrient as the simulation reads it now, for `report`: {"by_distance": the mean concentration at each of RIM_FRACTIONS of the
## radius, averaged over RIM_DIRECTIONS directions (where a ring or a step shows up), "at_selected": the concentration where the selected
## bup is}. Asked once of the world and waited for (MEDIUM_WAIT_FRAMES at most: {} if it does not answer); the screen's own reading
## (`Dish.nutrient_reading`) follows one point and answers a frame later, so it cannot read many points at once.
static func read_medium(view: DishView, tree: SceneTree) -> Dictionary:
	var world := WorldClient.shared()
	if view == null or view.dish.handle < 0 or world == null:
		return {}
	var points := PackedVector2Array()
	for fraction: float in RIM_FRACTIONS:
		for k in RIM_DIRECTIONS:
			points.append(Vector2.from_angle(TAU * k / RIM_DIRECTIONS) * view.dish.radius * fraction)
	var info := view.dish.bup_info(view.selected.bup) if view.dish.has_bup(view.selected.bup) else {}
	if info.has("pos"):
		points.append(info["pos"])
	var replies: Array[SimReply] = []
	for first in range(0, points.size(), GpuLayout.PROBES_MOST):
		var asked := PackedFloat32Array()
		for p in points.slice(first, first + GpuLayout.PROBES_MOST):
			asked.append_array([p.x, p.y, Dish.PROBE_SPEED, Dish.PROBE_SENSE])
		replies.append(world.probe(view.dish.handle, asked))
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
static func _husks(view: DishView) -> Dictionary:
	return {"count": view.dish.husk_count(), "drawn": 0}


## The dish's graph history: where it began, how many samples each part holds, and the newest figures.
static func _history(view: DishView) -> Dictionary:
	var newest := {}
	for series: String in view.dish.history.fine:
		if not (view.dish.history.fine[series] as Array).is_empty():
			newest[series] = view.dish.history.fine[series][-1]
	return {
		"origin_s": view.dish.history.origin,
		"samples": view.dish.history.fine["pop"].size(),
		"whole_run_samples": view.dish.history.whole["pop"].size(),
		"whole_run_factor": view.dish.history.whole_factor,
		"version": view.dish.history.version,
		"newest": newest,
	}


static func _layers_hidden(view: DishView) -> Array:
	var hidden := []
	for layer: String in DishView.Layer.keys():
		if not view.layer_shown(DishView.Layer[layer]):
			hidden.append(layer)
	return hidden


static func _selected(view: DishView, medium: Dictionary) -> Dictionary:
	var info := view.dish.bup_info(view.selected.bup) if view.dish.has_bup(view.selected.bup) else {}
	if not info.is_empty():  # (on the GPU path a bup's info comes a few frames after it is chosen, and goes as it dies)
		info["steering_reading"] = view.dish.bup_steering(view.selected.bup)
		info["nutrient_here"] = medium.get("at_selected", "not read")
		return {"bup": info}
	if view.selected.source != null:
		return {"source": view.source_details(view.selected.source)}
	if view.selected.plankton != null:
		return {"plankton": view.plankton_details(view.selected.plankton)}
	if view.selected.husk != DishPick.NO_HUSK:
		return {"husk": view.husk_details(view.selected.husk)}
	return {}
