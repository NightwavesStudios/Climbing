extends "res://scripts/editor/editor_base.gd"

func _ready():
	_setup_audio()
	_build_outline_shader()

	wall = get_node_or_null("Wall")
	if wall:
		if wall.has_method("set_editor_mode"): wall.set_editor_mode(true)
		if wall.has_method("_init_weather"):   wall._init_weather()

	if has_node("Camera2D"):
		camera = get_node("Camera2D")
	else:
		camera = Camera2D.new()
		camera.name = "Camera2D"
		camera.zoom = Vector2(0.5, 0.5)
		camera.position = Vector2(500, 0)
		add_child(camera)
	camera.make_current()
	if "position_smoothing_enabled" in camera: camera.position_smoothing_enabled = false
	if "drag_horizontal_enabled"    in camera:
		camera.drag_horizontal_enabled = false
		camera.drag_vertical_enabled   = false

	holds_container     = _get_or_create_node2d("Holds")
	crashpads_container = _get_or_create_node2d("Crashpads")
	preview_container   = _get_or_create_node2d("PreviewContainer")
	preview_container.z_index = 100

	for t in HOLD_SCENES:
		if ResourceLoader.exists(HOLD_SCENES[t]):
			loaded_scenes[t] = load(HOLD_SCENES[t])
	if ResourceLoader.exists(CRASHPAD_SCENE):
		crashpad_scene = load(CRASHPAD_SCENE)

	# Sync our environment with the shared EnvironmentConfig so the palette
	# filtering matches what the wall actually shows (e.g. MENU_SUNSET after
	# coming from the main menu).
	var env_autoload := get_node_or_null("/root/EnvironmentConfig")
	if env_autoload:
		current_environment = env_autoload.get_current_environment_name().to_lower()

	# The shared menu background (animated sunset sky) is an autoload that
	# persists across scenes — hide it here so it doesn't clutter the canvas.
	var menu_bg := get_node_or_null("/root/MenuBackgroundManager")
	if menu_bg and menu_bg.has_method("hide"):
		menu_bg.hide()

	_build_ui()
	_refresh_hold_palette_for_environment()
	update_wall_bounds()
	# Set initial window title
	_update_title_bar()

func _get_or_create_node2d(n: String) -> Node2D:
	if has_node(n): return get_node(n)
	var nd = Node2D.new(); nd.name = n; add_child(nd); return nd


# ═══════════════════════════════════════════════════════════════════════════
#  FIX 3 — OUTLINE SHADER
# ═══════════════════════════════════════════════════════════════════════════

func _build_outline_shader():
	_outline_shader = Shader.new()
	_outline_shader.code = OUTLINE_SHADER_SRC

## Apply or remove a purple outline on the hold's Sprite2D.
## Falls back to modulate tint if the hold has no Sprite2D child.
func _apply_hold_outline(hold: Node2D, active: bool):
	# Walk children looking for a Sprite2D or AnimatedSprite2D
	var sprite: Node2D = null
	for child in hold.get_children():
		if child is Sprite2D or child is AnimatedSprite2D:
			sprite = child
			break
	# Also check the hold itself
	if sprite == null and (hold is Sprite2D or hold is AnimatedSprite2D):
		sprite = hold

	if sprite != null:
		if active:
			var mat = ShaderMaterial.new()
			mat.shader = _outline_shader
			mat.set_shader_parameter("outline_color", C_MODIFIER)
			mat.set_shader_parameter("outline_width", 2.5)
			sprite.material = mat
		else:
			sprite.material = null
		# Keep modulate neutral — the outline carries the visual signal
		hold.modulate = Color(1, 1, 1)
	else:
		# Fallback: tint the whole hold
		hold.modulate = C_MODIFIER if active else Color(1, 1, 1)

