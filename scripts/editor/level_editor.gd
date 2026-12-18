extends "res://scripts/editor/editor_io.gd"

func _on_open_level_browser():
	"""Open the level‑browser popup — with unsaved‑changes guard."""
	if is_dirty:
		_show_confirm_dialog("Discard unsaved changes and open a different level?", _open_level_browser_inner)
	else:
		_open_level_browser_inner()

func _open_level_browser_inner():
	_build_level_browser()


# ── Level‑browser popup ──────────────────────────────────────────────────────

var _browser_nodes: Array[Node] = []

func _build_level_browser():
	# Modal route browser: saved routes plus every shipped route, grouped by
	# collection. Collections with no routes never render, so the list cannot
	# show an empty shell for content that was removed.
	_close_level_browser()

	var dim := ColorRect.new()
	dim.name = "LbDim"
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			_close_level_browser()
	)
	ui_layer.add_child(dim)
	_browser_nodes.append(dim)

	var panel := PanelContainer.new()
	panel.name = "LbPanel"
	panel.custom_minimum_size = Vector2(620, 470)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-310, -235)
	panel.add_theme_stylebox_override("panel", _panel_style())
	ui_layer.add_child(panel)
	_browser_nodes.append(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left","margin_right","margin_top","margin_bottom"]:
		margin.add_theme_constant_override(s, 20)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	# ── Header ──────────────────────────────────────────────────────────────
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var title := _label("Open route", FS_TITLE, C_TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_btn := _make_flat_button("×", Vector2(32, 32))
	close_btn.tooltip_text = "Close (Esc)"
	close_btn.pressed.connect(_close_level_browser)
	hdr.add_child(close_btn)

	# ── Catalogue ───────────────────────────────────────────────────────────
	var user_paths := _user_level_paths()
	var groups := _shipped_route_groups()
	var shipped_count := 0
	for g in groups:
		shipped_count += (g["paths"] as Array).size()

	# ── Tab bar ─────────────────────────────────────────────────────────────
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	vbox.add_child(tabs)

	var user_tab := _make_flat_button("My routes (%d)" % user_paths.size(), Vector2(140, 32))
	var shipped_tab := _make_flat_button("Shipped (%d)" % shipped_count, Vector2(140, 32))
	tabs.add_child(user_tab)
	tabs.add_child(shipped_tab)

	# ── Scrollable list ─────────────────────────────────────────────────────
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 300)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.add_theme_constant_override("separation", 6)
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list_vbox)

	var clear_list := func():
		for c in list_vbox.get_children():
			list_vbox.remove_child(c)
			c.queue_free()

	var show_user := func():
		clear_list.call()
		user_tab.add_theme_color_override("font_color", C_ACCENT)
		shipped_tab.add_theme_color_override("font_color", C_TEXT)
		if user_paths.is_empty():
			list_vbox.add_child(_empty_state("No saved routes yet",
				"Build a route, then press Save — saved routes show up here."))
			return
		for p in user_paths:
			list_vbox.add_child(_build_level_row(String(p), true))

	var show_shipped := func():
		clear_list.call()
		shipped_tab.add_theme_color_override("font_color", C_ACCENT)
		user_tab.add_theme_color_override("font_color", C_TEXT)
		if groups.is_empty():
			list_vbox.add_child(_empty_state("No shipped routes found",
				"The content catalogue in data/collections.json is empty."))
			return
		for g in groups:
			var head := _label(String(g["title"]).to_upper(), FS_MICRO, C_ACCENT)
			head.custom_minimum_size.y = 24
			head.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			list_vbox.add_child(head)
			for p in (g["paths"] as Array):
				list_vbox.add_child(_build_level_row(String(p), false))

	user_tab.pressed.connect(show_user)
	shipped_tab.pressed.connect(show_shipped)

	# Saved routes first: it is the list an author is most likely to want.
	show_user.call()


## Every saved user route, as absolute paths.
func _user_level_paths() -> Array:
	var paths: Array = []
	var lm := get_node_or_null("/root/LevelManager")
	if lm:
		for lvl in lm.get_user_levels():
			paths.append(String(lvl.path))
	return paths


