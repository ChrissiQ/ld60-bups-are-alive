extends SceneTree
## The pooled world reproduces the goldens recorded for this kind of device.
##
## Expected values:
## - On a device that has a golden set (a folder `tools/gpu/golden/<set>/`, `<set>` from `device_set`), for each scenario of SCENARIOS one dish of that scenario
##   (defined in tools/gpu/world_tools.gd) at seed 1 run for 6 sim-hours in steps of 20 s (what `tools/gpu/validate_dynamics.gd gpu <scenario> 1 6` does) gives
##   the same six SAMPLE lines as `dynamics_pooled_<scenario>_seed1_6h.txt` in the set, byte for byte [derived: the run is deterministic per seed on one
##   machine, and the same driver on the same kind of device is taken to give the same bits; the check asks for equality at one dish and one seed].
## - On a device with no set the test prints SKIP and says how to record one; it does not fail.
## - A set checks a refactor against the code it was recorded from: after a change that alters behaviour on purpose, record the sets again.
## - `-- record` writes the files of this device's set (`-- record=<folder>` writes them into that folder instead) and prints "RECORDED goldens_test", never
##   "OK"; the files come from the same run the check compares with, so a recording and a check of the same code on the same device are equal.
## Windowed only (GPU).

const Tools := preload("res://tools/gpu/world_tools.gd")
const Lab := preload("res://tools/gpu/gpu_lab.gd")
const GOLDEN_DIR := "res://tools/gpu/golden/"
const SCENARIOS := ["B", "D", "E", "F"]
const SEED := 1
const BATCH := 9  ## steps a call of the core runs, as validate_dynamics.gd does
const STEP := 20.0
const HOURS := 6
const RECORD_ARG := "record"


func _init() -> void:
	if not SimHarness.begin(self, "goldens_test", "the pooled goldens"):
		return
	var device := _device_set()
	var recording := _record_folder(GOLDEN_DIR + device + "/")
	var folder: String = recording if recording != "" else GOLDEN_DIR + device + "/"
	if recording == "" and not DirAccess.dir_exists_absolute(folder):
		SimHarness.skip(self, "goldens_test", "no golden set for this device (set %s); record one with `-- record` and commit %s" % [device, folder.trim_prefix("res://")], "a golden set for the device")
		return
	SimConstants.apply()
	if recording != "":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
		for scenario in SCENARIOS:
			var f := FileAccess.open(folder + _file(scenario), FileAccess.WRITE)
			f.store_string(_run(scenario))
			f.close()
		print("RECORDED goldens_test: set %s, %d files in %s" % [device, SCENARIOS.size(), folder])
		quit(0)
		return
	for scenario in SCENARIOS:
		var golden := FileAccess.get_file_as_string(folder + _file(scenario))
		var got := _run(scenario)
		TestUtil.show(not golden.is_empty() and got == golden, "scenario %s: the run equals %s/%s byte for byte" % [scenario, device, _file(scenario)])
	TestUtil.finish(self, "OK goldens_test")


## The name of the golden set for the device the simulation runs on: the rendering driver and the kind of device, "<driver>-<kind>". The kind is the
## device's vendor (lower case: apple, nvidia, amd, intel) or, for a software driver, the driver's own name (the first word of the device's name: llvmpipe).
## Two devices of one kind are taken to give the same bits; the driver is in the name because it decides the arithmetic as much as the hardware does. The device
## comes from a local `RenderingDevice` (the one the simulation uses); only its kind (a CPU) comes from the main adapter, which `RenderingDevice` does not report.
static func _device_set() -> String:
	var rd := RenderingServer.create_local_rendering_device()
	var vendor := rd.get_device_vendor_name()
	var device_name := rd.get_device_name()
	rd.free()
	var kind := vendor
	if RenderingServer.get_video_adapter_type() == RenderingDevice.DEVICE_TYPE_CPU:
		kind = device_name.get_slice(" ", 0)
	return "%s-%s" % [RenderingServer.get_current_rendering_driver_name(), kind.to_lower().validate_filename().replace(" ", "-")]


## The folder `-- record` or `-- record=<folder>` asks for ("" without it; the set's own folder for a bare `record`).
static func _record_folder(own: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a == RECORD_ARG:
			return own
		if a.begins_with(RECORD_ARG + "="):
			var path := a.substr(RECORD_ARG.length() + 1)
			return path if path.ends_with("/") else path + "/"
	return ""


static func _file(scenario: String) -> String:
	return "dynamics_pooled_%s_seed%d_%dh.txt" % [scenario, SEED, HOURS]


## The SAMPLE lines of a run, as validate_dynamics.gd prints them.
func _run(scenario: String) -> String:
	var per_hour := roundi(3600.0 / STEP)
	var h := SimHarness.make([Tools.scenario(scenario, SEED)], {"delta": STEP})
	var text := ""
	var done := 0
	for hour in range(1, HOURS + 1):
		while done < hour * per_hour:
			var n := mini(BATCH, hour * per_hour - done)
			h.step(n)
			done += n
		var got := Lab.sample(h, 0)
		text += Tools.sample_text("gpu", scenario, SEED, hour, got["count"], got["means"], got["energy"], got["nutrient"]) + "\n"
		if got["count"] == 0:
			break
	h.core.release()
	return text