func _refresh_hold_tint(hold: Node2D):
	if hold == custom_spawn_hold:
		hold.modulate = Color(0.4, 1.0, 0.5)
		# Remove outline if it was set
		for child in hold.get_children():
			if child is Sprite2D or child is AnimatedSprite2D:
				child.material = null
		return
	var has_m = _hold_modifiers.has(hold) and not (_hold_modifiers[hold] as Array).is_empty()
	_apply_hold_outline(hold, has_m)


# ═══════════════════════════════════════════════════════════════════════════
#  AUDIO
# ═══════════════════════════════════════════════════════════════════════════

func _setup_audio():
	_audio_player = AudioStreamPlayer.new()
	_audio_player.stream    = CLICK_SOUND
	_audio_player.volume_db = master_volume_db
	add_child(_audio_player)

func _sfx(pitch: float = 1.0):
	if not enable_editor_sounds: return
	_audio_player.pitch_scale = pitch + randf_range(-0.04, 0.04)
	_audio_player.play()


# ═══════════════════════════════════════════════════════════════════════════
#  UI BUILD
# ═══════════════════════════════════════════════════════════════════════════

func _build_ui():
	ui_layer       = CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)

	_build_top_bar()
	_build_palette()
	_build_drawer()
	_build_info_bar()


# ── TOP BAR ────────────────────────────────────────────────────────────────

func _build_top_bar():
	var bg = ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_preset(Control.PRESET_TOP_WIDE)
	bg.offset_bottom = TOP_BAR_H
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(bg)

	var line = ColorRect.new()
	line.color = C_BORDER
	line.set_anchors_preset(Control.PRESET_TOP_WIDE)
	line.offset_top = TOP_BAR_H - 1
	line.offset_bottom = TOP_BAR_H
	ui_layer.add_child(line)

	var margin = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_TOP_WIDE)
	margin.offset_bottom = TOP_BAR_H
	for s in ["margin_left","margin_right","margin_top","margin_bottom"]:
		margin.add_theme_constant_override(s, 10 if "left" in s or "right" in s else 6)
	ui_layer.add_child(margin)

	var hbox = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(hbox)

	# ── Back to main menu (kept visible & obvious — NOT hidden in the drawer) ──
	var back_btn = _make_action_button("← Back", C_TEXT, func(): _on_back_pressed())
	back_btn.tooltip_text = "Return to the main menu"
	hbox.add_child(back_btn)
	_bar_sep(hbox)

	var logo = _label("EDITOR", FS_MICRO, C_ACCENT)
	logo.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(logo)

	_bar_sep(hbox)

	# ── File operations ────────────────────────────────────────────────────
	_btn_new  = _make_action_button("New",  C_TEXT,   _on_new_level)
	_btn_open = _make_action_button("Open", C_TEXT,   _on_open_level_browser)
	_btn_save = _make_action_button("Save", C_SUCCESS, _on_save)
	_btn_new.tooltip_text  = "Start a new route (discards unsaved changes)"
	_btn_open.tooltip_text = "Open a previously saved route"
	_btn_save.tooltip_text = "Save the current route"
	hbox.add_child(_btn_new)
	hbox.add_child(_btn_open)
	hbox.add_child(_btn_save)

	_bar_sep(hbox)

	climb_name_input = LineEdit.new()
	climb_name_input.placeholder_text = "Route name…"
	climb_name_input.custom_minimum_size = Vector2(150, 30)
	_style_line_edit(climb_name_input)
	climb_name_input.text_changed.connect(func(t): climb_name = t)
	hbox.add_child(climb_name_input)

	var style_lbl = _label("Style", FS_MICRO, C_MUTED)
	style_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(style_lbl)

	discipline_dropdown = _make_option_button(92)
	discipline_dropdown.add_item("Boulder")
	discipline_dropdown.add_item("Roped")
	discipline_dropdown.item_selected.connect(_on_discipline_changed)
	hbox.add_child(discipline_dropdown)

	var grade_lbl = _label("Grade", FS_MICRO, C_MUTED)
	grade_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(grade_lbl)

	grade_dropdown = _make_option_button(74)
	_populate_grade_dropdown()
	grade_dropdown.item_selected.connect(_on_grade_changed)
	hbox.add_child(grade_dropdown)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(spacer)

	var test_btn = _make_action_button("Playtest", C_SUCCESS, func(): _on_preview())
	test_btn.tooltip_text = "Playtest the current route"
	hbox.add_child(test_btn)

	_bar_sep(hbox)

	fold_button = _make_action_button("Options ▼", C_TEXT, func(): _toggle_drawer())
	fold_button.tooltip_text = "Wall & weather, tools and shortcuts"
	hbox.add_child(fold_button)


