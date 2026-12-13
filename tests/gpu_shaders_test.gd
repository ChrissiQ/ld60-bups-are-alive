extends SceneTree
## Run: godot --headless --path . -s tests/gpu_shaders_test.gd
## The GPU kernels are written in gpu/kernels*.gd (GpuKernels.all()), turned into gpu/shaders/<name>.glsl and gpu/kernel_table.gd by tools/gen_gpu_shaders.gd, and
## imported (to SPIR-V) by the editor's importer. This checks, for every kernel, that the file exists and is what the generator would write now,
## that it declares each of its buffers, and that it compiled: the importer reports success even when the shader has an error, so
## the error is read from the imported resource. It also checks the table against the files, and its making on a small text.
## An edit of a kernel needs both steps (a headless -s run does not import):
const REGENERATE := "stale: run  godot --headless --path . -s tools/gen_gpu_shaders.gd  and then  godot --headless --path . --import"

const Generator := preload("res://tools/gen_gpu_shaders.gd")


func _init() -> void:
	var all := GpuKernels.all()
	TestUtil.check(not all.is_empty(), "GpuKernels.all() lists no kernels")
	for kernel_name: String in all:
		_check_kernel(kernel_name, all[kernel_name])
	for f in DirAccess.get_files_at("res://gpu/shaders"):
		if f.get_extension() == "glsl":
			TestUtil.check(all.has(f.get_basename()), "gpu/shaders/%s has no kernel in GpuKernels.all() (delete it and its .import)" % f)
	_check_table()
	TestUtil.finish(self, "GPU SHADERS TEST OK")


func _check_table() -> void:
	var texts := {}
	for f in DirAccess.get_files_at("res://gpu/shaders"):
		if f.get_extension() == "glsl":
			texts[f.get_basename()] = ShaderSet.text(f.get_basename())
	TestUtil.check(FileAccess.get_file_as_string(Generator.TABLE) == Generator.table_text(texts), "%s: differs from what the kernels' files give (%s)" % [Generator.TABLE, REGENERATE])
	var made := """#[compute]
layout(local_size_x = 128) in;
layout(set = 0, binding = 0, std430) buffer B_SECOND { float SECOND[]; };
layout(set = 0, binding = 1, std430) buffer B_FIRST { uint FIRST[]; };
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D PIC;
"""
	var expected := "\t\"a\": {\"buffers\": [\"SECOND\", \"FIRST\"], \"local_size\": 128, \"images\": {2: \"PIC\"}},\n\t\"b\": {\"buffers\": [], \"local_size\": 64, \"images\": {}},\n}\n"
	var table := Generator.table_text({"b": "layout(local_size_x = 64) in;\n", "a": made})
	TestUtil.check(table == Generator.TABLE_HEAD + expected, "the table holds a kernel's buffers in the order of their bindings, its group and its images, the kernels by name (%s)" % table)


func _check_kernel(kernel_name: String, def: Dictionary) -> void:
	var path := "res://gpu/shaders/%s.glsl" % kernel_name
	if not FileAccess.file_exists(path):
		TestUtil.check(false, "%s: missing (%s)" % [path, REGENERATE])
		return
	var text := FileAccess.get_file_as_string(path)
	TestUtil.check(text == def["source"], "%s: differs from what GpuKernels.all() generates (%s)" % [path, REGENERATE])
	TestUtil.check(text.contains("#[compute]"), "%s: has no #[compute] line" % path)
	for b: String in def["buffers"]:
		TestUtil.check(text.contains("buffer B_%s " % b), "%s: does not declare buffer %s" % [path, b])
	var file := load(path) as RDShaderFile
	if file == null:
		TestUtil.check(false, "%s: did not import as a RDShaderFile (%s)" % [path, REGENERATE])
		return
	TestUtil.check(file.get_base_error() == "", "%s: import error: %s" % [path, file.get_base_error()])
	var spirv := file.get_spirv()
	TestUtil.check(spirv != null and spirv.compile_error_compute == "", "%s: compile error: %s" % [path, spirv.compile_error_compute if spirv != null else "no SPIR-V"])
