extends "res://scripts/editor/editor_dialogs.gd"
## Route browser popup and route-file loading for the level editor.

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
				paths = _list_level_files(LEVELS_ROOT + level_dir + "/")
		paths.sort()
		if not paths.is_empty():
			groups.append({"title": String(def.get("name", def.get("id", "Routes"))), "paths": paths})
	var weekly := _list_level_files(WEEKLY_LEVELS_DIR)
	if not weekly.is_empty():
		groups.append({"title": "Weekly challenge", "paths": weekly})
	return groups


## All level files in a directory, sorted by path.
func _list_level_files(dir_path: String) -> Array:
	var files: Array = []
	var dir := DirAccess.open(dir_path)
	if dir:
		dir.list_dir_begin()
		var f := dir.get_next()
		while f != "":
			if not dir.current_is_dir() and (f.ends_with(".json") or f.ends_with(".climb")):
				files.append(dir_path + f)
			f = dir.get_next()
		dir.list_dir_end()
	files.sort()
	return files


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
		var mods = hd.get("modifiers", [])
		_spawn_editor_hold(
			String(hd.get("type", "JUG")),
			Vector2(hd.get("x", 0), hd.get("y", 0)),
			mods if mods is Array else [],
			bool(hd.get("custom_spawn", false))
		)

	if "crashpads" in data:
		for cpd in data["crashpads"]:
			_spawn_editor_crashpad(Vector2(cpd.get("x", 0), cpd.get("y", 0)))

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


## Instantiate one hold in the editor and restore its modifier data.
func _spawn_editor_hold(type_key: String, pos: Vector2, modifiers: Array = [], make_custom_spawn: bool = false) -> Node2D:
	if type_key not in loaded_scenes:
		return null
	var hold: Node2D = loaded_scenes[type_key].instantiate()
	if hold.has_method("set_hold_type_from_string"):
		hold.set_hold_type_from_string(type_key)
	hold.global_position = pos
	holds_container.add_child(hold)
	hold.add_to_group("holds")
	hold.set_meta("editor_type", type_key)
	if not modifiers.is_empty():
		_hold_modifiers[hold] = modifiers.duplicate(true)
		_refresh_hold_tint(hold)
	if make_custom_spawn:
		custom_spawn_hold = hold
		hold.modulate = Color(0.4, 1.0, 0.5)
	return hold


func _spawn_editor_crashpad(pos: Vector2) -> void:
	if crashpad_scene == null:
		return
	var cp: Node2D = crashpad_scene.instantiate()
	cp.global_position = pos
	crashpads_container.add_child(cp)
	cp.add_to_group("crashpads")


# --- Forward declarations for methods defined in the child layer ---
func _on_clear():
	pass