# ── LEFT PALETTE ────────────────────────────────────────────────────────────
# The palette is the primary hold picker. It only ever shows hold types that
# are valid for the current environment (see _refresh_hold_palette_for_environment).

func _build_palette():
	palette_panel = PanelContainer.new()
	palette_panel.name = "PalettePanel"
	palette_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	palette_panel.offset_left   = 6
	palette_panel.offset_right  = LEFT_PAL_W
	palette_panel.offset_top    = TOP_BAR_H + 6
	palette_panel.offset_bottom = -28
	var sty = StyleBoxFlat.new()
	sty.bg_color = Color(C_SURFACE.r, C_SURFACE.g, C_SURFACE.b, 0.96)
	sty.set_border_width_all(1)
	sty.border_color = C_BORDER
	sty.set_corner_radius_all(R_PANEL)
	sty.content_margin_left   = 10
	sty.content_margin_right  = 10
	sty.content_margin_top    = 10
	sty.content_margin_bottom = 10
	palette_panel.add_theme_stylebox_override("panel", sty)
	ui_layer.add_child(palette_panel)

	var outer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8)
	palette_panel.add_child(outer)

	var title = _label("HOLDS", FS_MICRO, C_ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(title)

	# All entries live in one list so widths stay consistent and there is no
	# dead space between the holds and the utility entries.
	palette_list = VBoxContainer.new()
	palette_list.add_theme_constant_override("separation", 6)
	palette_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	palette_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	outer.add_child(palette_list)

	# Hold type buttons — grouped for clarity; visibility is still filtered
	# by environment in _refresh_hold_palette_for_environment().
	var registry = get_node_or_null("/root/HoldRegistry")
	var hold_groups: Array[Array] = [
		["START & TOP", ["START", "TOP"]],
		["GRIPS", ["JUG", "CRIMP", "SLOPER", "POCKET", "UNDERCLING", "LEDGE"]],
		["FEET", ["FOOT"]],
		["WALL FEATURES", ["WINDOW"]],
	]
	for group in hold_groups:
		var group_title: String = group[0]
		var group_lbl = _label(group_title, FS_MICRO, C_MUTED)
		group_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		group_lbl.custom_minimum_size.y = 22
		group_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		palette_list.add_child(group_lbl)
		palette_group_labels[group_title] = group_lbl
		palette_group_types[group_title] = group[1]
		for type_key in (group[1] as Array):
			var display: String = type_key.capitalize()
			if registry:
				display = registry.get_hold_display_name(type_key)
			var btn = _make_palette_button(display, HOLD_COLORS.get(type_key, C_MUTED), HOLD_TOOLTIPS.get(type_key, ""))
			btn.pressed.connect(func(): _on_palette_type_selected(type_key))
			palette_list.add_child(btn)
			palette_buttons[type_key] = btn

	# ── Utility entries (crashpad / belayer) ─────────────────────────────
	var other = _label("OTHER", FS_MICRO, C_MUTED)
	other.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	palette_list.add_child(other)
	var sep = HSeparator.new()
	sep.add_theme_color_override("color", C_BORDER)
	palette_list.add_child(sep)

	crashpad_button = _make_palette_button("Crashpad", CRASHPAD_COLOR)
	crashpad_button.pressed.connect(func(): _on_place_crashpad_pressed())
	palette_list.add_child(crashpad_button)
	palette_buttons["CRASHPAD"] = crashpad_button

	belayer_placement_button = _make_palette_button("Belayer", C_WARN)
	belayer_placement_button.pressed.connect(func(): _on_place_belayer_pressed())
	belayer_placement_button.visible = false
	palette_list.add_child(belayer_placement_button)
	palette_buttons["BELAYER"] = belayer_placement_button

	# Default selection: none.
	_deselect_all_palette()
	_refresh_hold_palette_for_environment()


# ── DRAWER ─────────────────────────────────────────────────────────────────

func _build_drawer():
	# Floating rounded panel, centered under the top bar — matches the
	# project's card/popup style instead of a full-width strip.
	drawer_panel       = PanelContainer.new()
	drawer_panel.name  = "DrawerPanel"
	drawer_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	drawer_panel.offset_left   = -500
	drawer_panel.offset_right  = 500
	drawer_panel.offset_top    = TOP_BAR_H + 8
	drawer_panel.offset_bottom = TOP_BAR_H + 8 + DRAWER_H
	drawer_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	drawer_panel.visible      = false
	var sty = StyleBoxFlat.new()
	sty.bg_color = Color(C_BG.r, C_BG.g, C_BG.b, 0.98)
	sty.set_border_width_all(1)
	sty.border_color = C_BORDER
	sty.set_corner_radius_all(R_PANEL)
	sty.shadow_color = Color(0, 0, 0, 0.4)
	sty.shadow_size  = 10
	drawer_panel.add_theme_stylebox_override("panel", sty)
	ui_layer.add_child(drawer_panel)

	drawer_container = MarginContainer.new()
	drawer_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	drawer_container.visible    = false
	for s in ["margin_left","margin_right","margin_top","margin_bottom"]:
		drawer_container.add_theme_constant_override(s, 22 if "left" in s or "right" in s else 16)
	drawer_panel.add_child(drawer_container)

	var hbox = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 26)
	drawer_container.add_child(hbox)

	var env_col = _drawer_col(hbox, "WALL & WEATHER")
	var env_row = _drawer_row(env_col, "Surface")
	var environment_dropdown = OptionButton.new()
	environment_dropdown_ref = environment_dropdown
	environment_dropdown.custom_minimum_size = Vector2(124, 28)
	_style_option_button(environment_dropdown)
	_populate_environment_dropdown(environment_dropdown)
	environment_dropdown.item_selected.connect(func(i): on_environment_changed(i))
	env_row.add_child(environment_dropdown)

	var wx_row = _drawer_row(env_col, "Weather")
	weather_dropdown = OptionButton.new()
	weather_dropdown.custom_minimum_size = Vector2(124, 28)
	_style_option_button(weather_dropdown)
	for n in WEATHER_NAMES: weather_dropdown.add_item(n)
	weather_dropdown.item_selected.connect(_on_weather_changed)
	wx_row.add_child(weather_dropdown)

	var int_row = _drawer_row(env_col, "Intensity")
	weather_intensity_slider = HSlider.new()
	weather_intensity_slider.min_value = 0.1; weather_intensity_slider.max_value = 1.0
	weather_intensity_slider.step = 0.05; weather_intensity_slider.value = 1.0
	weather_intensity_slider.custom_minimum_size = Vector2(90, 20)
	weather_intensity_slider.value_changed.connect(_on_weather_intensity_changed)
	int_row.add_child(weather_intensity_slider)
	weather_intensity_label = _label("100%", FS_MICRO, C_MUTED)
	int_row.add_child(weather_intensity_label)
	int_row.visible = false
	weather_intensity_slider.set_meta("int_row", int_row)

	var tod_row = _drawer_row(env_col, "Time of Day")
	time_of_day_dropdown = OptionButton.new()
	time_of_day_dropdown.custom_minimum_size = Vector2(124, 28)
	_style_option_button(time_of_day_dropdown)
	for n in TIME_OF_DAY_NAMES: time_of_day_dropdown.add_item(n)
	time_of_day_dropdown.select(0)  # "Random"
	time_of_day_dropdown.item_selected.connect(_on_time_of_day_changed)
	tod_row.add_child(time_of_day_dropdown)

	_drawer_vsep(hbox)

	var ed_col = _drawer_col(hbox, "TOOLS")

	var row1 = HBoxContainer.new()
	row1.add_theme_constant_override("separation", 6)
	ed_col.add_child(row1)

	grid_button = _make_flat_button("Snap: ON", Vector2(88, 28))
	grid_button.add_theme_color_override("font_color", C_ACCENT)
	grid_button.tooltip_text = "Snap holds to the grid (G)"
	grid_button.pressed.connect(func(): _set_grid(not grid_enabled))
	row1.add_child(grid_button)

	var wall_btn = _make_flat_button("Edit Wall", Vector2(88, 28))
	wall_btn.tooltip_text = "Draw the wall outline the route is set on"
	wall_btn.pressed.connect(_on_toggle_wall_edit)
	row1.add_child(wall_btn)

	# One-click structural check against the same rules the content validator
	# uses, so shipped routes can be audited from inside the editor.
	var check_btn = _make_flat_button("Check", Vector2(88, 28))
	check_btn.tooltip_text = "Check this route against the content rules"
	check_btn.pressed.connect(_on_check_pressed)
	row1.add_child(check_btn)

	var row2 = HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	ed_col.add_child(row2)

	var save_as_btn = _make_flat_button("Save As", Vector2(88, 28))
	save_as_btn.add_theme_color_override("font_color", C_SUCCESS)
	save_as_btn.tooltip_text = "Save a copy under a new name"
	save_as_btn.pressed.connect(_on_save_as)
	row2.add_child(save_as_btn)

	var export_btn = _make_flat_button("Export", Vector2(88, 28))
	export_btn.tooltip_text = "Copy the current route as JSON to the clipboard"
	export_btn.pressed.connect(func(): _on_copy_json())
	row2.add_child(export_btn)

	var import_btn = _make_flat_button("Import", Vector2(88, 28))
	import_btn.tooltip_text = "Load a route from JSON on the clipboard"
	import_btn.pressed.connect(func(): _on_paste_json())
	row2.add_child(import_btn)

	var row3 = HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	row3.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ed_col.add_child(row3)

	var clear_btn = _make_flat_button("Clear All", Vector2(88, 28))
	clear_btn.add_theme_color_override("font_color", C_WARN)
	clear_btn.tooltip_text = "Remove every hold, pad and wall edit from this route"
	clear_btn.pressed.connect(_on_clear)
	row3.add_child(clear_btn)

	var clear_hint = _label("starts over", FS_MICRO, C_MUTED)
	clear_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row3.add_child(clear_hint)

	_drawer_vsep(hbox)

	var sc_col = _drawer_col(hbox, "SHORTCUTS")
	for pair in [
		["Click",         "Place hold"],
		["Right-click",   "Delete hold"],
		["Ctrl + Right",  "Hold properties"],
		["Shift + Right", "Set spawn"],
		["Ctrl + Z",      "Undo"],
		["G",             "Toggle snapping"],
		["W/A/S/D",       "Pan camera"],
		["Scroll",        "Zoom"],
	]:
		var r = HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		sc_col.add_child(r)
		r.custom_minimum_size.y = 22.0
		var k = _label(pair[0], FS_MICRO, C_ACCENT)
		k.custom_minimum_size = Vector2(100, 22)
		r.add_child(k)
		var description := _label(pair[1], FS_MICRO, C_MUTED)
		description.custom_minimum_size.y = 22.0
		r.add_child(description)