## Shipped routes grouped by collection, read straight from the content
## catalogue (the same file GameState loads) plus the weekly rotation. Groups
## with no routes are dropped, so a removed collection cannot leave a shell.
func _shipped_route_groups() -> Array:
	var groups: Array = []
	var catalog: Dictionary = {}
	if FileAccess.file_exists(COLLECTIONS_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(COLLECTIONS_PATH))
		if parsed is Dictionary:
			catalog = parsed
	for raw in catalog.get("collections", []):
		if not raw is Dictionary:
			continue
		var def: Dictionary = raw
		var paths: Array = []
		if def.has("levels") and def["levels"] is Array:
			for p in def["levels"]:
				if FileAccess.file_exists(String(p)):
					paths.append(String(p))
		else:
			var level_dir := String(def.get("level_dir", ""))
			if not level_dir.is_empty():
				var dir := DirAccess.open(LEVELS_ROOT + level_dir + "/")
				if dir:
					dir.list_dir_begin()
					var f := dir.get_next()
					while f != "":
						if not dir.current_is_dir() and (f.ends_with(".json") or f.ends_with(".climb")):
							paths.append(LEVELS_ROOT + level_dir + "/" + f)
						f = dir.get_next()
					dir.list_dir_end()
		paths.sort()
		if not paths.is_empty():
			groups.append({"title": String(def.get("name", def.get("id", "Routes"))), "paths": paths})
	var weekly: Array = []
	var dir := DirAccess.open(WEEKLY_LEVELS_DIR)
	if dir:
		dir.list_dir_begin()
		var f := dir.get_next()
		while f != "":
			if not dir.current_is_dir() and (f.ends_with(".json") or f.ends_with(".climb")):
				weekly.append(WEEKLY_LEVELS_DIR + f)
			f = dir.get_next()
		dir.list_dir_end()
	weekly.sort()
	if not weekly.is_empty():
		groups.append({"title": "Weekly challenge", "paths": weekly})
	return groups


func _empty_state(title: String, hint: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.add_child(_label(title, FS_SMALL, C_TEXT))
	var hint_lbl := _label(hint, FS_MICRO, C_MUTED)
	hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint_lbl)
	return box


## One route in the browser: name, meta line, Open (+ Delete when saved).
func _build_level_row(path: String, is_user: bool) -> PanelContainer:
	var name_str := path.get_file().get_basename().replace("_", " ").capitalize()
	var grade_str := ""
	var disc_str := ""
	var env_str := ""
	var hold_count := 0
	if FileAccess.file_exists(path):
		var file := FileAccess.open(path, FileAccess.READ)
		if file:
			var j := JSON.new()
			if j.parse(file.get_as_text()) == OK and j.data is Dictionary:
				var d: Dictionary = j.data
				name_str = String(d.get("name", name_str))
				grade_str = String(d.get("grade", ""))
				disc_str = String(d.get("discipline", ""))
				env_str = String(d.get("environment", ""))
				hold_count = (d.get("holds", []) as Array).size()
			file.close()

	var card := PanelContainer.new()
	var csty := StyleBoxFlat.new()
	csty.bg_color = Color(C_SURFACE.r, C_SURFACE.g, C_SURFACE.b, 0.55)
	csty.set_border_width_all(1); csty.border_color = C_BORDER
	csty.set_corner_radius_all(R_CARD)
	card.add_theme_stylebox_override("panel", csty)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var mrg := MarginContainer.new()
	for s in ["margin_left","margin_right","margin_top","margin_bottom"]:
		mrg.add_theme_constant_override(s, 10)
	card.add_child(mrg)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	mrg.add_child(hbox)

	var info_vbox := VBoxContainer.new()
	info_vbox.add_theme_constant_override("separation", 2)
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(info_vbox)

	var name_lbl := _label(name_str, FS_SMALL, C_TEXT)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_vbox.add_child(name_lbl)

	var meta_parts: Array[String] = []
	if grade_str != "":   meta_parts.append(grade_str)
	if disc_str != "":    meta_parts.append(disc_str.capitalize())
	if env_str != "":     meta_parts.append(env_str.capitalize())
	meta_parts.append("%d holds" % hold_count)
	info_vbox.add_child(_label("  ·  ".join(meta_parts), FS_MICRO, C_MUTED))

	var btn_col := VBoxContainer.new()
	btn_col.add_theme_constant_override("separation", 6)
	btn_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(btn_col)

	var path_copy := path
	var open_btn := _make_flat_button("Open", Vector2(72, 28))
	open_btn.pressed.connect(func():
		_close_level_browser()
		_load_level_from_file(path_copy)
	)
	btn_col.add_child(open_btn)

	if is_user:
		var delete_btn := _make_flat_button("Delete", Vector2(72, 28))
		delete_btn.add_theme_color_override("font_color", C_WARN)
		delete_btn.add_theme_color_override("font_hover_color", C_WARN)
		var path_copy2 := path
		var display_name := name_str
		delete_btn.pressed.connect(func():
			_close_level_browser()
			_show_confirm_dialog("Delete \"%s\"? This cannot be undone." % display_name, func():
				var lm := get_node_or_null("/root/LevelManager")
				if lm and lm.has_method("delete_user_level"):
					var lvi = lm.get_level_by_path(path_copy2)
					if lvi:
						lm.delete_user_level(lvi)
					if current_file_path == path_copy2:
						current_file_path = ""
						current_file_name = ""
						_update_title_bar()
					_notify("Deleted: " + display_name)
					_sfx(0.6)
			)
		)
		btn_col.add_child(delete_btn)

	return card


