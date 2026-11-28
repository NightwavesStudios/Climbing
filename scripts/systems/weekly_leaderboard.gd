extends Node
## Autoload singleton for managing Steam leaderboards for weekly levels.
## Updated for GodotSteam GDExtension API.
##
## Each weekly climb has one persistent leaderboard keyed by its level file,
## so every rotation of the same climb shares scores. Times are milliseconds.
##
## If the player beats their own time, Steam's KEEP_BEST upload method
## automatically replaces the old score with the new better one.

enum PendingOp { NONE, UPLOAD, DOWNLOAD }

const LEADERBOARD_PREFIX := "WeeklyLevelTimes"
const LEGACY_LEADERBOARD_ALIASES: Dictionary = {
	"WeeklyLevelTimes2952": "WeeklyLevelTimesweekly_01",
	"WeeklyLevelTimes2963": "WeeklyLevelTimesweekly_01",
	"WeeklyLevelTimes2964": "WeeklyLevelTimesweekly_01",
}
const LEADERBOARD_FULL_LIST_SIZE := 100
const CLIMB_ONE_MERGE_BOARDS: Array[String] = [
	"WeeklyLevelTimesweekly_01",
	"WeeklyLevelTimes2952",
	"WeeklyLevelTimes2963",
	"WeeklyLevelTimes2964",
]

enum DownloadScope { AROUND_PLAYER, FULL_LIST }

var _download_scope: int = DownloadScope.AROUND_PLAYER
var _current_level_path: String = ""
var _current_leaderboard_handle: int = 0
var _current_leaderboard_name: String = ""
var _pending_operation: int = PendingOp.NONE
var _pending_score_ms: int = 0
var _steam_available := false

## GodotSteam ships as a GDExtension singleton, not a built-in. Declaring it
## here (shadowing the extension's global name) keeps this script compiling
## (and the game booting) on machines without the extension installed.
@warning_ignore("shadowed_global_identifier")
var Steam: Variant = null

# Cache of Steam persona names keyed by 64-bit steam_id.
var _persona_names: Dictionary = {}
# Last emitted leaderboard data, so we can refresh names when persona data loads async.
var _last_entries: Array = []
var _last_player_rank: int = 0
var _last_player_time: float = 0.0
# Player's rank from the last successful upload (global_rank_new) — used to
# identify the player's row even if the entry's steam_id comes back as 0.
var _last_uploaded_rank: int = 0
# Cached local player persona name (Steam.getPersonaName).
var _local_player_name: String = ""
var _merge_mode_active: bool = false
var _merge_pending_handles: Dictionary = {}
var _merge_entries_by_player: Dictionary = {}
var _merge_board_index: int = 0
var _merge_current_board_name: String = ""
var _merge_current_handle: int = 0
var _merge_scope: int = DownloadScope.AROUND_PLAYER

signal leaderboard_ready(entries: Array, player_rank: int, player_time: float)
signal score_uploaded(success: bool, rank: int)

func _ready() -> void:
	Steam = Engine.get_singleton("Steam") if Engine.has_singleton("Steam") else null
	_steam_available = Steam != null and Steam.isSteamRunning()
	if not _steam_available:
		print("WeeklyLeaderboard: Steam not available — leaderboard disabled")
		return
	process_mode = PROCESS_MODE_ALWAYS
	Steam.leaderboard_find_result.connect(_on_leaderboard_find_result)
	Steam.leaderboard_score_uploaded.connect(_on_leaderboard_score_uploaded)
	Steam.leaderboard_scores_downloaded.connect(_on_leaderboard_scores_downloaded)
	Steam.persona_state_change.connect(_on_persona_state_change)
	print("WeeklyLeaderboard: Ready")

func _process(_delta: float) -> void:
	if _steam_available:
		Steam.run_callbacks()

@warning_ignore("integer_division")
func get_current_week_number() -> int:
	var unix_now := int(Time.get_unix_time_from_system())
	return unix_now / (7 * 86400)

func get_leaderboard_name(level_path: String = "") -> String:
	# Keep compatibility for tools/older callers that pass a legacy board name.
	if LEGACY_LEADERBOARD_ALIASES.has(level_path):
		return LEGACY_LEADERBOARD_ALIASES[level_path]
	var path: String = level_path
	if path.is_empty():
		path = WeeklyRotation.get_current_weekly_level_path()
	var climb_id: String = path.get_file().get_basename().to_lower()
	# Weekly files identify a climb, not the week it appears in rotation.
	var canonical_name: String = LEADERBOARD_PREFIX + climb_id
	if LEGACY_LEADERBOARD_ALIASES.has(canonical_name):
		return LEGACY_LEADERBOARD_ALIASES[canonical_name]
	return canonical_name