func _on_palette_type_selected(type_key: String):
	if selected_hold_type == type_key:
		selected_hold_type = ""
		_deselect_all_palette()
		clear_preview()
		return
	_deselect_all_palette()
	selected_hold_type = type_key
	placing_crashpad   = false
	placing_belayer    = false
	clear_preview()
	_close_props_panel()
	_highlight_palette_button(type_key, true)
	_sfx(1.2)

func _deselect_all_palette():
	for key in palette_buttons:
		_highlight_palette_button(key, false)

func _highlight_palette_button(key: String, active: bool):
	var btn = palette_buttons.get(key)
	if btn == null: return
	var col: Color = HOLD_COLORS.get(key, C_MUTED)
	if key == "CRASHPAD": col = CRASHPAD_COLOR
	elif key == "BELAYER": col = C_WARN
	_style_palette_button(btn, col, active)


## Build a palette entry button (full width, hold-colour coded).
## tooltip: optional help text shown on hover.
func _make_palette_button(text: String, col: Color, tooltip: String = "") -> Button:
	var btn = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 38)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", FS_SMALL)
	btn.clip_text = true
	if tooltip != "":
		btn.tooltip_text = tooltip
	# Thin coloured accent stripe on the left edge (kept inset so it sits
	# inside the 1px border / rounded corner).
	var stripe := ColorRect.new()
	stripe.name = "Stripe"
	stripe.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	stripe.offset_left = 1.0
	stripe.offset_right = 4.0
	stripe.offset_top = 1.0
	stripe.offset_bottom = -1.0
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(stripe)
	_style_palette_button(btn, col, false)
	return btn


