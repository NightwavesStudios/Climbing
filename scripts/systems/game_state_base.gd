extends Node
## Autoload singleton for managing game state, collections, and progression.
##
## Collections are data, not code: they live in `data/collections.json` and
## their levels are discovered by scanning `data/levels/<level_dir>/`. Adding a
## collection or a level therefore never requires touching this script.

# ── Collection data ──────────────────────────────────────────────────────────
const COLLECTIONS_PATH := "res://data/collections.json"
const LEVELS_ROOT := "res://data/levels/"
const SAVE_PATH := "user://savegame.json"
const SAVE_TEMP_PATH := "user://savegame.json.tmp"

## collection_id -> collection definition (see data/collections.json).
## Populated by `_load_collections()` at startup.
var COLLECTIONS: Dictionary = {}

## Ordered collection ids, exactly as authored in the JSON.
var _collection_order: Array[String] = []


# Current gameplay state
var current_level: String = ""
var current_collection: String = ""

# Progress tracking
var completed_levels: Dictionary = {}  # level_path: completion_time
var completed_collections: Array[String] = []

# Stats tracking
var total_falls: int = 0
var total_falling_holds: int = 0

# Weekly level best times: weekly_level_path -> best_time_seconds
var weekly_best_times: Dictionary = {}


# =============================================================================
# READY
# =============================================================================
# --- Forward declarations for methods defined in the child layer ---
func _load_collections() -> void:
	pass
