extends Node
## Headless test runner.
##
## Discovers every `res://tests/test_*.gd`, instantiates it, and calls each
## `test_*` method it declares. Tests follow the existing convention of keeping
## their own `_failures` counter, so the runner reports per-file results and
## exits non-zero when anything failed.
##
## Usage:
##   godot --headless --path . res://tests/test_runner.tscn
##
## A plain `--script` run would skip the game's autoloads, which some tests
## (weekly leaderboard, rotation) legitimately need, so this runs as a scene.

const TESTS_DIR := "res://tests/"

var _checks_total: int = 0
var _failures_total: int = 0
var _files_run: int = 0
var _files_failed: int = 0

func _ready() -> void:
	print("═══ TEST RUN ═══")
	for path in _discover_test_files():
		_run_file(path)
	print("───────────────")
	print("Files: %d run, %d failed" % [_files_run, _files_failed])
	print("TOTALS: failures=%d" % _failures_total)
	print("RESULT: %s" % ("PASS" if _failures_total == 0 else "FAIL"))
	get_tree().quit(0 if _failures_total == 0 else 1)

func _discover_test_files() -> Array[String]:
	var files: Array[String] = []
	var dir := DirAccess.open(TESTS_DIR)
	if dir == null:
		push_error("test_runner: cannot open " + TESTS_DIR)
		return files
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.begins_with("test_") and name.ends_with(".gd"):
			files.append(TESTS_DIR + name)
		name = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files

func _run_file(path: String) -> void:
	var script := load(path)
	if script == null:
		push_error("test_runner: could not load " + path)
		_failures_total += 1
		_files_failed += 1
		return

	var instance: Node = script.new()
	if instance == null:
		push_error("test_runner: could not instantiate " + path)
		_failures_total += 1
		_files_failed += 1
		return

	# Deliberately NOT added to the tree: some tests (weekly leaderboard) do
	# their work in _ready() and call quit() themselves, which would kill the
	# run. Tests use Engine.get_main_loop() when they need the tree.
	var methods := _test_methods(instance)
	if methods.is_empty():
		push_warning("test_runner: %s declares no test_* methods — skipped" % path)
		instance.queue_free()
		return

	print("── %s (%d tests)" % [path.get_file(), methods.size()])
	for method in methods:
		instance.call(method)

	var failures := 0
	var reported = instance.get("_failures")
	if reported != null:
		failures = int(reported)
	var checks := 0
	var reported_checks = instance.get("_checks")
	if reported_checks != null:
		checks = int(reported_checks)

	_checks_total += checks
	_failures_total += failures
	_files_run += 1
	if failures > 0:
		_files_failed += 1
	print("   %s: %d/%d checks passed" % [
		"FAIL" if failures > 0 else "ok", checks - failures, checks
	])

	instance.free()

func _test_methods(instance: Node) -> Array[String]:
	var seen: Dictionary = {}
	var methods: Array[String] = []
	for entry in instance.get_method_list():
		var method_name: String = entry.get("name", "")
		if not method_name.begins_with("test_"):
			continue
		if seen.has(method_name):
			continue
		seen[method_name] = true
		methods.append(method_name)
	methods.sort()
	return methods
