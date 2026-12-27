extends SceneTree
## Run: godot --headless --path . -s tests/command_queue_test.gd
## The command queue, replies and the main thread's door to the simulation, with the processor's stub
## backend and the test double; no device.
##
## Expected values [derived from the classes' contracts]:
##  - CommandQueue: three pushes drain as a, b, c, and the queue is empty after; two writer threads of 1,000 commands each arrive all
##    2,000, each writer's in its own order; a reader waiting in `wait` wakes on a push. After 10,000 pushes drained with no wait (a
##    running sim thread drains between iterations without waiting), one `wait` returns at once and the next sleeps until a push 60 ms
##    later (40 ms or more) [derived: a push posts only when no post is waiting, so 9,999 earlier pushes leave one post and one wait returns at once].
##  - SimCommand: 18 classes; SimThread._handle and FakeWorld.submit each have a branch for every one (read in their text,
##    comments left out: `_handle` needs a GPU); RemoveDish, Freeze, Resize, SetParams and Inspect may make room, the other 13 not.
##  - SimReply: not done and null at first; `complete(v)` makes it done with v; a second complete changes nothing; an error comes back.
##  - CpuSimBackend: cannot simulate; no device name (""); a command's reply is done at once with null and no error; the snapshot is empty
##    (seq 0, no dishes); no view source.
##  - WorldClient on the stub: add_dish returns distinct handles, and none is ever given out again: a handle given back by remove_dish or
##    by freeze is not returned by the next three add_dish, and the dish's ask is let go; a freeze's reply is done at once (null); a
##    pipette reserves a handle of its own; set_time, ask and set_view send nothing back; `poll` emits nothing for the stub's empty
##    snapshot.
##  - WorldClient on FakeSimBackend: the commands reach the backend in call order with their arguments (add_dish's handle and a
##    copy of its spec; set_time's speed, pause and frame; ask's questions; set_view's handle); set_view, set_params and edit_world send
##    copies, which a later change of the caller's object does not reach; a reply scripted at 2 frames is done after
##    2 ticks; a served snapshot with seq 1 is emitted once by `poll`, and a refused dish's handle is let go of, emitted, and never given out
##    again. A refusal carried again by a later snapshot (the worker carries one until a snapshot with it is acknowledged) is emitted
##    once, and one of a dish already removed is not emitted; neither lets another dish's handle go.
##  - SimService (the autoload): headless, its world runs on the stub (cannot simulate); `use_backend` swaps in the fake.


func _initialize() -> void:
	_queue_order()
	_queue_threads()
	_queue_wait()
	_queue_posts()
	_reply()
	_every_command_is_handled()
	_commands_that_make_room()
	_stub()
	_client_on_stub()
	_client_on_fake()
	_service()
	TestUtil.finish(self, "COMMAND QUEUE TEST OK")


func _queue_order() -> void:
	var q := CommandQueue.new()
	var sent: Array[SimCommand] = [SimCommand.RemoveDish.new(1), SimCommand.RemoveDish.new(2), SimCommand.RemoveDish.new(3)]
	for cmd in sent:
		q.push(cmd)
	TestUtil.check(q.size() == 3, "three queued")
	TestUtil.check(q.drain() == sent, "drained in push order")
	TestUtil.check(q.drain().is_empty() and q.size() == 0, "empty after a drain")


func _queue_threads() -> void:
	var q := CommandQueue.new()
	var writers: Array[Thread] = []
	for w in 2:
		var t := Thread.new()
		t.start(func() -> void:
			for i in 1000:
				q.push(SimCommand.IdsAt.new(w, PackedInt32Array([i]))))
		writers.append(t)
	var got: Array[SimCommand] = []
	while got.size() < 2000:
		got.append_array(q.drain())
		OS.delay_usec(50)
	for t in writers:
		t.wait_to_finish()
	got.append_array(q.drain())
	var next := [0, 0]
	var in_order := true
	for c: SimCommand.IdsAt in got:  # (`seq` is the writer, the index its place)
		if c.indices[0] != next[c.seq]:
			in_order = false
		next[c.seq] = c.indices[0] + 1
	TestUtil.check(got.size() == 2000 and in_order, "two writers: all 2,000 arrive, each writer's in order (got %d, in order %s)" % [got.size(), in_order])


