class_name ParityGame
extends RefCounted
## The game's own stack on the real pooled world, for the windowed parity tests (tests/sim/parity_*_test.gd: each runs the game's screen on the pool and checks it against a
## recorded fixture, tools/gpu/golden/parity, made by the game's earlier CPU simulation, the one the pooled world replaced):
## SimService's world (GpuSimBackend, its sim thread and LineageStore), DishView nodes in the tree drawing from the shared
## textures, a camera, and the frames the game's Main would give them. A test drives a DishView as the screen does (strike, edits, picks) and
## reads the pool behind it through `inspect` (a call on the sim thread between iterations).
##
## - A dish sits at `place`: PLACE by default, away from the world's origin, where the game's screen has every dish: a conversion between the
##   screen's world and the dish that is left out or made twice shows only there. A test comparing reads with a fixture to 1e-4 puts it at the origin: a world coordinate is a float32,
##   whose step at 4e5 µm is 0.03 µm, which moves a read on a cloud's flank by up to 0.2% (measured: point (1524, 247) of the fixture).
## - `frame` tells the world the speed and pause each frame with the frame's real length (Main._advance_world's call).
## - `settle` waits until the sim thread has drained what was sent and the workers have done what that queued (the LineageStore lags
##   the pool by the lineage worker's queue): a check of the store against the pool is made paused and settled.
## - `fixture_dish` loads the fixture state (tools/gpu/golden/parity: 20,000 bups, its nutrient grid and 60 clouds, radius 3000,
##   100 grid squares across) as a dish of the world, paused, and checks that the pool holds it word for word before any test reads it.
## - `total` is the dish's nutrient as the fixture counted it: the grid and the deposits waiting for it (energy: concentration
##   times the cell's area) and the live clouds' mass.

const FIXTURES := "res://tools/gpu/golden/parity/"
const FIXTURE_RADIUS := 3000.0
const FIXTURE_SEED := 5
const FIXTURE_BUPS := 20000
const FIXTURE_RECORD_BYTES := 112  ## a record as the fixture's file holds it: the format it was recorded in, which the file keeps (fixture_records)
const PLACE := Vector2(4.0e5, 0.0)  ## the dish's centre in the world, far enough from the origin that a missed conversion cannot pass
const FRAME := 1.0 / 60.0
const WAIT_FRAMES := 3600

var tree: SceneTree
var world: WorldClient
var camera: Camera2D
var holder: Node2D  ## the nodes a test adds (added to the root while the test starts: the root takes no child later)
var frames := 0
var _last_usec := 0  ## when the last frame was told to the world (its real length is what the world is told, as Main tells it)
var place := PLACE  ## where the next dish is put


## The gate (SimHarness.begin: headless prints SKIP and quits) and the world. Null when the test must stop.
static func start(p_tree: SceneTree, test_name: String) -> ParityGame:
	if not SimHarness.begin(p_tree, test_name, "the pooled core (SimCore)"):
		return null
	SimConstants.apply()
	var g := ParityGame.new()
	g.tree = p_tree
	g.world = WorldClient.shared()
	g.holder = Node2D.new()
	p_tree.root.add_child(g.holder)
	g.camera = Camera2D.new()
	g.holder.add_child(g.camera)
	return g


## Waits for the sim thread to be ready (the world's device made and its kernels built), the test's camera current unless the test runs a
## screen with its own (`own_camera` false). False when it failed.
func world_ready(own_camera := true) -> bool:
	await tree.process_frame
	if own_camera:
		camera.make_current()
	var backend: Variant = world.backend
	for i in WAIT_FRAMES:
		var st: Dictionary = backend.status()
		if st.get("ready", false):
			return st.get("alive", false)
		await frame()
	return false


## One frame: the world is told the speed and whether it stands still, as Main does once a frame.
func frame(speed := 1.0, paused := true) -> void:
	var now := Time.get_ticks_usec()
	var dt := clampf((now - _last_usec) / 1e6, 0.0, Governor.MAX_FRAME_SECONDS) if _last_usec > 0 else FRAME
	_last_usec = now
	world.set_time(speed, paused, dt)
	await tree.process_frame
	frames += 1