func _close_level_browser():
	"""Remove level‑browser overlay nodes."""
	for n in _browser_nodes:
		if is_instance_valid(n): n.queue_free()
	_browser_nodes.clear()


func _load_level_from_file(path: String) -> bool:
	"""Load a .climb file into the editor (reuses the paste‑logic)."""
	if not FileAccess.file_exists(path):
		_notify("File not found: " + path, true)
		return false
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		_notify("Could not open file", true)
		return false
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		_notify("Invalid level file", true)
		return false
	file.close()
	var data: Dictionary = json.data
	if not "holds" in data:
		_notify("No holds in level file", true)
		return false

	# ── Clear and load ─────────────────────────────────────────────────────
	_suppress_dirty = true   # prevent dirty spamming during load
	_on_clear()

	climb_name = data.get("name", "")
	if climb_name_input: climb_name_input.text = climb_name

	current_discipline = data.get("discipline", "bouldering")
	if discipline_dropdown:
		match current_discipline:
			"bouldering": discipline_dropdown.select(0)
			"roped":      discipline_dropdown.select(1)
		_on_discipline_changed(discipline_dropdown.selected)
	var saved_grade: String = data.get("grade", "VB")
	if grade_dropdown:
		var grades: Array[String] = V_GRADES if current_discipline == "bouldering" else YDS_GRADES
		var idx: int = grades.find(saved_grade)
		if idx >= 0: grade_dropdown.select(idx); _on_grade_changed(idx)

	if "belayer_position" in data and data["belayer_position"]:
		var bd: Dictionary = data["belayer_position"]
		_create_belayer_marker(Vector2(bd.get("x",0), bd.get("y",0)))

	var env: Node = get_node_or_null("/root/EnvironmentConfig")
	if is_instance_valid(env):
		var en: String = data.get("environment", "gym")
		var types: Array = env.get_playable_environment_types()
		var matched: bool = false
		for i in types.size():
			if env.get_environment_name(types[i]).to_lower() == en.to_lower():
				env.set_environment(types[i])
				current_environment = en
				matched = true; break
		if not matched and not types.is_empty():
			env.set_environment(types[0])
			current_environment = env.get_environment_name(types[0]).to_lower()
		_refresh_hold_palette_for_environment()
		update_wall_bounds()

	var lw: int = int(data.get("weather", 0))
	var li: float = float(data.get("weather_intensity", 1.0))
	current_weather = lw; current_weather_intensity = li
	if weather_dropdown:
		weather_dropdown.select(clamp(lw, 0, weather_dropdown.get_item_count() - 1))
		_on_weather_changed(lw)
	if weather_intensity_slider: weather_intensity_slider.value = li

	# ── Time of day ──────────────────────────────────────────────────────────
	var tod: int = int(data.get("time_of_day", -1))
	current_time_of_day = tod
	if time_of_day_dropdown:
		time_of_day_dropdown.select(tod + 1)
	_on_time_of_day_changed(tod + 1)

	for hd in data["holds"]:
		var tn: String = hd.get("type", "JUG")
		if tn not in loaded_scenes: continue
		var hold: Node2D = loaded_scenes[tn].instantiate()
		if hold.has_method("set_hold_type_from_string"):
			hold.set_hold_type_from_string(tn)
		hold.global_position = Vector2(hd.get("x",0), hd.get("y",0))
		holds_container.add_child(hold)
		hold.add_to_group("holds")
		hold.set_meta("editor_type", tn)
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
			crashpads_container.add_child(cp)
			cp.add_to_group("crashpads")

	if "wall_polygon" in data and wall and wall.has_method("set_polygon_data"):
		wall.set_polygon_data(data["wall_polygon"])

	# A shipped route is opened as a copy: clearing the save path sends the
	# next Save through the name dialog into user://levels instead of writing
	# back over res://data/levels/.
	var is_shipped := path.begins_with("res://")
	var loaded_name := String(data.get("name", path.get_file().get_basename()))
	current_file_path = "" if is_shipped else path
	current_file_name = loaded_name if is_shipped else path.get_file().get_basename()
	_suppress_dirty = false
	is_dirty = false
	update_wall_bounds()
	_update_title_bar()
	_sfx(1.25)
	if is_shipped:
		_notify("Shipped route opened as a copy — Save gives it a name")
	else:
		_notify("Loaded: " + current_file_name)
	return true


