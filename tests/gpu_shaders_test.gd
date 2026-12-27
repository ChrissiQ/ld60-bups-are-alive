extends SceneTree
## Run: godot --headless --path . -s tests/gpu_shaders_test.gd
## The GPU kernels are written in gpu/src/ (tools/kernel_sources.gd says how), turned into gpu/shaders/<name>.glsl and gpu/kernel_table.gd by
## tools/gen_gpu_shaders.gd, and imported (to SPIR-V) by the editor's importer. This checks that the sources have no error and, for every
## kernel, that its shader file is what the generator would write now and that it compiled: the importer reports success even when the
## shader has an error, so the error is read from the imported resource. It also checks the table against the files, and its making on a
## small text. tests/kernel_sources_test.gd checks the reading of the sources.
## An edit of a kernel needs both steps (a headless -s run does not import):
const REGENERATE := "stale: run  godot --headless --path . -s tools/gen_gpu_shaders.gd  and then  godot --headless --path . --import"

const Generator := preload("res://tools/gen_gpu_shaders.gd")
const KernelSources := preload("res://tools/kernel_sources.gd")
const METAL_BUFFER_SLOTS := 31  ## the buffers one kernel can bind on Metal, its push constants one of them (docs/simulation.md, "The kernels")


func _init() -> void:
	TestUtil.check(FileAccess.file_exists(KernelSources.FOLDER.path_join(".gdignore")), "gpu/src/ has its .gdignore: without it the editor imports the sources as shaders and an export holds them")
	var read := KernelSources.read()
	TestUtil.check(read["errors"].is_empty(), "the sources in gpu/src/ have errors: %s" % [read["errors"]])
	var all: Dictionary = read["kernels"]
	TestUtil.check(not all.is_empty(), "gpu/src/ holds no kernels")
	for kernel_name: String in all:
		_check_kernel(kernel_name, all[kernel_name])
	for f in DirAccess.get_files_at("res://gpu/shaders"):
		if f.get_extension() == "glsl" and read["errors"].is_empty():  # (a source with an error is not among the kernels)
			TestUtil.check(all.has(f.get_basename()), "gpu/shaders/%s has no source in gpu/src/ (delete it and its .import)" % f)
	_check_table()
	_check_buffer_slots(GpuKernelTable.KERNELS, METAL_BUFFER_SLOTS)
	TestUtil.finish(self, "GPU SHADERS TEST OK")


## No kernel of `kernels` (the table's form) binds more storage buffers than `slots` allow, with one slot for its push constants when its
## file has them: a kernel over the limit fails only on Metal. Images are textures there and take no slot.
func _check_buffer_slots(kernels: Dictionary, slots: int) -> void:
	for kernel_name: String in kernels:
		var used: int = kernels[kernel_name]["buffers"].size()
		if ShaderSet.text(kernel_name).contains("layout(push_constant)"):
			used += 1
		TestUtil.check(used <= slots, "%s: binds %d buffers with its push constants, more than the %d slots a Metal kernel has (split the kernel or merge buffers)" % [kernel_name, used, slots])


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
	TestUtil.check(text == def["source"], "%s: differs from what its source gives (%s)" % [path, REGENERATE])
	var file := load(path) as RDShaderFile
	if file == null:
		TestUtil.check(false, "%s: did not import as a RDShaderFile (%s)" % [path, REGENERATE])
		return
	TestUtil.check(file.get_base_error() == "", "%s: import error: %s" % [path, file.get_base_error()])
	var spirv := file.get_spirv()
	TestUtil.check(spirv != null and spirv.compile_error_compute == "", "%s: compile error: %s" % [path, spirv.compile_error_compute if spirv != null else "no SPIR-V"])