## Apply the selected/unselected style to a palette button.
## Clean minimal look: near-white label with a thin coloured accent stripe
## on the left edge (matches the project's flat UI style).
func _style_palette_button(btn: Button, col: Color, active: bool):
	var n = StyleBoxFlat.new()
	n.content_margin_left = 12.0
	n.content_margin_right = 12.0
	n.content_margin_top = 6.0
	n.content_margin_bottom = 6.0
	n.bg_color = Color(col.r, col.g, col.b, 0.10 if active else 0.045)
	n.set_border_width_all(1)
	n.border_color = Color(col.r, col.g, col.b, 0.25)
	n.set_corner_radius_all(R_CARD)
	btn.add_theme_stylebox_override("normal", n)
	var h = StyleBoxFlat.new()
	h.bg_color = Color(col.r, col.g, col.b, 0.18 if active else 0.13)
	h.set_border_width_all(1)
	h.border_color = Color(col.r, col.g, col.b, 0.5)
	h.set_corner_radius_all(R_CARD)
	btn.add_theme_stylebox_override("hover", h)
	var p = h.duplicate()
	p.bg_color = Color(col.r, col.g, col.b, 0.22)
	btn.add_theme_stylebox_override("pressed", p)
	btn.add_theme_color_override("font_color", Color(1, 1, 1) if active else C_TEXT)
	btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	# Accent stripe brightens when the button is selected.
	var stripe := btn.get_node_or_null("Stripe")
	if stripe is ColorRect:
		stripe.color = Color(col.r, col.g, col.b, 0.95 if active else 0.65)


