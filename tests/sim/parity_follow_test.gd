extends SceneTree
## The windowed part of the info panel's follow (it keeps the selected bup in the middle of the stage), on the real pool at x10,000:
## the game screen itself (Main, free mode, on SimService's world), a bup selected and followed, and each frame where the bup is drawn
## that frame (between its place before and its place in the payload the dish's view drew, both read back from what the view holds, at
## the frame's share of the way) against the stage's middle, in screen pixels. Windowed only.
##
## Expected values [derived unless marked]:
## F  The bound: over 100 frames at x10,000, zoomed in to 2 px a µm, the followed bup is drawn within 2 px of the stage's middle
##    in every frame. StageInput.follow_selected puts the camera on DishView.bup_world_pos, which is where the frame draws the bup
##    (PayloadInfo.places and places_before at DishDrawing.share: the sim thread looks up the bups the dish asks after as it publishes, and
##    Main gives the view the frame's payload before it moves the camera), so the two differ by float rounding only: well under 0.01 px
##    [derived]. A frame drawn from a
##    payload published before the dish asked after the bup has no place for it; the 60 frames before the window leave none of those.
##    Frames are measured only while StageInput.following_id is the followed bup: if following stops because the bup died, the test selects
##    another living bup, follows it, waits until a picture carrying the bup's tracked place (`PayloadInfo.places`) is shown, and continues until 100 frames have been measured. If following stops
##    while the bup is still alive, or if the bup is missing from the picture while followed, the test fails.

var g: ParityGame
var main: Node


func _initialize() -> void:
	g = ParityGame.start(self, "parity_follow_test")
	if g == null:
		return
	var start := StartConditions.new()
	start.radius = 3000.0
	start.bups = 200
	start.bup_limit = 2000
	start.nutrient_density = 32.0
	main = TestUtil.game_screen(self, start)
	_run()


func _run() -> void:
	if not await g.world_ready(false):
		TestUtil.show(false, "the world's device was made")
		TestUtil.finish(self, "OK parity_follow_test")
		return
	await g.wait_until(func() -> bool: return main.dish != null)
	var dish: Dish = main.dish
	var view: DishView = main.view
	await g.wait_shown(view)
	await g.wait_picture(view)
	await g.settle()
	var ids := dish.bup_ids()
	var id: int = ids[ids.size() / 2] if not ids.is_empty() else -1
	if id < 0:
		TestUtil.show(false, "F a bup to follow (the dish has none in the family tree)")
		TestUtil.finish(self, "OK parity_follow_test")
		return
	view.selected.bup = id
	main.camera.zoom = Vector2.ONE * 2.0
	main.stage_input.toggle_follow()
	main.toolbar.set_paused(false)  # (presses the last play speed's button, x1: the speed is set after it)
	main.game.set_paused(false)
	main.game.speed = 10000.0
	for f in 60:
		await process_frame
	var errors: Array = []
	var missing := 0
	var between := 0
	var followed := 1
	var stopped_alive := false
	var waiting_for_picture := false
	var waited := 0
	while errors.size() + missing < 100 and waited < 600:
		await process_frame
		waited += 1
		if main.stage_input.following_id != id:
			if dish.has_bup(id):
				stopped_alive = true
				break
			var alive := dish.bup_ids()
			if alive.is_empty():
				break
			id = alive[alive.size() / 2]
			view.selected.bup = id
			main.stage_input.toggle_follow()
			followed += 1
			waiting_for_picture = true
			continue
		if waiting_for_picture:
			var p: PayloadInfo = view.drawing.view.payload() if view.drawing.view != null else null
			if p == null or not p.places.has(id):
				continue
			waiting_for_picture = false
		var at: Variant = _drawn_at(view, id)
		var t := view.drawing.share()
		between += 1 if t > 0.0 and t < 1.0 else 0
		if at == null:
			missing += 1
			continue
		var zoom: float = main.camera.zoom.x
		var shift: Vector2 = main.stage_input._centre_shift(main.stage.get_global_rect(), main.get_viewport_rect().size)
		var centre: Vector2 = main.camera.position + shift / zoom
		errors.append(((view.global_position + (at as Vector2)) - centre).length() * zoom)
	errors.sort()
	var worst: float = errors[-1] if not errors.is_empty() else INF
	print("     x10,000 (achieved x%.0f): followed %d bup(s) (last %d), the drawn bup off the stage's middle by median %.1f px, p95 %.1f px, worst %.1f px; %d frames it was not in the picture; %d frames drawn between pictures" % [g.world.latest().achieved_speed, followed, id, errors[errors.size() / 2] if not errors.is_empty() else -1.0, errors[int(errors.size() * 0.95)] if not errors.is_empty() else -1.0, worst, missing, between])
	TestUtil.show(g.world.latest().achieved_speed >= 5000.0, "the game runs at x10,000 (achieved x%.0f)" % g.world.latest().achieved_speed)
	TestUtil.show(not stopped_alive, "following stayed on while bup %d lived" % id)
	TestUtil.show(id >= 0 and main.stage_input.following_id == id and missing == 0 and errors.size() >= 100 and worst <= 2.0, "F the followed bup stays within 2 px of the stage's middle over 100 frames at x10,000 (worst %.1f px, %d missing, %d frames, %d bups followed)" % [worst, missing, errors.size(), followed])
	TestUtil.finish(self, "OK parity_follow_test")


