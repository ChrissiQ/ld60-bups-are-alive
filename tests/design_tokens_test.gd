extends SceneTree
## Run: godot --headless --path . -s tests/design_tokens_test.gd
## design/tokens.json is the one place the interface's colours, type, radii and spacing are defined. This checks that what is built
## from it (scenes/menu_theme.tres, docs/design-system.html) is not stale, and that the generators hold no colour of their own.
## The generators run in a legacy encoding (Python's UTF-8 mode and locale coercion off, the C locale): a generator that opens a file
## with the default encoding fails here as it does on Windows, where that encoding is not UTF-8.
## It needs a Python 3 on the PATH, started without a shell, and the project folder as the working directory (as `--path .` makes it).

const PYTHON_CANDIDATES := [["python3"], ["python"], ["py", "-3"]]  ## each an executable and its fixed arguments, in the order tried
const LEGACY_ENCODING := {"PYTHONUTF8": "0", "PYTHONCOERCECLOCALE": "0", "LC_ALL": "C"}  ## environment variables the generators inherit


## The first of `candidates` that exits 0 and whose `--version` output (stderr too, where a Python 2 prints it) starts "Python 3", or [] when none does.
## That rejects a program that is not Python, and the Microsoft Store stub that stands in for `python3` on Windows.
func _find_python(candidates: Array) -> Array:
	for candidate: Array in candidates:
		var output := []
		var code := OS.execute(candidate[0], PackedStringArray(candidate.slice(1) + ["--version"]), output, true)
		if code == 0 and "".join(output).strip_edges().begins_with("Python 3"):
			return candidate
	return []


## "" when `generated` is current, else why not: a stale file makes the generator exit 1 with no output, a crash exits 1 with a traceback.
func _check_generator(python: Array, generator: String, generated: String) -> String:
	var output := []
	var code := OS.execute(python[0], PackedStringArray(python.slice(1) + ["tools/" + generator, "--check"]), output, true)
	if code == 0:
		return ""
	var text := "".join(output).strip_edges()
	if code == 1 and text.is_empty():
		return "%s is stale: run %s tools/%s" % [generated, " ".join(python), generator]
	return "tools/%s failed (exit %d): %s" % [generator, code, text]


func _init() -> void:
	var godot := [OS.get_executable_path()]  # runs and prints a version, but is not Python
	var python := _find_python(PYTHON_CANDIDATES)
	TestUtil.check(_find_python([godot]).is_empty(), "a program that exits 0 and prints a version that does not start \"Python 3\" is taken for Python")
	TestUtil.check(_find_python([godot] + PYTHON_CANDIDATES) == python, "a candidate that is not Python 3 is not skipped for the next one")
	if python.is_empty():
		var tried := PYTHON_CANDIDATES.map(func(candidate: Array) -> String: return " ".join(candidate))
		TestUtil.check(false, "no Python 3 found (tried %s)" % ", ".join(tried))
	else:
		for variable in LEGACY_ENCODING:
			OS.set_environment(variable, LEGACY_ENCODING[variable])
		var problems := [_check_generator(python, "gen_theme.py", "scenes/menu_theme.tres"), _check_generator(python, "gen_design.py", "docs/design-system.html")]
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