func run_frames(n: int, speed := 1.0, paused := true) -> void:
	for i in n:
		await frame(speed, paused)


## Frames at `speed` until the dish's clock (its newest snapshot's: what the screen has seen) passes `seconds` more, then paused and settled.
## The world runs no faster than its iterations allow, whatever the frames claim, so a test waits for the world's time, not for frames.
func run_for(d: DishView, seconds: float, speed: float) -> void:
	var until := d.dish.time + seconds
	for i in WAIT_FRAMES * 4:
		if d.dish.time >= until:
			break
		await frame(speed, false)
	await settle()


## The longest world step (s) the governor may take at `speed` now: the shortest one on this display times the stretch the last iteration
## ran with (1 while the machine keeps up with steps of a display frame of simulated time).
func step_bound(speed: float) -> float:
	var snap := world.latest()
	var stretch := snap.timing.stretch if snap != null else 1.0
	return minf(Governor.MAX_STEP, Governor.shortest_step(speed, world.display_ms) * maxf(stretch, 1.0))


## Frames (paused unless `speed` > 0 and `paused` false) until `done` returns true; false when `most` frames pass first.
func wait_until(done: Callable, most := WAIT_FRAMES, speed := 1.0, paused := true) -> bool:
	for i in most:
		if done.call():
			return true
		await frame(speed, paused)
	return done.call()


## The value of a reply, frames passing (paused) until it is done.
func reply_value(reply: SimReply, speed := 1.0, paused := true) -> Variant:
	if reply == null:
		return null
	for i in WAIT_FRAMES:
		if reply.is_done():
			break
		await frame(speed, paused)
	return reply.value()


## `call(core: SimCore, rows: handle -> core row)` on the sim thread between iterations; its value.
func inspect(call: Callable) -> Variant:
	return await reply_value(world.inspect(call))


## Waits until the sim thread has done everything sent before and the workers have nothing queued, then a few frames (the
## snapshot that shows it).
func settle(speed := 1.0, paused := true) -> void:
	await reply_value(world.inspect(func(_core: SimCore, _rows: Dictionary) -> int: return 0), speed, paused)
	var thread: Variant = world.backend.get("thread")
	for i in WAIT_FRAMES:
		if thread == null or thread.queued() == 0:
			break
		await frame(speed, paused)
	await run_frames(3, speed, paused)


## Paused, a dish's questions (WorldClient.ask: tracked bups, probes, husks) are answered by the pass the command that asks them brings. A
## frame (DishView._process sends what it asks), then a pass of no steps after it (an `inspect`), then a few frames: the snapshot then carries
## the answers to what the dish asks now.
func answer_now() -> void:
	await frame()
	await reply_value(world.inspect(func(_core: SimCore, _rows: Dictionary) -> int: return 0))
	await run_frames(2)


## A DishView node at PLACE, in the tree, struck from `start` with `seed_value` (paused), once a snapshot shows it.
func strike(start: StartConditions, seed_value := 1, number := 1) -> DishView:
	var d := DishView.new()
	d.dish.number = number
	holder.add_child(d)
	d.global_position = place
	d.dish.set_seed(seed_value)
	d.dish.strike(start)
	await wait_shown(d)
	return d


## A DishView node at PLACE for a dish this test adds to the world itself (`spec`: founders, grid, settings), as `strike` makes one.
func add(spec: DishSpec) -> DishView:
	var d := DishView.new()
	d.dish.number = spec.number
	holder.add_child(d)
	d.global_position = place
	d.dish.radius = spec.radius
	d.dish.game_settings = StartConditions.new()
	d.dish.game_settings.take_game_from(spec.to_dict())
	d.dish.bup_limit = spec.bup_limit
	d.dish.feed_density = spec.feed_density
	d.dish.bloom_density = spec.bloom_density
	d.dish.patch_seed = spec.patch_seed
	d.dish.handle = world.add_dish(spec)
	d.dish.begin_at(world.latest().sim_time)
	await wait_shown(d)
	return d


