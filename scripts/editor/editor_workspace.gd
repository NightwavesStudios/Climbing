extends "res://scripts/editor/editor_properties.gd"

# ═══════════════════════════════════════════════════════════════════════════
#  FIX 1 — FALLING HOLD MODIFIER  (runtime component management)
# ═══════════════════════════════════════════════════════════════════════════

const _FALLING_MOD_NODE_NAME := "_FallingModifier"

func _registry() -> Node:
	return get_node_or_null("/root/HoldModifierRegistry")

## Attach all serialised modifier components to a hold node.
func _attach_all_modifiers(hold: Node2D):
	EditorModifierTools.attach_all(hold, _hold_modifiers.get(hold, []), _registry())

## Attach a single modifier component.
func _attach_modifier_component(hold: Node2D, data: Dictionary):
	EditorModifierTools.attach_component(hold, data, _registry())

## Remove a modifier component by type.
func _detach_modifier_component(hold: Node2D, type_key: String):
	EditorModifierTools.detach_component(hold, type_key, _registry())

## Update live parameters on an already-attached component.
func _sync_modifier_component(hold: Node2D, data: Dictionary):
	EditorModifierTools.sync_component(hold, data, _registry())

func _attach_falling_modifier(hold: Node2D, data: Dictionary):
	EditorModifierTools.attach_falling(hold, data, _registry())


# ═══════════════════════════════════════════════════════════════════════════
#  FIX 2 — ROPE VISUAL
# ═══════════════════════════════════════════════════════════════════════════

func _create_rope_visual():
	_destroy_rope_visual()
	if belayer_position == Vector2.ZERO: return
	if current_discipline != "roped": return

	_rope_visual = Line2D.new()
	_rope_visual.name = "RopeVisual"
	_rope_visual.default_color = Color(0.85, 0.72, 0.40, 0.85)
	_rope_visual.width = 3.0
	_rope_visual.z_index = 50
	add_child(_rope_visual)

func _destroy_rope_visual():
	if _rope_visual and is_instance_valid(_rope_visual):
		_rope_visual.queue_free()
	_rope_visual = null

func _update_rope_visual():
	if not _rope_visual or not is_instance_valid(_rope_visual): return
	if belayer_position == Vector2.ZERO:
		_rope_visual.clear_points()
		return
	var anchor = belayer_position
	var end_pos: Vector2
	if is_instance_valid(preview_player_ref):
		end_pos = preview_player_ref.global_position
	else:
		end_pos = anchor + Vector2(0, 400)

	_rope_visual.clear_points()
	var seg := 20
	var sag = clamp(anchor.distance_to(end_pos) * 0.18, 20.0, 300.0)
	for i in range(seg + 1):
		var t := float(i) / float(seg)
		var pt = anchor.lerp(end_pos, t)
		pt.y += sag * 4.0 * t * (1.0 - t)
		_rope_visual.add_point(pt)


# ═══════════════════════════════════════════════════════════════════════════
#  PROCESS
# ═══════════════════════════════════════════════════════════════════════════

func _process(delta):
	update_camera(delta)
	_update_preview()
	_update_info_label()
	if is_testing and is_instance_valid(preview_player_ref):
		camera.position = camera.position.lerp(preview_player_ref.global_position, 8.0 * delta)
		_update_rope_visual()
	queue_redraw()

func update_camera(delta):
	if is_testing: return
	var move = Vector2.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):    move.y -= 1
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):  move.y += 1
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):  move.x -= 1
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): move.x += 1
	if move.length() > 0:
		camera.position += move.normalized() * PAN_SPEED * delta / camera.zoom.x


# ═══════════════════════════════════════════════════════════════════════════
#  INPUT
# ═══════════════════════════════════════════════════════════════════════════