func _find_or_create(callback_op: int, level_path: String = "") -> void:
	_current_level_path = level_path if not level_path.is_empty() else WeeklyRotation.get_current_weekly_level_path()
	_current_leaderboard_name = get_leaderboard_name(_current_level_path)
	_merge_mode_active = false
	_pending_operation = callback_op
	_merge_mode_active = false
	Steam.findOrCreateLeaderboard(
		_current_leaderboard_name,
		Steam.LEADERBOARD_SORT_METHOD_ASCENDING,
		Steam.LEADERBOARD_DISPLAY_TYPE_TIME_MILLISECONDS
	)

func upload_score(time_seconds: float, level_path: String = "") -> void:
	if not _steam_available or time_seconds <= 0.0:
		return
	_pending_score_ms = int(time_seconds * 1000.0)
	_last_uploaded_rank = 0
	_download_scope = DownloadScope.AROUND_PLAYER
	_find_or_create(PendingOp.UPLOAD, level_path)

func _should_merge_climb_one(level_path: String) -> bool:
	return get_leaderboard_name(level_path) == "WeeklyLevelTimesweekly_01"

func download_entries_around_player(level_path: String = "") -> void:
	if not _steam_available:
		return
	_download_scope = DownloadScope.AROUND_PLAYER
	_current_level_path = level_path if not level_path.is_empty() else WeeklyRotation.get_current_weekly_level_path()
	if _should_merge_climb_one(_current_level_path):
		_download_merged_climb_one(DownloadScope.AROUND_PLAYER)
		return
	_find_or_create(PendingOp.DOWNLOAD, _current_level_path)

func download_full_leaderboard(level_path: String = "") -> void:
	if not _steam_available:
		return
	_download_scope = DownloadScope.FULL_LIST
	_current_level_path = level_path if not level_path.is_empty() else WeeklyRotation.get_current_weekly_level_path()
	if _should_merge_climb_one(_current_level_path):
		_download_merged_climb_one(DownloadScope.FULL_LIST)
		return
	_find_or_create(PendingOp.DOWNLOAD, _current_level_path)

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
	Steam.findLeaderboard(_merge_current_board_name)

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
	var local_steam_id: int = Steam.getSteamID()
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


func _on_leaderboard_find_result(leaderboard_handle: int, _found: int) -> void:
	if _merge_mode_active:
		if _merge_current_handle != 0:
			return
		if leaderboard_handle == 0:
			_merge_board_index += 1
			_find_next_merge_board()
			return
		var request_type: int = Steam.LEADERBOARD_DATA_REQUEST_GLOBAL
		var range_start: int = 1
		var range_end: int = LEADERBOARD_FULL_LIST_SIZE
		if _merge_scope == DownloadScope.AROUND_PLAYER:
			request_type = Steam.LEADERBOARD_DATA_REQUEST_GLOBAL_AROUND_USER
			range_start = -2
			range_end = 2
		_merge_current_handle = leaderboard_handle
		Steam.downloadLeaderboardEntries(range_start, range_end, request_type, leaderboard_handle)
		return
	if leaderboard_handle == 0:
		_pending_operation = PendingOp.NONE
		push_warning("WeeklyLeaderboard: Steam did not return a leaderboard handle for %s" % _current_leaderboard_name)
		return
	_current_leaderboard_handle = leaderboard_handle
	match _pending_operation:
		PendingOp.UPLOAD:
			Steam.uploadLeaderboardScore(
				_pending_score_ms,
				true,
				PackedInt32Array(),
				_current_leaderboard_handle
			)
		PendingOp.DOWNLOAD:
			if _download_scope == DownloadScope.FULL_LIST:
				Steam.downloadLeaderboardEntries(
				1,
				LEADERBOARD_FULL_LIST_SIZE,
				Steam.LEADERBOARD_DATA_REQUEST_GLOBAL,
				_current_leaderboard_handle
			)
			else:
				Steam.downloadLeaderboardEntries(
				-2,
				2,
				Steam.LEADERBOARD_DATA_REQUEST_GLOBAL_AROUND_USER,
				_current_leaderboard_handle
			)
	_pending_operation = PendingOp.NONE

func _on_leaderboard_score_uploaded(success: int, this_handle: int, this_score: Dictionary) -> void:
	if _merge_mode_active:
		return
	if this_handle != _current_leaderboard_handle:
		return
	_pending_score_ms = 0
	var rank: int = 0
	if success != 0:
		rank = this_score.get("global_rank_new", 0)
		_last_uploaded_rank = rank
	score_uploaded.emit(success == 1, rank)
	# Always fetch leaderboard entries — even if upload failed, we still show
	# whatever data is available (or "No leaderboard data yet").
	download_entries_around_player(_current_level_path)