## Frames until a snapshot shows the dish (its state).
func wait_shown(d: DishView) -> bool:
	return await wait_until(func() -> bool: return d.dish._state != null and d.dish.handle >= 0)


## Frames until the dish's picture is drawn from a publish of the world at its present time (the view made, the shown payload the
## dish's and at least as new as the snapshot's clock).
func wait_picture(d: DishView) -> bool:
	return await wait_until(func() -> bool:
		var p := world.shown_payload()
		return d.drawing.view != null and p != null and p.dish == d.dish.handle and p.sim_time >= world.latest().sim_time and d.drawing.view.payload().seq == p.seq)


## The camera on the dish: centred, `zoom` screen pixels to the µm.
func look_at(d: DishView, zoom: float) -> void:
	camera.position = d.global_position
	camera.zoom = Vector2.ONE * zoom


## The dish as the pool holds it now (SimCore.gather: a blocking read on the sim thread).
func gather(d: DishView) -> DishBlob:
	var handle := d.dish.handle
	return await inspect(func(core: SimCore, rows: Dictionary) -> DishBlob: return core.gather(rows[handle]) if rows.has(handle) else null)


## The core's row of a dish (-1 when the world does not run it).
func core_row(d: DishView) -> int:
	var handle := d.dish.handle
	return await inspect(func(_core: SimCore, rows: Dictionary) -> int: return rows.get(handle, -1))


## The nutrient in a gathered dish, in energy: the grid and the deposits waiting for it (each cell's concentration times its area) and
## the live clouds' mass.
static func total(blob: DishBlob) -> float:
	return grid_total(blob) + clouds_total(blob)


static func grid_total(blob: DishBlob) -> float:
	var n := int(sqrt(blob.conc.size()))
	var spacing := 2.0 * float(blob.spec["radius"]) / n
	var sum := 0.0
	for c in blob.conc.size():
		sum += blob.conc[c] + deposit(blob, c)
	return sum * spacing * spacing


## What waits in cell `c`'s deposits (a concentration: FIX20 of DPHI and DPLO).
static func deposit(blob: DishBlob, c: int) -> float:
	if blob.dplo.size() < (c + 1) * 4:
		return 0.0
	return float(blob.dphi.decode_u32(c * 4)) * 4096.0 + float(blob.dplo.decode_u32(c * 4)) * 9.5367431640625e-7


static func clouds_total(blob: DishBlob) -> float:
	var sum := 0.0
	for k in blob.clouds.size() / 8:
		sum += blob.clouds[k * 8 + 2]
	return sum


## The grid squares across the gathered dish's grid and their spacing.
static func grid_of(blob: DishBlob) -> Vector2:
	var n := int(sqrt(blob.conc.size()))
	return Vector2(n, 2.0 * float(blob.spec["radius"]) / n)


# ---- the fixture ---------------------------------------------------------------------------------------------------------------

static func gz(file: String) -> PackedByteArray:
	var f := FileAccess.open_compressed(FIXTURES + file, FileAccess.READ, FileAccess.COMPRESSION_GZIP)
	return f.get_buffer(f.get_length()) if f != null else PackedByteArray()


static func text(file: String) -> String:
	return FileAccess.get_file_as_string(FIXTURES + file)


static var _fixture_ids := PackedInt64Array()


## The fixture's id `id` (the fixture's own ids, a bare counter) as the id it has in the pool: the fixture's dish is the first one of a fresh
## world, whose founders take the world's ids 1, 2, ... in record order.
static func pooled_id(_number: int, id: int) -> int:
	if _fixture_ids.is_empty():
		var recs := fixture_records(_number)
		for i in recs.size() / GpuLayout.RECORD_BYTES:
			_fixture_ids.append(GpuLayout.id_of(recs, i))
	var at := _fixture_ids.find(id)
	return at + 1 if at >= 0 else -1