func _input(event):
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_Z and (event.ctrl_pressed or event.meta_pressed):
			if not is_testing: undo_last_action(); return
		# Snapping is the single most-used toggle, so it gets a key. Ignore it
		# while the route-name field has focus so typing never flips it.
		if event.keycode == KEY_G and not is_testing \
		and not (get_viewport().gui_get_focus_owner() is LineEdit):
			_set_grid(not grid_enabled)
			return
		match event.keycode:
			KEY_ESCAPE:
				if is_testing: _stop_testing(); return
				if _place_move_key != "":
					_cancel_move_point_placement(); _notify("Point placement cancelled"); return
				if props_panel and is_instance_valid(props_panel): _close_props_panel(); return
				selected_hold_type = ""; placing_crashpad = false; placing_belayer = false
				_deselect_all_palette(); clear_preview()
				dragging_hold = null; dragging_crashpad = null
			KEY_DELETE, KEY_BACKSPACE:
				if not is_testing:
					if dragging_hold:       _delete_hold(dragging_hold)
					elif dragging_crashpad: _delete_crashpad(dragging_crashpad)

	if is_testing: return
	if _is_mouse_over_ui(): return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _place_move_key != "":
					_place_move_point()
					return
				if props_panel and is_instance_valid(props_panel): _close_props_panel()
				_handle_left_click()
			else:
				if dragging_hold and dragging_hold.global_position != drag_start_position:
					save_undo_state(); update_wall_bounds()
				elif dragging_crashpad and dragging_crashpad.global_position != crashpad_drag_start_position:
					save_undo_state()
				dragging_hold = null; dragging_crashpad = null

		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			if _place_move_key != "":
				_cancel_move_point_placement(); _notify("Point placement cancelled")
				return
			var pos  = get_global_mouse_position()
			var hold = _get_hold_at(pos)
			if hold:
				if event.shift_pressed:    _set_custom_spawn(hold)
				elif event.ctrl_pressed:   _open_props_panel(hold)
				else:                      _delete_hold(hold)
			else:
				var cp = _get_crashpad_at(pos)
				if cp: _delete_crashpad(cp)

		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.zoom = (camera.zoom * (1.0 + ZOOM_SPEED)).clamp(
				Vector2(MIN_ZOOM,MIN_ZOOM), Vector2(MAX_ZOOM,MAX_ZOOM))
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.zoom = (camera.zoom * (1.0 - ZOOM_SPEED)).clamp(
				Vector2(MIN_ZOOM,MIN_ZOOM), Vector2(MAX_ZOOM,MAX_ZOOM))

	elif event is InputEventMagnifyGesture:
		var z = (event.factor - 1.0) * TRACKPAD_ZOOM_SPEED
		camera.zoom = (camera.zoom * (1.0 + z)).clamp(
			Vector2(MIN_ZOOM,MIN_ZOOM), Vector2(MAX_ZOOM,MAX_ZOOM))

	elif event is InputEventPanGesture:
		camera.position += event.delta * 50.0 / camera.zoom.x

	elif event is InputEventMouseMotion:
		if dragging_hold:
			var p = _snap(get_global_mouse_position() + drag_offset)
			dragging_hold.global_position = p.clamp(
				Vector2(CANVAS_MIN_X, CANVAS_MIN_Y), Vector2(CANVAS_MAX_X, CANVAS_MAX_Y))
		elif dragging_crashpad:
			var p = _snap(get_global_mouse_position() + drag_offset)
			dragging_crashpad.global_position = p.clamp(
				Vector2(CANVAS_MIN_X, CANVAS_MIN_Y), Vector2(CANVAS_MAX_X, CANVAS_MAX_Y))

func _handle_left_click():
	var pos = get_global_mouse_position()
	if selected_hold_type == "" and not placing_belayer and not placing_crashpad:
		var empty_hold: Node2D = _get_hold_at(pos)
		if empty_hold:
			save_undo_state()
			dragging_hold = empty_hold
			drag_offset = empty_hold.global_position - pos
			drag_start_position = empty_hold.global_position
			return
	if placing_belayer:
		save_undo_state(); _create_belayer_marker(_snap(pos))
		placing_belayer = false; _deselect_all_palette(); return

	if placing_crashpad and crashpad_scene:
		_place_crashpad(_snap(pos))
		return

	if selected_hold_type and selected_hold_type in loaded_scenes:
		_place_hold(_snap(pos))
		return

	var hold = _get_hold_at(pos)
	if hold:
		save_undo_state()
		dragging_hold = hold; drag_offset = hold.global_position - pos
		drag_start_position = hold.global_position
		return
	var cp = _get_crashpad_at(pos)
	if cp:
		save_undo_state()
		dragging_crashpad = cp; drag_offset = cp.global_position - pos
		crashpad_drag_start_position = cp.global_position

