extends "res://scripts/systems/weekly_leaderboard_base.gd"
## Combined "Climb One" leaderboard: downloads several historical boards and
## merges each player's best time into one ranked list.

func _should_merge_climb_one(level_path: String) -> bool:
	return get_leaderboard_name(level_path) == "WeeklyLevelTimesweekly_01"


func _download_merged_climb_one(scope: int) -> void:
	_merge_mode_active = true
	_merge_pending_handles.clear()
	_merge_entries_by_player.clear()
	_merge_scope = scope
	_merge_board_index = 0
	_merge_current_board_name = ""
	_pending_operation = PendingOp.NONE
	_find_next_merge_board()


func _find_next_merge_board() -> void:
	if not _merge_mode_active:
		return
	if _merge_board_index >= CLIMB_ONE_MERGE_BOARDS.size():
		_emit_merged_leaderboard()
		return
	_merge_current_board_name = CLIMB_ONE_MERGE_BOARDS[_merge_board_index]
	_merge_current_handle = 0
	_steam.findLeaderboard(_merge_current_board_name)


func _merge_downloaded_entries(entries: Array) -> void:
	for raw_entry: Variant in entries:
		if not raw_entry is Dictionary:
			continue
		var entry: Dictionary = raw_entry
		var steam_id: int = int(entry.get("steam_id", 0))
		if steam_id <= 0:
			continue
		var score: int = int(entry.get("score", 0))
		if score <= 0:
			continue
		var player_name: String = String(entry.get("name", ""))
		if player_name.is_empty() and _steam_available:
			player_name = _get_persona_name(steam_id)
		var candidate: Dictionary = {
			"steam_id": steam_id,
			"score": score,
			"global_rank": int(entry.get("global_rank", 0)),
			"name": player_name,
		}
		if not _merge_entries_by_player.has(steam_id) or score < int(_merge_entries_by_player[steam_id].get("score", 0)):
			_merge_entries_by_player[steam_id] = candidate


func _sorted_merge_entries(entries_by_player: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for steam_id: Variant in entries_by_player.keys():
		result.append(entries_by_player[steam_id])
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("score", 0)) == int(b.get("score", 0)):
			return int(a.get("steam_id", 0)) < int(b.get("steam_id", 0))
		return int(a.get("score", 0)) < int(b.get("score", 0))
	)
	for index: int in range(result.size()):
		result[index]["global_rank"] = index + 1
	return result


func _emit_merged_leaderboard() -> void:
	var entries: Array[Dictionary] = _sorted_merge_entries(_merge_entries_by_player)
	var local_steam_id: int = _steam.getSteamID()
	var player_rank: int = 0
	var player_time: float = 0.0
	for entry: Dictionary in entries:
		if int(entry.get("steam_id", 0)) == local_steam_id:
			player_rank = int(entry.get("global_rank", 0))
			player_time = float(entry.get("score", 0)) / 1000.0
			break
	_merge_mode_active = false
	call_deferred(&"_deferred_emit_leaderboard_ready", entries, player_rank, player_time)


func _merge_entries_for_test(raw_entries: Array) -> Dictionary:
	var previous: Dictionary = _merge_entries_by_player
	_merge_entries_by_player = {}
	_merge_downloaded_entries(raw_entries)
	var merged: Dictionary = _merge_entries_by_player.duplicate(true)
	_merge_entries_by_player = previous
	return merged


func _sorted_merged_entries_for_test(entries: Dictionary) -> Array[Dictionary]:
	return _sorted_merge_entries(entries)


# --- Forward declarations for methods defined in the child layer ---
func get_leaderboard_name(level_path: String = "") -> String:
	return ""
func _get_persona_name(steam_id: int) -> String:
	return ""
