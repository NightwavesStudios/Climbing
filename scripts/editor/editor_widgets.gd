extends "res://scripts/editor/editor_base.gd"
## Shared editor widget builders and feedback helpers.
## These live near the base so every editor layer can call them directly.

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
#  COORDINATES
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