func _is_mouse_over_ui() -> bool:
	var mp = get_viewport().get_mouse_position()
	if mp.y < TOP_BAR_H:  return true
	if not ui_panel_collapsed and mp.y < TOP_BAR_H + DRAWER_H: return true
	if palette_panel and palette_panel.visible:
		if Rect2(palette_panel.global_position, palette_panel.size).has_point(mp): return true
	if props_panel and is_instance_valid(props_panel):
		if Rect2(props_panel.position, props_panel.size).has_point(mp): return true
	return false


# ═══════════════════════════════════════════════════════════════════════════
#  HOLDS
# ═══════════════════════════════════════════════════════════════════════════

func _place_hold(pos: Vector2) -> bool:
	if not selected_hold_type or selected_hold_type not in loaded_scenes: return false

	# FIX 4: hard guard — block placement if hold isn't valid for this wall type
	var registry = get_node_or_null("/root/HoldRegistry")
	if registry and not registry.is_hold_valid_for_wall(selected_hold_type, current_environment):
		_notify("'%s' hold not available on %s walls" % [selected_hold_type, current_environment], true)
		_sfx(0.5)
		return false

	pos = pos.clamp(Vector2(CANVAS_MIN_X,CANVAS_MIN_Y), Vector2(CANVAS_MAX_X,CANVAS_MAX_Y))
	if selected_hold_type == "START" and _count_type("START") >= MAX_START_HOLDS:
		_notify("Max %d START holds" % MAX_START_HOLDS, true); _sfx(0.5); return false
	if selected_hold_type == "TOP"   and _count_type("TOP")   >= MAX_TOP_HOLDS:
		_notify("Max %d TOP holds" % MAX_TOP_HOLDS, true); _sfx(0.5); return false
	if _too_close(pos, null):
		_notify("Too close to another hold", true); _sfx(0.5); return false
	if not _is_reachable(pos, null):
		_notify("Hold out of reach from route", true); _sfx(0.5); return false
	save_undo_state()
	var hold = loaded_scenes[selected_hold_type].instantiate()
	if hold.has_method("set_hold_type_from_string"): hold.set_hold_type_from_string(selected_hold_type)
	hold.global_position = pos
	holds_container.add_child(hold)
	hold.add_to_group("holds")
	hold.set_meta("editor_type", selected_hold_type)
	_sfx(1.2)
	update_wall_bounds()
	return true

func _delete_hold(hold: Node2D):
	_hold_modifiers.erase(hold)
	if props_hold == hold: _close_props_panel()
	save_undo_state()
	if hold == dragging_hold: dragging_hold = null
	if hold == custom_spawn_hold: custom_spawn_hold = null
	hold.queue_free(); _sfx(0.7)
	update_wall_bounds()

func _get_hold_at(pos: Vector2, max_dist: float = 44.0) -> Node2D:
	var closest: Node2D = null; var cd = max_dist
	for h in holds_container.get_children():
		var d = h.global_position.distance_to(pos)
		if d < cd: cd = d; closest = h
	return closest

func _place_crashpad(pos: Vector2) -> bool:
	if not crashpad_scene: _notify("Crashpad scene missing", true); return false
	pos = pos.clamp(Vector2(CANVAS_MIN_X,CANVAS_MIN_Y), Vector2(CANVAS_MAX_X,CANVAS_MAX_Y))
	save_undo_state()
	var cp = crashpad_scene.instantiate()
	cp.global_position = pos; crashpads_container.add_child(cp); cp.add_to_group("crashpads")
	_sfx(1.15); return true

func _delete_crashpad(cp: Node2D):
	save_undo_state()
	if cp == dragging_crashpad: dragging_crashpad = null
	cp.queue_free(); _sfx(0.7)

func _get_crashpad_at(pos: Vector2, max_dist: float = 60.0) -> Node2D:
	var closest: Node2D = null; var cd = max_dist
	for cp in crashpads_container.get_children():
		var d = cp.global_position.distance_to(pos)
		if d < cd: cd = d; closest = cp
	return closest

func get_hold_type(hold: Node2D) -> String:
	if hold.has_meta("editor_type"): return hold.get_meta("editor_type")
	if "hold_type" in hold:
		match hold.hold_type:
			0: return "JUG"
			1: return "START"
			2: return "TOP"
			3: return "CRIMP"
			4: return "SLOPER"
			5: return "FOOT"
			6: return "POCKET"
			7: return "WINDOW"
			8: return "LEDGE"
	return "JUG"

