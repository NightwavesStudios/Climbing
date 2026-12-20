extends "res://scripts/systems/game_state_unlocks.gd"

func save_game() -> void:
	# ── Atomic write: write to a temp file first, then rename ──
	# This prevents corruption if the game crashes mid-write.
	var file = FileAccess.open(SAVE_TEMP_PATH, FileAccess.WRITE)
	if not file:
		push_error("GameState: Could not open temp save file for writing: " + SAVE_TEMP_PATH)
		return
	file.store_string(JSON.stringify(get_save_data(), "\t"))
	file.close()

	# Rename temp → real (DirAccess.rename is atomic on most platforms)
	var dir := DirAccess.open("user://")
	if dir:
		dir.remove(SAVE_PATH.trim_prefix("user://"))
		dir.rename(SAVE_TEMP_PATH.trim_prefix("user://"), SAVE_PATH.trim_prefix("user://"))
	print("GameState: Game saved to " + SAVE_PATH)

func load_game() -> void:
	# Clean up any leftover temp file from a previous crash during save
	if FileAccess.file_exists(SAVE_TEMP_PATH):
		var dir := DirAccess.open("user://")
		if dir:
			dir.remove(SAVE_TEMP_PATH.trim_prefix("user://"))
			print("GameState: Cleaned up stale temp save file")

	if not FileAccess.file_exists(SAVE_PATH):
		print("GameState: No save file found — starting fresh")
		return

	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		push_error("GameState: Could not open save file for reading")
		return

	var raw := file.get_as_text()
	file.close()

	var json = JSON.new()
	var err = json.parse(raw)

	if err != OK:
		# ── Delete the corrupt file so it doesn't cause repeated failures ──
		push_error("GameState: Save file JSON is corrupt — deleting and starting fresh")
		var dir := DirAccess.open("user://")
		if dir:
			dir.remove(SAVE_PATH.trim_prefix("user://"))
		return

	load_save_data(json.data)
	print("GameState: Game loaded. Completed levels: " + str(completed_levels.size()))

func reset_progress() -> void:
	completed_levels.clear()
	completed_collections.clear()
	current_level = ""
	current_collection = ""
	total_falls = 0
	total_falling_holds = 0
	weekly_best_times.clear()
	save_game()
	print("GameState: Progress reset")

func get_save_data() -> Dictionary:
	return {
		"completed_levels": completed_levels,
		"completed_collections": completed_collections,
		"current_level": current_level,
		"current_collection": current_collection,
		"total_falls": total_falls,
		"total_falling_holds": total_falling_holds,
		"weekly_best_times": weekly_best_times,
	}

func load_save_data(data: Dictionary) -> void:
	completed_levels = {}
	var saved_levels = data.get("completed_levels", {})
	if saved_levels is Dictionary:
		for level_path in saved_levels:
			var value = saved_levels[level_path]
			if not (value is int or value is float):
				continue
			var completion_time := float(value)
			# Old demo builds stored -1.0 for a skipped level. Drop those
			# entries so legacy skip data cannot mark a route complete.
			if completion_time >= 0.0:
				completed_levels[String(level_path)] = completion_time
	completed_collections.assign(data.get("completed_collections", []))
	current_level = data.get("current_level", "")
	current_collection = data.get("current_collection", "")
	total_falls = data.get("total_falls", 0)
	total_falling_holds = data.get("total_falling_holds", 0)
	weekly_best_times = data.get("weekly_best_times", {})
