extends "res://scripts/editor/editor_ui.gd"

func _open_props_panel(hold: Node2D):
	_close_props_panel()
	props_hold  = hold
	props_panel = PanelContainer.new()
	props_panel.name = "PropsPanel"
	props_panel.custom_minimum_size = Vector2(240, 0)

	var screen_pos = _world_to_screen(hold.global_position) + Vector2(16, -32)
	screen_pos.x = clamp(screen_pos.x, 8.0, get_viewport_rect().size.x - 250)
	screen_pos.y = clamp(screen_pos.y, TOP_BAR_H + 4,  get_viewport_rect().size.y - 20)
	props_panel.position = screen_pos

	props_panel.add_theme_stylebox_override("panel", _panel_style())

	var margin = MarginContainer.new()
	for s in ["margin_left","margin_right","margin_top","margin_bottom"]:
		margin.add_theme_constant_override(s, 16 if "left" in s or "right" in s else 12)
	props_panel.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var hdr = HBoxContainer.new()
	vbox.add_child(hdr)
	var ttl = _label("HOLD PROPERTIES", FS_MICRO, C_ACCENT)
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(ttl)
	var close_btn = _make_flat_button("X", Vector2(22, 22))
	close_btn.pressed.connect(_close_props_panel)
	hdr.add_child(close_btn)

	var sub = _label(get_hold_type(hold) + " hold", FS_MICRO, C_MUTED)
	vbox.add_child(sub)

	vbox.add_child(_hsep())

	var mod_list = VBoxContainer.new()
	mod_list.name = "ModList"
	mod_list.add_theme_constant_override("separation", 4)
	vbox.add_child(mod_list)
	_props_mod_list = mod_list
	_rebuild_mod_list(mod_list, hold)

	vbox.add_child(_hsep())

	var add_hbox = HBoxContainer.new()
	add_hbox.add_theme_constant_override("separation", 6)
	vbox.add_child(add_hbox)

	add_hbox.add_child(_label("Add:", FS_SMALL, C_MUTED))

	var add_dd = OptionButton.new()
	add_dd.custom_minimum_size = Vector2(118, 26)
	_style_option_button(add_dd)
	var registry = get_node_or_null("/root/HoldModifierRegistry")
	if registry:
		for key in registry.get_all_modifier_types():
			add_dd.add_item(registry.get_display_name(key))
			add_dd.set_item_metadata(add_dd.get_item_count() - 1, key)
	else:
		add_dd.add_item("Falling"); add_dd.set_item_metadata(0, "falling")
	add_hbox.add_child(add_dd)

	var add_btn = _make_flat_button("＋", Vector2(28, 26))
	add_btn.add_theme_color_override("font_color", C_SUCCESS)
	add_btn.pressed.connect(func():
		var idx = add_dd.selected
		if idx < 0: return
		var key: String = add_dd.get_item_metadata(idx)
		_add_modifier(hold, key, mod_list)
	)
	add_hbox.add_child(add_btn)

	ui_layer.add_child(props_panel)
	_sfx(1.3)


