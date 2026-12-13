class_name MotionFingerprint
extends RefCounted
## What the motion table (scripts/model/motion_table.gd) was measured from, as two hashes it carries with it, so that a table
## measured from a swimmer that no longer exists is found rather than trusted.
##   - The constants hash covers the constants of the real run-and-tumble swimming (SimConstants.MOTION_INPUTS).
##   - The code hash covers the text of the swimming in the kernels (CODE: what a bup does in a step, and its random numbers), with
##     comments and spacing left out, so only a change to what it does counts. It does not cover how the swimmer reads the nutrient.
## tests/motion_table_test.gd compares both with the table's; tests/sim/motion_test.gd (windowed, on the pooled GPU world)
## compares the coarse motion with the fine one directly (which catches what a hash can't); SimConstants.apply() checks the
## constants in a debug game. The fix for a stale table is always the same: run tools/gen_motion_table.gd (the command is in
## its header), which measures the table again; after an edit of the swimming's text that leaves its compiled code as it was, its
## `stamp=` mode gives the table the new code hash instead.


## The sources of the swimming that every kernel that moves the bups includes (tools/kernel_sources.gd says how a kernel is made of them).
const CODE := ["res://gpu/src/include/swim.glsl", "res://gpu/src/include/random.glsl"]


static func constants_hash() -> String:
	var built := SimConstants.build()
	var text := ""
	var names: Array = SimConstants.MOTION_INPUTS.duplicate()
	names.sort()
	for key: String in names:
		text += "%s=%s\n" % [key, var_to_str(built[key])]
	return text.sha256_text()


## The texts of the files `paths`, "" for one that cannot be read.
static func texts(paths: Array) -> Array:
	return paths.map(func(path: String) -> String: return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else "")


## The hash of the swimming's texts `code`, or "" when one of them is empty (code that is not there is never the current one).
static func code_hash(code: Array = texts(CODE)) -> String:
	if code.is_empty() or "" in code:
		return ""
	return "\n".join(code.map(_squeezed)).sha256_text()


static func constants_current() -> bool:
	return constants_hash() == MotionTable.CONSTANTS_HASH


static func code_current(code: Array = texts(CODE)) -> bool:
	var now := code_hash(code)
	return not now.is_empty() and now == MotionTable.CODE_HASH


## `source` with the comments taken out and all spacing squeezed to nothing.
static func _squeezed(source: String) -> String:
	var text := GpuKernels.without_comments(source)
	for blank in [" ", "\t", "\r", "\n"]:
		text = text.replace(blank, "")
	return text