# ── Confirmation dialog ──────────────────────────────────────────────────────

func _show_confirm_dialog(msg: String, on_confirm: Callable):
	"""A simple yes/no confirmation overlay."""
	_close_confirm_dialog()

	var dim := ColorRect.new()
	dim.name = "ConfirmDim"
	dim.color = Color(0, 0, 0, 0.50)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(dim)

	var panel := PanelContainer.new()
	panel.name = "ConfirmPanel"
	panel.custom_minimum_size = Vector2(380, 160)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-190, -80)
	panel.add_theme_stylebox_override("panel", _panel_style())
	ui_layer.add_child(panel)

	var margin := MarginContainer.new()
	for s in ["margin_left","margin_right","margin_top","margin_bottom"]:
		margin.add_theme_constant_override(s, 20)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	margin.add_child(vbox)

	var msg_lbl := _label(msg, FS_SMALL, C_TEXT)
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(msg_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 10)
	btn_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(btn_row)

	var cancel_btn := _make_flat_button("Cancel", Vector2(100, 30))
	btn_row.add_child(cancel_btn)

	var confirm_btn := _make_action_button("Confirm", C_WARN, func():
		_close_confirm_dialog()
		on_confirm.call()
	)
	btn_row.add_child(confirm_btn)

	cancel_btn.pressed.connect(_close_confirm_dialog)


func _close_confirm_dialog():
	for name in ["ConfirmDim", "ConfirmPanel"]:
		var n := ui_layer.get_node_or_null(name)
		if n and is_instance_valid(n): n.queue_free()


func _close_dialog(name: String):
	var n := ui_layer.get_node_or_null(name)
	if n and is_instance_valid(n): n.queue_free()


# ═══════════════════════════════════════════════════════════════════════════
#  CLEAR / BACK
# ═══════════════════════════════════════════════════════════════════════════

func _on_clear():
	for h  in holds_container.get_children():    h.queue_free()
	for cp in crashpads_container.get_children(): cp.queue_free()
	if wall and wall.has_method("reset_polygon"): wall.reset_polygon()
	_hold_modifiers.clear(); _close_props_panel(); custom_spawn_hold = null
	current_discipline = "bouldering"; _clear_belayer_marker()
	_destroy_rope_visual()
	placing_belayer = false
	if discipline_dropdown: discipline_dropdown.select(0); _on_discipline_changed(0)
	climb_name = ""; climb_grade = "VB"
	if climb_name_input: climb_name_input.text = ""
	_populate_grade_dropdown()
	current_weather = 0; current_weather_intensity = 1.0
	if weather_dropdown: weather_dropdown.select(0); _on_weather_changed(0)
	if weather_intensity_slider: weather_intensity_slider.value = 1.0
	update_wall_bounds(); undo_stack.clear(); _sfx(0.6); _notify("Editor cleared")
	_mark_dirty()
	is_dirty = false    # clean — brand new or just cleared
	_update_title_bar()

func _on_back_pressed():
	if is_dirty:
		_show_confirm_dialog("Discard unsaved changes and go back?", func():
			_do_go_back()
		)
	else:
		_do_go_back()

