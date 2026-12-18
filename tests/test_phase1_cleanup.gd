## test_phase1_cleanup.gd
## Guards the Phase 1 release scope: cut systems stay cut, the shipped content
## stays at 12 Gym routes plus 2 weekly routes, and the art manifest matches
## the files on disk.

extends Node

var _checks: int = 0
var _failures: int = 0
var _log: String = ""

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		_log += "PASS: " + msg + "\n"
	else:
		_failures += 1
		_log += "FAIL: " + msg + "\n"

func _root() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root if tree != null else null

func _finish(name: String) -> void:
	_log += "RESULT: " + str(_checks - _failures) + "/" + str(_checks) + " checks passed, " + str(_failures) + " failed"
	print("==============================================")
	print(_log)
	assert(_failures == 0, name + ": " + _log.replace("\n", " | "))

func test_scope_stays_cut() -> void:
	var cut_paths := [
		"res://scripts/levels/speed_timer.gd",
		"res://scripts/climbing/switching_hold_modifier.gd",
		"res://scripts/climbing/hidden_hold_modifier.gd",
		"res://scripts/climbing/slippery_hold_modifier.gd",
		"res://scripts/climbing/hot_hold_modifier.gd",
		"res://scripts/climbing/fragile_hold_modifier.gd",
		"res://scenes/menus/project_mode_complete.tscn",
		"res://scripts/ui/menus/project_mode_complete.gd",
		"res://data/levels/tutorial/tutorial_07.json",
		"res://data/levels/tutorial/tutorial_09.json",
		"res://data/levels/weekly/weekly_03.json",
		"res://data/levels/weekly/weekly_04.json",
	]
	for path in cut_paths:
		_check(not FileAccess.file_exists(path), "cut file removed: " + path.get_file())

	var project_text := FileAccess.get_file_as_string("res://project.godot")
	_check(not project_text.contains("project_mode"), "project_mode input action is removed")
	var menu_text := FileAccess.get_file_as_string("res://scenes/menus/main_menu.tscn")
	_check(not menu_text.contains("LevelEditor"), "public editor menu entry is removed")

	var root := _root()
	var registry: Node = root.get_node_or_null("HoldModifierRegistry") if root else null
	_check(registry != null, "HoldModifierRegistry autoload present")
	if registry != null:
		var keys: Array = registry.get_all_modifier_types()
		keys.sort()
		_check(keys == ["falling", "moving", "soft_hold", "undercling"],
			"only the 4 kept modifiers remain (got %s)" % str(keys))
		for cut_key in ["switching", "hidden", "slippery", "hot", "fragile"]:
			_check(registry.create_modifier(cut_key) == null, "modifier '%s' cannot be created" % cut_key)

	_check(ClimbingDiscipline.Type.keys() == ["BOULDERING", "ROPED"],
		"only bouldering and roped disciplines remain")
	var editor_script: GDScript = load("res://scripts/editor/level_editor.gd")
	var constants: Dictionary = editor_script.get_script_constant_map() if editor_script else {}
	var weather_names: Array = constants.get("WEATHER_NAMES", [])
	_check(weather_names.size() == 7, "editor weather list has 7 entries")
	_check(not weather_names.has("Night") and not weather_names.has("Wind"),
		"weather picker exposes no Night or Wind")
	_finish("PHASE1_SCOPE_TESTLOG")

func test_environments_and_routes() -> void:
	var root := _root()
	var env: Node = root.get_node_or_null("EnvironmentConfig") if root else null
	_check(env != null, "EnvironmentConfig autoload present")
	if env != null:
		var playable: Array = env.get_playable_environment_types()
		_check(playable.size() == 5, "exactly 5 playable environments")
		_check(env.ENVIRONMENTS.size() == 6, "playable environments plus Menu Sunset only")
		_check(not env.is_playable_environment(env.EnvironmentType.MENU_SUNSET),
			"Menu Sunset is not playable")
		for key in ["gym", "granite", "sandstone", "ice", "building"]:
			var valid := false
			for env_type in env.get_all_environment_types():
				if String(env.get_environment_name(env_type)).to_lower() == key:
					valid = true
			_check(valid, "environment exists: " + key)

	var tutorial_files := _json_files("res://data/levels/tutorial/")
	var weekly_files := _json_files("res://data/levels/weekly/")
	_check(tutorial_files.size() == 12, "Gym ships 12 routes (got %d)" % tutorial_files.size())
	_check(weekly_files.size() == 2, "2 weekly routes ship (got %d)" % weekly_files.size())
	_finish("PHASE1_ROUTES_TESTLOG")

func _json_files(dir_path: String) -> Array[String]:
	var files: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return files
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.ends_with(".json"):
			files.append(dir_path + name)
		name = dir.get_next()
	dir.list_dir_end()
	return files

func test_asset_manifest() -> void:
	_check(AssetManifest.load_entries().size() > 0, "asset manifest loads")
	_check(AssetManifest.count_by_status("ready") == 20, "20 ready assets listed")
	_check(AssetManifest.count_by_status("planned") == 14, "14 planned assets listed")
	_check(AssetManifest.count_by_status("optional") == 3, "3 optional assets listed")
	for entry in AssetManifest.load_entries():
		if not entry is Dictionary:
			_check(false, "manifest entry is an object")
			continue
		var path := String(entry.get("path", ""))
		var status := String(entry.get("status", ""))
		if status == "ready":
			_check(AssetManifest.file_exists(path), "ready asset exists: " + path.get_file())
		elif status == "planned":
			_check(not AssetManifest.file_exists(path),
				"planned asset not present yet: " + path.get_file())
	_finish("PHASE1_MANIFEST_TESTLOG")
