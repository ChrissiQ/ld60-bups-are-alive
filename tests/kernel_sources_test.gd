extends SceneTree
## Run: godot --headless --path . -s tests/kernel_sources_test.gd
## How tools/kernel_sources.gd makes a kernel's shader file from its source, on small sources written to a scratch folder: what is included,
## declared and kept, and the error each mistake in a source gives. tests/gpu_shaders_test.gd checks the game's own kernels.

const KernelSources := preload("res://tools/kernel_sources.gd")
const ROOT := "user://kernel_sources_test"
const HEAD := "#pragma buffers P WORLD\nlayout(local_size_x = 64) in;\n"

var _folders := 0


func _init() -> void:
	_check_kernel_text()
	_check_includes()
	_check_local_size()
	_check_errors()
	_remove(ROOT)
	TestUtil.finish(self, "KERNEL SOURCES TEST OK")


## The kernels of a folder that holds `files` (path -> text), as KernelSources.read gives them.
func _read(files: Dictionary) -> Dictionary:
	_folders += 1
	var folder := ROOT.path_join(str(_folders))
	for path: String in files:
		DirAccess.make_dir_recursive_absolute(folder.path_join(path).get_base_dir())
		var file := FileAccess.open(folder.path_join(path), FileAccess.WRITE)
		file.store_string(files[path])
		file.close()
	return KernelSources.read(folder)


func _remove(folder: String) -> void:
	for dir in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(dir))
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)


func _check_kernel_text() -> void:
	var read := _read({"field/a.glsl": "// What it does, beside R_MASS.\n" + HEAD + "\nvoid main() { P[P_DELTA] = float(D_MAX); }\n"})
	TestUtil.check(read["errors"].is_empty() and read["kernels"].keys() == ["a"], "a kernel is named by its file (%s)" % [read])
	var expected := KernelSources.GENERATED % "field/a.glsl" + "#[compute]\n#version 450\nlayout(local_size_x = 64) in;\n" + KernelSources.PUSH_CONSTANT
	expected += "layout(set = 0, binding = 0, std430) buffer B_P { float P[]; };\nlayout(set = 0, binding = 1, std430) buffer B_WORLD { uint WORLD[]; };\n"
	expected += "const uint D_MAX = %du;\nconst int P_DELTA = %d;\n" % [GpuLayout.D_MAX, GpuLayout.p_slot("delta")]
	expected += "// What it does, beside R_MASS.\n\nvoid main() { P[P_DELTA] = float(D_MAX); }\n"
	TestUtil.check(read["kernels"]["a"] == {"source": expected, "buffers": ["P", "WORLD"], "local_size": 64}, "the shader file holds the header, the buffers in their order, the shared names its code uses and the code (%s)" % [read["kernels"]["a"]])


func _check_includes() -> void:
	var read := _read({
		"include/one.glsl": "int one;\n", "include/two.glsl": "#include \"include/one.glsl\"\nint two;\n",
		"field/a.glsl": HEAD + "#include \"include/one.glsl\"\n#include \"include/two.glsl\"\nint a;\n",
		"life/b.glsl": "#define B\n#include \"field/a.glsl\"\n",
	})
	TestUtil.check(read["errors"].is_empty() and read["kernels"].size() == 2, "includes: no errors and the two kernels (%s)" % [read])
	var a: String = read["kernels"]["a"]["source"]
	TestUtil.check(a.ends_with("int one;\nint two;\nint a;\n") and a.count("int one;") == 1, "a file is taken once, where it is first included (%s)" % a)
	TestUtil.check(read["kernels"]["b"]["source"].ends_with("#define B\nint one;\nint two;\nint a;\n") and read["kernels"]["b"]["buffers"] == ["P", "WORLD"], "a kernel that includes another has its code and its buffers (%s)" % [read["kernels"]["b"]])


func _check_local_size() -> void:
	var read := _read({"life/a.glsl": "#pragma buffers P\nlayout(local_size_x = BLK_SLOTS) in;\nBLOCK_LOOP(f)\n"})
	TestUtil.check(read["errors"].is_empty() and read["kernels"]["a"]["local_size"] == GpuLayout.BLK_SLOTS and read["kernels"]["a"]["source"].contains("layout(local_size_x = %d) in;" % GpuLayout.BLK_SLOTS), "a local size can be a shared name (%s)" % [read])


## Each mistake gives one error, which names the kernel's file and says what is wrong, and no kernel.
func _check_errors() -> void:
	var cases := {
		"no file for the line  #include \"include/gone.glsl\"": {"field/a.glsl": HEAD + "#include \"include/gone.glsl\"\n"},
		"#pragma buffers <names>, not 1": {"field/a.glsl": "layout(local_size_x = 64) in;\n"},
		"in;, not 1": {"field/a.glsl": "#pragma buffers P\n"},
		"neither a number nor a shared name": {"field/a.glsl": "#pragma buffers P\nlayout(local_size_x = THREADS) in;\n"},
		"buffer NOPE has no type": {"field/a.glsl": "#pragma buffers P NOPE\nlayout(local_size_x = 64) in;\n"},
		"BLOCK_LOOP": {"field/a.glsl": HEAD + "BLOCK_LOOP(f)\n"},
	}
	for what: String in cases:
		var read := _read(cases[what])
		TestUtil.check(read["kernels"].is_empty() and read["errors"].size() == 1 and read["errors"][0].begins_with("field/a.glsl: ") and read["errors"][0].contains(what), "expected one error about field/a.glsl with '%s', got %s" % [what, read["errors"]])
	var twice := _read({"field/a.glsl": HEAD, "life/a.glsl": HEAD})
	TestUtil.check(twice["errors"].size() == 1 and twice["errors"][0].contains("field/a.glsl") and twice["errors"][0].contains("life/a.glsl"), "two kernels of one name are an error that names both files (%s)" % [twice["errors"]])
