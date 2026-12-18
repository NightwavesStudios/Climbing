extends "res://scripts/levels/main_scene_disciplines.gd"

func get_current_level_path() -> String:
	return _current_level_path

func set_current_level_path(path: String) -> void:
	_current_level_path = path

# =============================================================================
#  LEVEL EVENTS
# =============================================================================

func on_level_complete():
	print("=== LEVEL COMPLETE ===")

	if _current_level_path == "":
		push_error("_current_level_path is empty!")
		return

	# Abort any active route preview so the overlay isn't blocked
	if _preview_tween and _preview_tween.is_valid():
		_preview_tween.kill()
	if _return_tween and _return_tween.is_valid():
		_return_tween.kill()
	_cam_mode = CameraMode.FOLLOW_PLAYER
	_force_exit_planning()

	if pause_menu and pause_menu.visible:
		pause_menu.hide_pause_menu()

	var completion_time := 0.0

	var weekly_elapsed := 0.0
	var is_weekly_level := _current_level_path.begins_with("res://data/levels/weekly/")
	if is_weekly_level and weekly_timer and is_instance_valid(weekly_timer):
		if weekly_timer.has_method("stop_timer"):
			weekly_elapsed = weekly_timer.stop_timer()
			# Record weekly best time
			var gs := get_node_or_null("/root/GameState")
			if gs and gs.has_method("record_weekly_best_time"):
				gs.record_weekly_best_time(_current_level_path, weekly_elapsed)

			# Upload time to Steam leaderboard for this week
			var wl := get_node_or_null("/root/WeeklyLeaderboard")
			if wl and wl.has_method("upload_score"):
				wl.upload_score(weekly_elapsed, _current_level_path)

	var game_state = get_node_or_null("/root/GameState")
	if game_state and game_state.has_method("record_level_completion"):
		game_state.record_level_completion(_current_level_path, completion_time)


	# ── Achievement: roped climb (ROPE_GUN) ─────────────────────────────
	if current_discipline == ClimbingDiscipline.Type.ROPED \
			and get_node_or_null("/root/Achievements"):
		Achievements.check_rope_gun()

	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(false)

	if level_complete_overlay:
		level_complete_overlay.show_overlay(_current_level_path, weekly_elapsed)
	else:
		Transition.to("res://scenes/menus/level_completed.tscn")

	# The weekly summary already shows the time, so hide the top-of-screen
	# timer while the summary is up. It reappears on the next climb start.
	if is_weekly_level and weekly_timer and is_instance_valid(weekly_timer):
		if weekly_timer.has_method("hide_timer"):
			weekly_timer.hide_timer()

func on_player_reset():
	# Manual reset (Escape/R key) — does NOT count toward skip threshold
	_do_player_reset()

func on_player_fell():
	_do_player_reset()

func _do_player_reset():
	if player and not player._grab_initialized:
		return

	# Hide the rope restart hint — the climb is being restarted
	_hide_restart_hint()

	# Kill any active route preview tween so it doesn't fight the camera
	if _preview_tween and _preview_tween.is_valid():
		_preview_tween.kill()
	if _return_tween and _return_tween.is_valid():
		_return_tween.kill()
	_cam_mode = CameraMode.FOLLOW_PLAYER
	_force_exit_planning()

	position_player_at_spawn()
	camera_owned_by_main = false

	if player and player.has_method("reset_climb"):
		player.reset_climb()

	# Reset the tutorial guide if active
	if _tutorial_guide and is_instance_valid(_tutorial_guide):
		_tutorial_guide.reset()

	# Reset the zoom tutorial guide if active
	if _zoom_tutorial_guide and is_instance_valid(_zoom_tutorial_guide):
		_zoom_tutorial_guide.reset()

	# Reset weekly timer on fall/reset
	if weekly_timer and is_instance_valid(weekly_timer):
		if weekly_timer.has_method("reset_timer"):
			weekly_timer.reset_timer()

func on_climb_start():
	print("Climb started!")

	# If the player grabs before the auto-preview finishes, abort it cleanly
	# Only abort preview if enough time has passed (ignore the spawn grab)
	if _cam_mode == CameraMode.ROUTE_PREVIEW:
		var elapsed := 0.0
		var any_alive := false
		if _preview_tween and _preview_tween.is_valid():
			elapsed = _preview_tween.get_total_elapsed_time()
			any_alive = true
		elif _return_tween and _return_tween.is_valid():
			elapsed = PREVIEW_HOLD_TIME + _return_tween.get_total_elapsed_time()
			any_alive = true
		if any_alive and elapsed > PREVIEW_HOLD_TIME * 0.5:
			if _preview_tween and _preview_tween.is_valid():
				_preview_tween.kill()
			if _return_tween and _return_tween.is_valid():
				_return_tween.kill()
			# Snap zoom back to normal so camera doesn't stay zoomed out
			if is_instance_valid(camera):
				camera.zoom = _preview_zoom_normal
			_finish_preview()

	# Start weekly count-up timer on first move (for weekly levels)
	if weekly_timer and is_instance_valid(weekly_timer):
		if weekly_timer.has_method("start_timer"):
			weekly_timer.start_timer()

	for hold in get_tree().get_nodes_in_group("holds"):
		if hold.has_method("notify_climb_start"):
			hold.notify_climb_start()

