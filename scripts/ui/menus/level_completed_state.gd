extends "res://scripts/ui/menus/level_completed_base.gd"

func _ready() -> void:
	visible = false
	layer = 10
	_reset_all()
	# Make the weekly overlay buttons a uniform width, sized to the widest one.
	call_deferred(&"_equalize_button_widths")


## Give every weekly overlay button the same width (based on the longest label),
## so Retry / Share on Discord / Home line up as a cohesive column.
func _equalize_button_widths() -> void:
	UniversalButton.equalize_widths([restart_button, discord_button, menu_button])


func _exit_tree() -> void:
	# Disconnect from leaderboard signal when leaving the scene
	var wl := get_node_or_null("/root/WeeklyLeaderboard")
	if wl and wl.has_signal("leaderboard_ready") and wl.leaderboard_ready.is_connected(_on_leaderboard_ready):
		wl.leaderboard_ready.disconnect(_on_leaderboard_ready)


func _reset_all() -> void:
	_leaderboard_data_received = false
	_leaderboard_displayed = false
	_showing_full_leaderboard = false
	# Weekly overlay group
	if backdrop:
		backdrop.modulate = Color(1, 1, 1, 0)
	if box:
		box.modulate = Color(1, 1, 1, 0)
		box.scale = Vector2(0.85, 0.85)
	for child in [title_label, time_label, best_time_label,
				  restart_button, discord_button, menu_button,
				  leaderboard_title, leaderboard_status, full_leaderboard_button]:
		if child:
			child.modulate = Color(1, 1, 1, 0)
	_reset_leaderboard()
	# Next button (simple layout)
	if next_button:
		next_button.modulate = Color(1, 1, 1, 0)
		next_button.modulate.a = 0.0


# =============================================================================
#  LEVEL NAVIGATION HELPERS
# =============================================================================

func _get_next_destination(level_path: String) -> String:
	var next_in_collection: String = GameState.get_next_level(level_path)
	if next_in_collection != "":
		return next_in_collection

	var current_col: String = GameState.get_current_collection()

	var collection_ids: Array = GameState.get_all_collection_ids()
	var current_col_index: int = collection_ids.find(current_col)

	for i in range(current_col_index + 1, collection_ids.size()):
		var candidate: String = collection_ids[i]
		if GameState.is_collection_unlocked(candidate):
			var data: Dictionary = GameState.get_collection_data(candidate)
			if not data.is_empty() and data.levels.size() > 0:
				return data.levels[0]

	return ""


func _is_last_in_collection(level_path: String) -> bool:
	return GameState.get_next_level(level_path) == ""




# =============================================================================
#  SHOW OVERLAY (entry point)
# =============================================================================

func show_overlay(completed_level_path: String, completion_time: float = 0.0) -> void:
	_completed_level_path = completed_level_path
	_is_weekly = completed_level_path.begins_with("res://data/levels/weekly/")

	_reset_all()

	if _is_weekly:
		_show_weekly_overlay(completion_time)
	else:
		_show_normal_overlay()


# ── Weekly: full overlay with time, Retry, Discord, Home ───────────────────

# --- Forward declarations for methods defined in the child layer ---
func _show_weekly_overlay(completion_time: float) -> void:
	pass
func _show_normal_overlay() -> void:
	pass
func _on_leaderboard_ready(entries: Array, player_rank: int, _player_time: float) -> void:
	pass
func _reset_leaderboard() -> void:
	pass
