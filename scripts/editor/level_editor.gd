extends "res://scripts/editor/editor_browser.gd"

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
		var mods = hd.get("modifiers", [])
		_spawn_editor_hold(
			String(hd["type"]),
			Vector2(hd["x"], hd["y"]),
			mods if mods is Array else [],
			bool(hd.get("custom_spawn", false))
		)
	for cpd in state["crashpads"]:
		_spawn_editor_crashpad(Vector2(cpd["x"], cpd["y"]))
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
