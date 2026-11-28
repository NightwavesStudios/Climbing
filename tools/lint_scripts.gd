extends SceneTree
## Compile every script in the project and report the ones that fail.
##
## Run headless:
##   godot --headless --script res://tools/lint_scripts.gd
##
## `load()` parses and compiles a script; a parse error makes it return null and
## Godot prints the real diagnostic (file:line) to stderr. This turns the
## editor's red squiggles into something CI can check.

const ROOTS := ["res://scripts", "res://tests", "res://tools"]

var _checked: int = 0
var _failed: Array[String] = []

func _initialize() -> void:
	print("═══ SCRIPT LINT ═══")
	for root in ROOTS:
		_walk(root)

	print("───────────────")
	print("Scripts checked: %d" % _checked)
	if _failed.is_empty():
		print("RESULT: PASS — every script compiles")
		quit(0)
		return

	print("FAILED (%d):" % _failed.size())
	for path in _failed:
		print("  " + path)
	print("RESULT: FAIL")
	quit(1)

func _walk(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		var full := path + "/" + entry
		if dir.current_is_dir():
			if not entry.begins_with("."):
				_walk(full)
		elif entry.ends_with(".gd"):
			_check_script(full)
		entry = dir.get_next()
	dir.list_dir_end()

func _check_script(path: String) -> void:
	_checked += 1
	var resource := ResourceLoader.load(path)
	if resource == null:
		_failed.append(path)
		return
	var script := resource as GDScript
	if script == null:
		_failed.append(path + " (not a GDScript)")
		return
	# load() returns a GDScript whose body failed to parse instead of null, and
	# it prints the real diagnostic ("The member X shadows a native class",
	# etc.) to stderr. Such a script has no base type and cannot be
	# instantiated. Do not use reload() here: it reports ERR_BUSY for scripts
	# that are already instantiated (every autoload) and fails them falsely.
	if String(script.get_instance_base_type()).is_empty() or not script.can_instantiate():
		_failed.append(path + " (parse error)")