func _rebuild_mod_list(list: VBoxContainer, hold: Node2D):
	for c in list.get_children(): c.queue_free()

	var mods: Array = _hold_modifiers.get(hold, [])
	if mods.is_empty():
		list.add_child(_label("No modifiers yet", FS_SMALL, C_MUTED))
		return

	var registry = get_node_or_null("/root/HoldModifierRegistry")

	for i in range(mods.size()):
		var md: Dictionary = mods[i]
		var mod_type: String = md.get("type", "?")

		var card = PanelContainer.new()
		var card_sty = StyleBoxFlat.new()
		card_sty.bg_color = Color(C_MODIFIER.r, C_MODIFIER.g, C_MODIFIER.b, 0.08)
		card_sty.set_border_width_all(1)
		card_sty.border_color = Color(C_MODIFIER.r, C_MODIFIER.g, C_MODIFIER.b, 0.30)
		card_sty.set_corner_radius_all(R_CARD)
		card.add_theme_stylebox_override("panel", card_sty)
		list.add_child(card)

		var card_margin = MarginContainer.new()
		for s in ["margin_left","margin_right","margin_top","margin_bottom"]:
			card_margin.add_theme_constant_override(s, 10 if "left" in s or "right" in s else 8)
		card.add_child(card_margin)

		var card_vbox = VBoxContainer.new()
		card_vbox.add_theme_constant_override("separation", 4)
		card_margin.add_child(card_vbox)

		var row = HBoxContainer.new()
		card_vbox.add_child(row)
		var display = registry.get_display_name(mod_type) if registry else mod_type.capitalize()
		var lbl = _label(display, FS_SMALL, C_MODIFIER)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var rm = _make_flat_button("X", Vector2(20, 20))
		rm.add_theme_color_override("font_color", C_WARN)
		var ci = i
		rm.pressed.connect(func():
			save_undo_state()
			var cur: Array = _hold_modifiers.get(hold, [])
			if ci < cur.size(): cur.remove_at(ci)
			if cur.is_empty(): _hold_modifiers.erase(hold)
			else: _hold_modifiers[hold] = cur
			_rebuild_mod_list(list, hold)
			_refresh_hold_tint(hold)
			# FIX 1: detach runtime modifier component when removed
			_detach_modifier_component(hold, mod_type)
			_sfx(0.7)
		)
		row.add_child(rm)

		if mod_type == "falling":
			var fields_grid = GridContainer.new()
			fields_grid.columns = 2
			fields_grid.add_theme_constant_override("h_separation", 8)
			fields_grid.add_theme_constant_override("v_separation", 4)
			card_vbox.add_child(fields_grid)

			fields_grid.add_child(_label("Fall delay", FS_MICRO, C_MUTED))
			var delay_spin = SpinBox.new()
			delay_spin.min_value = 0.5; delay_spin.max_value = 10.0
			delay_spin.step = 0.1; delay_spin.suffix = "s"
			delay_spin.value = float(md.get("fall_delay", 2.2))
			delay_spin.custom_minimum_size = Vector2(90, 22)
			var ci2 = i
			delay_spin.value_changed.connect(func(v):
				var cur: Array = _hold_modifiers.get(hold, [])
				if ci2 < cur.size():
					(cur[ci2] as Dictionary)["fall_delay"] = v
				_hold_modifiers[hold] = cur
				# FIX 1: live-update runtime component parameter
				_sync_modifier_component(hold, cur[ci2])
			)
			fields_grid.add_child(delay_spin)

			fields_grid.add_child(_label("Gravity", FS_MICRO, C_MUTED))
			var grav_spin = SpinBox.new()
			grav_spin.min_value = 200.0; grav_spin.max_value = 4000.0
			grav_spin.step = 100.0; grav_spin.suffix = "px/s²"
			grav_spin.value = float(md.get("fall_gravity", 1800.0))
			grav_spin.custom_minimum_size = Vector2(90, 22)
			var ci3 = i
			grav_spin.value_changed.connect(func(v):
				var cur: Array = _hold_modifiers.get(hold, [])
				if ci3 < cur.size():
					(cur[ci3] as Dictionary)["fall_gravity"] = v
				_hold_modifiers[hold] = cur
				_sync_modifier_component(hold, cur[ci3])
			)
			fields_grid.add_child(grav_spin)

		if mod_type == "soft_hold":
			var soft_grid = GridContainer.new()
			soft_grid.columns = 2
			soft_grid.add_theme_constant_override("h_separation", 8)
			soft_grid.add_theme_constant_override("v_separation", 4)
			card_vbox.add_child(soft_grid)

			soft_grid.add_child(_label("Max uses", FS_MICRO, C_MUTED))
			var uses_spin = SpinBox.new()
			uses_spin.min_value = 1; uses_spin.max_value = 20
			uses_spin.step = 1; uses_spin.suffix = " grabs"
			uses_spin.value = float(int(md.get("max_uses", 4)))
			uses_spin.custom_minimum_size = Vector2(90, 22)
			var ci4 = i
			uses_spin.value_changed.connect(func(v):
				var cur: Array = _hold_modifiers.get(hold, [])
				if ci4 < cur.size():
					(cur[ci4] as Dictionary)["max_uses"] = int(v)
				_hold_modifiers[hold] = cur
				_sync_modifier_component(hold, cur[ci4])
			)
			soft_grid.add_child(uses_spin)

		if mod_type == "moving":
			var move_vbox = VBoxContainer.new()
			move_vbox.add_theme_constant_override("separation", 4)
			card_vbox.add_child(move_vbox)

			move_vbox.add_child(_label("Click a button, then click the wall to place that point.", FS_MICRO, C_MUTED))

			var pt_row = HBoxContainer.new()
			pt_row.add_theme_constant_override("separation", 6)
			move_vbox.add_child(pt_row)

			var mi = i
			var set_start_btn = _make_flat_button("Set Start", Vector2(95, 24))
			set_start_btn.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
			set_start_btn.pressed.connect(func(): _begin_move_point_placement(hold, mi, "start"))
			pt_row.add_child(set_start_btn)

			var set_end_btn = _make_flat_button("Set End", Vector2(95, 24))
			set_end_btn.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
			set_end_btn.pressed.connect(func(): _begin_move_point_placement(hold, mi, "end"))
			pt_row.add_child(set_end_btn)

			# Live readouts so the designer sees the currently-set points.
			var ro = _label("", FS_MICRO, C_MUTED)
			ro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ro.custom_minimum_size = Vector2(0, 26)
			move_vbox.add_child(ro)
			_show_move_points(ro, md)

			var spd_row = GridContainer.new()
			spd_row.columns = 2
			spd_row.add_theme_constant_override("h_separation", 8)
			spd_row.add_theme_constant_override("v_separation", 4)
			move_vbox.add_child(spd_row)

			spd_row.add_child(_label("Speed", FS_MICRO, C_MUTED))
			var speed_spin = SpinBox.new()
			speed_spin.min_value = 10.0; speed_spin.max_value = 600.0
			speed_spin.step = 5.0; speed_spin.suffix = " px/s"
			speed_spin.value = float(md.get("speed", 80.0))
			speed_spin.custom_minimum_size = Vector2(90, 22)
			var ci5 = i
			speed_spin.value_changed.connect(func(v):
				var cur: Array = _hold_modifiers.get(hold, [])
				if ci5 < cur.size():
					(cur[ci5] as Dictionary)["speed"] = v
				_hold_modifiers[hold] = cur
				_sync_modifier_component(hold, cur[ci5])
			)
			spd_row.add_child(speed_spin)


