extends "res://scripts/editor/editor_io.gd"
## Confirmation and overlay dialog helpers for the level editor.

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
	for dialog_name in ["ConfirmDim", "ConfirmPanel"]:
		var n := ui_layer.get_node_or_null(dialog_name)
		if n and is_instance_valid(n): n.queue_free()


func _close_dialog(dialog_name: String):
	var n := ui_layer.get_node_or_null(dialog_name)
	if n and is_instance_valid(n): n.queue_free()
