class_name SettingsSchema
extends RefCounted
## Single source of truth for settings keys, option values and input labels.
## Shared by SettingsLoader, the Settings menu, InputHelper and the main menu.

const SETTINGS_PATH := "user://settings.cfg"
const PREFS_PATH := "user://prefs.cfg"
const DEFAULT_VOLUME := 0.5

const REBINDABLE_ACTIONS: Array[String] = [
	"select_left",
	"select_right",
	"select_left_foot",
	"select_right_foot",
	"restart",
	"route_view",
	"ui_cancel",
]

const ACTION_LABELS: Dictionary = {
	"select_left": "Left Hand",
	"select_right": "Right Hand",
	"select_left_foot": "Left Foot",
	"select_right_foot": "Right Foot",
	"restart": "Restart Climb",
	"route_view": "Route View (Tab)",
	"ui_cancel": "Pause / Cancel",
}

const FPS_CAP_VALUES: Array[int] = [0, 30, 60, 120, 144]

const WINDOW_MODES: Array[int] = [
	DisplayServer.WINDOW_MODE_WINDOWED,
	DisplayServer.WINDOW_MODE_FULLSCREEN,
	DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN,
]


static func apply_window_mode(index: int) -> void:
	if index >= 0 and index < WINDOW_MODES.size():
		DisplayServer.window_set_mode(WINDOW_MODES[index])


static func apply_vsync(enabled: bool) -> void:
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED
	)


static func apply_fps_cap(index: int) -> void:
	if index >= 0 and index < FPS_CAP_VALUES.size():
		Engine.max_fps = FPS_CAP_VALUES[index]


## Converts a saved keybind value to an InputEvent. Accepts the current
## var_to_str() string and the old integer physical_keycode format.
static func parse_keybind(value: Variant) -> InputEvent:
	if value is int:
		var ev := InputEventKey.new()
		ev.physical_keycode = value as Key
		return ev
	if value is String:
		return str_to_var(value) as InputEvent
	return null


static func action_label(action: String) -> String:
	return ACTION_LABELS.get(action, action.capitalize())


static func event_label(event: InputEvent) -> String:
	if event is InputEventKey:
		return (event as InputEventKey).as_text_physical_keycode()
	if event is InputEventMouseButton:
		return mouse_button_name((event as InputEventMouseButton).button_index)
	if event is InputEventJoypadButton:
		return joypad_button_name((event as InputEventJoypadButton).button_index)
	if event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		return joypad_axis_name(motion.axis, motion.axis_value)
	return "(unknown)"


static func joypad_button_name(button: int) -> String:
	match button:
		0:  return "Cross (A)"
		1:  return "Circle (B)"
		2:  return "Square (X)"
		3:  return "Triangle (Y)"
		4:  return "L1 (LB)"
		5:  return "R1 (RB)"
		6:  return "L2 (LT)"
		7:  return "R2 (RT)"
		8:  return "Select"
		9:  return "Start"
		10: return "L3 (LS)"
		11: return "R3 (RS)"
		12: return "D-Pad Up"
		13: return "D-Pad Down"
		14: return "D-Pad Left"
		15: return "D-Pad Right"
		_:   return "Button %d" % button


static func joypad_axis_name(axis: int, value: float) -> String:
	var dir := "Left" if value < 0 else "Right"
	match axis:
		0:  return "LS %s" % dir
		1:  return "LS %s" % ("Up" if value < 0 else "Down")
		2:  return "RS %s" % ("Left" if value < 0 else "Right")
		3:  return "RS %s" % ("Up" if value < 0 else "Down")
		4:  return "L2 Axis"
		5:  return "R2 Axis"
		_:  return "Axis %d %s" % [axis, dir]


static func mouse_button_name(button: int) -> String:
	match button:
		MOUSE_BUTTON_LEFT:    return "Left Click"
		MOUSE_BUTTON_RIGHT:   return "Right Click"
		MOUSE_BUTTON_MIDDLE:  return "Middle Click"
		_:                    return "Mouse %d" % button