func _do_go_back():
	_stop_testing(); _close_props_panel(); _close_level_browser(); _close_confirm_dialog()
	selected_hold_type = ""; placing_crashpad = false; placing_belayer = false
	_deselect_all_palette(); clear_preview()
	Transition.to("res://scenes/menus/main_menu.tscn")


# ═══════════════════════════════════════════════════════════════════════════
#  UNDO
# ═══════════════════════════════════════════════════════════════════════════

const MAX_UNDO = 50

func save_undo_state():
	var state = {
		"holds": [], "crashpads": [],
		"belayer_position": belayer_position, "wall_polygon": null,
		"weather": current_weather, "weather_intensity": current_weather_intensity,
	}
	for h in holds_container.get_children():
		state.holds.append({
			"type": get_hold_type(h), "x": h.global_position.x, "y": h.global_position.y,
			"modifiers": (_hold_modifiers.get(h, []) as Array).duplicate(true),
			"custom_spawn": (h == custom_spawn_hold)
		})
	for cp in crashpads_container.get_children():
		state.crashpads.append({"x": cp.global_position.x, "y": cp.global_position.y})
	if wall and wall.has_method("get_polygon_data"): state.wall_polygon = wall.get_polygon_data()
	undo_stack.append(state)
	if undo_stack.size() > MAX_UNDO: undo_stack.pop_front()
	_mark_dirty()

func undo_last_action():
	if undo_stack.is_empty(): _notify("Nothing to undo"); return
	var state = undo_stack.pop_back()
	for h  in holds_container.get_children():    h.queue_free()
	for cp in crashpads_container.get_children(): cp.queue_free()
	_hold_modifiers.clear(); _close_props_panel(); custom_spawn_hold = null
	for hd in state["holds"]:
		if hd["type"] not in loaded_scenes: continue
		var hold = loaded_scenes[hd["type"]].instantiate()
		if hold.has_method("set_hold_type_from_string"): hold.set_hold_type_from_string(hd["type"])
		hold.global_position = Vector2(hd["x"], hd["y"])
		holds_container.add_child(hold); hold.add_to_group("holds"); hold.set_meta("editor_type", hd["type"])
		if "modifiers" in hd and not (hd["modifiers"] as Array).is_empty():
			_hold_modifiers[hold] = (hd["modifiers"] as Array).duplicate(true)
			_refresh_hold_tint(hold)
		if hd.get("custom_spawn", false):
			custom_spawn_hold = hold
			hold.modulate = Color(0.4, 1.0, 0.5)
	if crashpad_scene:
		for cpd in state["crashpads"]:
			var cp = crashpad_scene.instantiate(); cp.global_position = Vector2(cpd["x"], cpd["y"])
			crashpads_container.add_child(cp); cp.add_to_group("crashpads")
	if state["belayer_position"] != Vector2.ZERO: _create_belayer_marker(state["belayer_position"])
	else: _clear_belayer_marker()
	if state["wall_polygon"] and wall and wall.has_method("set_polygon_data"):
		wall.set_polygon_data(state["wall_polygon"])
	if "weather" in state:
		current_weather = state["weather"]; current_weather_intensity = float(state.get("weather_intensity", 1.0))
		if weather_dropdown: weather_dropdown.select(clamp(current_weather,0,weather_dropdown.get_item_count()-1)); _on_weather_changed(current_weather)
		if weather_intensity_slider: weather_intensity_slider.value = current_weather_intensity
	update_wall_bounds(); _sfx(1.1); _notify("Undo")


# ═══════════════════════════════════════════════════════════════════════════
#  DRAW
# ═══════════════════════════════════════════════════════════════════════════

