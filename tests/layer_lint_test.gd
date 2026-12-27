extends SceneTree
## Run: godot --headless --path . -s tests/layer_lint_test.gd
##
## Keeps the code's layers pointing one way: a script names the classes of its own layer and of lower layers only (the layers and
## their folders are in AGENTS.md, "Conventions the tests enforce"). For each script of a lower layer it fails on an identifier, outside
## comments and string literals, that names a class (or an autoload) of a higher layer, and on a path to a higher layer's file inside a
## string. What to do instead: move the class to the layer that needs it, or hand the value in from above (a parameter, a callback).
##
## The screen layer's `scripts/game/` holds the game being played, which runs with no screen: each script there extends RefCounted and names no
## node class (one whose bases end at an engine Node, or an engine Node itself) and no autoload. What a node must do, it does on the game's signal.

## The layers, lowest first: name -> the folders whose scripts belong to it (each folder on its own, subfolders not included).
const LAYERS := [
	["model", ["res://scripts/model"]],
	["sim", ["res://scripts/sim", "res://gpu"]],
	["screen", ["res://scripts", "res://scripts/game", "res://ui"]],
]
const GAME_FOLDER := "res://scripts/game"  ## the scripts that name no node
const SCREEN_FOLDERS := ["res://scenes"]  ## scenes are screen too (a path to one is a path to the screen)
## A violation that cannot be removed yet: script -> {class: why}. A line here that no longer matches anything fails too.
const ALLOWED := {
	"res://scripts/model/bup_names.gd": {
		"Strings": "builds a bup's default name from the player's text; the rest of the file (`clean`, the random names) is read by the model and the simulation, so the one source of a name stays in one place",
		"UiText": "groups the digits of the number in that default name",
	},
}

var _class_layer := {}  ## class_name or autoload name -> layer index
var _class_path := {}  ## class_name -> its script
var _autoloads := {}  ## autoload name -> true
var _used_allowed := {}  ## "script|class" -> true for each allow-list entry that matched


func _init() -> void:
	var scripts := {}  ## path -> layer index
	for layer in LAYERS.size():
		for path: String in TestUtil.files(LAYERS[layer][1], ["gd"]):
			scripts[path] = layer
			var name := _class_name_of(path)
			if name != "":
				_class_layer[name] = layer
				_class_path[name] = path
	_add_autoloads(scripts)

	var checked := 0
	var lines_checked := 0
	for path: String in scripts:
		var layer: int = scripts[path]
		if layer == LAYERS.size() - 1:
			continue  # (the top layer may name anything)
		checked += 1
		var in_block := false
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var code: String = lines[i]
			var shown := _code_only(code, in_block)
			in_block = shown[1]
			code = shown[0]
			lines_checked += 1
			for word in _identifiers(code):
				var of_layer: int = _class_layer.get(word, -1)
				if of_layer > layer:
					_report(path, i + 1, word, "names %s, a class of the %s layer" % [word, LAYERS[of_layer][0]])
			for target in _paths(shown[2]):
				if _path_layer(target) > layer:
					_report(path, i + 1, target, "names %s, a file of the %s layer" % [target, LAYERS[_path_layer(target)][0]])
		if layer == 0 and not FileAccess.get_file_as_string(path).contains("\nextends RefCounted"):
			TestUtil.failures.append("%s: a model script extends RefCounted (no node, no resource, no device)" % path)

	var game_scripts := TestUtil.files([GAME_FOLDER], ["gd"])
	for path: String in game_scripts:
		_check_names_no_node(path)
	TestUtil.check(not game_scripts.is_empty(), "the scan found the scripts of %s" % GAME_FOLDER)

	for path: String in ALLOWED:
		for name: String in ALLOWED[path]:
			TestUtil.check(_used_allowed.has("%s|%s" % [path, name]), "the allow-list entry %s -> %s is still needed" % [path, name])
	TestUtil.check(checked >= 40 and _class_layer.size() >= 100 and lines_checked >= 10000, "the scan found %d scripts, %d classes, %d lines" % [checked, _class_layer.size(), lines_checked])
	TestUtil.finish(self, "LAYER LINT OK  (%d lower-layer scripts, %d classes, %d allowed)" % [checked, _class_layer.size(), _used_allowed.size()], "LAYER LINT FAILED - %d problem(s):" % TestUtil.failures.size())