func _count_type(t: String) -> int:
	var n = 0
	for h in holds_container.get_children():
		if get_hold_type(h) == t: n += 1
	return n

func _too_close(pos: Vector2, ex: Node2D) -> bool:
	for h in holds_container.get_children():
		if h == ex: continue
		if h.global_position.distance_to(pos) < MIN_HOLD_DISTANCE: return true
	return false

func _is_reachable(pos: Vector2, ex: Node2D) -> bool:
	if selected_hold_type in ["START","FOOT","WINDOW","LEDGE"]: return true
	var non_start = 0
	for h in holds_container.get_children():
		if h != ex and get_hold_type(h) != "START": non_start += 1
	if non_start == 0: return true
	var nearest = INF
	for h in holds_container.get_children():
		if h == ex or get_hold_type(h) == "START": continue
		nearest = min(nearest, h.global_position.distance_to(pos))
	return nearest <= MAX_REACH_DISTANCE

func update_wall_bounds():
	if wall and wall.has_method("calculate_bounds_from_holds"):
		wall.calculate_bounds_from_holds(holds_container)
	queue_redraw()


# ═══════════════════════════════════════════════════════════════════════════
#  PREVIEW (ghost hold under cursor)
# ═══════════════════════════════════════════════════════════════════════════

func _update_preview():
	if placing_crashpad and crashpad_scene:
		if not preview_crashpad or not is_instance_valid(preview_crashpad):
			clear_preview()
			preview_crashpad = crashpad_scene.instantiate()
			preview_crashpad.modulate = Color(1,1,1,0.45)
			preview_crashpad.z_index  = 100
			preview_container.add_child(preview_crashpad)
		if _is_mouse_over_ui(): preview_crashpad.visible = false
		else:
			preview_crashpad.visible = true
			preview_crashpad.global_position = _snap(get_global_mouse_position()).clamp(
				Vector2(CANVAS_MIN_X,CANVAS_MIN_Y), Vector2(CANVAS_MAX_X,CANVAS_MAX_Y))
		return

	if not selected_hold_type or selected_hold_type not in loaded_scenes or _is_mouse_over_ui():
		clear_preview(); return

	if not preview_hold or not is_instance_valid(preview_hold):
		clear_preview()
		preview_hold = loaded_scenes[selected_hold_type].instantiate()
		preview_hold.z_index = 100
		preview_container.add_child(preview_hold)

	var sp = _snap(get_global_mouse_position()).clamp(
		Vector2(CANVAS_MIN_X,CANVAS_MIN_Y), Vector2(CANVAS_MAX_X,CANVAS_MAX_Y))
	var bad = _too_close(sp, null) or not _is_reachable(sp, null)
	preview_hold.modulate = Color(1, 0.3, 0.3, 0.5) if bad else Color(1,1,1,0.5)
	preview_hold.global_position = sp

func clear_preview():
	if preview_hold     and is_instance_valid(preview_hold):     preview_hold.queue_free()
	if preview_crashpad and is_instance_valid(preview_crashpad): preview_crashpad.queue_free()
	preview_hold = null; preview_crashpad = null

# ── Dirty tracking ───────────────────────────────────────────────────────────
func _mark_dirty():
	if _suppress_dirty: return
	is_dirty = true
	_update_title_bar()

func _update_title_bar():
	"""Update the editor title / status strip to show the file and dirty state."""
	var tag = ("* " if is_dirty else "") + (current_file_name if current_file_name else "New Route")
	DisplayServer.window_set_title("Climbing Simplified – Level Editor: " + tag)
	if is_instance_valid(_file_label):
		_file_label.text = tag
		_file_label.add_theme_color_override("font_color", C_ACCENT if is_dirty else C_MUTED)


# ═══════════════════════════════════════════════════════════════════════════
#  INFO BAR
# ═══════════════════════════════════════════════════════════════════════════

