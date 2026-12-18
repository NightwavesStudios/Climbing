extends "res://scripts/ui/menus/level_completed_state.gd"

func _show_weekly_overlay(completion_time: float) -> void:
	# Hide the simple Next button
	if next_button:
		next_button.visible = false

	# Title
	if title_label:
		title_label.text = "Route Complete!"

	# Time labels
	_show_completion_time(completion_time)

	# Show weekly buttons
	_set_button_visible(restart_button, true)
	_set_button_visible(discord_button, true)
	_set_button_visible(menu_button, true)

	# ── Leaderboard ────────────────────────────────────────────────────────
	_show_leaderboard_loading()

	# ── Animate in ─────────────────────────────────────────────────────────
	visible = true

	var tween := create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_active_tweens.append(tween)
	tween.tween_property(backdrop, "modulate:a", 1.0, 0.4)
	tween.tween_property(box, "modulate:a", 1.0, 0.35)
	tween.tween_property(box, "scale", Vector2.ONE, 0.4)

	var children_to_fade: Array[Node] = [title_label]
	if time_label and time_label.visible:
		children_to_fade.append(time_label)
	if best_time_label and best_time_label.visible:
		children_to_fade.append(best_time_label)
	if restart_button and restart_button.visible:
		children_to_fade.append(restart_button)
	if discord_button and discord_button.visible:
		children_to_fade.append(discord_button)
	if menu_button and menu_button.visible:
		children_to_fade.append(menu_button)

	var delay := 0.15
	for child in children_to_fade:
		if child:
			var ct := create_tween()
			_active_tweens.append(ct)
			ct.tween_interval(delay)
			ct.tween_property(child, "modulate:a", 1.0, 0.35) \
				.set_ease(Tween.EASE_OUT) \
				.set_trans(Tween.TRANS_CUBIC)
			delay += 0.1

	call_deferred(&"_focus_overlay_button")


# ── Normal level: simple Next button ────────────────────────────────────────

func _show_normal_overlay() -> void:
	# Hide the weekly overlay group
	_set_weekly_group_visible(false)

	# Configure the Next button
	var next_dest: String = _get_next_destination(_completed_level_path)

	if next_button:
		if next_dest == "":
			next_button.visible = false
			next_button.disabled = true
		else:
			next_button.visible = true
			next_button.disabled = false
			if _is_last_in_collection(_completed_level_path):
				next_button.text = "Next Area"
			else:
				next_button.text = "Next Climb"

	# ── Simple fade-in ─────────────────────────────────────────────────────
	visible = true
	if next_button and next_button.visible:
		var tween := create_tween()
		_active_tweens.append(tween)
		next_button.modulate.a = 0.0
		tween.tween_property(next_button, "modulate:a", 1.0, 0.35) \
			.set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_CUBIC)

	call_deferred(&"_focus_overlay_button")


# =============================================================================
#  HELPERS
# =============================================================================

func _set_weekly_group_visible(do_show: bool) -> void:
	for node in [backdrop, box, title_label, time_label, best_time_label,
				 restart_button, discord_button, menu_button,
				 leaderboard_title, leaderboard_entries, leaderboard_status]:
		if node:
			node.visible = do_show


func _set_button_visible(button: Button, visible_flag: bool) -> void:
	if not button:
		return
	button.visible = visible_flag
	button.disabled = not visible_flag


func _show_completion_time(current_time: float) -> void:
	if time_label:
		time_label.visible = false
	if best_time_label:
		best_time_label.visible = false

	if current_time <= 0.0:
		return

	var fmt := WeeklyTimer._format_time(current_time)

	if time_label:
		time_label.visible = true
		time_label.text = fmt

	if best_time_label:
		var best_time := GameState.get_weekly_best_time(_completed_level_path)
		if best_time > 0.0:
			best_time_label.visible = true
			if current_time <= best_time:
				best_time_label.text = "New Personal Best!"
				best_time_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.5))
			else:
				var diff := current_time - best_time
				best_time_label.text = "Best: %s (+%s)" % [WeeklyTimer._format_time(best_time), WeeklyTimer._format_time(diff)]
				best_time_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.6))
		else:
			best_time_label.visible = true
			best_time_label.text = "Personal Best"
			best_time_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.5))


# =============================================================================
#  LEADERBOARD
# =============================================================================

func _show_leaderboard_loading() -> void:
	"""Show a loading indicator while waiting for Steam leaderboard data."""
	if leaderboard_title:
		leaderboard_title.visible = true
		leaderboard_title.modulate = Color(0.95, 0.85, 0.4, 0)
		# Fade in the title after the main overlay animation finishes
		var tween := create_tween()
		_active_tweens.append(tween)
		tween.tween_interval(0.5)
		tween.tween_property(leaderboard_title, "modulate:a", 1.0, 0.35) \
			.set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_CUBIC)

	if leaderboard_status:
		leaderboard_status.visible = true
		leaderboard_status.text = "Loading leaderboard..."
		leaderboard_status.modulate = Color(0.6, 0.6, 0.7, 0)
		# Fade in the status after the title
		var tween := create_tween()
		_active_tweens.append(tween)
		tween.tween_interval(0.65)
		tween.tween_property(leaderboard_status, "modulate:a", 0.6, 0.35) \
			.set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_CUBIC)

	if leaderboard_entries:
		leaderboard_entries.visible = false
		_reset_leaderboard()
	if full_leaderboard_button:
		full_leaderboard_button.visible = false
		full_leaderboard_button.disabled = true
		full_leaderboard_button.text = "View Full Leaderboard"

	# Connect to the WeeklyLeaderboard singleton if it exists.
	# The upload_score() call in main_scene.gd already started the full chain:
	# findOrCreate → upload → download → emit leaderboard_ready.
	# We just need to listen for the result — no need to call download_entries_around_player() here.
	var wl := get_node_or_null("/root/WeeklyLeaderboard")
	if wl and wl.has_signal("leaderboard_ready") and not wl.leaderboard_ready.is_connected(_on_leaderboard_ready):
		wl.leaderboard_ready.connect(_on_leaderboard_ready)

	# Fallback: if Steam data never arrives (e.g., no Steam connection), show a message after 5s.
	var tree := get_tree()
	if tree:
		var timeout := tree.create_timer(5.0)
		timeout.timeout.connect(_on_leaderboard_timeout)

# --- Forward declarations for methods defined in the child layer ---
func _on_leaderboard_ready(entries: Array, player_rank: int, _player_time: float) -> void:
	pass
func _on_leaderboard_timeout() -> void:
	pass
func _reset_leaderboard() -> void:
	pass
func _focus_overlay_button() -> void:
	pass
