extends Node
## Autoload that loads and applies saved settings on game startup.
## Settings are persisted to user://settings.cfg by the Settings UI scene.
## Without this loader, settings like volume, window mode, vsync, and keybinds
## would not take effect until the player opens the Settings menu.


func _ready() -> void:
	_load_and_apply()


func _load_and_apply() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SettingsSchema.SETTINGS_PATH) != OK:
		print("SettingsLoader: No saved settings to apply — using defaults")
		return

	# ── Audio ──────────────────────────────────────────────────────────────
	if cfg.has_section_key("audio", "master_volume_db"):
		AudioServer.set_bus_volume_db(0, cfg.get_value("audio", "master_volume_db"))
	if cfg.has_section_key("audio", "muted"):
		AudioServer.set_bus_mute(0, cfg.get_value("audio", "muted"))

	# ── Window mode ────────────────────────────────────────────────────────
	var wm_idx: int = cfg.get_value("video", "window_mode_index", 1)
	SettingsSchema.apply_window_mode(wm_idx)

	# ── VSync + FPS cap (single source of truth) ───────────────────────────
	apply_fps_cap()

	# ── Keybinds ───────────────────────────────────────────────────────────
	for action in SettingsSchema.REBINDABLE_ACTIONS:
		if cfg.has_section_key("keybinds", action):
			var ev := SettingsSchema.parse_keybind(cfg.get_value("keybinds", action))
			if ev:
				InputMap.action_erase_events(action)
				InputMap.action_add_event(action, ev)

	print("SettingsLoader: Applied saved settings from ", SettingsSchema.SETTINGS_PATH)


## Reads the saved VSync + FPS cap from settings.cfg and applies them.
## Safe to call from anywhere (menus, level entry) — it is idempotent and
## always leaves Engine.max_fps / vsync in the state the player configured.
func apply_fps_cap() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SettingsSchema.SETTINGS_PATH) != OK:
		return  # no saved settings — leave engine defaults

	var vsync_on: bool = cfg.get_value("video", "vsync_enabled", true)
	SettingsSchema.apply_vsync(vsync_on)

	# ── FPS cap (only meaningful when VSync is off) ────────────────────────
	if vsync_on:
		Engine.max_fps = 0
	else:
		SettingsSchema.apply_fps_cap(cfg.get_value("performance", "fps_cap_index", 0))