func _update_info_label():
	var placing = "—"
	if placing_belayer:    placing = "Rope anchor"
	elif placing_crashpad: placing = "Crashpad"
	elif selected_hold_type: placing = selected_hold_type

	var disc_map = {"bouldering":"Boulder","roped":"Roped"}
	var parts: Array = [
		"%s  %s" % [disc_map.get(current_discipline, current_discipline), climb_grade],
		"Env: %s" % current_environment.capitalize(),
		"Holds: %d" % holds_container.get_child_count(),
		"Start: %d/%d  Top: %d/%d" % [_count_type("START"), MAX_START_HOLDS,
									   _count_type("TOP"),   MAX_TOP_HOLDS],
	]
	if current_discipline == "bouldering":
		parts.append("Pads: %d" % crashpads_container.get_child_count())
	var mod_count = 0
	for h in holds_container.get_children():
		if _hold_modifiers.has(h) and not (_hold_modifiers[h] as Array).is_empty(): mod_count += 1
	if mod_count > 0: parts.append("Modifiers: %d" % mod_count)
	if is_instance_valid(custom_spawn_hold): parts.append("Custom spawn set")
	if belayer_position != Vector2.ZERO: parts.append("Anchor set")
	parts.append("Placing: " + placing)
	parts.append("Snap: " + ("ON" if grid_enabled else "OFF"))
	if is_instance_valid(info_label):
		info_label.text = "   ·   ".join(parts)
	var mode_hint: String = "Click to place" if selected_hold_type != "" or placing_crashpad or placing_belayer else "Click a hold to move · Right-click to delete · Esc to select"
	if is_instance_valid(hint_label):
		hint_label.text = mode_hint


# ═══════════════════════════════════════════════════════════════════════════
#  CALLBACKS
# ═══════════════════════════════════════════════════════════════════════════

func _on_discipline_changed(index: int):
	match index:
		0:
			current_discipline = "bouldering"; climb_grade = "VB"
			belayer_placement_button.visible = false
			crashpad_button.visible = true
			_clear_belayer_marker()
			_destroy_rope_visual()
		1:
			current_discipline = "roped"; climb_grade = "5.5"
			belayer_placement_button.visible = true
			crashpad_button.visible = true
			_notify("Click Belayer to place belay point")
	_populate_grade_dropdown()

func _on_grade_changed(index: int):
	var grades = V_GRADES if current_discipline == "bouldering" else YDS_GRADES
	if index >= 0 and index < grades.size(): climb_grade = grades[index]

func _populate_grade_dropdown():
	grade_dropdown.clear()
	var grades = V_GRADES if current_discipline == "bouldering" else YDS_GRADES
	for g in grades: grade_dropdown.add_item(g)
	grade_dropdown.select(0)

func _on_place_crashpad_pressed():
	_deselect_all_palette()
	placing_crashpad   = true; selected_hold_type = ""; placing_belayer = false
	clear_preview(); _close_props_panel()
	_highlight_palette_button("CRASHPAD", true)

func _on_place_belayer_pressed():
	placing_belayer = true; selected_hold_type = ""; placing_crashpad = false
	_deselect_all_palette(); clear_preview(); _close_props_panel()
	_highlight_palette_button("BELAYER", true)
	_notify("Click anywhere to place rope anchor")

func _create_belayer_marker(pos: Vector2):
	_clear_belayer_marker()
	belayer_marker = Node2D.new(); belayer_marker.name = "BelayerMarker"
	belayer_marker.z_index = 100; belayer_marker.global_position = pos
	belayer_position = pos

	var sp = Sprite2D.new()
	var img = Image.create(32, 48, false, Image.FORMAT_RGBA8); img.fill(Color.TRANSPARENT)
	for y in range(48):
		for x in range(32):
			if Vector2(x-16,y-8).length() < 6: img.set_pixel(x,y,Color.ORANGE)
			if x>=14 and x<=18 and y>=14 and y<=32: img.set_pixel(x,y,Color.ORANGE)
			if y>=18 and y<=22 and x>=8  and x<=24: img.set_pixel(x,y,Color.ORANGE)
			if y>=32 and y<=46 and ((x>=10 and x<=13) or (x>=19 and x<=22)): img.set_pixel(x,y,Color.ORANGE)
	sp.texture = ImageTexture.create_from_image(img)
	belayer_marker.add_child(sp)
	add_child(belayer_marker)
	_notify("Rope anchor placed")

func _clear_belayer_marker():
	if belayer_marker and is_instance_valid(belayer_marker): belayer_marker.queue_free()
	belayer_marker = null; belayer_position = Vector2.ZERO

