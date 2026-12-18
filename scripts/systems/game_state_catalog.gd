extends "res://scripts/systems/game_state_base.gd"

func _ready():
	current_level = ""
	current_collection = ""
	_load_collections()
	load_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# Save game progress when the window is closed from anywhere
		save_game()


# =============================================================================
# COLLECTION LOADING (data-driven)
# =============================================================================

func _load_collections() -> void:
	COLLECTIONS.clear()
	_collection_order.clear()

	var data := _read_json(COLLECTIONS_PATH)
	if data.is_empty():
		push_error("GameState: could not load " + COLLECTIONS_PATH)
		return

	var entries: Array = data.get("collections", [])
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 0)) < int(b.get("order", 0))
	)

	for raw in entries:
		if not raw is Dictionary:
			continue
		var def: Dictionary = (raw as Dictionary).duplicate(true)
		var id: String = String(def.get("id", ""))
		if id.is_empty():
			push_warning("GameState: collection entry without an id — skipped")
			continue

		def["levels"] = _resolve_collection_levels(def)
		if not def.has("unlock_requirement"):
			def["unlock_requirement"] = {"type": "always"}

		COLLECTIONS[id] = def
		_collection_order.append(id)

	print("GameState: loaded %d collections (%d levels total)" % [
		COLLECTIONS.size(), get_total_levels_in_game()
	])


## Resolve a collection's level list. An explicit `levels` array in the JSON
## wins; otherwise scan `data/levels/<level_dir>/` and sort by filename.
func _resolve_collection_levels(def: Dictionary) -> Array:
	if def.has("levels") and def["levels"] is Array:
		var explicit: Array = []
		for path in def["levels"]:
			explicit.append(String(path))
		return explicit

	var level_dir := String(def.get("level_dir", ""))
	if level_dir.is_empty():
		return []

	var dir_path := LEVELS_ROOT + level_dir + "/"
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		# A planned collection with no content yet is not an error.
		return []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and (file_name.ends_with(".json") or file_name.ends_with(".climb")):
			found.append(dir_path + file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	found.sort()
	return found


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var raw := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(raw) != OK:
		push_error("GameState: JSON parse error in %s at line %d: %s" % [
			path, json.get_error_line(), json.get_error_message()
		])
		return {}
	if not json.data is Dictionary:
		return {}
	return json.data


# =============================================================================
# LEVEL MANAGEMENT
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func get_total_levels_in_game() -> int:
	return 0
func save_game() -> void:
	pass
func load_game() -> void:
	pass
