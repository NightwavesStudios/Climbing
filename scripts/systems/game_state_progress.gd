extends "res://scripts/systems/game_state_catalog.gd"

func set_current_level(level_path: String) -> void:
	current_level = level_path
	_update_current_collection_from_level(level_path)
	print("GameState: Level set to " + level_path)

func get_current_level() -> String:
	return current_level

func get_last_completed_level() -> String:
	return last_completed_level

func record_level_completion(level_path: String, completion_time: float) -> void:
	last_completed_level = level_path
	_update_current_collection_from_level(level_path)

	var is_first_completion := level_path not in completed_levels

	if is_first_completion:
		completed_levels[level_path] = completion_time
		print("GameState: Completed " + level_path + " in " + str(completion_time) + "s")

		# ── Achievement: first-ever climb ──────────────────────────────────
		if completed_levels.size() == 1:
			if get_node_or_null("/root/Achievements") and Achievements.has_method("check_first_climb"):
				Achievements.check_first_climb()

		# ── Achievement: weekly level (WEEKLY_LEVEL) ──────────────────────
		if level_path.begins_with("res://data/levels/weekly/"):
			if get_node_or_null("/root/Achievements") and Achievements.has_method("check_weekly_level"):
				Achievements.check_weekly_level()

		_check_collection_completion(level_path)
		save_game()
	else:
		if completion_time < completed_levels[level_path]:
			completed_levels[level_path] = completion_time
			print("GameState: New best time for " + level_path + ": " + str(completion_time) + "s")
			save_game()

func is_level_completed(level_path: String) -> bool:
	return level_path in completed_levels or is_level_skipped(level_path)

func record_level_skip(level_path: String) -> void:
	if level_path not in completed_levels:
		completed_levels[level_path] = -1.0 # Use -1.0 to indicate skipped
		_check_collection_completion(level_path)
		save_game()

func is_level_skipped(level_path: String) -> bool:
	return completed_levels.get(level_path, 0.0) == -1.0

func get_level_completion_time(level_path: String) -> float:
	return completed_levels.get(level_path, 0.0)


# =============================================================================
# CLIMB METADATA (Name & Grade)
# =============================================================================

func set_climb_metadata(level_path: String, climb_name: String, grade: String) -> void:
	"""Set the name and difficulty grade for a climb"""
	climb_metadata[level_path] = {
		"name": climb_name,
		"grade": grade
	}
	print("GameState: Set metadata for " + level_path + " - " + climb_name + " (" + grade + ")")


func get_climb_name(level_path: String) -> String:
	"""Get the name of a climb (returns empty string if not set)"""
	if level_path in climb_metadata:
		return climb_metadata[level_path].get("name", "")
	return ""

func get_climb_grade(level_path: String) -> String:
	"""Get the difficulty grade of a climb (returns empty string if not set)"""
	if level_path in climb_metadata:
		return climb_metadata[level_path].get("grade", "")
	return ""

func get_climb_metadata(level_path: String) -> Dictionary:
	"""Get full metadata for a climb"""
	return climb_metadata.get(level_path, {"name": "", "grade": ""})


# =============================================================================
# COLLECTION MANAGEMENT
# =============================================================================

func set_current_collection(collection_id: String) -> void:
	current_collection = collection_id
	print("GameState: Collection set to " + collection_id)

func get_current_collection() -> String:
	return current_collection

func get_collection_data(collection_id: String) -> Dictionary:
	return COLLECTIONS.get(collection_id, {})

## Every collection that exists in data/collections.json, in authored order.
func get_all_collection_ids() -> Array:
	var result: Array = []
	for id in _collection_order:
		if id in COLLECTIONS:
			result.append(id)
	return result

func get_effective_collection_ids() -> Array:
	## Alias of `get_all_collection_ids()` — the collections currently playable.
	return get_all_collection_ids()

## Environment key (e.g. "granite") declared by a collection.
func get_collection_environment(collection_id: String) -> String:
	return String(get_collection_data(collection_id).get("environment", ""))

## Declared difficulty window, e.g. { "v": ["VB", "V4"], "yds": ["5.5", "5.10"] }.
func get_collection_grade_range(collection_id: String) -> Dictionary:
	return get_collection_data(collection_id).get("grade_range", {})

func is_collection_unlocked(collection_id: String) -> bool:
	if debug_unlock_all:
		return true

	if collection_id not in COLLECTIONS:
		return false

	var req = COLLECTIONS[collection_id].unlock_requirement

	match req.type:
		"always":
			return true

		"collection_complete":
			return is_collection_completed(req.collection)

		"total_levels":
			return get_total_completed_levels() >= req.count

		"collections_complete":
			return completed_collections.size() >= req.count

		"specific_levels":
			for level in req.levels:
				if not is_level_completed(level):
					return false
			return true

	return false

func is_collection_completed(collection_id: String) -> bool:
	return collection_id in completed_collections

func get_collection_progress(collection_id: String) -> Dictionary:
	var data = get_collection_data(collection_id)
	if data.is_empty():
		return {"completed": 0, "total": 0, "percentage": 0.0}

	var levels = data.levels
	var completed_count = 0

	for level in levels:
		if is_level_completed(level):
			completed_count += 1

	var total := float(levels.size())
	return {
		"completed": completed_count,
		"total": levels.size(),
		"percentage": (float(completed_count) / total) * 100.0 if total > 0.0 else 0.0
	}

func _check_collection_completion(level_path: String) -> void:
	for collection_id in COLLECTIONS:
		var levels = COLLECTIONS[collection_id].levels
		if level_path not in levels:
			continue

		var all_complete = true
		for level in levels:
			if not is_level_completed(level):
				all_complete = false
				break

		if all_complete and collection_id not in completed_collections:
			completed_collections.append(collection_id)
			print("COLLECTION COMPLETE: " + COLLECTIONS[collection_id].name)

func _update_current_collection_from_level(level_path: String) -> void:
	"""Find and set which collection this level belongs to"""
	# Check regular collections first
	for collection_id in COLLECTIONS:
		if level_path in COLLECTIONS[collection_id].levels:
			current_collection = collection_id
			print("GameState: Current collection set to " + collection_id)
			return

	# Check if this is a weekly level
	if level_path.begins_with("res://data/levels/weekly/"):
		current_collection = "weekly"
		print("GameState: Current collection set to weekly")


# =============================================================================
# LEVEL LOCKING (Within Collections)
# =============================================================================

func is_level_unlocked(collection_id: String, level_index: int) -> bool:
	if debug_unlock_all:
		return true

	var data = get_collection_data(collection_id)
	if data.is_empty():
		return false

	# Collection must be unlocked before any of its levels are accessible
	if not is_collection_unlocked(collection_id):
		return false

	# First two levels are always available once the collection is unlocked
	if level_index <= 1:
		return true

	# A level unlocks if either of the two levels before it has been completed.
	# e.g. level 4 (index 4) unlocks when index 2 or 3 is completed.
	# This means completing any level always unlocks up to 2 levels ahead,
	# and players can skip a level they're stuck on without being fully blocked.
	var levels = data.levels
	if level_index >= levels.size():
		return false

	for i in range(level_index - 2, level_index):
		if i >= 0 and is_level_completed(levels[i]):
			return true

	return false

# --- Forward declarations for methods defined in the child layer ---
func get_total_completed_levels() -> int:
	return 0
func save_game() -> void:
	pass
