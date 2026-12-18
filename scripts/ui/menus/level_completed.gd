extends "res://scripts/ui/menus/level_completed_overlays.gd"

func _on_leaderboard_ready(entries: Array, player_rank: int, _player_time: float) -> void:
	"""Handle leaderboard data from Steam."""
	_leaderboard_data_received = true
	_reset_leaderboard()

	if entries.is_empty():
		if full_leaderboard_button:
			full_leaderboard_button.disabled = true
			full_leaderboard_button.text = "View Full Leaderboard"
		# Title is already faded in by _show_leaderboard_loading(); just update the status
		if leaderboard_status:
			leaderboard_status.text = "No leaderboard data yet"
			leaderboard_status.modulate = Color(1, 1, 1, 0)
			var tween := create_tween()
			_active_tweens.append(tween)
			tween.tween_property(leaderboard_status, "modulate:a", 0.6, 0.35) \
				.set_ease(Tween.EASE_OUT) \
				.set_trans(Tween.TRANS_CUBIC)
		return

	# Hide the loading status now that we have real data
	if leaderboard_status:
		leaderboard_status.visible = false

	if leaderboard_entries:
		leaderboard_entries.visible = true
	if full_leaderboard_button:
		full_leaderboard_button.visible = true
		full_leaderboard_button.disabled = false
		full_leaderboard_button.text = "Show Nearby Players" if _showing_full_leaderboard else "View Full Leaderboard"

	# Create an entry row for each leaderboard entry
	for entry in entries:
		var row := _create_leaderboard_row(entry, player_rank)
		if row:
			leaderboard_entries.add_child(row)

	# Fade in the leaderboard entries only the first time data arrives
	# (later re-emissions are name refreshes from persona_state_change — don't flash).
	if leaderboard_entries and leaderboard_entries.get_child_count() > 0 and not _leaderboard_displayed:
		_leaderboard_displayed = true
		leaderboard_entries.modulate = Color(1, 1, 1, 0)
		var tween := create_tween()
		_active_tweens.append(tween)
		tween.tween_interval(0.5)
		tween.tween_property(leaderboard_entries, "modulate:a", 1.0, 0.35) \
			.set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_CUBIC)


func _on_full_leaderboard_pressed() -> void:
	var wl := get_node_or_null("/root/WeeklyLeaderboard")
	if not wl:
		return
	var show_nearby: bool = full_leaderboard_button.text == "Show Nearby Players"
	full_leaderboard_button.disabled = true
	full_leaderboard_button.text = "Loading..."
	leaderboard_status.text = "Loading leaderboard..."
	leaderboard_status.visible = true
	leaderboard_status.modulate = Color(1, 1, 1, 0.6)
	leaderboard_entries.visible = false
	_reset_leaderboard()
	_showing_full_leaderboard = not show_nearby
	if show_nearby:
		wl.download_entries_around_player(_completed_level_path)
	else:
		wl.download_full_leaderboard(_completed_level_path)


func _on_leaderboard_timeout() -> void:
	"""Fallback if Steam leaderboard data never arrives."""
	if _leaderboard_data_received:
		return
	# Title is already faded in by _show_leaderboard_loading(); just update the status text
	if leaderboard_status and leaderboard_status.visible:
		leaderboard_status.text = "Leaderboard unavailable"
		leaderboard_status.modulate = Color(1, 1, 1, 0)
		var tween := create_tween()
		_active_tweens.append(tween)
		tween.tween_property(leaderboard_status, "modulate:a", 0.6, 0.35) \
			.set_ease(Tween.EASE_OUT) \
			.set_trans(Tween.TRANS_CUBIC)
