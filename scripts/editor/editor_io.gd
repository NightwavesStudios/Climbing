extends "res://scripts/editor/editor_workspace.gd"

func _on_copy_json():
	var env = get_node_or_null("/root/EnvironmentConfig")
	var env_name = env.get_current_environment_name().to_lower() if env else "gym"
	var data = {
		"name": climb_name if climb_name != "" else "Unnamed Route",
		"grade": climb_grade, "environment": env_name,
		"discipline": current_discipline, "weather": current_weather,
		"weather_intensity": current_weather_intensity,
		"time_of_day": current_time_of_day, "holds": [], "crashpads": []
	}
	if current_discipline == "roped" and belayer_position != Vector2.ZERO:
		data["belayer_position"] = {"x": belayer_position.x, "y": belayer_position.y}
	if wall and wall.has_method("get_polygon_data"):
		var pd = wall.get_polygon_data(); if pd: data["wall_polygon"] = pd
	for h in holds_container.get_children():
		var e = {"type": get_hold_type(h), "x": h.global_position.x, "y": h.global_position.y}
		var mods: Array = _hold_modifiers.get(h, [])
		if not mods.is_empty(): e["modifiers"] = mods.duplicate(true)
		if is_instance_valid(custom_spawn_hold) and h == custom_spawn_hold:
			e["custom_spawn"] = true
		data["holds"].append(e)
	for cp in crashpads_container.get_children():
		data["crashpads"].append({"x": cp.global_position.x, "y": cp.global_position.y})
	DisplayServer.clipboard_set(JSON.stringify(data, "\t"))
	_sfx(1.3); _notify("Route copied to clipboard")

func _on_paste_json():
	var clip = DisplayServer.clipboard_get()
	if clip.is_empty(): _notify("Clipboard empty", true); _sfx(0.5); return
	var json = JSON.new()
	if json.parse(clip) != OK: _notify("Invalid JSON in clipboard", true); _sfx(0.5); return
	var data = json.data
	if not "holds" in data: _notify("No holds data found", true); _sfx(0.5); return
	_on_clear()
	climb_name = data.get("name",""); if climb_name_input: climb_name_input.text = climb_name
	current_discipline = data.get("discipline","bouldering")
	if discipline_dropdown:
		match current_discipline:
			"bouldering": discipline_dropdown.select(0)
			"roped":      discipline_dropdown.select(1)
		_on_discipline_changed(discipline_dropdown.selected)
	var saved_grade: String = data.get("grade","VB")
	if grade_dropdown:
		var grades: Array[String] = V_GRADES if current_discipline == "bouldering" else YDS_GRADES
		var idx: int = grades.find(saved_grade); if idx >= 0: grade_dropdown.select(idx); _on_grade_changed(idx)
	if "belayer_position" in data and data["belayer_position"]:
		var bd: Dictionary = data["belayer_position"]
		_create_belayer_marker(Vector2(bd.get("x",0), bd.get("y",0)))
	var env: Node = get_node_or_null("/root/EnvironmentConfig")
	if is_instance_valid(env):
		var en: String = data.get("environment","gym")
		var types: Array = env.get_playable_environment_types()
		var matched: bool = false
		for i in range(types.size()):
			if env.get_environment_name(types[i]).to_lower() == en.to_lower():
				env.set_environment(types[i])
				current_environment = en   # FIX 4: sync env on paste
				matched = true; break
		if not matched and not types.is_empty():
			env.set_environment(types[0])
			current_environment = env.get_environment_name(types[0]).to_lower()
		_refresh_hold_palette_for_environment()
		update_wall_bounds()
	var lw: int = int(data.get("weather",0)); var li: float = float(data.get("weather_intensity",1.0))
	current_weather = lw; current_weather_intensity = li
	if weather_dropdown: weather_dropdown.select(clamp(lw,0,weather_dropdown.get_item_count()-1)); _on_weather_changed(lw)
	if weather_intensity_slider: weather_intensity_slider.value = li

	# ── Time of day ──────────────────────────────────────────────────────────
	var tod: int = int(data.get("time_of_day", -1))
	current_time_of_day = tod
	if time_of_day_dropdown:
		time_of_day_dropdown.select(tod + 1)
	_on_time_of_day_changed(tod + 1)

	for hd in data["holds"]:
		var tn: String = hd.get("type","JUG")
		if tn not in loaded_scenes: continue
		var hold: Node2D = loaded_scenes[tn].instantiate()
		if hold.has_method("set_hold_type_from_string"): hold.set_hold_type_from_string(tn)
		hold.global_position = Vector2(hd.get("x",0), hd.get("y",0))
		holds_container.add_child(hold); hold.add_to_group("holds"); hold.set_meta("editor_type", tn)
		if "modifiers" in hd and not (hd["modifiers"] as Array).is_empty():
			_hold_modifiers[hold] = (hd["modifiers"] as Array).duplicate(true)
			_refresh_hold_tint(hold)
		if hd.get("custom_spawn", false):
			custom_spawn_hold = hold
			hold.modulate = Color(0.4, 1.0, 0.5)
	if "crashpads" in data and crashpad_scene:
		for cpd in data["crashpads"]:
			var cp: Node2D = crashpad_scene.instantiate()
			cp.global_position = Vector2(cpd.get("x",0), cpd.get("y",0))
			crashpads_container.add_child(cp); cp.add_to_group("crashpads")
	if "wall_polygon" in data and wall and wall.has_method("set_polygon_data"):
		wall.set_polygon_data(data["wall_polygon"])
	update_wall_bounds(); _sfx(1.25); _notify("Route loaded: " + climb_name)


