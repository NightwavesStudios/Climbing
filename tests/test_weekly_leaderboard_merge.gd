extends Node

const BOARD_SCRIPT: Script = preload("res://scripts/systems/weekly_leaderboard.gd")

var _failures: int = 0

func _ready() -> void:
	test_board_names()
	test_merge_deduplicates_and_keeps_best_time()
	print("Weekly leaderboard merge tests: %d failure(s)" % _failures)
	get_tree().quit(0 if _failures == 0 else 1)

func _check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		_failures += 1
		push_error("FAIL: " + description)

func test_board_names() -> void:
	var board: Node = BOARD_SCRIPT.new()
	_check(board.get_leaderboard_name("res://data/levels/weekly/weekly_01.json") == "WeeklyLevelTimesweekly_01", "climb one canonical board name")
	_check(board.get_leaderboard_name("WeeklyLevelTimes2963") == "WeeklyLevelTimesweekly_01", "legacy ID routes to canonical board")
	board.free()

func test_merge_deduplicates_and_keeps_best_time() -> void:
	var board: Node = BOARD_SCRIPT.new()
	var merged: Dictionary = board._merge_entries_for_test([
		{"steam_id": 10, "score": 5183, "global_rank": 1, "name": "tweaqout"},
		{"steam_id": 20, "score": 9566, "global_rank": 2, "name": "NightwavesG"},
		{"steam_id": 10, "score": 4883, "global_rank": 1, "name": "tweaqout"},
		{"steam_id": 30, "score": 14800, "global_rank": 3, "name": "haegelemj"},
		{"steam_id": 20, "score": 11999, "global_rank": 2, "name": "NightwavesG"},
	])
	_check(merged.size() == 3, "duplicate SteamIDs collapse to one row")
	_check(int(merged[10]["score"]) == 4883, "best time selected for a player")
	_check(int(merged[20]["score"]) == 9566, "best time selected across separate boards")
	var sorted: Array[Dictionary] = board._sorted_merged_entries_for_test(merged)
	_check(sorted.size() == 3 and int(sorted[0]["steam_id"]) == 10, "merged entries sorted by best time")
	_check(int(sorted[1]["steam_id"]) == 20 and int(sorted[1]["score"]) == 9566, "next best unique player time")
	board.free()
