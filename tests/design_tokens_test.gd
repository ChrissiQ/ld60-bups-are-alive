extends SceneTree
## Run: godot --headless --path . -s tests/design_tokens_test.gd
## design/tokens.json is the one place the interface's colours, type, radii and spacing are defined. This checks that what is built
## from it (scenes/menu_theme.tres, docs/design-system.html) is not stale, and that the generators hold no colour of their own.
## The generators run in a legacy encoding (Python's UTF-8 mode and locale coercion off, the C locale): a generator that opens a file
## with the default encoding fails here as it does on Windows, where that encoding is not UTF-8.

const LEGACY_ENCODING := {"PYTHONUTF8": "0", "PYTHONCOERCECLOCALE": "0", "LC_ALL": "C"}  ## environment variables the generators inherit


## "" when `generated` is current, else why not: a stale file makes the generator exit 1 with no output, a crash exits 1 with a traceback.
func _check_generator(generator: String, generated: String) -> String:
	var root := ProjectSettings.globalize_path("res://")
	var output := []
	var code := OS.execute("/bin/sh", ["-c", "cd '%s' && python3 tools/%s --check" % [root, generator]], output, true)
	if code == 0:
		return ""
	var text := "".join(output).strip_edges()
	if code == 1 and text.is_empty():
		return "%s is stale: run python3 tools/%s" % [generated, generator]
	return "tools/%s failed (exit %d): %s" % [generator, code, text]


func _init() -> void:
	for variable in LEGACY_ENCODING:
		OS.set_environment(variable, LEGACY_ENCODING[variable])
	var problems := [_check_generator("gen_theme.py", "scenes/menu_theme.tres"), _check_generator("gen_design.py", "docs/design-system.html")]
	for variable in LEGACY_ENCODING:
		OS.unset_environment(variable)
	for problem: String in problems:
		TestUtil.check(problem.is_empty(), problem)
	# A colour written as numbers in a generator is a second place to change it.
	var literal := RegEx.create_from_string("\\(\\s*[01]?\\.?\\d+\\s*,\\s*[01]?\\.?\\d+\\s*,\\s*[01]?\\.?\\d+\\s*,\\s*[01]?\\.?\\d+\\s*\\)")
	for path in ["res://tools/gen_theme.py", "res://tools/gen_design.py"]:
		for line in FileAccess.get_file_as_string(path).split("\n"):
			var found := literal.search(line)
			# (four-number tuples are margins (a, b, c, d) in gen_theme.py; a colour has a fractional part)
			if found and "." in found.get_string() and not line.strip_edges().begins_with("#"):
				TestUtil.check(false, "%s holds a colour literal %s: put it in design/tokens.json" % [path, found.get_string()])
	TestUtil.finish(self, "design tokens test OK")