# ── Moving-hold modifier: click-to-place points ────────────────────────────

func _begin_move_point_placement(hold: Node2D, idx: int, key: String):
	if is_testing: return
	_place_move_hold = hold
	_place_move_idx  = idx
	_place_move_key  = key
	_notify("Click on the wall to set the %s point (ESC cancels)" % key)
	_sfx(1.0)

func _cancel_move_point_placement():
	_place_move_hold = null
	_place_move_idx  = -1
	_place_move_key  = ""

func _place_move_point():
	var hold: Node2D = _place_move_hold
	var key: String  = _place_move_key
	if hold == null or not is_instance_valid(hold):
		_cancel_move_point_placement(); queue_redraw(); return

	var pos := _snap(get_global_mouse_position())
	var cur: Array = _hold_modifiers.get(hold, [])
	if _place_move_idx >= 0 and _place_move_idx < cur.size():
		var md: Dictionary = cur[_place_move_idx]
		if key == "start":
			md["start_x"] = pos.x
			md["start_y"] = pos.y
		else:
			md["end_x"] = pos.x
			md["end_y"] = pos.y
		cur[_place_move_idx] = md
		_hold_modifiers[hold] = cur
		_sync_modifier_component(hold, md)
	_cancel_move_point_placement()
	if _props_mod_list and is_instance_valid(_props_mod_list):
		_rebuild_mod_list(_props_mod_list, hold)
	queue_redraw()
	_sfx(1.2)
	_notify("Set %s point" % key)