func _queue_wait() -> void:
	var q := CommandQueue.new()
	var woke := [false]
	var t := Thread.new()
	t.start(func() -> void:
		q.wait()
		woke[0] = true)
	OS.delay_msec(20)
	var before: bool = woke[0]
	q.push(SimCommand.SaveAll.new())
	t.wait_to_finish()
	TestUtil.check(not before and woke[0], "a waiting reader sleeps until a push wakes it")


func _queue_posts() -> void:
	var q := CommandQueue.new()
	for i in 10000:
		q.push(SimCommand.SaveAll.new())
	q.drain()
	q.wait()  # (the one post the pushes left)
	var late := Thread.new()
	late.start(func() -> void:
		OS.delay_msec(60)
		q.push(SimCommand.RemoveDish.new(1)))
	var t0 := Time.get_ticks_usec()
	q.wait()
	var waited_ms := (Time.get_ticks_usec() - t0) / 1000.0
	late.wait_to_finish()
	var got := q.drain()
	TestUtil.check(waited_ms >= 40.0 and got.size() == 1 and got[0] is SimCommand.RemoveDish, "after 10,000 pushes drained without a wait, the second wait sleeps until the next push (%.1f ms)" % waited_ms)


func _reply() -> void:
	var r := SimReply.new()
	TestUtil.check(not r.is_done() and r.value() == null, "a new reply is not done")
	r.complete(7)
	TestUtil.check(r.is_done() and r.value() == 7 and r.error() == "", "complete(7): done with 7")
	r.complete(8, "late")
	TestUtil.check(r.value() == 7 and r.error() == "", "a second complete changes nothing")
	var e := SimReply.new()
	e.complete(null, "refused")
	TestUtil.check(e.is_done() and e.error() == "refused", "an error comes back")


## The classes of SimCommand: name -> script.
func _command_classes() -> Dictionary:
	var out := {}
	var constants := (SimCommand as GDScript).get_script_constant_map()
	for key: String in constants:
		if constants[key] is GDScript and (constants[key] as GDScript).get_base_script() == SimCommand:
			out[key] = constants[key]
	return out


func _every_command_is_handled() -> void:
	var classes := _command_classes()
	TestUtil.check(classes.size() == 18, "SimCommand has 18 commands (%d: %s)" % [classes.size(), classes.keys()])
	var bodies := {"SimThread._handle": _body("res://scripts/sim/sim_thread.gd", "func _handle("), "FakeWorld.submit": _body("res://tests/fakes/fake_world.gd", "func submit(")}
	for where: String in bodies:
		var missing := classes.keys().filter(func(key: String) -> bool: return RegEx.create_from_string("(?m)^[^#\\n]*\\bis SimCommand\\.%s\\b" % key).search(bodies[where]) == null)
		TestUtil.check(missing.is_empty(), "%s has a branch for every command (missing %s)" % [where, missing])


## The text of a script's function that begins with `head`, up to the next function.
func _body(path: String, head: String) -> String:
	var text := FileAccess.get_file_as_string(path)
	var from := text.find(head)
	return text.substr(from, text.find("\nfunc ", from) - from) if from >= 0 else ""


func _commands_that_make_room() -> void:
	var makes := []
	var classes := _command_classes()
	var made: Array[SimCommand] = [SimCommand.AddDish.new(1, null), SimCommand.RemoveDish.new(1), SimCommand.Freeze.new(1), SimCommand.Thaw.new(1, null),
		SimCommand.Pipette.new(1, Vector2.ZERO, 1.0, 2), SimCommand.Resize.new(1, 1.0), SimCommand.SetParams.new(1, null), SimCommand.EditWorld.new(1, null),
		SimCommand.SetTime.new(1.0, false, 0.0), SimCommand.SetView.new(null), SimCommand.Ask.new(1, null), SimCommand.SaveAll.new(), SimCommand.Inspect.new(Callable()),
		SimCommand.WorldSeed.new(1), SimCommand.Probe.new(1, PackedFloat32Array()), SimCommand.IdsAt.new(1, PackedInt32Array()), SimCommand.DiscardFrozen.new(1), SimCommand.BeginGame.new(0.0)]
	for cmd in made:
		classes.erase(SimCommand.name_of(cmd))
		if cmd.may_make_room():
			makes.append(SimCommand.name_of(cmd))
	TestUtil.check(classes.is_empty() and makes == ["RemoveDish", "Freeze", "Resize", "SetParams", "Inspect"], "the commands that may make room (%s; not looked at: %s)" % [makes, classes.keys()])
	TestUtil.check(SimCommand.name_of(SimCommand.new()) == "a command" and not SimCommand.new().may_make_room(), "a command of no class has no name")