func _draw():
	var grid_col  = Color(0.42,0.42,0.48,0.30)
	var major_col = Color(0.46,0.47,0.55,0.38)
	var bdr_col   = Color(1.0, 1.0, 1.0, 0.22)

	draw_rect(Rect2(CANVAS_MIN_X, CANVAS_MIN_Y,
		CANVAS_MAX_X-CANVAS_MIN_X, CANVAS_MAX_Y-CANVAS_MIN_Y), bdr_col, false, 2.0)

	var bounds = _get_route_bounds()
	if bounds.valid:
		draw_rect(Rect2(bounds.min, bounds.size), Color(0.30,0.50,0.80, 0.22), true)
		draw_rect(Rect2(bounds.min, bounds.size), Color(0.40,0.70,1.00, 0.55), false, 3.0)

	if belayer_position != Vector2.ZERO and not is_testing:
		draw_circle(belayer_position, 15, Color(1,0.5,0,0.25))
		draw_arc(belayer_position, 20, 0, TAU, 32, Color.ORANGE, 2.0)
		var dangle_end = belayer_position + Vector2(0, 120)
		draw_line(belayer_position, dangle_end, Color(0.85,0.72,0.40,0.55), 2.5)

	if is_instance_valid(custom_spawn_hold):
		var sp = custom_spawn_hold.global_position
		draw_circle(sp, 18, Color(0.3,1.0,0.4,0.15))
		draw_arc(sp, 22, 0, TAU, 36, Color(0.3,1.0,0.4,0.80), 2.0)

	for h in holds_container.get_children():
		if _hold_modifiers.has(h) and not (_hold_modifiers[h] as Array).is_empty():
			# Motion path for moving modifiers: line + green start marker + red end marker.
			for md in (_hold_modifiers[h] as Array):
				if (md as Dictionary).get("type", "") == "moving":
					var sp := Vector2(float(md.get("start_x", 0.0)), float(md.get("start_y", 0.0)))
					var ep := Vector2(float(md.get("end_x",   0.0)), float(md.get("end_y",   0.0)))
					draw_line(sp, ep, Color(C_MODIFIER.r, C_MODIFIER.g, C_MODIFIER.b, 0.55), 2.0)
					draw_circle(sp, 6, Color(0.3, 1.0, 0.45, 0.55))
					draw_arc(sp, 9, 0, TAU, 24, Color(0.3, 1.0, 0.45, 0.9), 2.0)
					draw_circle(ep, 6, Color(1.0, 0.4, 0.3, 0.55))
					draw_arc(ep, 9, 0, TAU, 24, Color(1.0, 0.4, 0.3, 0.9), 2.0)
					# Small arrows indicate travel direction.
					var dir := (ep - sp).normalized()
					var mid := sp.lerp(ep, 0.5)
					draw_line(mid, mid + dir * 14.0, Color(1.0, 1.0, 1.0, 0.6), 2.0)
			draw_string(ThemeDB.fallback_font,
				h.global_position + Vector2(-5, -28),
				"M", HORIZONTAL_ALIGNMENT_LEFT, -1, 11,
				Color(C_MODIFIER.r, C_MODIFIER.g, C_MODIFIER.b, 0.85))

	if not grid_enabled: return

	var vr = get_viewport_rect()
	var half = vr.size / (2.0 * camera.zoom.x)
	var vmin = camera.position - half; var vmax = camera.position + half
	var dx = max(vmin.x, CANVAS_MIN_X); var ex = min(vmax.x, CANVAS_MAX_X)
	var dy = max(vmin.y, CANVAS_MIN_Y); var ey = min(vmax.y, CANVAS_MAX_Y)
	var sx = max(floor(dx/grid_size)*grid_size, CANVAS_MIN_X)
	var ex2 = min(ceil(ex/grid_size)*grid_size, CANVAS_MAX_X)
	var sy = max(floor(dy/grid_size)*grid_size, CANVAS_MIN_Y)
	var ey2 = min(ceil(ey/grid_size)*grid_size, CANVAS_MAX_Y)
	var x = sx
	while x <= ex2: draw_line(Vector2(x,dy), Vector2(x,ey), grid_col, 1.0); x += grid_size
	var y = sy
	while y <= ey2: draw_line(Vector2(dx,y), Vector2(ex,y), grid_col, 1.0); y += grid_size

	# Major grid lines every 128px (4 cells) for orientation.
	var major_step := grid_size * 4.0
	var mx = sx
	while mx <= ex2: draw_line(Vector2(mx,dy), Vector2(mx,ey), major_col, 1.5); mx += major_step
	var my = sy
	while my <= ey2: draw_line(Vector2(dx,my), Vector2(ex,my), major_col, 1.5); my += major_step

func _get_route_bounds() -> Dictionary:
	if holds_container.get_child_count() == 0:
		return {"min":Vector2.ZERO,"max":Vector2.ZERO,"valid":false}
	var mn_x=INF; var mx_x=-INF; var mn_y=INF; var mx_y=-INF
	for h in holds_container.get_children():
		mn_x=min(mn_x,h.global_position.x); mx_x=max(mx_x,h.global_position.x)
		mn_y=min(mn_y,h.global_position.y); mx_y=max(mx_y,h.global_position.y)
	var wmin=Vector2(mn_x-WALL_PADDING_SIDES, mn_y-WALL_PADDING_TOP)
	var wmax=Vector2(mx_x+WALL_PADDING_SIDES, mx_y+WALL_PADDING_BOTTOM)
	return {"min":wmin,"max":wmax,"center":(wmin+wmax)/2.0,"size":wmax-wmin,"valid":true}


