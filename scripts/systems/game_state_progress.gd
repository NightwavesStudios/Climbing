extends "res://scripts/systems/game_state_catalog.gd"

func set_current_level(level_path: String) -> void:
	current_level = level_path
	_update_current_collection_from_level(level_path)
	print("GameState: Level set to " + level_path)

func get_current_level() -> String:
	return current_level

func record_level_completion(level_path: String, completion_time: float) -> void:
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
	return level_path in completed_levels

func get_level_completion_time(level_path: String) -> float:
	return completed_levels.get(level_path, 0.0)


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

func is_collection_unlocked(collection_id: String) -> bool:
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
