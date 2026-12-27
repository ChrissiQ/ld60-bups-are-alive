extends SceneTree
## What a snapshot must bring once (a dish's history samples, the new copy of its world) stays in every snapshot until one that carried it is
## acknowledged, dish by dish.
##
## Expected: a dish's sample and world copy, not acknowledged, are in the next snapshot too, beside its next sample; a second dish has only
## its own sample and no copy; once the first two snapshots are acknowledged, the next one holds neither their samples nor the copy, only what
## came after. A refusal is in every snapshot until the first that carried it is acknowledged.

func _item(dish: int, sample_time: float, worlds: Dictionary) -> Dictionary:
	return {
		"kind": "iteration", "steps": 0, "sim_time": 0.0, "achieved": 1.0, "paused": false, "stats": PackedByteArray(),
		"rows": [{"row": dish, "number": dish + 4, "count": 1, "core_row": 0, "fractions": {}, "extinct": false, "lost": 0, "clouds": 0, "husks": 0, "answers": {}}],
		"samples": [[0, sample_time]], "worlds": worlds, "refused": {}, "payload": null, "field_view": null, "husk_view": HuskView.new(), "timing": SimTiming.new(),
	}


func _times(snap: Snapshot, dish: int) -> Array:
	return (snap.history[dish] as Array).map(func(h: Dictionary) -> float: return h["time"])


func _init() -> void:
	var w := ResultWorker.new()
	w._iteration(_item(3, 10.0, {3: DishWorldCopy.new()}))
	var a := w.latest()
	TestUtil.check(a.history[3].size() == 1 and a.worlds.has(3), "the dish has its sample and world copy")
	w._iteration(_item(3, 20.0, {}))
	var b := w.latest()
	TestUtil.check(_times(b, 3) == [10.0, 20.0] and b.worlds.has(3), "unacknowledged, they stay in the next snapshot (%s)" % [_times(b, 3)])
	w._iteration(_item(4, 30.0, {}))
	var c := w.latest()
	TestUtil.check(_times(c, 4) == [30.0] and not c.worlds.has(4), "a second dish has only its own (%s)" % [_times(c, 4)])
	TestUtil.check(_times(c, 3) == [10.0, 20.0] and c.worlds.has(3), "...and the first keeps its own (%s)" % [_times(c, 3)])
	w.ack(b.seq)
	w._iteration(_item(4, 40.0, {}))
	var d := w.latest()
	TestUtil.check(not d.history.has(3) and not d.worlds.has(3), "acknowledged, the first dish's sample and copy go")
	TestUtil.check(_times(d, 4) == [30.0, 40.0], "...and what came after stays (%s)" % [_times(d, 4)])
	var no := _item(4, 50.0, {})
	no["refused"] = {5: "no room"}
	w._iteration(no)
	var e := w.latest()
	w._iteration(_item(4, 60.0, {}))
	TestUtil.check(e.refused.has(5) and w.latest().refused.has(5), "a refusal is in every snapshot until one that carried it is acknowledged")
	w.ack(e.seq)
	w._iteration(_item(4, 70.0, {}))
	TestUtil.check(not w.latest().refused.has(5), "...the first that carried it is enough")
	TestUtil.finish(self, "OK result_worker_dishes_test")