# ═══════════════════════════════════════════════════════════════════════════
#  SAVE / LOAD / NEW
# ═══════════════════════════════════════════════════════════════════════════

func _on_new_level():
	"""Start a fresh empty level — with unsaved‑changes guard."""
	if is_dirty:
		_show_confirm_dialog("Discard unsaved changes and start a new level?", _do_new_level)
	else:
		_do_new_level()

func _do_new_level():
	_on_clear()
	current_file_path = ""
	current_file_name = ""
	is_dirty = false
	_update_title_bar()
	_notify("New level — ready to create!")

func _on_save():
	"""Save.  If never saved, prompt for a name."""
	if current_file_path and not current_file_path.is_empty():
		_save_to_path(current_file_path)
	else:
		_show_save_dialog()

func _on_save_as():
	_show_save_dialog()


# ── ROUTE CHECK ─────────────────────────────────────────────────────────────

## Structural check that mirrors tools/validate_content.gd, so a route that
## passes here also passes content validation. Returns
## { "ok": bool, "errors": PackedStringArray, "warnings": PackedStringArray }.
func validate_current_route() -> Dictionary:
	var errors := PackedStringArray()
	var warnings := PackedStringArray()

	if climb_name.strip_edges().is_empty():
		errors.append("the route needs a name")
	if holds_container == null or holds_container.get_child_count() == 0:
		errors.append("the route has no holds")
		return {"ok": false, "errors": errors, "warnings": warnings}

	var starts := _count_type("START")
	var tops := _count_type("TOP")
	if starts == 0 and not is_instance_valid(custom_spawn_hold):
		warnings.append("no START hold or set spawn")
	if starts > MAX_START_HOLDS:
		warnings.append("%d START holds (max %d)" % [starts, MAX_START_HOLDS])
	if tops > MAX_TOP_HOLDS:
		warnings.append("%d TOP holds (max %d)" % [tops, MAX_TOP_HOLDS])
	if tops == 0 and not _wall_has_top_edge():
		warnings.append("no TOP hold and no top edge on the wall")
	if climb_grade.strip_edges().is_empty():
		warnings.append("no grade set")

	return {"ok": errors.is_empty(), "errors": errors, "warnings": warnings}


func _wall_has_top_edge() -> bool:
	if wall == null or not wall.has_method("get_polygon_data"):
		return false
	var poly: Dictionary = wall.get_polygon_data()
	if poly.is_empty():
		return false
	var edges: Array = poly.get("top_edge_indices", [])
	return not edges.is_empty()


func _on_check_pressed():
	var report := validate_current_route()
	var errors: PackedStringArray = report["errors"]
	var warnings: PackedStringArray = report["warnings"]
	if not report["ok"]:
		_notify("Check failed — " + "; ".join(errors), true)
		_sfx(0.5)
		if is_instance_valid(hint_label):
			hint_label.text = "Check found problems"
		return
	_sfx(1.1)
	if warnings.is_empty():
		_notify("Check passed — ready to save")
	else:
		_notify("Check passed with %d note%s — %s" % [
			warnings.size(), "" if warnings.size() == 1 else "s", "; ".join(warnings)])
	if is_instance_valid(hint_label):
		hint_label.text = "Check passed"


func _save_to_path(path: String):
	# Shipped routes live under res:// — they must never be overwritten from
	# the editor, so saves always go through the name dialog into user://levels.
	if path.begins_with("res://"):
		_notify("Shipped routes are read-only — use Save As", true)
		return
	var data = _build_save_data()
	var file = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		_notify("Failed to save level — check permissions", true)
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	current_file_path = path
	current_file_name = path.get_file().get_basename()
	is_dirty = false
	_update_title_bar()
	# Refresh level list so the new file appears immediately
	var lm := get_node_or_null("/root/LevelManager")
	if lm: lm.refresh_levels()
	_sfx(1.2)
	_notify("Saved: " + current_file_name)

