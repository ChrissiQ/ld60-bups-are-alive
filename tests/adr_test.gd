extends SceneTree
## Run: godot --headless --path . -s tests/adr_test.gd
## The decision records name code that exists: everything in backticks in docs/adr/*.md is a class, a member (`Class.member`, a script
## with no class name being named by its file) or a path, and each one is still there (docs/adr/README.md, "Code in backticks").

const DIR := "res://docs/adr"
const NOT_RECORDS := ["README.md", "template.md"]
const SCRIPT_DIRS := ["res://scripts", "res://ui", "res://gpu", "res://tests", "res://tools"]

var _scripts := {}  ## a class name, or a script's file name in PascalCase -> its path


func _init() -> void:
	for c: Dictionary in ProjectSettings.get_global_class_list():
		_scripts[str(c["class"])] = str(c["path"])
	for dir: String in SCRIPT_DIRS:
		_collect(dir)
	var span_rx := RegEx.create_from_string("`([^`\\n]+)`")
	var count := 0
	var missing := []
	for file in DirAccess.get_files_at(DIR):
		if not file.ends_with(".md") or file in NOT_RECORDS:
			continue
		for m in span_rx.search_all(FileAccess.get_file_as_string(DIR.path_join(file))):
			count += 1
			if not _exists(m.get_string(1)):
				missing.append("`%s` in %s" % [m.get_string(1), file])
	TestUtil.check(count > 0, "the decision records name code (%d names)" % count)
	TestUtil.check(missing.is_empty(), "every name in a decision record is a class, a member or a path that exists (%s)" % [missing])
	TestUtil.finish(self, "ADR TESTS OK", "ADR TESTS FAILED:")


func _exists(span: String) -> bool:
	if span.contains("/") or RegEx.create_from_string("^[\\w.-]+\\.(gd|md|tscn|tres|cfg|json|py|sh|yml|cpp|h)$").search(span):
		return FileAccess.file_exists("res://" + span) or DirAccess.dir_exists_absolute("res://" + span)
	var m := RegEx.create_from_string("^([A-Z]\\w*)(?:\\.(\\w+)(?:\\(\\))?)?$").search(span)
	if m == null:
		return false
	var owner := m.get_string(1)
	var member := m.get_string(2)
	if _scripts.has(owner):
		return member.is_empty() or _declares(_scripts[owner], member)
	if not ClassDB.class_exists(owner):
		return false
	return member.is_empty() or ClassDB.class_has_method(owner, member) or ClassDB.class_has_integer_constant(owner, member) \
		or ClassDB.class_has_signal(owner, member) or ClassDB.class_has_enum(owner, member) \
		or ClassDB.class_get_property_list(owner).any(func(p: Dictionary) -> bool: return p["name"] == member)


## Whether the script at `path`, or a script it extends, declares `member` (a constant, variable, function, signal, enum, inner class or enum value).
func _declares(path: String, member: String) -> bool:
	var text := FileAccess.get_file_as_string(path)
	var decl := RegEx.create_from_string("(?m)^\\s*(?:static\\s+)?(?:const|var|func|signal|enum|class)\\s+%s\\b" % member)
	var enum_value := RegEx.create_from_string("(?s)\\benum\\s*\\w*\\s*\\{[^}]*\\b%s\\b" % member)
	if decl.search(text) or enum_value.search(text):
		return true
	var base := RegEx.create_from_string("(?m)^extends\\s+(\"?)([^\"\\s]+)\\1").search(text)
	if base == null:
		return false
	var parent := base.get_string(2)
	if parent.begins_with("res://"):
		return _declares(parent, member)
	return _scripts.has(parent) and _declares(_scripts[parent], member)


func _collect(dir: String) -> void:
	for path: String in TestUtil.files([dir], ["gd"]):
		var name := path.get_file().get_basename().to_pascal_case()
		if not _scripts.has(name):
			_scripts[name] = path
	for sub in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub))
