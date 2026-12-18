extends Node
## Shared state and constants for the WeeklyLeaderboard autoload layers.
##
## Each weekly climb has one persistent leaderboard keyed by its level file,
## so every rotation of the same climb shares scores. Times are milliseconds.

enum PendingOp { NONE, UPLOAD, DOWNLOAD }
enum DownloadScope { AROUND_PLAYER, FULL_LIST }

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
var _steam: Variant = null

# Cache of Steam persona names keyed by 64-bit steam_id.
var _persona_names: Dictionary = {}
# Last emitted leaderboard data, so we can refresh names when persona data loads async.
var _last_entries: Array = []
var _last_player_rank: int = 0
var _last_player_time: float = 0.0
# Player's rank from the last successful upload (global_rank_new) — used to
# identify the player's row even if the entry's steam_id comes back as 0.
var _last_uploaded_rank: int = 0
# Cached local player persona name (_steam.getPersonaName).
var _local_player_name: String = ""

# Combined "Climb One" leaderboard state.
var _merge_mode_active: bool = false
var _merge_pending_handles: Dictionary = {}
var _merge_entries_by_player: Dictionary = {}
var _merge_board_index: int = 0
var _merge_current_board_name: String = ""
var _merge_current_handle: int = 0
var _merge_scope: int = DownloadScope.AROUND_PLAYER

signal leaderboard_ready(entries: Array, player_rank: int, player_time: float)
signal score_uploaded(success: bool, rank: int)