func _create_leaderboard_row(entry: Dictionary, player_rank: int) -> HBoxContainer:
	"""Create a single leaderboard row (rank, name, time) for one entry."""
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)

	# Rank label
	var rank_label := Label.new()
	rank_label.text = "#" + str(entry["global_rank"])
	rank_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	rank_label.add_theme_font_size_override("font_size", 14)
	rank_label.custom_minimum_size = Vector2(40, 0)

	# Player name label
	var name_label := Label.new()
	var display_name: String = str(entry.get("name", ""))
	if display_name == "" and entry.get("global_rank", 0) == player_rank and player_rank > 0:
		# This is the local player's row but the name didn't resolve — use the persona name directly.
		var wl := get_node_or_null("/root/WeeklyLeaderboard")
		if wl and wl.has_method("get_local_player_name"):
			display_name = wl.get_local_player_name()
	name_label.text = display_name
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.add_theme_font_size_override("font_size", 14)

	# Time label
	var row_time_label := Label.new()
	var time_seconds: float = entry["score"] / 1000.0
	row_time_label.text = WeeklyLeaderboard.format_time(time_seconds)
	row_time_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	row_time_label.add_theme_font_size_override("font_size", 14)
	row_time_label.custom_minimum_size = Vector2(80, 0)
	row_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# Highlight the local player's row
	if entry["global_rank"] == player_rank and player_rank > 0:
		rank_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.5))
		name_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.5))
		row_time_label.add_theme_color_override("font_color", Color(0.35, 1.0, 0.5))
	else:
		rank_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
		name_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))
		row_time_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.85))

	row.add_child(rank_label)
	row.add_child(name_label)
	row.add_child(row_time_label)
	return row


func _reset_leaderboard() -> void:
	"""Clear all dynamically created leaderboard entry rows."""
	if leaderboard_entries:
		for child in leaderboard_entries.get_children():
			leaderboard_entries.remove_child(child)
			child.queue_free()


# =============================================================================
#  TRANSITIONS
# =============================================================================

func _fade_out_all() -> void:
	_kill_active_tweens()
	var tween := create_tween().set_parallel(true).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	_active_tweens.append(tween)

	var items: Array[Node] = [backdrop, box, title_label, time_label, best_time_label,
		restart_button, discord_button, menu_button, next_button,
		leaderboard_title, leaderboard_entries, leaderboard_status]

	var any_added := false
	for node in items:
		if node and node.visible:
			tween.tween_property(node, "modulate:a", 0.0, 0.2)
			any_added = true
	if any_added:
		await tween.finished
	else:
		tween.kill()
	visible = false


func _focus_overlay_button() -> void:
	if _is_weekly:
		for btn in [restart_button, discord_button, menu_button, full_leaderboard_button]:
			if btn and not btn.disabled and btn.visible:
				btn.grab_focus()
				return
	else:
		if next_button and not next_button.disabled and next_button.visible:
			next_button.grab_focus()
			return

func _kill_active_tweens() -> void:
	for t in _active_tweens:
		if t and is_instance_valid(t):
			t.kill()
	_active_tweens.clear()


# =============================================================================
#  BUTTON HANDLERS
# =============================================================================

func _on_next_button_pressed() -> void:
	var next_dest: String = _get_next_destination(_completed_level_path)
	if next_dest == "":
		if next_button:
			next_button.visible = false
			next_button.disabled = true
		return
	GameState.set_current_level(next_dest)
	_kill_active_tweens()
	await _fade_out_all()
	next_level_requested.emit(next_dest)


func _on_menu_button_pressed() -> void:
	_kill_active_tweens()
	await _fade_out_all()
	menu_requested.emit()


func _on_restart_button_pressed() -> void:
	_kill_active_tweens()
	await _fade_out_all()
	restart_requested.emit()


func _on_discord_button_pressed() -> void:
	if OS.get_name() == "Web":
		JavaScriptBridge.eval("""
			var a = document.createElement('a');
			a.href = '""" + DISCORD_URL + """';
			a.target = '_blank';
			a.rel = 'noopener noreferrer';
			document.body.appendChild(a);
			a.click();
			document.body.removeChild(a);
		""", true)
	else:
		OS.shell_open(DISCORD_URL)