# ═══════════════════════════════════════════════════════════════════════════
#  NOTIFICATION TOAST
# ═══════════════════════════════════════════════════════════════════════════

func _notify(text: String, is_error: bool = false):
	var old = ui_layer.get_node_or_null("Toast"); if old: old.queue_free()
	var ui_bottom = TOP_BAR_H + (DRAWER_H if not ui_panel_collapsed else 0.0) + 8.0

	# Minimal card-style toast: dark translucent panel, coloured edge/text only.
	var toast = PanelContainer.new(); toast.name = "Toast"
	toast.custom_minimum_size = Vector2(460, 40)
	toast.position = Vector2(get_viewport_rect().size.x/2.0 - 230.0, ui_bottom)
	var sty = StyleBoxFlat.new()
	sty.bg_color = Color(0.16, 0.09, 0.09, 0.97) if is_error else Color(0.07, 0.11, 0.08, 0.97)
	sty.set_border_width_all(1)
	sty.border_color = Color(1.0, 0.45, 0.4, 0.45) if is_error else Color(0.55, 0.85, 0.62, 0.4)
	sty.set_corner_radius_all(8)
	sty.shadow_color = Color(0, 0, 0, 0.35)
	sty.shadow_size  = 6
	toast.add_theme_stylebox_override("panel", sty)

	var margin = MarginContainer.new()
	for m in ["margin_left","margin_right","margin_top","margin_bottom"]:
		margin.add_theme_constant_override(m, 12)
	toast.add_child(margin)

	var lbl = Label.new(); lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment   = VERTICAL_ALIGNMENT_CENTER
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", FS_SMALL)
	lbl.add_theme_color_override("font_color", Color(1.0, 0.72, 0.68) if is_error else Color(0.82, 0.95, 0.85))
	margin.add_child(lbl)
	ui_layer.add_child(toast)

	await get_tree().create_timer(2.2).timeout
	if is_instance_valid(toast): toast.queue_free()


# ═══════════════════════════════════════════════════════════════════════════
#  HELPERS
# ═══════════════════════════════════════════════════════════════════════════

func _snap(pos: Vector2) -> Vector2:
	if not grid_enabled: return pos
	return Vector2(round(pos.x/grid_size)*grid_size, round(pos.y/grid_size)*grid_size)

func _world_to_screen(world_pos: Vector2) -> Vector2:
	return (world_pos - camera.global_position) * camera.zoom + get_viewport_rect().size * 0.5


# ── Widget helpers ──────────────────────────────────────────────────────────

func _label(text: String, size: int, color: Color) -> Label:
	var l = Label.new(); l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

## Shared card style for the drawer, side panels and dialogs.
func _panel_style(alpha: float = 0.98) -> StyleBoxFlat:
	var sty := StyleBoxFlat.new()
	sty.bg_color = Color(C_BG.r, C_BG.g, C_BG.b, alpha)
	sty.set_border_width_all(1)
	sty.border_color = C_BORDER
	sty.set_corner_radius_all(R_PANEL)
	sty.shadow_color = Color(0, 0, 0, 0.35)
	sty.shadow_size = 10
	return sty

func _hsep() -> HSeparator:
	var s = HSeparator.new()
	s.add_theme_color_override("color", C_BORDER)
	return s

func _bar_sep(parent: HBoxContainer):
	var s = ColorRect.new(); s.color = C_BORDER
	s.custom_minimum_size = Vector2(1, 22); parent.add_child(s)

func _style_line_edit(le: LineEdit):
	var n = StyleBoxFlat.new()
	n.bg_color = C_SURFACE; n.set_border_width_all(1); n.border_color = C_BORDER
	n.set_corner_radius_all(R_INPUT)
	le.add_theme_stylebox_override("normal", n)
	le.add_theme_font_size_override("font_size", FS_SMALL)
	le.add_theme_color_override("font_color", C_TEXT)
	le.add_theme_color_override("placeholder_font_color", C_MUTED)

