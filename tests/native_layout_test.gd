extends SceneTree
## Run: godot --headless --path . -s tests/native_layout_test.gd
## native/src/gpu_layout.h gives the C++ lineage store the words of the family events, written from GpuLayout by tools/gen_native_layout.gd.
## This checks that the file is what the generator would write now.
const REGENERATE := "stale: run  godot --headless --path . -s tools/gen_native_layout.gd  and then rebuild the native library"


func _init() -> void:
	var path := "res://native/src/gpu_layout.h"
	var text: String = (load("res://tools/gen_native_layout.gd") as GDScript).header_text()
	TestUtil.check(FileAccess.file_exists(path), "%s: missing (%s)" % [path, REGENERATE])
	TestUtil.check(FileAccess.get_file_as_string(path) == text, "%s: differs from what GpuLayout generates (%s)" % [path, REGENERATE])
	TestUtil.finish(self, "NATIVE LAYOUT TEST OK")