func _stub() -> void:
	var b := CpuSimBackend.new()
	TestUtil.check(not b.can_simulate() and b.device_name() == "", "the stub cannot simulate and names no device")
	var r := SimReply.new()
	b.submit(SimCommand.Freeze.new(1, r))
	TestUtil.check(r.is_done() and r.value() == null and r.error() == "", "the stub completes a reply at once with nothing")
	var s := b.latest()
	TestUtil.check(s.seq == 0 and s.dishes.is_empty(), "the stub's snapshot is empty")
	b.shutdown()


## One question: the share of bups at 30 µm/s or more.
func _fast() -> DishQuestions:
	var q := DishQuestions.new()
	q.fractions = {"fast": ["speed", 30.0]}
	return q


func _client_on_stub() -> void:
	var w := WorldClient.new(CpuSimBackend.new())
	var emitted := [0]
	w.snapshot_changed.connect(func(_s: Snapshot) -> void: emitted[0] += 1)
	w.set_time(1.0, false, 1.0 / 60.0)
	var a := w.add_dish(DishSpec.new())
	var b := w.add_dish(DishSpec.new())
	TestUtil.check(a > 0 and b > 0 and a != b, "add_dish returns distinct handles (got %d, %d)" % [a, b])
	w.ask(a, _fast())
	w.remove_dish(a)
	var handed := [w.add_dish(DishSpec.new()), w.add_dish(DishSpec.new()), w.add_dish(DishSpec.new())]
	TestUtil.check(not handed.has(a) and not w._asked.has(a), "a handle given back by remove_dish is never given out again, and its ask is let go (got %s)" % [handed])
	w.ask(b, _fast())
	var fr := w.freeze(b)
	TestUtil.check(fr.is_done() and fr.value() == null, "a freeze on the stub is done at once")
	handed = [w.add_dish(DishSpec.new()), w.add_dish(DishSpec.new()), w.add_dish(DishSpec.new())]
	TestUtil.check(not handed.has(b) and not w._asked.has(b), "a handle given back by freeze is never given out again, and its ask is let go (got %s)" % [handed])
	var live: int = handed[2]
	var before := w.handles()
	var pr := w.pipette(live, Vector2.ZERO, 100.0)
	TestUtil.check(pr.is_done() and w.handles().size() == before.size() + 1, "a pipette reserves a handle of its own (%s -> %s)" % [before, w.handles()])
	w.set_view(live, ViewRequest.new())
	w.poll()
	TestUtil.check(emitted[0] == 0, "poll emits nothing for the stub's empty snapshot")


