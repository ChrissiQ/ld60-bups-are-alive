extends SceneTree
## Two big dishes at once on the game screen at x10,000 (both grow to the limit): what each gets of the frame.
## On macOS:
## godot --path . --rendering-driver metal --position 6000,6000 -s tools/gpu/dishes_perf.gd -- [dishes] [seconds]

const PIPETTE_WAIT := 120  ## real seconds the pipette's answer is waited for


func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	var args := OS.get_cmdline_user_args()
	var count := int(args[0]) if args.size() > 0 else 2
	var seconds := float(args[1]) if args.size() > 1 else 60.0
	var start := StartConditions.new()
	start.bups = 250
	start.bup_limit = int(OS.get_environment("LIMIT")) if OS.get_environment("LIMIT") != "" else 100000
	start.radius = 90000.0
	start.nutrient_density = 4.0
	start.bloom_density = 2.0
	start.spread_founders()
	var m: Node = TestUtil.game_screen(self, start)
	for i in 3600:  # (the screen's _ready, its dish and the world's device come a few frames after the script starts)
		if m.is_node_ready() and m.dish != null and m.dish.handle >= 0:
			break
		await process_frame
	for i in 3600:
		if WorldClient.shared().status().get("ready", false):
			break
		await process_frame
	m.toolbar.set_paused(false)
	m.game.set_paused(false)
	m.game.speed = float(OS.get_environment("SPEED")) if OS.get_environment("SPEED") != "" else 10000.0
	for i in count - 1:
		m.game.add_dish(start)
	var t0 := Time.get_ticks_msec()
	var piped := OS.get_environment("PIPETTE") == "1"  # (PIPETTE=1: at 25 s the pipette takes the bups within 30 mm of the middle into a new dish, and the time to its answer is printed)
	var next := 10.0
	while (Time.get_ticks_msec() - t0) / 1000.0 < seconds:
		await process_frame
		var elapsed := (Time.get_ticks_msec() - t0) / 1000.0
		if piped and elapsed >= 25.0:
			piped = false
			await _pipette(m)
		if elapsed >= next:
			next += 10.0
			var line := "t=%.0fs achieved x%.0f fps %.0f" % [elapsed, m.game.achieved_speed, Engine.get_frames_per_second()]
			for d: Dish in m.game.dishes:
				line += " | %d bups sim-h %.1f" % [d.population(), d.time / 3600.0]
			var lo := 1e30
			var hi := -1e30
			for d: Dish in m.game.dishes:
				lo = minf(lo, d.time)
				hi = maxf(hi, d.time)
			print(line + " | clock spread %.0f s" % (hi - lo))
	quit(0)


## The pipette of the dish in view, its middle and radius 30 mm: waits for the simulation's answer (at most PIPETTE_WAIT real seconds) and prints how long it took from the ask until
## the new dish was in the game and in view. The game holds until the old dish is answered, so it is kept, and the dishes go on.
func _pipette(m: Node) -> void:
	var before: int = m.dish.population()
	var answers := []
	m.game.pipette_answered.connect(func(_source: Dish, receiver: Dish, moved: int) -> void: answers.append([receiver, moved, Time.get_ticks_msec()]))
	var started := Time.get_ticks_msec()
	var frames := 0
	m.game.pipette(m.dish, Vector2.ZERO, 30000.0)
	while answers.is_empty() and not m.game.pipetting.is_empty() and Time.get_ticks_msec() - started < PIPETTE_WAIT * 1000.0:
		await process_frame
		frames += 1
	if answers.is_empty():
		var why := "refused, or no bups in the circle" if m.game.pipetting.is_empty() else "no answer in %d s" % PIPETTE_WAIT
		print("PIPETTE: %d bups before, new dish false (%s, %d ms, %d frames)" % [before, why, Time.get_ticks_msec() - started, frames])
		return
	var made: Dish = answers[0][0]
	var some := made.bup_ids()
	print("PIPETTE: %d bups before, %d moved, new dish %s, answered %d ms (%d frames) after the ask, a moved bup has a family line of %d" % [before, answers[0][1], str(m.game.dishes.has(made) and m.dish == made), answers[0][2] - started, frames, made.lineage_chain(some[0]).size() if not some.is_empty() else 0])
	m._answer_old_dish("keep")
