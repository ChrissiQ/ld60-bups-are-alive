extends SceneTree
## Run: godot --headless --path . -s tests/runner_errors_test.gd
## tools/run_headless_tests.sh and tools/run_sim_tests.sh with a stand-in for Godot (a shell script that prints what its case
## needs), checking the verdicts they give on a log with a script error:
## - headless: an OK line alone passes; an OK line after a SCRIPT ERROR line fails, the FAIL line giving that line; no OK line fails;
## - windowed: a run that exits 0 with a clean log passes; one that exits 0 with a SCRIPT ERROR line in its log fails.
## Each runner is called on one small test, so it starts the stand-in once. Nothing is captured: the runners' output goes to a file
## in the scratch folder, so the stand-ins' script error line never reaches this test's own log.
## On Windows the shell is the one in SHELL (start the test from Git Bash, which sets it).

const DIR := "user://runner_errors_test"  ## the scratch folder: stand-ins, logs and output; removed at the end
const HEADLESS_TEST := "keys"  ## a small test in tests/ (the headless runner's names)
const WINDOWED_TEST := "field_padding"  ## a small test in tests/sim/

var _shell := "/bin/sh"  ## the shell that runs the commands
var _root := ""  ## the project folder, where the runners are started
var _dir := ""  ## the scratch folder, as an absolute path


## Runs `command` in the project folder with the shell; only the exit code is kept.
func _sh(command: String) -> int:
	return OS.execute(_shell, ["-c", "cd '%s' && %s" % [_root, command]])


## A stand-in for Godot: a shell script that runs `body`, made executable. Returns its path. It lasts a second:
## a run that ends while its runner still starts its timer can leave the timer sleeping, which on Windows holds this test open.
func _stand_in(file: String, body: String) -> String:
	var path := _dir + "/" + file
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("#!/bin/sh\nsleep 1\n" + body)
	f.close()
	_sh("chmod +x '%s'" % path)
	return path


## The headless runner on HEADLESS_TEST with `stand_in` as Godot. Returns its exit code and its output.
func _headless(stand_in: String, case_name: String) -> Dictionary:
	var case_dir := _dir + "/" + case_name
	var out := case_dir + ".out"
	var code := _sh("HEADLESS_TEST_OUT='%s/logs' HEADLESS_TEST_TIMEOUT=60 GODOT='%s' bash tools/run_headless_tests.sh %s >'%s' 2>&1" % [case_dir, stand_in, HEADLESS_TEST, out])
	return {"code": code, "out": FileAccess.get_file_as_string(out)}


## The windowed runner on WINDOWED_TEST with `stand_in` as the binary. Returns its exit code and its output.
func _windowed(stand_in: String, case_name: String) -> Dictionary:
	var case_dir := _dir + "/" + case_name
	var out := case_dir + ".out"
	var code := _sh("RUN_SIM_OUT='%s/sim' RUN_LOCK_DIR='%s/lock' RUN_WINDOWED_BIN='%s' RUN_SIM_TIMEOUT=60 bash tools/run_sim_tests.sh %s >'%s' 2>&1" % [case_dir, case_dir, stand_in, WINDOWED_TEST, out])
	return {"code": code, "out": FileAccess.get_file_as_string(out)}


## Whether a line of `text` starts with `start` and contains `part`.
func _has_line(text: String, start: String, part: String) -> bool:
	for line in text.split("\n"):
		if line.begins_with(start) and line.contains(part):
			return true
	return false


func _init() -> void:
	if OS.has_feature("windows"):
		_shell = OS.get_environment("SHELL")
	_root = ProjectSettings.globalize_path("res://")
	_dir = ProjectSettings.globalize_path(DIR)
	if _shell.is_empty():
		TestUtil.check(false, "SHELL is not set: start this test from Git Bash")
		TestUtil.finish(self, "RUNNER ERRORS TEST OK", "RUNNER ERRORS TEST FAILED:")
		return
	_sh("rm -rf '%s'" % _dir)
	DirAccess.make_dir_recursive_absolute(_dir)

	var headless_ok := _stand_in("headless_ok.sh", "echo 'RUNNER STUB OK'\n")
	var headless_script_error := _stand_in("headless_script_error.sh", "echo 'SCRIPT ERROR: Parse Error: stub'\necho 'RUNNER STUB OK'\n")
	var headless_no_ok := _stand_in("headless_no_ok.sh", "echo 'nothing here passes'\n")
	var windowed_clean := _stand_in("windowed_clean.sh", "echo 'RUNNER STUB clean'\n")
	var windowed_script_error := _stand_in("windowed_script_error.sh", "echo 'SCRIPT ERROR: Parse Error: stub'\n")

	var r := _headless(headless_ok, "headless_ok")
	TestUtil.check(r["code"] == 0, "headless: an OK line alone passes (runner exit %d)" % r["code"])
	TestUtil.check(_has_line(r["out"], "ok ", HEADLESS_TEST), "headless: an OK line alone is reported ok")

	r = _headless(headless_script_error, "headless_script_error")
	TestUtil.check(r["code"] == 1, "headless: an OK line after a script error line fails (runner exit %d)" % r["code"])
	TestUtil.check(_has_line(r["out"], "FAIL ", "Parse Error: stub"), "headless: the FAIL line gives the script error line as its reason")

	r = _headless(headless_no_ok, "headless_no_ok")
	TestUtil.check(r["code"] == 1, "headless: a log with no OK line fails (runner exit %d)" % r["code"])
	TestUtil.check(_has_line(r["out"], "FAIL ", "no OK line"), "headless: the FAIL line gives no OK line as its reason")

	r = _windowed(windowed_clean, "windowed_clean")
	TestUtil.check(r["code"] == 0, "windowed: exit 0 with a clean log passes (runner exit %d)" % r["code"])

	r = _windowed(windowed_script_error, "windowed_script_error")
	TestUtil.check(r["code"] == 1, "windowed: exit 0 with a script error line in the log fails (runner exit %d)" % r["code"])
	TestUtil.check(_has_line(r["out"], "FAILED ", "a script error in its log"), "windowed: the FAILED line names the script error")

	_sh("rm -rf '%s'" % _dir)
	TestUtil.finish(self, "RUNNER ERRORS TEST OK", "RUNNER ERRORS TEST FAILED:")
