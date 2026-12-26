extends SceneTree
## Run: godot --headless --path . -s tests/snapshot_shape_test.gd
## The fake's canned snapshots have the real `Snapshot`'s shape, and the fake's own machinery works.
## Expected values [derived from the real Snapshot and its client]:
##  - every member of `Snapshot` (read from the script) is present in a canned snapshot with the declared type: seq/sim_time/
##    achieved_speed/paused: int/float/float/bool, dishes/history/worlds: Dictionary, payloads: Array, timing/totals/husk_view/payload/field_view/thumbs: objects of
##    SimTiming/DishTotals/HuskView/PayloadInfo/FieldViewInfo/ThumbsInfo; `Snapshot` has exactly 15 members;
##  - a new SimTiming has a stretch of 1; `to_dict` has every field; a copy is another object. No script reads the timing, the husk list or
##    the totals by a key: on an object `get("misspelt")` compiles and gives null;
##  - a DishState's stats keys equal the keys of the population statistics the game reads, in order (measured once: count, speed, sense, metabolism, size,
##    harm, mutations, mutator, donor, key, generation = 11);
##  - a tracked answer is GpuLayout.ANSWER_BYTES (96) bytes; a record GpuLayout.RECORD_BYTES (128); records(3) is 384 bytes with ids 1..3;
##  - serve: latest() is the served snapshot (same object); before serve it is an empty Snapshot;
##  - replies at latency 0 are done at submit; at latency 2 they are not done after 0 and 1 ticks and done after 2; a scripted value, then
##    the default, then (queue empty) the default again; a scripted error comes back as the error;
##  - the call log has one entry per submit, in order, as it was sent; calls_of filters; feed_lineage without a store is
##    counted in lineage_pending and with a store passes the arguments on;
##  - shutdown completes the pending replies with an error and sets shut_down; the base SimBackend is the CPU stub's face: cannot
##    simulate, empty snapshot, no view source, no error from any call.

const SNAPSHOT_MEMBERS := {
	"seq": TYPE_INT, "sim_time": TYPE_FLOAT, "achieved_speed": TYPE_FLOAT, "paused": TYPE_BOOL, "dishes": TYPE_DICTIONARY,
	"history": TYPE_DICTIONARY, "refused": TYPE_DICTIONARY, "payload": TYPE_OBJECT, "payloads": TYPE_ARRAY, "field_view": TYPE_OBJECT, "thumbs": TYPE_OBJECT, "totals": TYPE_OBJECT,
	"husk_view": TYPE_OBJECT, "worlds": TYPE_DICTIONARY, "timing": TYPE_OBJECT, "lineage_ticket": TYPE_INT,
}


class StoreProbe:
	extends RefCounted
	var got: Array = []

	func apply_events(births: PackedByteArray, deaths: PackedByteArray, first_step_end: float, step_seconds: float) -> void:
		got = [births.size(), deaths.size(), first_step_end, step_seconds]


func _init() -> void:
	_shape()
	_timing()
	_no_figure_read_as_a_key()
	_stats_keys()
	_records()
	_serve()
	_replies()
	_log()
	_lineage_seam()
	_shutdown_and_stub()
	TestUtil.finish(self, "SNAPSHOT SHAPE TEST OK")


func _shape() -> void:
	var members := {}
	for p: Dictionary in (Snapshot as Script).get_script_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			members[p["name"]] = p["type"]
	TestUtil.check(members.size() == SNAPSHOT_MEMBERS.size() and members == SNAPSHOT_MEMBERS, "Snapshot has exactly the declared members: %s" % [members])
	var snap := FakeScenes.snapshot(3, 10)
	for name: String in SNAPSHOT_MEMBERS:
		TestUtil.check(typeof(snap.get(name)) == SNAPSHOT_MEMBERS[name], "canned snapshot's %s has the declared type" % name)
	TestUtil.check(snap.payload is PayloadInfo and snap.field_view is FieldViewInfo and snap.thumbs is ThumbsInfo, "payload, field_view and thumbs are the real classes")
	TestUtil.check(snap.dishes.size() == 3 and snap.dishes[2] is DishState and (snap.dishes[2] as DishState).number == 3, "three dishes, numbered 1..3")
	var blank := Snapshot.new()
	TestUtil.check(blank.husk_view is HuskView and blank.husk_view.dish == -1 and blank.totals is DishTotals and blank.totals.stats.is_empty(), "a new snapshot has no husk list and no totals")
	var fresh := DishState.new()
	TestUtil.check(fresh.tracked == {} and fresh.steer == {} and fresh.probes == PackedFloat32Array() and fresh.husks == [], "a new dish state has no answers")


