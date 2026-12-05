extends SceneTree
## The cloud slots an iteration is given room for follow the husks' pieces that fall due, not the husks there are (SimCore.room_needed,
## `pool_husk_due`). Windowed only.
##
## A dish of 40 bups is frozen and thawed with 350,000 husks put in by hand, in groups by what they are due to let go (a husk lets its first
## piece go when its age reaches 1,350 s: HUSK_SECONDS / 8): A, 120,000 husks 30 s from it; B, 160,000 husks 100 s from it; C, 60,000 husks
## with 3 pieces let go and nowhere near the next; D, 5,000 with all 12 let go; E, 5,000 dead. The steps are 20 s.
##
## Expected values [derived unless marked]:
## - the thaw counts the husks it puts in by their ages (the host's twin of the kernel's count): A 30 s from falling due is in the 40 s
##   bucket, B 100 s from it in the 160 s bucket, the rest in none, so an iteration of one step asks for no piece at all, where the bound
##   before this change was two cloud slots a husk (700,000);
## - after one step the device's own count (`_husk_due`) holds A in the first bucket (A is then 10 s from falling due: 120,000), B in the
##   80 s bucket (80 s: 160,000) and nothing else; the cloud slots an iteration of one step asks for are those in use, the 120,000 pieces
##   due and the deaths' estimate (a few thousand), far under a slot a husk;
## - the second step lets A's 120,000 pieces go (A's age is 1,360 s): the cloud slots in use grow by 120,000 and no more than the 40 bups'
##   own deaths (no compaction falls in these steps), which is inside what was asked; after it A is counted no more and B is 60 s from
##   falling due;
## - no kernel found a buffer full (the overflow flag stays 0), and the pool holds fewer cloud slots than husks.

const A := 120000
const B := 160000
const C := 60000
const D := 5000
const E := 5000


func _init() -> void:
	if not SimHarness.begin(self, "husk_room_test", "the pooled core (SimCore)"):
		return
	SimConstants.apply()
	var h := SimHarness.make([Scenario.small(40, 600.0).seed(5)], {"delta": 20.0})
	var core = h.core
	while int(core._world_step) % 16 != 3:  # (no compaction of the clouds falls in the steps below: slots in use only grow)
		h.step_whole(1)
	var blob: Variant = h.freeze(0)
	var husks := PackedFloat32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for group: Array in [[A, 0, 1320.0, true], [B, 0, 1250.0, true], [C, 3, 8000.0, true], [D, 12, 33000.0, true], [E, 0, 100.0, false]]:
		for k: int in group[0]:
			var at := Vector2.from_angle(rng.randf() * TAU) * 500.0 * sqrt(rng.randf())
			husks.append_array(PackedFloat32Array([at.x, at.y, 10.0, group[2], float(group[1]), 1.0, 1.0 if group[3] else 0.0, 0.0]))
	blob.husks = husks
	var row: int = h.thaw(blob)
	var held: PackedInt64Array = core._husk_due
	TestUtil.show(row >= 0 and held == PackedInt64Array([0, A, 0, B, 0, 0]), "the thaw counts the husks put in by their ages: A in the 40 s bucket, B in the 160 s (%s)" % held)
	var top: int = core._wd(GpuLayout.WD_CLOUD_SLOTS)
	var husk_top: int = core._wd(GpuLayout.WD_HUSK_SLOTS)
	var first: Dictionary = core.room_needed(1, 0, false)
	TestUtil.show(int(first["clouds"]) - top < 5000 and husk_top == A + B + C + D + E, "none is due in the next step: %d slots over the %d in use for %d husks, not two a husk" % [int(first["clouds"]) - top, top, husk_top])
	h.step_whole(1)
	var due: PackedInt64Array = core._husk_due
	TestUtil.show(due == PackedInt64Array([A, 0, B, 0, 0, 0]), "the device's count after one step: A in the first bucket, B in the third (%s)" % due)
	top = core._wd(GpuLayout.WD_CLOUD_SLOTS)
	var asked := int((core.room_needed(1, 0, false) as Dictionary)["clouds"]) - top
	TestUtil.show(asked >= A and asked <= A + 5000, "an iteration of one step asks for the %d pieces due and the deaths' estimate: %d over the %d slots in use" % [A, asked, top])
	h.step_whole(1)
	var after: int = core._wd(GpuLayout.WD_CLOUD_SLOTS)
	TestUtil.show(after - top >= A and after - top <= A + 40, "the second step let A's pieces go: %d more cloud slots in use (%d to %d)" % [after - top, top, after])
	TestUtil.show(after - top <= asked, "inside what was asked (%d)" % asked)
	due = core._husk_due
	TestUtil.show(due == PackedInt64Array([0, 0, B, 0, 0, 0]), "after it A is counted no more and B is 60 s from falling due (%s)" % due)
	TestUtil.show(int(core.overflow()) == 0 and int(core.arena.cloud_cap) < husk_top, "no buffer was full, and the pool holds fewer cloud slots (%d) than husks (%d)" % [int(core.arena.cloud_cap), husk_top])
	core.release()
	TestUtil.finish(self, "OK husk_room_test")