# =============================================================================
#  ROPE CATCH — reset falling holds without full reset
# =============================================================================

func _on_rope_caught() -> void:
	"""When the rope catches a fall, reset any falling/dropped holds
	back to their origin with a pop-in animation, without resetting
	the entire climb or repositioning the player."""
	for hold in get_tree().get_nodes_in_group("holds"):
		if is_instance_valid(hold) and hold.has_method("notify_caught_reset"):
			hold.notify_caught_reset()

func reset_level():
	cleanup_discipline_systems()
	if _current_level_path != "":
		await _load_initial_level(_current_level_path)

# =============================================================================
#  OVERLAY SIGNAL HANDLERS
# =============================================================================

func _on_next_level_requested(next_level_path: String) -> void:
	print("Next level: ", next_level_path)

	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(false)
	if pause_menu:
		pause_menu.pausing_enabled = false

	await Transition.fade_out_only()

	if player and player.has_method("reset_climb"):
		player.reset_climb()
	await get_tree().process_frame

	cleanup_discipline_systems()
	level_loader.unload_level()

	await _load_initial_level(next_level_path)

	await get_tree().process_frame
	await get_tree().process_frame
	if player and player.has_method("reset_climb"):
		player.reset_climb()

	_show_popup_for_level(next_level_path)

	await get_tree().create_timer(0.1).timeout

	await Transition.fade_in_only()

	if pause_menu:
		pause_menu.pausing_enabled = true
	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(true)

func _on_level_complete_menu_requested() -> void:
	cleanup_discipline_systems()
	# Weekly levels go back to main menu; other levels go to collections
	if _current_level_path.begins_with("res://data/levels/weekly/"):
		Transition.to("res://scenes/menus/main_menu.tscn")
	else:
		Transition.to("res://scenes/menus/collections_select.tscn")

func _on_level_complete_restart_requested() -> void:
	print("Restarting: ", _current_level_path)

	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(false)
	if pause_menu:
		pause_menu.pausing_enabled = false

	await Transition.fade_out_only()

	if player and player.has_method("reset_climb"):
		player.reset_climb()
	await get_tree().process_frame

	cleanup_discipline_systems()
	level_loader.unload_level()

	await _load_initial_level(_current_level_path)

	await get_tree().create_timer(0.1).timeout

	await Transition.fade_in_only()

	if pause_menu:
		pause_menu.pausing_enabled = true
	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(true)


# =============================================================================
#  DISCIPLINE CLEANUP
# =============================================================================

func _force_free_node(node: Node) -> void:
	if not is_instance_valid(node):
		return
	node.set_process(false)
	node.set_physics_process(false)
	if node.get_parent():
		node.get_parent().remove_child(node)
	node.free()

func cleanup_discipline_systems():
	# Kill any active preview tween before cleanup so it doesn't reference
	# nodes that are about to be freed
	if _preview_tween and _preview_tween.is_valid():
		_preview_tween.kill()
	if _return_tween and _return_tween.is_valid():
		_return_tween.kill()
	_cam_mode = CameraMode.FOLLOW_PLAYER
	_force_exit_planning()

	if rope_system != null:
		if is_instance_valid(rope_system):
			if rope_system.has_method("cleanup"):
				rope_system.cleanup()
			_force_free_node(rope_system)
		rope_system = null
		if is_instance_valid(player) and player.has_method("set_rope_system"):
			player.set_rope_system(null)

	if weekly_timer != null:
		if is_instance_valid(weekly_timer):
			if weekly_timer.has_method("cleanup"):
				weekly_timer.cleanup()
			_force_free_node(weekly_timer)
		weekly_timer = null

	# Clean up the zoom tutorial guide if it's active
	if _zoom_tutorial_guide != null:
		if is_instance_valid(_zoom_tutorial_guide):
			_force_free_node(_zoom_tutorial_guide)
		_zoom_tutorial_guide = null

	current_discipline = 0

# =============================================================================
#  MESSAGES
# =============================================================================

func show_message(text: String, color: Color = Color.WHITE):
	var label = Label.new()
	label.text = text
	label.position = Vector2(get_viewport().size.x / 2 - 100, 200)
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 5)
	add_child(label)
	await get_tree().create_timer(1.5).timeout
	if is_instance_valid(label):
		label.queue_free()

# =============================================================================
#  TRANSITION CALLBACKS
# =============================================================================

func _on_transition_started():
	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(false)
	if pause_menu:
		pause_menu.pausing_enabled = false

func _on_transition_finished():
	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(true)
	if pause_menu:
		pause_menu.pausing_enabled = true

# =============================================================================
#  INSTRUCTIONS / POPUP DISMISS
# =============================================================================

func _on_hide_instructions_pressed() -> void:
	if _popup_manager:
		_popup_manager.try_dismiss()
	# Start the interactive tutorial after dismissing the popup for Route #1.
	# Wait for the route preview to finish first so the camera is in FOLLOW_PLAYER mode.
	if _current_level_path.ends_with("tutorial_01.json") and _preview_complete:
		_start_tutorial()
	# Start zoom tutorial after dismissing the popup for the first roped route.
	# Wait for the route preview to finish first so the camera is in FOLLOW_PLAYER mode.
	if _current_level_path.ends_with("tutorial_05.json") and _preview_complete:
		_start_zoom_tutorial()