func _show_move_points(ro: Label, md: Dictionary):
	var sx := float(md.get("start_x", 0.0))
	var sy := float(md.get("start_y", 0.0))
	var ex := float(md.get("end_x", 0.0))
	var ey := float(md.get("end_y", 0.0))
	ro.text = "Start (%d, %d)  →  End (%d, %d)" % [sx, sy, ex, ey]


func _add_modifier(hold: Node2D, type_key: String, list: VBoxContainer):
	var existing: Array = _hold_modifiers.get(hold, [])
	for m in existing:
		if (m as Dictionary).get("type","") == type_key:
			_notify("Already has '%s' modifier" % type_key, true)
			_sfx(0.5)
			return
	save_undo_state()
	var registry = get_node_or_null("/root/HoldModifierRegistry")
	var default_data: Dictionary = {"type": type_key}
	if registry:
		var tmp = registry.create_modifier(type_key)
		if tmp and tmp.has_method("serialize"): default_data = tmp.serialize(); tmp.queue_free()
	# Ensure defaults for falling if registry didn't supply them
	if type_key == "falling":
		if not default_data.has("fall_delay"):   default_data["fall_delay"]   = 2.2
		if not default_data.has("fall_gravity"): default_data["fall_gravity"] = 1800.0
	# Ensure defaults for soft hold if registry didn't supply them
	if type_key == "soft_hold":
		if not default_data.has("max_uses"): default_data["max_uses"] = 4
	# Ensure defaults for moving hold: span a vertical path around the hold.
	# The modifier's serialize() defaults are arbitrary (origin-based), so the
	# start/end points are always anchored to the hold's current position.
	if type_key == "moving":
		if not default_data.has("speed"): default_data["speed"] = 80.0
		if not default_data.has("pause"): default_data["pause"] = false
		if not default_data.has("pause_time"): default_data["pause_time"] = 0.5
		default_data["start_x"] = hold.global_position.x
		default_data["start_y"] = hold.global_position.y - 64.0
		default_data["end_x"]   = hold.global_position.x
		default_data["end_y"]   = hold.global_position.y + 64.0
	if not _hold_modifiers.has(hold): _hold_modifiers[hold] = []
	(_hold_modifiers[hold] as Array).append(default_data)
	_rebuild_mod_list(list, hold)
	_refresh_hold_tint(hold)
	# FIX 1: attach runtime modifier component immediately
	_attach_modifier_component(hold, default_data)
	_sfx(1.2)
	_notify("Added '%s' modifier" % type_key)

func _close_props_panel():
	if props_panel and is_instance_valid(props_panel): props_panel.queue_free()
	props_panel = null; props_hold = null
	_props_mod_list = null
	_cancel_move_point_placement()

# --- Forward declarations for methods defined in the child layer ---
func _attach_modifier_component(hold: Node2D, data: Dictionary):
	pass
func _detach_modifier_component(hold: Node2D, type_key: String):
	pass
func _sync_modifier_component(hold: Node2D, data: Dictionary):
	pass
func get_hold_type(hold: Node2D) -> String:
	return ""
func save_undo_state():
	pass
func _notify(text: String, is_error: bool = false):
	pass
func _snap(pos: Vector2) -> Vector2:
	return Vector2.ZERO
func _world_to_screen(world_pos: Vector2) -> Vector2:
	return Vector2.ZERO
func _label(text: String, size: int, color: Color) -> Label:
	return null
func _panel_style(alpha: float = 0.98) -> StyleBoxFlat:
	return null
func _hsep() -> HSeparator:
	return null
func _style_option_button(ob: OptionButton):
	pass
func _make_flat_button(text: String, min_size: Vector2) -> Button:
	return null
