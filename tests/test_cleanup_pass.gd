## test_cleanup_pass.gd
## Guards the old-design cleanup: the flashlight, demo/debug switches and the
## old skip-save state stay gone.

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

func _finish() -> void:
	_log += "RESULT: " + str(_checks - _failures) + "/" + str(_checks) + " checks passed, " + str(_failures) + " failed"
	print("==============================================")
	print(_log)
	assert(_failures == 0, "CLEANUP_PASS_TESTLOG: " + _log.replace("\n", " | "))

func test_cleanup_pass() -> void:
	var removed_files := [
		"res://assets/textures/light.png",
		"res://scripts/systems/debug.gd",
		"res://scripts/editor/grid_overlay.gd",
		"res://scripts/editor/editor_state.gd",
		"res://scenes/menus/original-horizontal-dark.svg",
		"res://assets/images/map/gym_location_icon.png",
		"res://assets/images/map/granite_location_map.png",
	]
	for path in removed_files:
		_check(not FileAccess.file_exists(path), "old file removed: " + path.get_file())

	var character_scene := FileAccess.get_file_as_string("res://scenes/player/character.tscn")
	_check(not character_scene.contains("PointLight2D"), "character scene has no flashlight light node")
	_check(not character_scene.contains("SpotLight2D"), "character scene has no SpotLight2D node")
	_check(not character_scene.contains("light.png"), "character scene no longer loads the light texture")

	var main_scene := FileAccess.get_file_as_string("res://scenes/main/main_scene.tscn")
	_check(not main_scene.contains("debug.gd"), "main scene has no debug script")
	_check(not main_scene.contains("name=\"Debug\""), "main scene has no Debug node")

	var project_text := FileAccess.get_file_as_string("res://project.godot")
	_check(not project_text.contains("ui_fps_toggle"), "FPS debug input action is removed")
	_check(not project_text.contains("rest_mode"), "unused rest_mode input action is removed")
	_check(not project_text.contains("editor_state.gd"), "unused EditorState autoload is removed")

	var menu_scene := FileAccess.get_file_as_string("res://scenes/menus/main_menu.tscn")
	_check(not menu_scene.contains("DemoNotice") and not menu_scene.contains("Demo Notice"),
		"main menu has no old demo notice popup")
	var menu_script := FileAccess.get_file_as_string("res://scripts/ui/menus/main_menu.gd")
	_check(not menu_script.contains("demo_notice") and not menu_script.contains("DEMO_NOTICE_KEY"),
		"main menu script has no demo notice code")

	var character_script := FileAccess.get_file_as_string("res://scripts/player/character_base.gd")
	_check(not character_script.contains("@export var debug"), "character debug export is removed")
	_check(not character_script.contains("@export var show_load_hud"), "character load HUD export is removed")
	_check(not character_script.contains("@export var aesthetic"), "character aesthetic toggle is removed")

	var game_state_base := FileAccess.get_file_as_string("res://scripts/systems/game_state_base.gd")
	_check(not game_state_base.contains("debug_unlock_all"), "debug unlock-all flag is removed")
	var game_state_progress := FileAccess.get_file_as_string("res://scripts/systems/game_state_progress.gd")
	_check(not game_state_progress.contains("record_level_skip") and not game_state_progress.contains("is_level_skipped"),
		"old skip-level state code is removed")

	var achievements := FileAccess.get_file_as_string("res://scripts/systems/achievements.gd")
	_check(not achievements.contains("DEMO_COMPLETE") and not achievements.contains("check_demo_complete"),
		"old demo achievement code is removed")

	var tree := Engine.get_main_loop() as SceneTree
	var gs: Node = tree.root.get_node_or_null("GameState") if tree != null else null
	_check(gs != null, "GameState autoload present")
	if gs != null:
		_check(gs.get("debug_unlock_all") == null, "GameState has no debug unlock-all property")
		_check(not gs.has_method("record_level_skip"), "GameState has no skip-level API")
		var backup: Dictionary = gs.get_save_data()
		gs.load_save_data({
			"completed_levels": {
				"res://data/levels/tutorial/tutorial_01.json": -1.0,
				"res://data/levels/tutorial/tutorial_02.json": 12.5,
			},
		})
		_check(not gs.is_level_completed("res://data/levels/tutorial/tutorial_01.json"),
			"old -1.0 skip marker cannot mark a route complete")
		_check(gs.is_level_completed("res://data/levels/tutorial/tutorial_02.json")
			and is_equal_approx(gs.get_level_completion_time("res://data/levels/tutorial/tutorial_02.json"), 12.5),
			"real completion time still loads")
		gs.load_save_data(backup)

	_finish()