# ── FIX 4: PALETTE WALL-TYPE FILTERING ────────────────────────────────────

func _refresh_hold_palette_for_environment():
	"""Show/hide palette buttons based on what's valid for the current wall type.
	Also clears the active selection if it's no longer valid."""
	var registry = get_node_or_null("/root/HoldRegistry")
	for type_key in HOLD_TYPES:
		var btn = palette_buttons.get(type_key)
		if btn == null:
			continue
		var valid = true
		if registry:
			valid = registry.is_hold_valid_for_wall(type_key, current_environment)
		btn.visible = valid
		# If the currently selected type is no longer valid, deselect it
		if not valid and selected_hold_type == type_key:
			selected_hold_type = ""
			clear_preview()
			_deselect_all_palette()
			_notify("'%s' hold not available on %s walls" % [type_key, current_environment], true)
	# Hide a group heading when every hold in it is hidden for this wall —
	# an empty heading is exactly the kind of thing that reads as broken.
	for title in palette_group_labels:
		var any_visible := false
		for group_type in (palette_group_types.get(title, []) as Array):
			var group_btn = palette_buttons.get(group_type)
			if group_btn is Button and (group_btn as Button).visible:
				any_visible = true
				break
		var heading = palette_group_labels[title]
		if heading is Label:
			(heading as Label).visible = any_visible


