extends SceneTree
## Shows whether an edit changed what any compute kernel does, without a GPU: it records a hash of each kernel's compiled code (the imported
## gpu/shaders/<kernel>.glsl) and compares the present ones with a recording.
##   godot --headless --path . -s tools/compiled_kernels.gd -- record=<file>
##   godot --headless --path . -s tools/compiled_kernels.gd -- compare=<file>
## Record before the edit; after it generate and import the kernels (tools/gen_gpu_shaders.gd, then --import) and compare. The hash leaves
## out names and comments, so renaming or moving text is no difference; the order of functions and an unused constant are. It cannot see
## two buffers of one type swapped in a kernel's list of buffers.
## A recording is JSON: the Godot version (another compiler gives other code), the hash of the swimming kernel's text
## (MotionFingerprint.code_hash, which is not compared), and each kernel's hash.

const SHADER_DIR := "res://gpu/shaders"
const IMPORT := "run  godot --headless --path . --import"
## What SPIR-V holds about the source: OpSourceContinued, OpSource, OpSourceExtension, OpName, OpMemberName, OpString, OpLine, OpNoLine, OpModuleProcessed.
const DEBUG_OPS := [2, 3, 4, 5, 6, 7, 8, 317, 330]
const HEADER_WORDS := 5  ## the words before SPIR-V's first instruction


func _init() -> void:
	var record := ""
	var compare := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("record="):
			record = a.substr(7)
		elif a.begins_with("compare="):
			compare = a.substr(8)
	if (record == "") == (compare == ""):
		_fail(["give record=<file> or compare=<file>"])
		return
	var now := {"godot": Engine.get_version_info()["string"], "code_hash": MotionFingerprint.code_hash(), "kernels": {}}
	var problems := []
	for f in DirAccess.get_files_at(SHADER_DIR):
		if f.get_extension() != "glsl":
			continue
		var path := SHADER_DIR.path_join(f)
		var problem := import_problem(path)
		if problem == "":
			now["kernels"][f.get_basename()] = code_hash((load(path) as RDShaderFile).get_spirv().bytecode_compute)
		else:
			problems.append("%s: %s" % [f, problem])
	if not problems.is_empty():
		_fail(problems)
		return
	if record != "":
		var file := FileAccess.open(record, FileAccess.WRITE)
		if file == null:
			_fail(["cannot write %s" % record])
			return
		file.store_string(JSON.stringify(now, "\t", true) + "\n")
		file.close()
		print("%d kernels recorded in %s" % [now["kernels"].size(), record])
		quit(0)
		return
	var then: Variant = JSON.parse_string(FileAccess.get_file_as_string(compare))
	if not then is Dictionary or not (then as Dictionary).has_all(now.keys()):
		_fail(["%s is not a recording" % compare])
		return
	var found := differences(then, now)
	for line: String in found:
		print(line)
	print("%d kernels compared" % now["kernels"].size())
	print("COMPILED KERNELS OK" if found.is_empty() else "COMPILED KERNELS DIFFER")
	quit(0 if found.is_empty() else 1)


func _fail(problems: Array) -> void:
	for line: String in problems:
		print("compiled_kernels: ", line)
	print("COMPILED KERNELS NOT READ")
	quit(1)


## What is wrong with the import of the kernel file `path`, or "": the importer keeps the MD5 of the file it compiled.
static func import_problem(path: String) -> String:
	var config := ConfigFile.new()
	if config.load(path + ".import") != OK:
		return "not imported (%s)" % IMPORT
	var made: String = config.get_value("remap", "path", "")
	var kept := ConfigFile.new()
	if kept.parse(FileAccess.get_file_as_string(made.get_basename() + ".md5")) != OK or kept.get_value("", "source_md5", "") != FileAccess.get_md5(path):
		return "edited since it was imported (%s)" % IMPORT
	var file := load(path) as RDShaderFile
	if file == null or file.get_base_error() != "" or file.get_spirv() == null or file.get_spirv().compile_error_compute != "":
		return "does not compile"
	return ""


## The hash of compiled code (SPIR-V) without what it holds about its source.
static func code_hash(spirv: PackedByteArray) -> String:
	var words := spirv.to_int32_array()
	var kept := words.slice(0, HEADER_WORDS)
	var i := HEADER_WORDS
	while i < words.size():
		var length := (words[i] >> 16) & 0xFFFF
		if not (words[i] & 0xFFFF) in DEBUG_OPS:
			kept.append_array(words.slice(i, i + length))
		i += maxi(length, 1)
	return kept.to_byte_array().hex_encode().sha256_text()


## A line for each way the recording `now` differs from the recording `then`.
static func differences(then: Dictionary, now: Dictionary) -> Array:
	var lines := []
	if then["godot"] != now["godot"]:
		lines.append("recorded with Godot %s, this is %s: record again" % [then["godot"], now["godot"]])
	var before: Dictionary = then["kernels"]
	var after: Dictionary = now["kernels"]
	for kernel_name: String in before:
		if not after.has(kernel_name):
			lines.append("gone     %s" % kernel_name)
		elif after[kernel_name] != before[kernel_name]:
			lines.append("differs  %s" % kernel_name)
	for kernel_name: String in after:
		if not before.has(kernel_name):
			lines.append("new      %s" % kernel_name)
	return lines
