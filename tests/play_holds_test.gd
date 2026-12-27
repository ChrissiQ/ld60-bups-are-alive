extends SceneTree
## Run: godot --headless --path . -s tests/play_holds_test.gd
## PlayHolds on a Game with no screen. Expected values are derived from scripts/game/play_holds.gd.
## Holds pause the game; release plays it on at the speed from before the hold; two holds need two releases.


func _initialize() -> void:
	_run()


func _run() -> void:
	SimConstants.apply()
	TestUtil.use_fake_world(self)
	var g := Game.new(true, TestUtil.small_start())
	var holds := g.holds
	var changes := [0]
	g.play_changed.connect(func() -> void: changes[0] += 1)

	# A hold pauses and locks; RESTORE gives back the speed from before.
	g.play_at(100.0)
	TestUtil.check(not g.paused and g.speed == 100.0, "setup: playing at x100")
	holds.hold(&"a")
	TestUtil.check(holds.has(&"a") and g.paused and g.resume_locked, "a hold pauses the game and locks it")
	g.set_paused(false)
	TestUtil.check(g.paused, "a locked game cannot be resumed")
	holds.release(&"a")
	TestUtil.check(not holds.has(&"a") and not g.resume_locked, "release lifts the hold and the lock")
	TestUtil.check(not g.paused and g.speed == 100.0, "RESTORE after a hold begun while playing returns to the x100 playing")

	# A hold begun while already paused stays paused on RESTORE.
	g.play_at(1000.0)
	g.set_paused(true)
	holds.hold(&"a")
	holds.release(&"a")
	TestUtil.check(g.paused, "RESTORE after a hold begun while paused stays paused")
	g.set_paused(false)
	TestUtil.check(not g.paused and g.speed == 1000.0, "the last speed is kept through a paused hold")

	# STAY and RESUME.
	g.play_at(100.0)
	holds.hold(&"a")
	holds.release(&"a", PlayHolds.Then.STAY)
	TestUtil.check(g.paused, "STAY leaves the game paused")
	holds.hold(&"a")
	holds.release(&"a", PlayHolds.Then.RESUME)
	TestUtil.check(not g.paused and g.speed == 100.0, "RESUME plays at the last speed")

	# Idempotence: a second hold of the same name keeps the first's memory; releasing what is not held changes nothing.
	holds.hold(&"a")
	g.set_paused(true)  # (already paused by the hold)
	holds.hold(&"a")
	holds.release(&"a")
	TestUtil.check(not g.paused, "holding a name twice keeps what the first hold found (playing)")
	holds.release(&"nothing")
	TestUtil.check(not g.paused and not g.resume_locked, "releasing a name that holds nothing changes nothing")

	# Two holds need two releases.
	holds.hold(&"a")
	holds.hold(&"b")
	holds.release(&"a")
	TestUtil.check(holds.has(&"b") and g.paused and g.resume_locked, "one release of two holds leaves the game paused and locked")
	holds.release(&"b")
	TestUtil.check(not g.resume_locked and g.paused, "released in the order held: the second hold began while paused, so the game stays paused")
	g.set_paused(false)
	holds.hold(&"a")
	holds.hold(&"b")
	holds.release(&"b")
	TestUtil.check(g.paused and g.resume_locked, "the later hold released first leaves the game paused and locked")
	holds.release(&"a")
	TestUtil.check(not g.paused and not g.resume_locked, "the later hold released first: the earlier one's memory restores the playing")

	# RESTORE under another hold does nothing; RESUME under another hold plays but keeps the lock of the one left.
	holds.hold(&"a")
	holds.hold(&"b", false)
	holds.release(&"a", PlayHolds.Then.RESUME)
	TestUtil.check(not g.paused and not g.resume_locked, "RESUME plays at once even while an unlocked hold remains, and only locked holds lock")

	# A hold that does not lock: the player may resume, enforce pauses again.
	g.set_paused(true)
	g.set_paused(false)
	TestUtil.check(not g.paused, "an unlocked hold lets the player resume")
	holds.enforce()
	TestUtil.check(g.paused and holds.has(&"b"), "enforce pauses again while a hold remains")
	holds.release(&"b", PlayHolds.Then.STAY)
	g.set_paused(false)
	holds.enforce()
	TestUtil.check(not g.paused, "enforce does nothing with no holds")

	# A speed chosen while locked is kept for when play resumes.
	g.play_at(100.0)
	holds.hold(&"a")
	g.play_at(1000.0)
	TestUtil.check(g.paused and g.speed == 1000.0, "a speed chosen while the game is locked does not play it")
	holds.release(&"a")
	TestUtil.check(not g.paused and g.speed == 1000.0, "...and is the one it plays at once the hold is lifted")

	# The game says so when how it plays changes, and only then.
	var before: int = changes[0]
	g.set_paused(false)
	g.play_at(1000.0)
	holds.release(&"nothing")
	TestUtil.check(changes[0] == before, "nothing is said when nothing changed")
	g.set_paused(true)
	TestUtil.check(changes[0] == before + 1, "a pause is said once")
	holds.hold_quietly(&"q")
	TestUtil.check(holds.stills_world() and changes[0] == before + 2, "a quiet hold stills the world, and is said")
	holds.release(&"q")
	TestUtil.check(not holds.stills_world() and g.paused, "...and lifting it leaves the game as it was")
	g.leave()
	TestUtil.finish(self, "play_holds_test OK (%d checks)" % TestUtil.checks)