func _on_leaderboard_scores_downloaded(_message: String, leaderboard_handle: int, leaderboard_entries: Array) -> void:
	if _merge_mode_active:
		if leaderboard_handle != _merge_current_handle:
			return
		_merge_downloaded_entries(leaderboard_entries)
		_merge_board_index += 1
		_find_next_merge_board()
		return
	# Ignore stale async callbacks when an overlay has already switched climbs.
	if leaderboard_handle != _current_leaderboard_handle:
		return
	var parsed_entries: Array[Dictionary] = []
	var player_rank: int = 0
	var player_time: float = 0.0
	var local_steam_id: int = Steam.getSteamID()
	var local_name: String = _get_local_player_name()
	for entry in leaderboard_entries:
		var entry_dict: Dictionary = entry as Dictionary
		var entry_steam_id: int = entry_dict.get("steam_id", 0)
		var entry_rank: int = entry_dict.get("global_rank", 0)
		# Identify the local player's row three ways:
		# 1. steam_id matches the local user, or
		# 2. rank matches the rank reported by the last upload callback, or
		# 3. steam_id missing AND this is the only entry (fresh weekly board).
		var is_local_player: bool = false
		if entry_steam_id > 0 and entry_steam_id == local_steam_id:
			is_local_player = true
		elif _last_uploaded_rank > 0 and entry_rank == _last_uploaded_rank:
			is_local_player = true
		elif entry_steam_id <= 0 and leaderboard_entries.size() == 1:
			is_local_player = true
		if is_local_player:
			player_rank = entry_rank
			player_time = entry_dict.get("score", 0) / 1000.0
		# Name: Steam persona lookup by steam_id; fall back to the local
		# player's own name when the lookup fails but we know it's them.
		var entry_name: String = ""
		if entry_steam_id > 0:
			entry_name = _get_persona_name(entry_steam_id)
		if entry_name == "" and is_local_player:
			entry_name = local_name
		parsed_entries.append({
			"steam_id": entry_steam_id,
			"global_rank": entry_rank,
			"score": entry_dict.get("score", 0),
			"name": entry_name
		})
	# Defer the emit to the next frame so the overlay (which started the async chain
	# in the current frame) has time to connect to the signal before receiving data.
	call_deferred(&"_deferred_emit_leaderboard_ready", parsed_entries, player_rank, player_time)


func _deferred_emit_leaderboard_ready(entries: Array, player_rank: int, player_time: float) -> void:
	# Remember the last emitted data so we can refresh names when Steam
	# finishes loading persona info asynchronously (persona_state_change).
	_last_entries = entries
	_last_player_rank = player_rank
	_last_player_time = player_time
	leaderboard_ready.emit(entries, player_rank, player_time)


func _get_persona_name(steam_id: int) -> String:
	"""Fetch a user's Steam persona name, kicking off async loading if needed."""
	if steam_id <= 0:
		return ""
	if _persona_names.has(steam_id):
		return _persona_names[steam_id]
	# The local player's own name is always available synchronously via getPersonaName().
	# getFriendPersonaName() can return "" for self while persona data loads async.
	if steam_id == Steam.getSteamID():
		var self_name: String = get_local_player_name()
		if self_name != "":
			_persona_names[steam_id] = self_name
		return self_name
	# Kick off async persona name loading (returns true if data is still loading).
	Steam.requestUserInformation(steam_id, true)
	var persona_name: String = Steam.getFriendPersonaName(steam_id)
	if persona_name != "":
		_persona_names[steam_id] = persona_name
	return persona_name


func _get_local_player_name() -> String:
	"""The local player's own Steam persona name (cached)."""
	if _local_player_name == "":
		_local_player_name = Steam.getPersonaName()
	return _local_player_name


func get_local_player_name() -> String:
	"""Public accessor for the local player's cached Steam persona name."""
	return _get_local_player_name()


func _on_persona_state_change(steam_id: int, _flags: int) -> void:
	"""Persona data finished loading — update any leaderboard rows showing this user."""
	if not _steam_available:
		return
	var persona_name: String = Steam.getFriendPersonaName(steam_id)
	if persona_name == "":
		return
	_persona_names[steam_id] = persona_name
	var updated: bool = false
	for entry in _last_entries:
		if entry.get("steam_id", 0) == steam_id and entry.get("name", "") != persona_name:
			entry["name"] = persona_name
			updated = true
	if updated:
		leaderboard_ready.emit(_last_entries, _last_player_rank, _last_player_time)

func format_time(seconds: float) -> String:
	var mins := int(seconds / 60.0)
	var secs := int(seconds) % 60
	var millis := int((seconds - int(seconds)) * 100.0)
	return "%02d:%02d.%02d" % [mins, secs, millis]
