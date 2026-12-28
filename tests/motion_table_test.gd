extends SceneTree
## Run: godot --headless --path . -s tests/motion_table_test.gd
## The motion of fast playback (long steps, the coarse model) is read from a table measured from the real run-and-tumble
## swimming (scripts/model/motion_table.gd, made by tools/gen_motion_table.gd). This keeps the two from drifting apart:
##   1. every constant handed to the simulation is classed as a motion input or not, so a new one gets a decision;
##   2. the table carries hashes of what it was measured from (the constants, and the text of the swimming, MotionFingerprint.CODE) and
##      they must match what is there now; code that cannot be read never matches; and the generator's `stamp=` gives a table the hash of a
##      reworded text only on a recording that shows the same compiled code;
##   3. what a bup pays and how it grows sits outside that hash (UPKEEP_GROWTH), so nothing there may write a word of the movement;
##   4. tests/sim/motion_test.gd has passed with this table and with the code that reads the nutrient and the table (MotionFingerprint.READS);
##   5. the table has the shape the lookup counts on.
## What a hash cannot catch (a change in how the model works that the kernel's text does not show) is checked on the GPU by
## tests/sim/motion_test.gd, which runs the coarse model against the real one and checks the generator's calibration factor.
## A failure of 2 is fixed by running tools/gen_motion_table.gd (windowed, see its header) and committing the new table.
## A failure of 4 is fixed by running that test and then tools/gen_motion_table.gd with checked=<the test's output file> (headless).

const Gen := preload("res://tools/gen_motion_table.gd")
const REGENERATE := "stale: run tools/gen_motion_table.gd (windowed: see its header)"
const CHECK_AGAIN := "run tests/sim/motion_test.gd, windowed; when it passes, run tools/gen_motion_table.gd with checked=<the test's output file> (headless)"
const UPKEEP_GROWTH := "res://gpu/src/include/upkeep_growth.glsl"  ## what a bup pays and how it grows: the end of the swim, outside the hash because nothing in it moves a bup
const RISING_S_MAX := 0.3  ## up to here the drift never falls with s; past it, at low eps, it declines from its peak (a measurement)
const MAX_DECLINE := 0.01  ## the most a row may fall below the one before, as a share of speed


func _init() -> void:
	_check_constants_are_classed()
	_check_table_is_current()
	_check_stamp()
	_check_motion_was_checked()
	_check_table_shape()
	_check_weak_gradient_fit()
	TestUtil.finish(self, "MOTION TABLE TESTS OK")


# ---- 1 and 2: what the table was measured from ----------------------------------------------------------

func _check_constants_are_classed() -> void:
	var built := SimConstants.build()
	var unclassed := []
	for key: String in built:
		var motion: bool = key in SimConstants.MOTION_INPUTS
		var other: bool = key in SimConstants.OTHER_CONSTANTS
		if motion == other:
			unclassed.append(key)
	TestUtil.check(unclassed.is_empty(), "every constant handed to the simulation is in exactly one of SimConstants.MOTION_INPUTS and OTHER_CONSTANTS (decide whether the real swimming reads it): %s" % [unclassed])
	var unknown := []
	for key: String in SimConstants.MOTION_INPUTS + SimConstants.OTHER_CONSTANTS:
		if not built.has(key):
			unknown.append(key)
	TestUtil.check(unknown.is_empty(), "the lists in SimConstants name only constants that exist: %s" % [unknown])


func _check_table_is_current() -> void:
	TestUtil.check(MotionFingerprint.constants_current(), "the motion table was measured from the constants of the swimming as they are now (%s)" % REGENERATE)
	TestUtil.check(MotionFingerprint.code_hash() != "", "the swimming's sources can be read (%s)" % [MotionFingerprint.CODE])
	TestUtil.check(MotionFingerprint.code_hash(["x", ""]) == "" and not MotionFingerprint.code_current(["x", ""]) and MotionFingerprint.texts(["res://no_such_file"]) == [""], "code that is not there never matches the table")
	TestUtil.check(MotionFingerprint.code_hash(["// a comment\nx", "y"]) == MotionFingerprint.code_hash(["x", " y"]), "the code hash ignores comments and spacing")
	TestUtil.check(MotionFingerprint.code_hash(["x", "y"]) != MotionFingerprint.code_hash(["z", "y"]) and MotionFingerprint.code_hash(["x", "y"]) != MotionFingerprint.code_hash(["x", "z"]), "the code hash sees the code of each file")
	TestUtil.check(MotionFingerprint.CODE.any(func(path: String) -> bool: return path.ends_with("/swim.glsl")) and MotionFingerprint.CODE.any(func(path: String) -> bool: return path.ends_with("/random.glsl")), "the code hash covers the swim and its random numbers")
	TestUtil.check(MotionFingerprint.code_current(), "the motion table was measured from the swimming's code as it is now (%s)" % REGENERATE)
	var moved := []
	for m: RegExMatch in RegEx.create_from_string("BUPS\\[[^\\]]*R_([A-Z_0-9]+)\\]\\s*[-+*/]?=[^=]").search_all(FileAccess.get_file_as_string(UPKEEP_GROWTH)):
		if not moved.has(m.get_string(1)):
			moved.append(m.get_string(1))
	moved.sort()
	TestUtil.check(moved == ["ENERGY", "MASS"], "%s, which the hash leaves out, writes only the reserve and the mass (%s)" % [UPKEEP_GROWTH, moved])