# ── INFO BAR ──────────────────────────────────────────────────────────────

func _build_info_bar():
	# A slim status strip along the bottom edge, consistent with the top bar.
	var strip = ColorRect.new()
	strip.color = Color(C_BG.r, C_BG.g, C_BG.b, 0.92)
	strip.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	strip.offset_top = -28
	strip.offset_bottom = 0
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(strip)

	var line = ColorRect.new()
	line.color = C_BORDER
	line.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	line.offset_top = -28
	line.offset_bottom = -27
	ui_layer.add_child(line)

	var margin = MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	margin.offset_top = -27
	margin.offset_bottom = 0
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	ui_layer.add_child(margin)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)

	# File identity on the left, live route stats in the middle, the current
	# mouse mode on the right — the strip never has to wrap or truncate.
	_file_label = _label("New Route", FS_MICRO, C_MUTED)
	_file_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_file_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_file_label)

	var dot = _label("·", FS_MICRO, C_MUTED)
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(dot)

	info_label = _label("", FS_MICRO, C_MUTED)
	info_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	info_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info_label)

	hint_label = _label("", FS_MICRO, C_MUTED)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hint_label)
	_update_info_label()


# ═══════════════════════════════════════════════════════════════════════════
#  PROPERTIES PANEL  (contextual, Ctrl+Right-click on hold)
# ═══════════════════════════════════════════════════════════════════════════

# --- Forward declarations for methods defined in the child layer ---
func _close_props_panel():
	pass
func update_wall_bounds():
	pass
func clear_preview():
	pass
func _update_title_bar():
	pass
func _update_info_label():
	pass
func _on_discipline_changed(index: int):
	pass
func _on_grade_changed(index: int):
	pass
func _populate_grade_dropdown():
	pass
func _on_place_crashpad_pressed():
	pass
func _on_place_belayer_pressed():
	pass
func _toggle_drawer():
	pass
func _set_grid(enabled: bool):
	pass
func _populate_environment_dropdown(dd: OptionButton):
	pass
func on_environment_changed(index: int):
	pass
func _on_weather_changed(index: int):
	pass
func _on_weather_intensity_changed(v: float):
	pass
func _on_time_of_day_changed(index: int):
	pass
func _on_toggle_wall_edit():
	pass
func _on_preview():
	pass
func _on_copy_json():
	pass
func _on_paste_json():
	pass
func _on_new_level():
	pass
func _on_save():
	pass
func _on_save_as():
	pass
func _on_check_pressed():
	pass
func _on_open_level_browser():
	pass
func _on_clear():
	pass
func _on_back_pressed():
	pass
func _notify(text: String, is_error: bool = false):
	pass
func _label(text: String, size: int, color: Color) -> Label:
	return null
func _bar_sep(parent: HBoxContainer):
	pass
func _style_line_edit(le: LineEdit):
	pass
func _make_option_button(min_w: int) -> OptionButton:
	return null
func _style_option_button(ob: OptionButton):
	pass
func _make_action_button(text: String, color: Color, cb: Callable) -> Button:
	return null
func _make_flat_button(text: String, min_size: Vector2) -> Button:
	return null
func _drawer_col(parent: HBoxContainer, title: String) -> VBoxContainer:
	return null
func _drawer_row(parent: VBoxContainer, lbl_text: String) -> HBoxContainer:
	return null
func _drawer_vsep(parent: HBoxContainer):
	pass
