extends "res://scripts/ui/menus/level_select_base.gd"

func _get_env_palette(env: String) -> Dictionary:
	return EnvironmentPalette.get_palette(env)

func _ready() -> void:
	# Show the shared persistent menu background
	MenuBackgroundManager.show()
	
	btn_prev.pressed.connect(_on_prev_pressed)
	btn_next.pressed.connect(_on_next_pressed)
	_populate_levels()
	_show_page(0)

func _populate_levels() -> void:
	var collection_id := GameState.get_current_collection()
	if collection_id == "":
		for id in GameState.get_all_collection_ids():
			if GameState.is_collection_unlocked(id):
				collection_id = id
				GameState.set_current_collection(id)
				break
	if collection_id == "":
		return
	var data := GameState.get_collection_data(collection_id)
	collection_title.text = data.get("name", collection_id)
	_levels.clear()
	for i in range(data.levels.size()):
		var lpath := data.levels[i] as String
		_levels.append({
			"index":     i,
			"path":      lpath,
			"unlocked":  GameState.is_level_unlocked(collection_id, i),
			"completed": GameState.is_level_completed(lpath),
			"time":      GameState.get_level_completion_time(lpath),
		})

func _load_json(level_path: String) -> Dictionary:
	if not FileAccess.file_exists(level_path):
		return {}
	var mtime := FileAccess.get_modified_time(level_path)
	var cached = _json_cache.get(level_path)
	if cached is Dictionary and int(cached.get("mtime", -1)) == mtime:
		return cached.get("data", {})
	var file := FileAccess.open(level_path, FileAccess.READ)
	if not file:
		return {}
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return {}
	var data: Dictionary = json.data if json.data is Dictionary else {}
	_json_cache[level_path] = { "mtime": mtime, "data": data }
	return data

