extends "res://scripts/ui/menus/level_select_details.gd"

func _start_weather_preview(svp: SubViewport) -> void:
	svp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var timer := Timer.new()
	timer.name = "PreviewRefresh"
	timer.wait_time = 1.0 / PREVIEW_UPDATE_HZ
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		if is_instance_valid(svp):
			svp.render_target_update_mode = SubViewport.UPDATE_ONCE
	)
	svp.add_child(timer)


func _defer_freeze_viewport(svp: SubViewport) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(svp):
		svp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _format_time(seconds: float) -> String:
	return "%02d:%02d" % [int(seconds / 60), int(seconds) % 60]

func _update_nav() -> void:
	btn_prev.disabled = _transitioning or _current_index <= 0
	btn_next.disabled = _transitioning or _current_index >= _levels.size() - 1

func _on_prev_pressed() -> void:
	if not _transitioning and _current_index > 0:
		_flip_to(_current_index - 1, -1)

func _on_next_pressed() -> void:
	if not _transitioning and _current_index < _levels.size() - 1:
		_flip_to(_current_index + 1, 1)

func _flip_to(new_index: int, direction: int) -> void:
	_transitioning = true
	_update_nav()

	if _tween:
		_tween.kill()

	var origin_x := page_container.position.x
	var slide    := page_container.size.x * 0.3 * direction

	_tween = create_tween().set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	_tween.tween_property(page_container, "position:x", origin_x - slide, 0.18)
	_tween.tween_callback(func():
		page_container.position.x = origin_x + slide
		_show_page(new_index)
	)
	_tween.tween_property(page_container, "position:x", origin_x, 0.18)
	_tween.tween_callback(func():
		_transitioning = false
		_update_nav()
	)

func _focus_climb_button() -> void:
	# Focus the first interactive button in the page container for controller nav
	for child in page_container.get_children():
		var btns := child.find_children("*", "Button", true, false)
		for btn in btns:
			if btn is Button and not btn.disabled and btn.visible:
				btn.grab_focus()
				return
	# Fallback: focus the Back button
	if btn_back and not btn_back.disabled:
		btn_back.grab_focus()

func _on_level_selected(level_path: String) -> void:
	GameState.set_current_level(level_path)
	Transition.to("res://scenes/main/main_scene.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()

func _on_back_pressed() -> void:
	Transition.to("res://scenes/menus/collections_select.tscn")