func _toggle_drawer():
	ui_panel_collapsed = !ui_panel_collapsed
	drawer_panel.visible     = not ui_panel_collapsed
	drawer_container.visible = not ui_panel_collapsed
	fold_button.text = "Options ▲" if not ui_panel_collapsed else "Options ▼"

func _set_grid(enabled: bool):
	grid_enabled = enabled
	if is_instance_valid(grid_button):
		grid_button.text = "Snap: ON" if grid_enabled else "Snap: OFF"
		grid_button.add_theme_color_override("font_color", C_ACCENT if grid_enabled else C_MUTED)
	_notify("Snapping " + ("on — holds align to the grid" if grid_enabled else "off — holds place freely"))
	queue_redraw()

func _set_custom_spawn(hold: Node2D):
	if is_instance_valid(custom_spawn_hold) and custom_spawn_hold != hold:
		custom_spawn_hold.modulate = Color(1,1,1); _refresh_hold_tint(custom_spawn_hold)
	if custom_spawn_hold == hold:
		hold.modulate = Color(1,1,1); _refresh_hold_tint(hold)
		custom_spawn_hold = null; _notify("Spawn cleared"); _sfx(0.7); return
	custom_spawn_hold = hold; hold.modulate = Color(0.4,1.0,0.5)
	_notify("Spawn set on %s  (Shift+Right-click to clear)" % get_hold_type(hold)); _sfx(1.4)

func _populate_environment_dropdown(dd: OptionButton):
	dd.clear()
	var env = get_node_or_null("/root/EnvironmentConfig")
	if env:
		var selected := 0
		var types: Array = env.get_playable_environment_types()
		for i in range(types.size()):
			dd.add_item(env.get_environment_name(types[i]))
			if types[i] == env.get_current_environment():
				selected = i
		dd.select(selected)
	else:
		# EnvironmentConfig always exists in the running game; if it is ever
		# missing, fall back to the shipped surface only instead of listing
		# collection-era walls that no longer have content.
		dd.add_item("Gym")
		dd.select(0)

func on_environment_changed(index: int):
	var env = get_node_or_null("/root/EnvironmentConfig")
	if not env: return
	var types = env.get_playable_environment_types()
	if index < types.size():
		env.set_environment(types[index])
		# FIX 4: sync current_environment and refresh palette
		current_environment = env.get_environment_name(types[index]).to_lower()
	update_wall_bounds()
	_refresh_hold_palette_for_environment()
	for h in holds_container.get_children():
		if h.has_method("_update_sprite_for_environment"): h._update_sprite_for_environment()
	for cp in crashpads_container.get_children():
		if cp.has_method("_update_sprite_for_environment"): cp._update_sprite_for_environment()
	for h in holds_container.get_children(): _refresh_hold_tint(h)

func _on_weather_changed(index: int):
	current_weather = index
	if weather_intensity_slider.has_meta("int_row"):
		weather_intensity_slider.get_meta("int_row").visible = index > 0
	if wall and wall.has_method("set_weather"): wall.set_weather(index, current_weather_intensity)
	for h in holds_container.get_children():
		h.modulate = Color(1, 1, 1)
		_refresh_hold_tint(h)
	_notify("Weather: " + (WEATHER_NAMES[index] if index < WEATHER_NAMES.size() else "?"))

func _on_weather_intensity_changed(v: float):
	current_weather_intensity = v
	weather_intensity_label.text = "%d%%" % int(v * 100)
	if wall and wall.has_method("set_weather"): wall.set_weather(current_weather, v)

func _on_time_of_day_changed(index: int):
	# index 0 = Random (-1), 1 = Day (0), 2 = Dusk (1), 3 = Night (2)
	current_time_of_day = index - 1
	# If no wall yet (e.g. during _on_level_open before wall is ready), defer
	if wall and wall.has_method("set_time_of_day"):
		wall.set_time_of_day(current_time_of_day)
	elif is_inside_tree():
		# Try finding a DynamicWall child
		var found_wall = get_node_or_null("Wall")
		if found_wall and found_wall.has_method("set_time_of_day"):
			found_wall.set_time_of_day(current_time_of_day)
	_notify("Time of day: " + TIME_OF_DAY_NAMES[index])