func _client_on_fake() -> void:
	var fake := FakeSimBackend.new()
	var w := WorldClient.new(fake)
	var spec := DishSpec.new()
	spec.number = 4
	var handle := w.add_dish(spec)
	spec.number = 5
	w.set_time(2.0, false, 0.016)
	w.ask(handle, _fast())
	var view := ViewRequest.new()
	view.pixel_um = 3.0
	w.set_view(handle, view)
	var kinds := fake.calls.map(SimCommand.name_of)
	TestUtil.check(kinds == ["AddDish", "SetTime", "Ask", "SetView"], "commands in call order (got %s)" % [kinds])
	var add: SimCommand.AddDish = fake.calls[0]
	TestUtil.check(add.dish == handle and add.spec.number == 4, "add_dish sends its handle and a copy of its spec")
	var st: SimCommand.SetTime = fake.calls[1]
	TestUtil.check(st.speed == 2.0 and not st.paused and st.real_dt == 0.016, "set_time's speed, pause and frame")
	TestUtil.check((fake.calls[2] as SimCommand.Ask).questions.fractions["fast"] == ["speed", 30.0], "ask's questions")
	var sv: SimCommand.SetView = fake.calls[3]
	TestUtil.check(sv.view.dish == handle and sv.view.pixel_um == 3.0, "set_view's handle and view")
	view.pixel_um = 4.0
	TestUtil.check(sv.view.pixel_um == 3.0, "...the view a copy (%s)" % sv.view.pixel_um)
	spec.feed_density = 7.0
	w.set_params(handle, spec)
	spec.feed_density = 8.0
	TestUtil.check((fake.calls[4] as SimCommand.SetParams).spec.feed_density == 7.0, "set_params sends a copy of its spec")
	var edit := WorldEdit.drop(Vector2(1.0, 2.0), 9.0)
	w.edit_world(handle, edit)
	edit.amount = 5.0
	TestUtil.check((fake.calls[5] as SimCommand.EditWorld).edit.amount == 9.0, "edit_world sends a copy of its edit")
	fake.script_reply(SimCommand.Freeze, "blob", 2)
	var r := w.freeze(handle)
	fake.tick()
	var after_one := r.is_done()
	fake.tick()
	TestUtil.check(not after_one and r.is_done() and r.value() == "blob", "a reply scripted at 2 frames is done after 2 ticks")
	var emitted: Array = []
	var gone: Array = []
	w.snapshot_changed.connect(func(s: Snapshot) -> void: emitted.append(s.seq))
	w.refused.connect(func(rw: int, why: String) -> void: gone.append([rw, why]))
	var again := w.add_dish(DishSpec.new())
	w.ask(again, _fast())
	var snap := Snapshot.new()
	snap.seq = 1
	snap.refused = {again: "no room"}
	fake.serve(snap)
	w.poll()
	w.poll()
	TestUtil.check(emitted == [1], "a new snapshot is emitted once (got %s)" % [emitted])
	TestUtil.check(gone == [[again, "no room"]] and not w.handles().has(again), "a refused dish's handle is freed and emitted")
	var handed := [w.add_dish(DishSpec.new()), w.add_dish(DishSpec.new()), w.add_dish(DishSpec.new())]
	TestUtil.check(not handed.has(again) and not w._asked.has(again), "a handle given back by a refusal is never given out again, and its ask is let go (got %s)" % [handed])
	var refused_handle := w.add_dish(DishSpec.new())
	snap = Snapshot.new()
	snap.seq = 2
	snap.refused = {refused_handle: "no room"}
	fake.serve(snap)
	w.poll()
	var live := w.add_dish(DishSpec.new())
	snap = Snapshot.new()
	snap.seq = 3
	snap.refused = {refused_handle: "no room"}  # (not yet acknowledged: carried again)
	fake.serve(snap)
	w.poll()
	TestUtil.check(gone == [[again, "no room"], [refused_handle, "no room"]] and w.handles().has(live), "a refusal carried by two snapshots is emitted once (refusals %s)" % [gone])
	var removed := w.add_dish(DishSpec.new())
	w.remove_dish(removed)
	gone.clear()
	snap = Snapshot.new()
	snap.seq = 4
	snap.refused = {removed: "no room"}
	fake.serve(snap)
	w.poll()
	TestUtil.check(gone.is_empty() and w.handles().has(live), "a refusal of a dish already removed is not emitted (refusals %s)" % [gone])
	snap = Snapshot.new()
	snap.seq = 5
	for s in [1, 2]:
		var p := PayloadInfo.new()
		p.seq = s
		p.sim_time = 20.0 * s
		p.dish = handle
		snap.payloads.append(p)
	fake.serve(snap)
	for i in 4:
		w.poll()
	var rate := w.picture_rate()
	TestUtil.check(rate["shown"] == 1 and rate["published"] == 2 and rate["skipped"] == 1 and rate["longest_hold_frames"] == 3, "two publishes in one snapshot, the playout's first: the newest shown at once (its clock starts there), the older skipped, still up three frames later (got %s)" % [rate])


func _service() -> void:
	var service := root.get_node_or_null("SimService")
	TestUtil.check(service != null, "the SimService autoload is there")
	if service == null:
		return
	TestUtil.check(not service.started(), "nothing is made before the world is asked for")
	var w: WorldClient = service.world()
	TestUtil.check(service.backend() is CpuSimBackend and not w.backend.can_simulate(), "headless: the world runs on the stub")
	var fake := FakeSimBackend.new()
	service.use_backend(fake)
	TestUtil.check(service.world().backend == fake, "use_backend swaps in the test double")
	service.shutdown()