func _make_option_button(min_w: int) -> OptionButton:
	var ob = OptionButton.new(); ob.custom_minimum_size = Vector2(min_w, 30)
	_style_option_button(ob); return ob

func _style_option_button(ob: OptionButton):
	ob.add_theme_font_size_override("font_size", FS_SMALL)
	ob.add_theme_constant_override("arrow_margin", 6)
	ob.add_theme_color_override("font_color", C_TEXT)
	var n = StyleBoxFlat.new()
	n.bg_color = C_SURFACE; n.set_border_width_all(1); n.border_color = C_BORDER
	n.set_corner_radius_all(R_INPUT); ob.add_theme_stylebox_override("normal", n)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = Color(0.18, 0.18, 0.22, 0.90); h.border_color = C_ACCENT
	ob.add_theme_stylebox_override("hover", h)
	var p := h.duplicate() as StyleBoxFlat
	p.bg_color = C_SURFACE
	ob.add_theme_stylebox_override("pressed", p)

func _make_action_button(text: String, color: Color, cb: Callable) -> Button:
	var btn = Button.new(); btn.text = text; btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(0, 38)
	btn.add_theme_font_size_override("font_size", FS_SMALL)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color.lightened(0.25))
	var n = StyleBoxFlat.new(); n.bg_color = C_SURFACE
	n.set_border_width_all(1); n.border_color = C_BORDER; n.set_corner_radius_all(R_CARD)
	btn.add_theme_stylebox_override("normal", n)
	var h = StyleBoxFlat.new(); h.bg_color = Color(C_SURFACE.r+0.07,C_SURFACE.g+0.07,C_SURFACE.b+0.07)
	h.content_margin_left = 12.0; h.content_margin_right = 12.0
	h.content_margin_top = 6.0; h.content_margin_bottom = 6.0
	h.set_border_width_all(1); h.border_color = color; h.set_corner_radius_all(R_CARD)
	btn.add_theme_stylebox_override("hover", h)
	var p = h.duplicate(); p.bg_color = Color(C_SURFACE.r+0.03,C_SURFACE.g+0.03,C_SURFACE.b+0.03)
	btn.add_theme_stylebox_override("pressed", p)
	btn.pressed.connect(cb); return btn

func _make_flat_button(text: String, min_size: Vector2) -> Button:
	var btn = Button.new(); btn.text = text; btn.custom_minimum_size = min_size
	btn.focus_mode = Control.FOCUS_NONE; btn.add_theme_font_size_override("font_size", FS_SMALL)
	btn.add_theme_color_override("font_hover_color", C_ACCENT.lightened(0.3))
	var n = StyleBoxFlat.new(); n.bg_color = C_SURFACE
	n.set_border_width_all(1); n.border_color = C_BORDER; n.set_corner_radius_all(R_CARD)
	btn.add_theme_stylebox_override("normal", n)
	var h = StyleBoxFlat.new(); h.bg_color = Color(C_SURFACE.r+0.07,C_SURFACE.g+0.07,C_SURFACE.b+0.07)
	h.set_border_width_all(1); h.border_color = C_ACCENT; h.set_corner_radius_all(R_CARD)
	btn.add_theme_stylebox_override("hover", h)
	var p = h.duplicate(); p.bg_color = Color(C_SURFACE.r+0.03,C_SURFACE.g+0.03,C_SURFACE.b+0.03)
	btn.add_theme_stylebox_override("pressed", p)
	return btn

func _drawer_col(parent: HBoxContainer, title: String) -> VBoxContainer:
	var col = VBoxContainer.new(); col.add_theme_constant_override("separation", 8); parent.add_child(col)
	var t = _label(title, FS_MICRO, C_ACCENT); col.add_child(t); return col

func _drawer_row(parent: VBoxContainer, lbl_text: String) -> HBoxContainer:
	var hb = HBoxContainer.new(); hb.add_theme_constant_override("separation", 10); parent.add_child(hb)
	var l = _label(lbl_text + ":", FS_SMALL, C_MUTED); l.custom_minimum_size = Vector2(64, 0)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hb.add_child(l)
	return hb

func _drawer_vsep(parent: HBoxContainer):
	var s = ColorRect.new(); s.color = C_BORDER
	s.custom_minimum_size = Vector2(1, 150); parent.add_child(s)