func _show_page(index: int) -> void:
	if _levels.is_empty():
		return
	_current_index = index
	for child in page_container.get_children():
		child.queue_free()
	await get_tree().process_frame

	var meta: Dictionary = _levels[index]
	var json: Dictionary = _load_json(meta.path)

	var route_name:        String = json.get("name",             "Route %d" % (index + 1))
	var grade:             String = json.get("grade",             "—")
	var discipline:        String = json.get("discipline",        "bouldering")
	var environment:       String = json.get("environment",       "gym")
	var weather_int:       int    = int(json.get("weather",       0))
	var weather_intensity: float  = float(json.get("weather_intensity", 1.0))
	var time_of_day_int:   int    = int(json.get("time_of_day", -1))      # -1=random, 0=day, 1=dusk, 2=night
	var time_of_day:       float  = _tod_game_to_diagram(time_of_day_int)
	var holds:             Array  = json.get("holds",             [])
	var crashpads:         Array  = json.get("crashpads",         [])
	var palette                   = _get_env_palette(environment)

	var hbox := HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 0)
	page_container.add_child(hbox)

	var diagram_wrap := Control.new()
	diagram_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	diagram_wrap.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	diagram_wrap.size_flags_stretch_ratio = 0.56
	diagram_wrap.clip_contents = true
	hbox.add_child(diagram_wrap)

	var diagram: Control = _build_route_diagram(json, weather_int, weather_intensity, time_of_day, crashpads)
	diagram.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	diagram_wrap.add_child(diagram)

	if not meta.unlocked:
		_apply_locked_overlay(diagram_wrap)
		_desaturate_diagram(diagram)

	var divider := ColorRect.new()
	divider.color = Color(1, 1, 1, 0.08)
	divider.custom_minimum_size = Vector2(1, 0)
	divider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hbox.add_child(divider)

	var info_wrap := Control.new()
	info_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_wrap.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	info_wrap.size_flags_stretch_ratio = 0.44
	hbox.add_child(info_wrap)

	var info_vbox := VBoxContainer.new()
	info_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	info_vbox.add_theme_constant_override("separation", 0)
	info_wrap.add_child(info_vbox)

	var header_ctrl := Control.new()
	header_ctrl.custom_minimum_size = Vector2(0, 80)
	header_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_child(header_ctrl)

	var header_bg := ColorRect.new()
	header_bg.color = Color(palette.wall.r * 0.30, palette.wall.g * 0.30, palette.wall.b * 0.30, 0.55)
	header_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	header_ctrl.add_child(header_bg)

	var header_m := MarginContainer.new()
	header_m.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	header_m.add_theme_constant_override("margin_left",   18)
	header_m.add_theme_constant_override("margin_right",  14)
	header_m.add_theme_constant_override("margin_top",    10)
	header_m.add_theme_constant_override("margin_bottom", 10)
	header_ctrl.add_child(header_m)

	var header_hbox := HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 0)
	header_m.add_child(header_hbox)

	var grade_lbl := Label.new()
	grade_lbl.text = grade if meta.unlocked else "?"
	grade_lbl.add_theme_font_size_override("font_size", 40)
	grade_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grade_lbl.add_theme_color_override("font_color", Color.WHITE)
	header_hbox.add_child(grade_lbl)

	var num_lbl := Label.new()
	num_lbl.text = "#%02d" % (index + 1)
	num_lbl.add_theme_font_size_override("font_size", 11)
	num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	num_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.40))
	header_hbox.add_child(num_lbl)

	var accent := ColorRect.new()
	accent.color = palette.edge
	accent.custom_minimum_size = Vector2(0, 2)
	accent.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_child(accent)

	var name_m := MarginContainer.new()
	name_m.add_theme_constant_override("margin_left",   18)
	name_m.add_theme_constant_override("margin_right",  14)
	name_m.add_theme_constant_override("margin_top",    16)
	name_m.add_theme_constant_override("margin_bottom", 2)
	var name_lbl := Label.new()
	name_lbl.text = route_name if meta.unlocked else "Locked Route"
	name_lbl.add_theme_font_size_override("font_size", 18)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.88) if meta.unlocked else Color(1,1,1,0.25))
	name_m.add_child(name_lbl)
	info_vbox.add_child(name_m)

	var tags_m := MarginContainer.new()
	tags_m.add_theme_constant_override("margin_left",   18)
	tags_m.add_theme_constant_override("margin_right",  14)
	tags_m.add_theme_constant_override("margin_top",    8)
	tags_m.add_theme_constant_override("margin_bottom", 16)
	var tags_hbox := HBoxContainer.new()
	tags_hbox.add_theme_constant_override("separation", 5)
	tags_m.add_child(tags_hbox)
	info_vbox.add_child(tags_m)

	if meta.unlocked:
		_add_tag(tags_hbox, discipline.capitalize(),   Color(palette.wall.r, palette.wall.g, palette.wall.b, 0.30))
		_add_tag(tags_hbox, environment.capitalize(),  Color(palette.wall.r * 0.7, palette.wall.g * 0.7, palette.wall.b * 0.7, 0.30))
		if weather_int > 0:
			_add_tag(tags_hbox, WEATHER_NAMES.get(weather_int, ""), Color(0.35, 0.45, 0.58, 0.35))
		# Time-of-day tag: only show if meaningfully non-midday
		var tod_label := _time_of_day_label(time_of_day)
		if tod_label != "":
			_add_tag(tags_hbox, tod_label, Color(0.30, 0.30, 0.38, 0.35))

	var sep1 := ColorRect.new()
	sep1.color = Color(1, 1, 1, 0.06)
	sep1.custom_minimum_size = Vector2(0, 1)
	sep1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_child(sep1)

	var stats_m := MarginContainer.new()
	stats_m.add_theme_constant_override("margin_left",   18)
	stats_m.add_theme_constant_override("margin_right",  14)
	stats_m.add_theme_constant_override("margin_top",    16)
	stats_m.add_theme_constant_override("margin_bottom", 8)
	var stats_vbox := VBoxContainer.new()
	stats_vbox.add_theme_constant_override("separation", 12)
	stats_m.add_child(stats_vbox)
	info_vbox.add_child(stats_m)

	if meta.unlocked:
		if meta.completed:
			_add_stat(stats_vbox, "STATUS", "Completed", Color(0.35, 0.88, 0.50))
		else:
			_add_stat(stats_vbox, "STATUS", "Not yet climbed", Color(1, 1, 1, 0.35))
		if meta.completed and meta.time > 0.0:
			_add_stat(stats_vbox, "BEST TIME", _format_time(meta.time), Color(0.95, 0.80, 0.35))
		var foot_count := holds.filter(func(h): return h.get("type","") == "FOOT").size()
		var move_count := holds.size() - foot_count
		_add_stat(stats_vbox, "HOLDS", "%d moves  +  %d feet" % [move_count, foot_count], Color(1,1,1,0.55))
		if crashpads.size() > 0:
			_add_stat(stats_vbox, "CRASHPADS", str(crashpads.size()), Color(1,1,1,0.55))
	else:
		_add_stat(stats_vbox, "STATUS", "Complete the previous route to unlock", Color(1,1,1,0.28))

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_vbox.add_child(spacer)

	var sep2 := ColorRect.new()
	sep2.color = Color(1, 1, 1, 0.06)
	sep2.custom_minimum_size = Vector2(0, 1)
	sep2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.add_child(sep2)

	var btn_m := MarginContainer.new()
	btn_m.add_theme_constant_override("margin_left",   18)
	btn_m.add_theme_constant_override("margin_right",  14)
	btn_m.add_theme_constant_override("margin_top",    14)
	btn_m.add_theme_constant_override("margin_bottom", 18)
	info_vbox.add_child(btn_m)

	if meta.unlocked:
		var btn := UniversalButton.new()
		btn.text = "Climb Again" if meta.completed else "Climb"
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 42)
		btn.pressed.connect(_on_level_selected.bind(meta.path))
		btn_m.add_child(btn)
	else:
		var placeholder := Control.new()
		placeholder.custom_minimum_size = Vector2(0, 42)
		btn_m.add_child(placeholder)

	page_label.text = "%d / %d" % [index + 1, _levels.size()]
	_update_nav()
	call_deferred(&"_focus_climb_button")

# =============================================================================
# TIME-OF-DAY HELPERS
# =============================================================================

## Converts the game's time-of-day value (-1=random, 0=day, 1=dusk, 2=night)
## to the diagram's float representation (0-1, 0.5 = noon).

# --- Forward declarations for methods defined in the child layer ---
func _tod_game_to_diagram(tod: int) -> float:
	return 0.0
func _time_of_day_label(tod: float) -> String:
	return ""
func _add_tag(parent: HBoxContainer, text: String, bg: Color) -> void:
	pass
func _add_stat(parent: VBoxContainer, label_text: String, value_text: String, value_color: Color) -> void:
	pass
func _desaturate_diagram(diagram_root: Control) -> void:
	pass
func _apply_locked_overlay(parent: Control) -> void:
	pass
func _build_route_diagram(
		json:              Dictionary,
		weather_int:       int   = 0,
		weather_intensity: float = 1.0,
		_time_of_day:      float = 0.5,
		crashpads_data:    Array = []
) -> Control:
	return null
func _format_time(seconds: float) -> String:
	return ""
func _update_nav() -> void:
	pass
func _on_prev_pressed() -> void:
	pass
func _on_next_pressed() -> void:
	pass
func _focus_climb_button() -> void:
	pass
func _on_level_selected(level_path: String) -> void:
	pass
