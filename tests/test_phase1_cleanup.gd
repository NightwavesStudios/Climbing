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
	var editor_script: GDScript = load("res://scripts/editor/editor_base.gd")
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
	var level_dirs: Array[String] = []
	var levels_root := DirAccess.open("res://data/levels/")
	if levels_root != null:
		levels_root.list_dir_begin()
		var entry := levels_root.get_next()
		while entry != "":
			if levels_root.current_is_dir() and not entry.begins_with("."):
				level_dirs.append(entry)
			entry = levels_root.get_next()
		levels_root.list_dir_end()
		level_dirs.sort()
	_check(level_dirs == ["tutorial", "weekly"],
		"only the Gym and weekly route folders remain (got %s)" % str(level_dirs))
	var weekly_granite_sample := false
	for path in weekly_files:
		var data = _read_json(path)
		if data is Dictionary and String(data.get("environment", "")) == "granite":
			weekly_granite_sample = true
	_check(weekly_granite_sample, "weekly routes include the Granite sample route")
	_finish("PHASE1_ROUTES_TESTLOG")

func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var raw := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(raw)
	return parsed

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

func test_weather_and_route_cleanup() -> void:
	var schema = load("res://scripts/environment/weather_schema.gd")
	_check(schema != null, "weather schema loads")
	if schema == null:
		_finish("PHASE1_CLEANUP_TESTLOG")
		return

	var expected_order := ["None", "Rain", "Fog", "Sandstorm", "Snow", "Hail", "Lightning"]
	var editor_script: GDScript = load("res://scripts/editor/editor_base.gd")
	var editor_constants: Dictionary = editor_script.get_script_constant_map() if editor_script else {}
	_check(editor_constants.get("WEATHER_NAMES", []) == expected_order,
		"editor weather picker matches the shared weather list")
	_check(schema.DISPLAY_NAMES.get(2, "") == "Fog", "weather index 2 is Fog (no Night)")
	_check(schema.DISPLAY_NAMES.get(3, "") == "Sandstorm", "weather index 3 is Sandstorm")
	_check(schema.DISPLAY_NAMES.get(4, "") == "Snow", "weather index 4 is Snow")
	_check(schema.DISPLAY_NAMES.get(5, "") == "Hail", "weather index 5 is Hail")
	_check(schema.DISPLAY_NAMES.get(6, "") == "Lightning", "weather index 6 is Lightning")
	_check(not schema.DISPLAY_NAMES.values().has("Night"), "weather list has no Night")
	_check(schema.EDITOR_NAMES.size() == 7 and not schema.EDITOR_NAMES.has("Wind"),
		"editor picker exposes none plus the 6 active weather types")

	var level_select_base: GDScript = load("res://scripts/ui/menus/level_select_base.gd")
	var select_constants: Dictionary = level_select_base.get_script_constant_map() if level_select_base else {}
	_check(select_constants.get("WEATHER_NAMES", {}) == schema.DISPLAY_NAMES,
		"level select weather tags match the shared weather list")

	var route_files: Array[String] = []
	route_files.append_array(_json_files("res://data/levels/tutorial/"))
	route_files.append_array(_json_files("res://data/levels/weekly/"))
	var speed_routes: Array[String] = []
	for path in route_files:
		var raw := FileAccess.get_file_as_string(path)
		if raw.contains("speed_time_limit"):
			speed_routes.append(path.get_file())
	_check(speed_routes.is_empty(), "no route carries cut speed data%s" % (
		"" if speed_routes.is_empty() else " (" + ", ".join(speed_routes) + ")"
	))
	_finish("PHASE1_CLEANUP_TESTLOG")

func test_asset_manifest() -> void:
	_check(AssetManifest.load_entries().size() > 0, "asset manifest loads")
	_check(AssetManifest.count_by_status("ready") == 20, "20 ready assets listed")
	_check(AssetManifest.count_by_status("planned") == 14, "14 planned assets listed")
	_check(AssetManifest.count_by_status("optional") == 3, "3 optional assets listed")
	var agreed_paths := {
		"overlay-soft-hold-1": "res://assets/images/holds/states/soft_hold_damage_1.png",
		"overlay-soft-hold-2": "res://assets/images/holds/states/soft_hold_damage_2.png",
		"overlay-soft-hold-3": "res://assets/images/holds/states/soft_hold_damage_3.png",
		"overlay-moving-cue": "res://assets/images/holds/states/moving_cue.png",
		"overlay-ice-frost": "res://assets/images/holds/states/ice_frost.png",
		"free-solo-banner": "res://assets/images/free_solo/banner.png",
		"free-solo-icon": "res://assets/images/free_solo/icon.png",
	}
	for entry in AssetManifest.load_entries():
		if not entry is Dictionary:
			_check(false, "manifest entry is an object")
			continue
		var path := String(entry.get("path", ""))
		var status := String(entry.get("status", ""))
		var id := String(entry.get("id", ""))
		if agreed_paths.has(id):
			_check(path == agreed_paths[id], "manifest path matches agreed list: " + id)
		if status == "ready":
			_check(AssetManifest.file_exists(path), "ready asset exists: " + path.get_file())
		elif status == "planned":
			_check(not AssetManifest.file_exists(path),
				"planned asset not present yet: " + path.get_file())
	_finish("PHASE1_MANIFEST_TESTLOG")