func _on_toggle_wall_edit():
	if not wall: _notify("No wall found", true); return
	if not wall.has_method("enable_edit_mode"): _notify("Wall doesn't support editing", true); return
	var editing = wall.edit_mode if "edit_mode" in wall else false
	if not editing:
		save_undo_state(); selected_hold_type = ""; placing_crashpad = false
		placing_belayer = false; _deselect_all_palette(); clear_preview(); _close_props_panel()
	wall.enable_edit_mode(not editing)
	_notify("Wall edit %s" % ("ON — click line to add point, drag to move, right-click to delete" if not editing else "OFF"))
	if editing: save_undo_state()


# ═══════════════════════════════════════════════════════════════════════════
#  TEST MODE
# ═══════════════════════════════════════════════════════════════════════════

func _on_preview():
	if holds_container.get_child_count() == 0: _notify("No holds to test", true); _sfx(0.5); return
	var starts = []
	for h in holds_container.get_children():
		if get_hold_type(h) == "START": starts.append(h)
	if starts.is_empty() and not is_instance_valid(custom_spawn_hold):
		_notify("Need a START hold (or Shift+Right-click to set spawn)", true); _sfx(0.5); return
	var path = "res://scenes/player/character.tscn"
	if not ResourceLoader.exists(path): _notify("Player scene not found", true); return
	var old = get_node_or_null("PreviewPlayer")
	if old: old.queue_free()
	var player = load(path).instantiate()
	player.name = "PreviewPlayer"; add_child(player)
	_disable_player_cameras.call_deferred(player)
	preview_player_ref = player; is_testing = true
	_close_props_panel()
	var spawn = _get_spawn_pos()
	player.global_position = spawn; camera.position = spawn; camera.zoom = Vector2(1,1)
	camera.make_current()

	# FIX 1: attach all modifier components on all holds when entering test
	for h in holds_container.get_children():
		_attach_all_modifiers(h)
		# Moving modifiers: re-capture the base so the path reflects any
		# dragging done in edit mode, then enable simulation.
		var reg := get_node_or_null("/root/HoldModifierRegistry")
		if reg:
			var mcomp = reg.find_modifier(h, "moving")
			if mcomp and mcomp.has_method("rebase"):
				mcomp.rebase()
	MovingHoldModifier.simulate_in_editor = true

	# FIX 2: create rope visual for roped discipline
	if current_discipline == "roped":
		_create_rope_visual()
		if belayer_position != Vector2.ZERO:
			if player.has_method("set_belayer_position"):
				player.set_belayer_position(belayer_position)
			elif "belayer_position" in player:
				player.belayer_position = belayer_position

	_sfx(1.2); _notify("Testing — press ESC to exit")

func _get_spawn_pos() -> Vector2:
	if is_instance_valid(custom_spawn_hold):
		var hp = custom_spawn_hold.get_node_or_null("HoldPoint")
		return (hp.global_position if hp else custom_spawn_hold.global_position) + Vector2(0,80)
	var starts = []
	for h in holds_container.get_children():
		if get_hold_type(h) == "START": starts.append(h)
	if starts.size() == 1:
		var hp = starts[0].get_node_or_null("HoldPoint")
		return (hp.global_position if hp else starts[0].global_position) + Vector2(0,80)
	elif starts.size() > 1:
		var s = Vector2.ZERO
		for h in starts:
			var hp = h.get_node_or_null("HoldPoint")
			s += hp.global_position if hp else h.global_position
		return s / starts.size() + Vector2(0,80)
	return Vector2.ZERO

func _disable_player_cameras(player: Node):
	for c in player.find_children("*","Camera2D",true,false): c.enabled = false; c.make_current()
	camera.make_current()

func _stop_testing():
	is_testing = false; preview_player_ref = null
	MovingHoldModifier.simulate_in_editor = false
	var pp = get_node_or_null("PreviewPlayer"); if pp: pp.queue_free()
	for h in holds_container.get_children():
		var comp = h.get_node_or_null(_FALLING_MOD_NODE_NAME)
		if comp: comp.queue_free()
	_destroy_rope_visual()
	camera.make_current()


# ═══════════════════════════════════════════════════════════════════════════
#  JSON COPY / PASTE
# ═══════════════════════════════════════════════════════════════════════════

# --- Forward declarations for methods defined in the child layer ---
func save_undo_state():
	pass
func undo_last_action():
	pass
func _notify(text: String, is_error: bool = false):
	pass
func _snap(pos: Vector2) -> Vector2:
	return Vector2.ZERO
