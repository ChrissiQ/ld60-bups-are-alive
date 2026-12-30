extends SceneTree
## Run: godot --headless --path . -s tests/run_windowed_test.gd
## tools/run_windowed.sh with a stand-in for Godot (a script that sleeps as long as it is told), on a system whose `pkill` does nothing
## (Git Bash has none):
## - a run that ends before its timeout exits 0 and leaves no timer behind: a timer left sleeping holds the caller's input open, so a
##   caller that waits for it (a Windows program started from WSL or over SSH) waits out the whole timeout;
## - a run over its timeout is stopped and exits 124;
## - both release the lock.
## On Windows the shell is the one in SHELL (start the test from Git Bash, which sets it); each command is written to a file so the shell
## sees it without a second layer stripping variables, and no output is captured. A stand-in `sleep` records the timer's pid when called
## with TIMER so the test can check it without `pgrep`, and `cygpath -u` (where present) converts the stand-ins' folder for PATH.

const DIR := "user://run_windowed_test"
const TIMER := 4013  ## a timeout no other run sleeps for, so the stand-in sleep records the timer's pid by it

var _shell := "/bin/sh"


func _sh(command: String) -> int:
	var root := ProjectSettings.globalize_path("res://")
	var file := ProjectSettings.globalize_path(DIR) + "/command.sh"
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string("cd '%s' || exit 1\n%s\n" % [root, command])
	f.close()
	return OS.execute(_shell, [file])


func _run(dir: String, timeout: int, run_for: int) -> Dictionary:
	var env := "PATH=\"$(cygpath -u '%s/bin' 2>/dev/null || echo '%s/bin'):$PATH\" RUN_LOCK_DIR='%s/lock' RUN_WINDOWED_BIN='%s/godot.sh' RUN_TIMEOUT=%d" % [dir, dir, dir, dir, timeout]
	var start := Time.get_ticks_msec()
	var code := _sh("%s bash tools/run_windowed.sh '%s/out.txt' -- %d" % [env, dir, run_for])
	return {"code": code, "seconds": (Time.get_ticks_msec() - start) / 1000.0}


func _write_script(path: String, body: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(body)
	f.close()


func _init() -> void:
	if OS.has_feature("windows"):
		_shell = OS.get_environment("SHELL")
	if _shell.is_empty():
		TestUtil.check(false, "SHELL is not set: start this test from Git Bash")
		TestUtil.finish(self, "RUN WINDOWED TEST OK", "RUN WINDOWED TEST FAILED:")
		return
	var dir := ProjectSettings.globalize_path(DIR)
	DirAccess.make_dir_recursive_absolute(dir + "/bin")
	_sh("rm -f '%s/timer.pid'" % dir)
	_write_script(dir + "/godot.sh", "#!/bin/sh\nexec sleep \"$1\"\n")
	_write_script(dir + "/bin/sleep", "#!/bin/sh\n[ \"$1\" = %d ] && echo $$ > '%s/timer.pid'\nPATH=/usr/bin:/bin exec sleep \"$1\"\n" % [TIMER, dir])
	_write_script(dir + "/bin/pkill", "#!/bin/sh\nexit 1\n")
	_sh("chmod +x '%s/godot.sh' '%s/bin/pkill' '%s/bin/sleep'" % [dir, dir, dir])

	var quick := _run(dir, TIMER, 1)  # lasts 1 s so the timer has set its trap before the run finishes
	var has_pid := FileAccess.file_exists(dir + "/timer.pid")
	TestUtil.check(has_pid, "the timer was started")
	var left := has_pid and _sh("kill -0 $(cat '%s/timer.pid') 2>/dev/null" % dir) == 0
	TestUtil.check(quick["code"] == 0, "a run that ends in time exits 0 (exit %d)" % quick["code"])
	TestUtil.check(not left, "a run that ends in time leaves no timer sleeping")
	TestUtil.check(not DirAccess.dir_exists_absolute(dir + "/lock"), "a run that ends in time releases the lock")
	if has_pid:
		_sh("kill $(cat '%s/timer.pid') 2>/dev/null || true" % dir)

	var over := _run(dir, 1, 30)
	TestUtil.check(over["code"] == 124, "a run over its timeout exits 124 (exit %d)" % over["code"])
	TestUtil.check(over["seconds"] < 15.0, "a run over its timeout is stopped soon after it (%.1f s for a 1 s timeout)" % over["seconds"])
	TestUtil.check(not DirAccess.dir_exists_absolute(dir + "/lock"), "a run over its timeout releases the lock")

	_sh("rm -rf '%s'" % dir)
	TestUtil.finish(self, "RUN WINDOWED TEST OK", "RUN WINDOWED TEST FAILED:")
