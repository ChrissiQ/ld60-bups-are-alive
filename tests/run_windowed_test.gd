extends SceneTree
## Run: godot --headless --path . -s tests/run_windowed_test.gd
## tools/run_windowed.sh with a stand-in for Godot (a script that sleeps as long as it is told), on a system whose `pkill` does nothing
## (Git Bash has none):
## - a run that ends before its timeout exits 0 and leaves no timer behind: a timer left sleeping holds the caller's input open, so a
##   caller that waits for it (a Windows program started from WSL or over SSH) waits out the whole timeout;
## - a run over its timeout is stopped and exits 124;
## - both release the lock.

const DIR := "user://run_windowed_test"
const TIMER := 4013  ## a timeout no other process sleeps for, so a timer left behind is found by its command line


func _sh(command: String, output := []) -> int:
	var root := ProjectSettings.globalize_path("res://")
	return OS.execute("/bin/sh", ["-c", "cd '%s' && %s" % [root, command]], output, true)


func _run(dir: String, timeout: int, run_for: int) -> Dictionary:
	var env := "PATH='%s/bin':\"$PATH\" RUN_LOCK_DIR='%s/lock' RUN_WINDOWED_BIN='%s/godot.sh' RUN_TIMEOUT=%d" % [dir, dir, dir, timeout]
	var start := Time.get_ticks_msec()
	var code := _sh("%s bash tools/run_windowed.sh '%s/out.txt' -- %d" % [env, dir, run_for])
	return {"code": code, "seconds": (Time.get_ticks_msec() - start) / 1000.0}


func _init() -> void:
	var dir := ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(dir + "/bin")
	FileAccess.open(dir + "/godot.sh", FileAccess.WRITE).store_string("#!/bin/sh\nexec sleep \"$1\"\n")
	FileAccess.open(dir + "/bin/pkill", FileAccess.WRITE).store_string("#!/bin/sh\nexit 1\n")
	_sh("chmod +x '%s/godot.sh' '%s/bin/pkill'" % [dir, dir])

	var quick := _run(dir, TIMER, 0)
	var left := []
	_sh("pgrep -fx 'sleep %d' || true" % TIMER, left)
	TestUtil.check(quick["code"] == 0, "a run that ends in time exits 0 (exit %d)" % quick["code"])
	TestUtil.check(str(left[0]).strip_edges().is_empty(), "a run that ends in time leaves no timer sleeping (pids: %s)" % str(left[0]).strip_edges())
	TestUtil.check(not DirAccess.dir_exists_absolute(dir + "/lock"), "a run that ends in time releases the lock")
	_sh("pkill -fx 'sleep %d' || true" % TIMER)

	var over := _run(dir, 1, 30)
	TestUtil.check(over["code"] == 124, "a run over its timeout exits 124 (exit %d)" % over["code"])
	TestUtil.check(over["seconds"] < 15.0, "a run over its timeout is stopped soon after it (%.1f s for a 1 s timeout)" % over["seconds"])
	TestUtil.check(not DirAccess.dir_exists_absolute(dir + "/lock"), "a run over its timeout releases the lock")

	_sh("rm -rf '%s'" % dir)
	TestUtil.finish(self, "RUN WINDOWED TEST OK", "RUN WINDOWED TEST FAILED:")
