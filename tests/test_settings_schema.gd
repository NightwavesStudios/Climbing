## test_settings_schema.gd
## Checks the shared settings schema used by SettingsLoader, Settings and
## InputHelper: shared option lists, keybind parsing and event labels.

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
	assert(_failures == 0, "SETTINGS_SCHEMA_TESTLOG: " + _log.replace("\n", " | "))

func test_schema_constants() -> void:
	_check(SettingsSchema.SETTINGS_PATH == "user://settings.cfg", "settings path is shared")
	_check(SettingsSchema.PREFS_PATH == "user://prefs.cfg", "prefs path is shared")
	_check(SettingsSchema.FPS_CAP_VALUES == [0, 30, 60, 120, 144], "FPS caps are shared")
	_check(SettingsSchema.WINDOW_MODES.size() == 3, "window modes are shared")
	_check(SettingsSchema.REBINDABLE_ACTIONS.has("restart"), "restart is rebindable")
	_check(SettingsSchema.DEFAULT_VOLUME == 0.5, "default volume is shared")
	_finish()

func test_keybind_round_trip() -> void:
	var key_ev := InputEventKey.new()
	key_ev.physical_keycode = KEY_Q
	var saved := var_to_str(key_ev)
	var parsed := SettingsSchema.parse_keybind(saved) as InputEventKey
	_check(parsed != null, "string keybind parses")
	_check(parsed != null and parsed.physical_keycode == KEY_Q, "keybind keeps its keycode")

	var legacy := SettingsSchema.parse_keybind(KEY_E as int) as InputEventKey
	_check(legacy != null and legacy.physical_keycode == KEY_E, "old integer keybind still parses")
	_check(SettingsSchema.parse_keybind(null) == null, "unknown keybind value returns null")
	_finish()

func test_event_labels() -> void:
	var key_ev := InputEventKey.new()
	key_ev.physical_keycode = KEY_Q
	_check(SettingsSchema.event_label(key_ev).length() > 0, "keyboard event has a label")

	var mouse_ev := InputEventMouseButton.new()
	mouse_ev.button_index = MOUSE_BUTTON_LEFT
	_check(SettingsSchema.event_label(mouse_ev) == "Left Click", "mouse event label is friendly")

	var pad_ev := InputEventJoypadButton.new()
	pad_ev.button_index = 0
	_check(SettingsSchema.event_label(pad_ev) == "Cross (A)", "joypad event label is friendly")

	var axis_ev := InputEventJoypadMotion.new()
	axis_ev.axis = 1
	axis_ev.axis_value = -1.0
	_check(SettingsSchema.event_label(axis_ev) == "LS Up", "joypad axis label is friendly")
	_finish()