## The fixture's records in the record's current layout (the founders' ids are the world's: the core gives them out when the dish is
## added). The file holds them as they were recorded, FIXTURE_RECORD_BYTES each: the current record's first words, in the same places;
## the words added since are 0, as a founder has them.
static func fixture_records(_number: int) -> PackedByteArray:
	var file := gz("state_records.bin.gz")
	var added := PackedByteArray()
	added.resize(GpuLayout.RECORD_BYTES - FIXTURE_RECORD_BYTES)
	var out := PackedByteArray()
	for i in file.size() / FIXTURE_RECORD_BYTES:
		out.append_array(file.slice(i * FIXTURE_RECORD_BYTES, (i + 1) * FIXTURE_RECORD_BYTES))
		out.append_array(added)
	return out


## The fixture's clouds as pool slots (x, y, mass, variance, cut; the row word and the list words the core fills).
static func fixture_clouds() -> PackedFloat32Array:
	var five := gz("state_field_puffs.bin.gz").to_float32_array()
	var out := PackedFloat32Array()
	for k in five.size() / 5:
		out.append_array(five.slice(k * 5, k * 5 + 5))
		out.append_array(PackedFloat32Array([1.0, 0.0, 0.0]))
	return out


## The fixture's state as dish `number` (paused): its 20,000 bups as founders (so the LineageStore has their records), no feed, no bloom,
## its grid and clouds put in its field block, the field's picture of the reads and the clouds' lists made as a step makes them. Returns
## the DishView and a line naming what is not as the fixture holds it ("" when the pool holds it word for word).
func fixture_dish(number := 1) -> Array:
	var spec := DishSpec.new()
	spec.number = number
	spec.radius = FIXTURE_RADIUS
	spec.nutrient_resolution = StartConditions.MIN_NUTRIENT_RESOLUTION
	spec.bup_limit = FIXTURE_BUPS + 1000
	spec.seed = FIXTURE_SEED
	spec.nutrient_density = 0.0
	spec.feed_density = 0.0
	spec.bloom_density = 0.0
	spec.founders = fixture_records(number)
	var d: DishView = await add(spec)
	var conc := gz("state_field_conc.bin.gz").to_float32_array()
	var clouds := fixture_clouds()
	var handle := d.dish.handle
	await inspect(func(core: SimCore, rows: Dictionary) -> int:
		var cr: int = rows[handle]
		core.set_field(cr, conc)
		core._append_slots("PUFF", GpuLayout.WD_CLOUD_SLOTS, clouds, cr)
		var ds := core.dstate_row(cr)
		ds.encode_u32(GpuLayout.DS_CLOUD_SLOTS * 4, clouds.size() / 8)
		core._set_ds_row(cr, ds)
		core._run_list(func(cl: int) -> void:
			core._disp(cl, "pool_snapshot", SimCore._groups(core.arena.square_top))
			core._disp(cl, "pool_grad", SimCore._groups(core.arena.square_top))
			core._record_lists(cl, SimCore._groups(maxi(core._wd(GpuLayout.WD_CLOUD_SLOTS), 64))))
		return 0)
	var blob: DishBlob = await gather(d)
	var problem := ""
	if blob == null:
		problem = "no dish"
	elif blob.records != spec.founders:
		problem = "records differ (%d bytes against %d)" % [blob.records.size(), spec.founders.size()]
	elif blob.conc != conc:
		problem = "the grid differs"
	elif blob.clouds.size() != clouds.size():
		problem = "%d clouds, the fixture %d" % [blob.clouds.size() / 8, clouds.size() / 8]
	else:
		for k in clouds.size() / 8:
			for j in 5:
				if blob.clouds[k * 8 + j] != clouds[k * 8 + j]:
					problem = "cloud %d word %d differs" % [k, j]
	return [d, problem]