func _timing() -> void:
	var t := SimTiming.new()
	TestUtil.check(t.stretch == 1.0 and t.steps == 0 and t.refused_iteration == "" and t.pool == {}, "a new timing has a stretch of 1 and nothing else")
	var fields := []
	for p: Dictionary in (SimTiming as Script).get_script_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			fields.append(p["name"])
	TestUtil.check(fields.size() == 41 and t.to_dict().keys() == fields, "to_dict has every field (%d of %d)" % [t.to_dict().size(), fields.size()])
	t.steps = 3
	var c := t.copy()
	c.steps = 4
	c.device = "other"
	TestUtil.check(t.steps == 3 and t.device == "" and t.copy().to_dict() == t.to_dict(), "a changed copy leaves the first unchanged")


func _no_figure_read_as_a_key() -> void:
	var by_key := RegEx.create_from_string("\\b(timing|husk_view|totals)\\)*" + "(\\.get\\(|\\[)")
	var found := []
	var looked := 0
	for folder in ["res://scripts", "res://ui", "res://tests", "res://tools"]:
		for path in _scripts_in(folder):
			looked += 1
			var lines := FileAccess.get_file_as_string(path).split("\n")
			for i in lines.size():
				if by_key.search(lines[i]) != null:
					found.append("%s:%d" % [path, i + 1])
	TestUtil.check(looked > 100 and found.is_empty(), "no script reads a snapshot's timing, husk list or totals by a key (%d read: %s)" % [looked, found])


func _scripts_in(folder: String) -> PackedStringArray:
	var out := PackedStringArray()
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"):
			out.append(folder.path_join(file))
	for sub in DirAccess.get_directories_at(folder):
		out.append_array(_scripts_in(folder.path_join(sub)))
	return out


func _stats_keys() -> void:
	var real: Array = ["count", "speed", "sense", "metabolism", "size", "harm", "mutations", "mutator", "donor", "key", "generation"]  # the population statistics' keys, measured once
	TestUtil.check(real.size() == 11, "the population statistics have 11 keys (got %d)" % real.size())
	TestUtil.check(DishState.STATS_KEYS == Array(real, TYPE_STRING, "", null), "DishState.STATS_KEYS equal the population statistics' keys in order")
	var s := FakeScenes.stats(7)
	TestUtil.check(Array(s.keys()) == real and s["count"] == 7, "FakeScenes.stats has the real keys")
	var snap := FakeScenes.snapshot(2, 5)
	TestUtil.check(Array((snap.dishes[0] as DishState).stats.keys()) == real, "a canned dish's stats have the real keys")
	TestUtil.check(Array((snap.history[0][0]["stats"] as Dictionary).keys()) == real, "a history sample's stats have the real keys")


func _records() -> void:
	var recs := FakeScenes.records(3)
	TestUtil.check(GpuLayout.RECORD_BYTES == 128 and GpuLayout.ANSWER_BYTES == 96, "record 128 bytes, answer 96")
	TestUtil.check(recs.size() == 384, "records(3) is 384 bytes (got %d)" % recs.size())
	TestUtil.check([GpuLayout.id_of(recs, 0), GpuLayout.id_of(recs, 1), GpuLayout.id_of(recs, 2)] == [1, 2, 3], "ids 1..3")
	TestUtil.check(recs.decode_float(GpuLayout.R_SPEED * 4) == 10.0, "a gene word is where GpuLayout says")
	var snap := FakeScenes.snapshot(1, 5, 2)
	var tracked: Dictionary = (snap.dishes[0] as DishState).tracked
	TestUtil.check(tracked.size() == 2 and (tracked[1] as PackedByteArray).size() == GpuLayout.ANSWER_BYTES, "tracked answers are ANSWER_BYTES")


