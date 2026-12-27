extends SceneTree
## Run: godot --headless --path . -s tests/dish_test.gd
## A Dish with no node and no screen, on a FakeWorld: it is struck, edited, read in view and parked, frozen and taken out of the world by its own
## calls alone. What its view adds (picks, layers, the picture) is in the tests of the screens.

var fake: FakeWorld


func _initialize() -> void:
	_run()


## A frame of the world, as the game's screen gives one.
func _frames(count := 3) -> void:
	for i in count:
		WorldClient.shared().set_time(1.0, true, 1.0 / 60.0)
		WorldClient.shared().poll()


func _edits(kind: WorldEdit.Kind) -> Array:
	return fake.calls.filter(func(c: SimCommand) -> bool: return c is SimCommand.EditWorld and c.edit.kind == kind).map(func(c: SimCommand) -> WorldEdit: return c.edit)


func _run() -> void:
	SimConstants.apply()
	fake = TestUtil.use_fake_world(self)
	await process_frame
	var begun: Array[bool] = []
	var d := Dish.new()
	d.number = 1
	d.begun.connect(func(struck: bool) -> void: begun.append(struck))
	var start := TestUtil.small_start()
	start.bups = 5
	d.strike(start)
	TestUtil.check(d.handle >= 0 and fake.calls_of(SimCommand.AddDish).size() == 1 and begun == [true], "striking it asks the world for the dish and says a run begins")
	_frames()
	TestUtil.check(d.population() == 5 and d.bup_ids().size() == 5, "a snapshot's bups are read in view (%d)" % d.population())

	# Edits: places are the dish's own, from its centre.
	TestUtil.check(d.drop_nutrients(Vector2(40.0, -25.0), 3), "a drop is accepted")
	var drops := _edits(WorldEdit.Kind.DROP)
	TestUtil.check(drops.size() == 1 and drops[0].position.is_equal_approx(Vector2(40.0, -25.0)), "...and reaches the world at its place")
	TestUtil.check(d.place_source(Vector2(-60.0, 10.0), 5.0, true), "a source is accepted")
	_frames()
	TestUtil.check(d.sources.size() == 1 and d.sources[0].pos.is_equal_approx(Vector2(-60.0, 10.0)), "...and comes back in the world's copy at the same place")
	TestUtil.check(d.take_placed_source() == d.sources[0] and d.take_placed_source() == null, "...and is handed once to whoever picks what was placed")

	# The questions it sends in its frame.
	var first_bup: int = d.bup_ids()[0]
	d.update(first_bup)
	var asks := fake.calls_of(SimCommand.Ask)
	TestUtil.check(asks.size() > 0 and asks[-1].questions.tracked == [first_bup], "a frame's update asks after the picked bup")
	var asked := asks.size()
	d.update(first_bup)
	TestUtil.check(fake.calls_of(SimCommand.Ask).size() == asked, "...and not again while nothing changed")

	# Parked: snapshots are handed to it.
	d.park()
	fake.add_bups(d.handle, [Vector2.ZERO, Vector2(5.0, 5.0)])
	_frames()
	d.take_parked(WorldClient.shared().latest())
	TestUtil.check(d.is_parked() and d.population() == 7, "a parked dish has the count of the snapshot it was handed (%d)" % d.population())
	d.unpark()

	# Freezing takes it out of the world and answers with its blob.
	var handle := d.handle
	var reply := d.freeze()
	TestUtil.check(d.handle < 0 and reply != null and not reply.is_done(), "a freeze lets go of the handle at once and waits for its answer")
	_frames(5)
	TestUtil.check(reply.is_done() and reply.value() is DishBlob and not fake.handles().has(handle), "...which is the dish, no longer in the world")
	d.leave_world()
	TestUtil.check(fake.calls_of(SimCommand.RemoveDish).is_empty(), "leaving after a freeze removes nothing: the world has given it up")

	# The blob makes a dish again, and leaving takes it out once.
	var back := Dish.new()
	back.number = 1
	TestUtil.check(back.load_blob(reply.value()) and back.handle >= 0 and back.handle != handle, "the blob goes back into the world under another handle")
	_frames()
	TestUtil.check(back.population() == 7, "...with its bups (%d)" % back.population())
	var back_handle := back.handle
	back.leave_world()
	back.leave_world()
	_frames()
	TestUtil.check(back.handle < 0 and fake.calls_of(SimCommand.RemoveDish).size() == 1 and not fake.handles().has(back_handle), "leaving takes it out of the world, once however often it is asked")

	# Dying out is said once.
	var dying := Dish.new()
	dying.number = 2
	var died: Array[Dish] = []
	dying.extinct.connect(func(which: Dish) -> void: died.append(which))
	dying.strike(start)
	_frames()
	fake.kill(dying.handle)
	_frames()
	TestUtil.check(died == [dying] and dying.population() == 0, "a dish that dies out says so once, naming itself")
	dying.leave_world()
	died.clear()  # (it holds the dish, and the dish's signal holds it)
	TestUtil.finish(self, "OK dish_test")
