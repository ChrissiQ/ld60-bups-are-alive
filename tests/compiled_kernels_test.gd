extends SceneTree
## Run: godot --headless --path . -s tests/compiled_kernels_test.gd
## tools/compiled_kernels.gd says whether an edit changed what a kernel does. On a real kernel's compiled code: a name in it can change and
## the hash stays; a constant's value can't. A kernel that is not generated as its source is now is named. Two recordings that are equal show no difference, and each way they can differ shows one.

const Tool := preload("res://tools/compiled_kernels.gd")
const KERNEL := "res://gpu/shaders/pool_bn_sums.glsl"
const OP_NAME := 5  ## SPIR-V: the name of something (its id, then the letters)
const OP_CONSTANT := 43  ## SPIR-V: a constant (its type, its id, then the value)


func _init() -> void:
	_check_hash()
	_check_stale()
	_check_differences()
	TestUtil.finish(self, "COMPILED KERNELS TEST OK")


func _check_hash() -> void:
	TestUtil.check(Tool.import_problem(KERNEL) == "", "%s is imported as it is now (%s)" % [KERNEL, Tool.import_problem(KERNEL)])
	TestUtil.check(Tool.import_problem("res://gpu/shaders/no_such_kernel.glsl") != "", "a kernel that is not there is a problem")
	var code := (load(KERNEL) as RDShaderFile).get_spirv().bytecode_compute
	var whole := Tool.code_hash(code)
	TestUtil.check(Tool.code_hash(_changed(code, OP_NAME, 2)) == whole, "another letter in a name keeps the hash")
	TestUtil.check(Tool.code_hash(_changed(code, OP_CONSTANT, 3)) != whole, "another value of a constant changes the hash")


func _check_stale() -> void:
	var read := Tool.KernelSources.read()
	TestUtil.check(Tool.stale(read).is_empty(), "every kernel is generated and imported as its source is now (%s)" % [Tool.stale(read)])
	var kernel_name := KERNEL.get_file().get_basename()
	var edited := read.duplicate(true)
	edited["kernels"][kernel_name]["source"] += "// an edit\n"
	_check_named(Tool.stale(edited), KERNEL, "a kernel whose source gives another text")
	var removed := read.duplicate(true)
	removed["kernels"].erase(kernel_name)
	_check_named(Tool.stale(removed), KERNEL, "a shader file with no source")
	var added := read.duplicate(true)
	added["kernels"]["no_such_kernel"] = {"source": ""}
	_check_named(Tool.stale(added), "res://gpu/shaders/no_such_kernel.glsl", "a source with no shader file")
	var broken := read.duplicate(true)
	broken["errors"].append("life/a.glsl: an error")
	_check_named(Tool.stale(broken), "life/a.glsl", "an error of the sources")


func _check_named(problems: Array, file: String, what: String) -> void:
	TestUtil.check(problems.size() == 1 and str(problems[0]).begins_with(file + ": "), "%s is the one problem (%s)" % [what, problems])


## `code` with one bit changed in word `word` of its first instruction `op`.
func _changed(code: PackedByteArray, op: int, word: int) -> PackedByteArray:
	var words := code.to_int32_array()
	var i := Tool.HEADER_WORDS
	while i < words.size() and (words[i] & 0xFFFF) != op:
		i += (words[i] >> 16) & 0xFFFF
	TestUtil.check(i < words.size(), "%s has an instruction %d" % [KERNEL, op])
	if i < words.size():
		words[i + word] ^= 1
	return words.to_byte_array()


func _check_differences() -> void:
	var then := _recording("4", {"a": "1", "b": "2"})
	TestUtil.check(Tool.differences(then, _recording("4", {"b": "2", "a": "1"})).is_empty(), "equal recordings show no difference")
	TestUtil.check(Tool.differences(then, _recording("4", {"a": "1", "b": "3"})) == ["differs  b"], "another hash is a difference")
	TestUtil.check(Tool.differences(then, _recording("4", {"a": "1"})) == ["gone     b"], "a missing kernel is a difference")
	TestUtil.check(Tool.differences(then, _recording("4", {"a": "1", "b": "2", "c": "3"})) == ["new      c"], "a new kernel is a difference")
	TestUtil.check(Tool.differences(then, _recording("5", {"a": "1", "b": "2"})).size() == 1, "another Godot version is a difference")


func _recording(godot: String, kernels: Dictionary) -> Dictionary:
	return {"godot": godot, "code_hash": "", "kernels": kernels}