## When `stamp=` accepts a recording of the compiled kernels: the code hash and the compiled code are the table's, and the constants are.
func _check_stamp() -> void:
	var compiled := {}
	for kernel_name: String in Gen.SWIMMERS:
		compiled[kernel_name] = "hash of " + kernel_name
	var good := {"code_hash": "h", "kernels": compiled}
	TestUtil.check(Gen.stamp_problem(good, "h", true, compiled) == "", "a recording made with the table's code and the present compiled code is accepted")
	TestUtil.check(Gen.stamp_problem({}, "h", true, compiled) != "", "a file that is no recording is refused")
	TestUtil.check(Gen.stamp_problem(good, "g", true, compiled) != "", "a recording made with other code than the table's is refused")
	TestUtil.check(Gen.stamp_problem(good, "h", false, compiled) != "", "a table measured from other constants is refused")
	for kernel_name: String in Gen.SWIMMERS:
		var other := compiled.duplicate()
		other[kernel_name] = "another"
		TestUtil.check(Gen.stamp_problem(good, "h", true, other) != "", "another compiled %s is refused" % kernel_name)
	TestUtil.check(Gen.with_constant("const A := \"1\"\nconst AB := \"2\"\n", "A", "3") == "const A := \"3\"\nconst AB := \"2\"\n", "with_constant changes the named constant only")


func _check_motion_was_checked() -> void:
	var now := MotionFingerprint.checked_hash()
	TestUtil.check(now != "", "the sources that bring the nutrient and the table to the swimmer can be read (%s)" % [MotionFingerprint.READS])
	TestUtil.check(now == MotionTable.CHECKED_HASH, "the coarse motion was checked against the real one with this table and the code that reads the nutrient and the table as it is now (%s)" % CHECK_AGAIN)
	TestUtil.check(MotionFingerprint.checked_hash(["a // b", "c"]) == MotionFingerprint.checked_hash(["a", " c"]), "the checked hash ignores comments and spacing")
	TestUtil.check(MotionFingerprint.checked_hash(["a", "c"]) != MotionFingerprint.checked_hash(["a", "d"]), "the checked hash sees code")
	TestUtil.check(MotionFingerprint.checked_hash(["a", ""]) == "", "a file that cannot be read gives no checked hash")
	TestUtil.check(Gen.checked_problem("motion checked: h\nOK motion_test\n", "h") == "", "the output of a passed run of this code is accepted")
	TestUtil.check(Gen.checked_problem("motion checked: h\nFAILED:\n", "h") != "", "the output of a failed run is refused")
	TestUtil.check(Gen.checked_problem("motion checked: g\nOK motion_test\n", "h") != "", "the output of a run of other code is refused")
	TestUtil.check(Gen.checked_problem("motion checked: \nOK motion_test\n", "") != "", "a run whose code could not be read is refused")


func _check_table_shape() -> void:
	var ns: int = MotionTable.S_AXIS.size()
	var ne: int = MotionTable.E_AXIS.size()
	TestUtil.check(ns >= 8 and ne >= 8 and MotionTable.DRIFT.size() == ns * ne and MotionTable.D_ALONG.size() == ns * ne and MotionTable.D_ACROSS.size() == ns * ne and MotionTable.D_FLAT.size() == ne, "the table's arrays agree in size (%d x %d)" % [ns, ne])
	if MotionTable.DRIFT.size() != ns * ne:
		return
	for axis: Array in [MotionTable.S_AXIS, MotionTable.E_AXIS]:
		var step: float = log(axis[1] / axis[0])
		var even := true
		for i in range(1, axis.size()):
			even = even and absf(log(axis[i] / axis[i - 1]) - step) < 0.01 * step
		TestUtil.check(even and step > 0.0, "an axis of the table is even in its logarithm (the kernel's lookup counts on it)")
	var rising := true
	var declining := true
	var bounded := true
	for i in ns:
		for j in ne:
			var k := i * ne + j
			rising = rising and (i == 0 or MotionTable.S_AXIS[i] > RISING_S_MAX or MotionTable.DRIFT[k] >= MotionTable.DRIFT[k - ne] - 1e-9)
			declining = declining and (i == 0 or MotionTable.DRIFT[k - ne] - MotionTable.DRIFT[k] <= MAX_DECLINE)
			bounded = bounded and MotionTable.DRIFT[k] >= 0.0 and MotionTable.DRIFT[k] < 0.3 and MotionTable.D_ALONG[k] > 0.0 and MotionTable.D_ACROSS[k] > 0.0
	TestUtil.check(rising, "a steeper slope never gives less drift up to s = %s" % RISING_S_MAX)
	TestUtil.check(declining, "beyond that the drift declines, where it does, by less than %s of speed from one row to the next" % MAX_DECLINE)
	TestUtil.check(bounded, "the table's drift is a share of speed under 0.3 and its diffusions are positive")


## Where the generator fits the drift (a straight line through zero in s, k(eps) * s), the table holds exactly that, and k falls with eps.
func _check_weak_gradient_fit() -> void:
	var ne: int = MotionTable.E_AXIS.size()
	var straight := true
	var falling := true
	var last_k := INF
	for j in ne:
		if MotionTable.E_AXIS[j] < Gen.FIT_EPS_MIN:
			continue
		var k: float = MotionTable.DRIFT[j] / MotionTable.S_AXIS[0]
		for i in MotionTable.S_AXIS.size():
			if MotionTable.S_AXIS[i] <= Gen.FIT_S_MAX:
				straight = straight and absf(MotionTable.DRIFT[i * ne + j] / MotionTable.S_AXIS[i] - k) <= 1e-4 * k
		falling = falling and k <= last_k
		last_k = k
	TestUtil.check(straight, "the drift is a straight line through zero in s where the generator fits one (eps from %s, s up to %s)" % [Gen.FIT_EPS_MIN, Gen.FIT_S_MAX])
	TestUtil.check(falling, "the slope of that line never rises with eps")