func _build_save_data() -> Dictionary:
	"""Build the full level dictionary for saving (same structure as clipboard export)."""
	var env_name := "gym"
	var env := get_node_or_null("/root/EnvironmentConfig")
	if env:
		env_name = env.get_current_environment_name().to_lower()
	var data := {
		"name":              climb_name if climb_name != "" else "Unnamed Route",
		"grade":             climb_grade,
		"environment":       env_name,
		"discipline":        current_discipline,
		"weather":           current_weather,
		"weather_intensity": current_weather_intensity,
		"time_of_day":       current_time_of_day,
		"holds":             [],
		"crashpads":         [],
		"metadata":          {
			"editor_version": "2.0",
			"creator":        "Level Editor",
		},
	}
	if current_discipline == "roped" and belayer_position != Vector2.ZERO:
		data["belayer_position"] = {"x": belayer_position.x, "y": belayer_position.y}
	if wall and wall.has_method("get_polygon_data"):
		var pd = wall.get_polygon_data()
		if pd: data["wall_polygon"] = pd
	for h in holds_container.get_children():
		var e := {
			"type": get_hold_type(h),
			"x": h.global_position.x,
			"y": h.global_position.y,
		}
		var mods: Array = _hold_modifiers.get(h, [])
		if not mods.is_empty():
			e["modifiers"] = mods.duplicate(true)
		if is_instance_valid(custom_spawn_hold) and h == custom_spawn_hold:
			e["custom_spawn"] = true
		data["holds"].append(e)
	for cp in crashpads_container.get_children():
		data["crashpads"].append({"x": cp.global_position.x, "y": cp.global_position.y})
	return data

func _show_save_dialog():
	"""A small inline dialog that asks for a level name, then saves."""
	_close_level_browser()
	var dim := ColorRect.new()
	dim.name = "SaveDialogDim"
	dim.color = Color(0, 0, 0, 0.50)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			_close_dialog("SaveDialogDim")
	)
	ui_layer.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "SaveDialogPanel"
	panel.custom_minimum_size = Vector2(360, 200)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-180, -100)
	panel.add_theme_stylebox_override("panel", _panel_style())
	ui_layer.add_child(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left","margin_right","margin_top","margin_bottom"]:
		margin.add_theme_constant_override(s, 18)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	vbox.add_child(_label("Save route", FS_TITLE, C_TEXT))
	vbox.add_child(_label("Name", FS_SMALL, C_MUTED))

	var name_input := LineEdit.new()
	_style_line_edit(name_input)
	name_input.placeholder_text = "Route name"
	name_input.text = climb_name if climb_name != "" else ""
	name_input.custom_minimum_size.y = 32
	vbox.add_child(name_input)

	# Overwrite warning
	var warn_label := _label("", FS_MICRO, C_WARN)
	warn_label.visible = false
	vbox.add_child(warn_label)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	btn_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(btn_row)

	var cancel_btn := _make_flat_button("Cancel", Vector2(90, 30))
	btn_row.add_child(cancel_btn)

	var save_btn := _make_action_button("Save", C_SUCCESS, func(): pass)
	btn_row.add_child(save_btn)

	cancel_btn.pressed.connect(func(): _close_dialog("SaveDialogDim"); _close_dialog("SaveDialogPanel"))

	save_btn.pressed.connect(func():
		var raw := name_input.text.strip_edges()
		if raw.is_empty():
			warn_label.text = "Please enter a name"
			warn_label.visible = true
			return
		# Sanitise filename: keep only safe characters
		var safe_name := ""
		for ch in raw:
			safe_name += ch if ch in "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 _-" else "_"
		safe_name = safe_name.strip_edges()
		if safe_name.is_empty():
			safe_name = "Unnamed"
		var path := "user://levels/" + safe_name + ".climb"

		# Check overwrite
		if FileAccess.file_exists(path) and path != current_file_path:
			warn_label.text = "Level \"" + safe_name + "\" already exists!\nPress Save again to overwrite it."
			warn_label.visible = true
			# On second press, force overwrite
			save_btn.pressed.connect(func():
				_close_dialog("SaveDialogDim"); _close_dialog("SaveDialogPanel")
				_save_to_path(path)
			, CONNECT_ONE_SHOT)
			return

		_close_dialog("SaveDialogDim"); _close_dialog("SaveDialogPanel")
		_save_to_path(path)
	)

	# Focus the input once it is in the tree.
	await get_tree().process_frame
	name_input.grab_focus()

# --- Forward declarations for methods defined in the child layer ---
func _close_level_browser():
	pass
func _show_confirm_dialog(msg: String, on_confirm: Callable):
	pass
func _close_dialog(name: String):
	pass
func _on_clear():
	pass
func _notify(text: String, is_error: bool = false):
	pass
func _label(text: String, size: int, color: Color) -> Label:
	return null
func _panel_style(alpha: float = 0.98) -> StyleBoxFlat:
	return null
func _style_line_edit(le: LineEdit):
	pass
func _make_action_button(text: String, color: Color, cb: Callable) -> Button:
	return null
func _make_flat_button(text: String, min_size: Vector2) -> Button:
	return null
