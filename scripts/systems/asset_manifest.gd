class_name AssetManifest
extends RefCounted
## Reads data/asset_manifest.json: the agreed Phase 1 art list and which files
## are already present. Pure static helpers so the validator, tests and UI can
## check art without an autoload.

const MANIFEST_PATH := "res://data/asset_manifest.json"
const VALID_STATUSES := ["ready", "planned", "optional"]
const VALID_ENVIRONMENTS := ["gym", "granite", "sandstone", "ice", "building", "overlay"]

static func load_entries() -> Array:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return []
	var file := FileAccess.open(MANIFEST_PATH, FileAccess.READ)
	if file == null:
		return []
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if not parsed is Dictionary:
		return []
	var entries = (parsed as Dictionary).get("assets", [])
	return entries if entries is Array else []

static func entries_for_environment(env_key: String) -> Array:
	return load_entries().filter(func(entry: Dictionary) -> bool:
		return String(entry.get("env", "")) == env_key
	)

static func file_exists(path: String) -> bool:
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)

static func count_by_status(status: String) -> int:
	var count := 0
	for entry in load_entries():
		if entry is Dictionary and String(entry.get("status", "")) == status:
			count += 1
	return count