func _serve() -> void:
	var fake := FakeSimBackend.new()
	TestUtil.check(fake.latest() != null and fake.latest().dishes.is_empty(), "before serve: an empty snapshot")
	var snap := FakeScenes.snapshot(2, 4)
	fake.serve(snap)
	TestUtil.check(fake.latest() == snap, "after serve: the served snapshot")
	TestUtil.check(fake.can_simulate() and fake.device_name() == "fake", "the fake can simulate by default")
	fake.start(null)
	TestUtil.check(fake.started, "start is recorded")


func _replies() -> void:
	var fake := FakeSimBackend.new()
	var r0 := SimReply.new()
	fake.script_reply(SimCommand.Freeze, "blob", 0)
	fake.submit(SimCommand.Freeze.new(1, r0))
	TestUtil.check(r0.is_done() and r0.value() == "blob", "latency 0: done at submit with the scripted value")
	var r2 := SimReply.new()
	fake.script_reply(SimCommand.Pipette, "moved", 2)
	fake.submit(SimCommand.Pipette.new(1, Vector2.ZERO, 10.0, 2, r2))
	TestUtil.check(not r2.is_done(), "latency 2: not done at submit")
	fake.tick()
	TestUtil.check(not r2.is_done(), "latency 2: not done after 1 tick")
	fake.tick()
	TestUtil.check(r2.is_done() and r2.value() == "moved", "latency 2: done after 2 ticks with the value")
	var r3 := SimReply.new()
	fake.default_reply = 42
	fake.submit(SimCommand.Pipette.new(1, Vector2.ZERO, 10.0, 3, r3))
	TestUtil.check(r3.is_done() and r3.value() == 42, "queue empty: the default reply")
	var r4 := SimReply.new()
	fake.script_reply(SimCommand.Resize, null, 0, "no room")
	fake.submit(SimCommand.Resize.new(1, 500.0, -1, r4))
	TestUtil.check(r4.is_done() and r4.error() == "no room", "a scripted error comes back")
	fake.reply_latency_frames = 1
	var r5 := SimReply.new()
	fake.submit(SimCommand.SaveAll.new(r5))
	TestUtil.check(not r5.is_done(), "the default latency knob applies")
	fake.tick()
	TestUtil.check(r5.is_done(), "... and ends")
	r5.complete("again")
	TestUtil.check(r5.value() == 42, "a reply completes once")


func _log() -> void:
	var fake := FakeSimBackend.new()
	var sent: Array[SimCommand] = [SimCommand.SetTime.new(1.0, false, 0.016), SimCommand.AddDish.new(2, DishSpec.new()), SimCommand.SetTime.new(10.0, false, 0.016)]
	for cmd in sent:
		fake.submit(cmd)
	TestUtil.check(fake.calls == sent, "one log entry per submit, the command itself, in order")
	TestUtil.check(fake.calls_of(SimCommand.SetTime) == [sent[0], sent[2]] and fake.calls_of(SimCommand.Freeze).is_empty(), "calls_of filters by class")


func _lineage_seam() -> void:
	var fake := FakeSimBackend.new()
	fake.feed_lineage(PackedByteArray([1, 2]), PackedByteArray(), 1.5, 0.25)
	TestUtil.check(fake.lineage_pending == 1 and fake.calls.is_empty(), "no store: counted as pending")
	var probe := StoreProbe.new()
	fake.lineage_store = probe
	fake.feed_lineage(PackedByteArray([1, 2]), PackedByteArray([3]), 1.5, 0.25)
	TestUtil.check(probe.got == [2, 1, 1.5, 0.25], "a store gets the arguments")


func _shutdown_and_stub() -> void:
	var fake := FakeSimBackend.new()
	var r := SimReply.new()
	fake.script_reply(SimCommand.Freeze, "x", 5)
	fake.submit(SimCommand.Freeze.new(1, r))
	fake.shutdown()
	TestUtil.check(fake.shut_down and r.is_done() and r.error() == "shutdown", "shutdown completes pending replies with an error")
	var stub := SimBackend.new()
	stub.start(null)
	stub.submit(SimCommand.AddDish.new(1, DishSpec.new()))
	stub.shutdown()
	TestUtil.check(not stub.can_simulate() and stub.latest().dishes.is_empty(), "the base class is the stub's face")