## Where bup `id` is drawn this frame (dish-local): the share of the way the frame draws at (DishDrawing.share) from its place before to its
## place in the payload the dish's view drew, both read from what the view holds (the shared textures, or the bytes handed over); null when
## it is not there.
func _drawn_at(shown: DishView, id: int) -> Variant:
	var view := shown.drawing.view
	if view == null:
		return null
	var t := shown.drawing.share()
	var p := view.payload()
	if p != null and not p.bytes.is_empty():  # (handed over as bytes, with no ids: the place the payload gives the bup, if a texel of what was handed holds it)
		var at: Variant = p.places.get(id)
		for k in p.count:
			if at != null and p.bytes.decode_float(k * GpuLayout.PAYLOAD_BYTES) == at.x and p.bytes.decode_float(k * GpuLayout.PAYLOAD_BYTES + 4) == at.y:
				var was := Vector2(p.prev_bytes.decode_float(k * GpuLayout.PV_BYTES), p.prev_bytes.decode_float(k * GpuLayout.PV_BYTES + 4))
				return _between(was, Vector2(at.x, at.y), t)
		return null
	var imports: Dictionary = view._imports
	if p == null or p.texture_index < 0 or not imports.has("payload") or not imports.has("ids"):
		return null
	var pay: RID = imports["payload"]["rids"][p.texture_index]
	var idt: RID = imports["ids"]["rids"][p.texture_index]
	var got := [PackedByteArray(), PackedByteArray()]
	RenderingServer.call_on_render_thread(func() -> void:
		var rd := RenderingServer.get_rendering_device()
		got[0] = rd.texture_get_data(pay, 0)
		got[1] = rd.texture_get_data(idt, 0))
	var lo := id & 0xFFFFFFFF
	var hi := (id >> 32) & 0xFFFFFFFF
	for k in mini(p.count, (got[1] as PackedByteArray).size() / GpuLayout.IDS_BYTES):
		var o := k * GpuLayout.IDS_BYTES
		if got[1].decode_u32(o + GpuLayout.IDT_LO * 4) == lo and got[1].decode_u32(o + GpuLayout.IDT_HI * 4) == hi:
			var was := Vector2(got[1].decode_float(o + GpuLayout.IDS_PREV_X * 4), got[1].decode_float(o + GpuLayout.IDS_PREV_Y * 4))
			return _between(was, Vector2(got[0].decode_float(k * GpuLayout.PAYLOAD_BYTES), got[0].decode_float(k * GpuLayout.PAYLOAD_BYTES + 4)), t)
	return null


## `t` of the way from `was` to `here`, as the view's kernels draw it (`place_at`, gpu/src/include/view.glsl).
static func _between(was: Vector2, here: Vector2, t: float) -> Vector2:
	return here if t >= 1.0 else was * (1.0 - t) + here * t
