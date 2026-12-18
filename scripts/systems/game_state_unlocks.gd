extends "res://scripts/systems/game_state_progress.gd"

func get_next_unlocked_level_in_collection(collection_id: String) -> String:
	"""Get the first uncompleted (but unlocked) level in a collection"""
	var data = get_collection_data(collection_id)
	if data.is_empty():
		return ""

	for i in range(data.levels.size()):
		var level = data.levels[i]
		if not is_level_completed(level) and is_level_unlocked(collection_id, i):
			return level

	return ""  # All levels complete


# =============================================================================
# PROGRESSION & STATS
# =============================================================================

func get_next_level(level_path: String) -> String:
	"""Get the next level in the same collection"""
	# Prefer current_collection for lookup to avoid ambiguity
	if current_collection != "":
		var data = get_collection_data(current_collection)
		if not data.is_empty():
			var index = data.levels.find(level_path)
			if index != -1:
				if index + 1 < data.levels.size():
					var next_level = data.levels[index + 1]
					print("GameState: Next level is " + next_level)
					return next_level
				else:
					print("GameState: Last level in collection '" + current_collection + "'")
					return ""

	# Fallback: search all collections
	for collection_id in COLLECTIONS:
		var levels = COLLECTIONS[collection_id].levels
		var index = levels.find(level_path)
		if index != -1:
			if index + 1 < levels.size():
				var next_level = levels[index + 1]
				print("GameState: Next level is " + next_level)
				return next_level
			else:
				print("GameState: Last level in collection '" + collection_id + "'")
				return ""

	print("GameState: Level not found in any collection: " + level_path)
	return ""

func has_next_level(level_path: String) -> bool:
	return get_next_level(level_path) != ""

func get_total_completed_levels() -> int:
	return completed_levels.size()

func get_total_levels_in_game() -> int:
	var total = 0
	for collection_id in COLLECTIONS:
		total += COLLECTIONS[collection_id].levels.size()
	return total

func get_overall_completion_percentage() -> float:
	var total = get_total_levels_in_game()
	if total == 0:
		return 0.0
	return (float(completed_levels.size()) / float(total)) * 100.0


# =============================================================================
# STATS
# =============================================================================

func record_fall() -> void:
	total_falls += 1
	save_game()

	# ── Achievement: gravity check ────────────────────────────────────────
	if get_node_or_null("/root/Achievements"):
		Achievements.check_gravity_check()


func record_falling_hold() -> void:
	total_falling_holds += 1
	save_game()

	# ── Achievement: loose rock ───────────────────────────────────────────
	if get_node_or_null("/root/Achievements"):
		Achievements.check_loose_rock()


func get_weekly_best_time(level_path: String) -> float:
	"""Get the player's best time for a weekly level. Returns 0.0 if none."""
	return weekly_best_times.get(level_path, 0.0)


func record_weekly_best_time(level_path: String, time_seconds: float) -> bool:
	"""Record a new weekly best time. Returns true if it's a new personal best."""
	var current_best: float = weekly_best_times.get(level_path, INF)
	if time_seconds > 0.0 and time_seconds < current_best:
		weekly_best_times[level_path] = time_seconds
		save_game()
		print("GameState: New weekly best for ", level_path, ": ", time_seconds, "s")
		return true
	return false


func get_total_falls() -> int:
	return total_falls


func get_total_falling_holds() -> int:
	return total_falling_holds


# =============================================================================
# SAVE / LOAD
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func save_game() -> void:
	pass