func _report(path: String, line: int, what: String, text: String) -> void:
	if ALLOWED.has(path) and ALLOWED[path].has(what):
		_used_allowed["%s|%s" % [path, what]] = true
		return
	TestUtil.failures.append("%s:%d: %s" % [path, line, text])


## A script of the game's folder extends RefCounted and names no node class and no autoload.
func _check_names_no_node(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	if not text.contains("\nextends RefCounted"):
		TestUtil.failures.append("%s: a script of the game being played extends RefCounted" % path)
	var in_block := false
	var lines := text.split("\n")
	for i in lines.size():
		var shown := _code_only(lines[i], in_block)
		in_block = shown[1]
		for word: String in _identifiers(shown[0]):
			if _autoloads.has(word):
				TestUtil.failures.append("%s:%d: names %s, an autoload" % [path, i + 1, word])
			elif _is_node_class(word):
				TestUtil.failures.append("%s:%d: names %s, a node class" % [path, i + 1, word])


## Whether a class is a node: its bases, followed through the project's classes and paths, end at an engine class that is a Node.
func _is_node_class(name: String) -> bool:
	var rx := RegEx.create_from_string("(?m)^(?:class_name\\s+\\w+\\s+)?extends\\s+(?:\"([^\"]+)\"|(\\w+))")
	var path: String = _class_path.get(name, "")
	while path != "":
		var m := rx.search(FileAccess.get_file_as_string(path))
		if m == null:
			return false  # (no `extends`: a RefCounted)
		name = m.get_string(2)
		path = m.get_string(1) if m.get_string(1) != "" else _class_path.get(name, "")
	return ClassDB.class_exists(name) and (name == "Node" or ClassDB.is_parent_class(name, "Node"))


## The class_name a script declares ("" for none).
func _class_name_of(path: String) -> String:
	var rx := RegEx.create_from_string("^class_name\\s+(\\w+)")
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var m := rx.search(line)
		if m:
			return m.get_string(1)
	return ""


## An autoload is named in code like a class: its name is in the layer of its script.
func _add_autoloads(scripts: Dictionary) -> void:
	for prop in ProjectSettings.get_property_list():
		var key: String = prop["name"]
		if key.begins_with("autoload/"):
			_autoloads[key.trim_prefix("autoload/")] = true
			var path := str(ProjectSettings.get_setting(key)).trim_prefix("*")
			if path.ends_with(".gd") and scripts.has(path):
				_class_layer[key.trim_prefix("autoload/")] = scripts[path]
			elif path.ends_with(".gd"):
				TestUtil.failures.append("%s: the autoload %s is in no layer's folder" % [path, key])


## A line's code with its comment taken out, and the text of its string literals blanked; [code, inside a triple-quoted string at its end,
## the code with the strings kept (for paths)]. A '#' inside a string is not a comment.
static func _code_only(line: String, in_block: bool) -> Array:
	var blanked := ""
	var kept := ""
	var quote := ""
	var i := 0
	while i < line.length():
		var ch := line[i]
		if in_block:
			if line.substr(i, 3) == "\"\"\"":
				in_block = false
				i += 2
			i += 1
			continue
		if quote != "":
			kept += ch
			if ch == "\\":
				i += 1
				kept += line.substr(i, 1)
			elif ch == quote:
				quote = ""
			i += 1
			continue
		if line.substr(i, 3) == "\"\"\"":
			in_block = true
			i += 3
			continue
		if ch == "\"" or ch == "'":
			quote = ch
			kept += ch
		elif ch == "#":
			break
		else:
			blanked += ch
			kept += ch
		i += 1
	return [blanked, in_block, kept]


## The words of a line of code that are not a member after a dot.
static func _identifiers(code: String) -> Array:
	var out := []
	var rx := RegEx.create_from_string("(?<![\\w.])[A-Z]\\w*")
	for m in rx.search_all(code):
		out.append(m.get_string())
	return out


static func _paths(code: String) -> Array:
	var out := []
	for m in RegEx.create_from_string("res://[\\w/.\\-]+\\.(?:gd|tscn)").search_all(code):
		out.append(m.get_string())
	return out


## The layer of the file a path names (-1 for a path that is in no layer, such as a text file).
func _path_layer(path: String) -> int:
	var folder := path.get_base_dir()
	for layer in LAYERS.size():
		if folder in LAYERS[layer][1]:
			return layer
	return LAYERS.size() - 1 if folder in SCREEN_FOLDERS else -1
