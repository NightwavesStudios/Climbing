extends SceneTree
## Content validator — the guard rail for the collection catalogue.
##
## Run headless:
##   godot --headless --script res://tools/validate_content.gd
##
## Checks every collection in data/collections.json against the level files on
## disk: missing folders, unparseable JSON, unknown hold/environment/modifier
## values, missing grades, and grades outside the collection's declared range.
## Exits non-zero only for real defects; an unfinished collection is a WARN.

const COLLECTIONS_PATH := "res://data/collections.json"
const LEVELS_ROOT := "res://data/levels/"
const WEEKLY_LEVELS_DIR := "res://data/levels/weekly/"
const WEEKLY_ROUTE_TARGET := 2

## Environment strings are the lowercase display names from EnvironmentConfig.
## Only the five playable environments are valid. Menu Sunset is menu-only.
const KNOWN_ENVIRONMENTS := ["gym", "granite", "sandstone", "ice", "building"]

const KNOWN_HOLD_TYPES := [
	"JUG", "START", "TOP", "CRIMP", "SLOPER", "POCKET", "FOOT",
	"WINDOW", "LEDGE", "UNDERCLING",
]

const KNOWN_MODIFIERS := ["falling", "undercling", "soft_hold", "moving"]

const KNOWN_DISCIPLINES := ["bouldering", "roped"]

# Top-level fields left over from cut systems. Routes must not carry them.
const CUT_ROUTE_FIELDS := ["speed_time_limit"]

const WeatherSchema = preload("res://scripts/environment/weather_schema.gd")
# Wind (7) stays in code but is opened to routes in Phase 2, so the validator
# allows 0..6 for now.
const WEATHER_NAMES := WeatherSchema.COVERAGE_NAMES
const MAX_WEATHER_INDEX := WeatherSchema.MAX_ACTIVE_INDEX

var _errors: int = 0
var _warnings: int = 0
var _levels_seen: int = 0

# Per-collection mechanic coverage, reset for each collection.
var _declared_mechanics: Dictionary = {}
var _used_modifiers: Dictionary = {}
var _used_weather: Dictionary = {}
var _used_top_edge: bool = false

func _initialize() -> void:
	print("═══ CONTENT VALIDATION ═══")
	var collections := _load_collections()
	if collections.is_empty():
		printerr("FATAL: could not read " + COLLECTIONS_PATH)
		quit(1)
		return

	var total_target := 0
	var total_found := 0
	for def in collections:
		var found := _validate_collection(def)
		total_target += int(def.get("target_levels", 0))
		total_found += found

	_validate_asset_manifest()
	var weekly_found := _validate_weekly_routes()

	print("───────────────")
	print("Levels on disk: %d / %d planned" % [total_found, total_target])
	print("Weekly routes : %d / %d" % [weekly_found, WEEKLY_ROUTE_TARGET])
	print("Levels parsed : %d" % _levels_seen)
	print("Warnings: %d   Errors: %d" % [_warnings, _errors])
	print("RESULT: %s" % ("PASS" if _errors == 0 else "FAIL"))
	quit(0 if _errors == 0 else 1)

## The agreed Phase 1 art list. Every entry marked ready must exist; every
## entry has a known status and environment so the list stays honest.
func _validate_asset_manifest() -> void:
	var path := "res://data/asset_manifest.json"
	if not FileAccess.file_exists(path):
		_error("asset manifest missing: " + path)
		return
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_error("asset manifest cannot be opened")
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK or not json.data is Dictionary:
		_error("asset manifest is not valid JSON")
		file.close()
		return
	file.close()
	var entries: Array = (json.data as Dictionary).get("assets", [])
	var seen_ids: Dictionary = {}
	var ready := 0
	var planned := 0
	for entry in entries:
		if not entry is Dictionary:
			_error("asset manifest: entry is not an object")
			continue
		var id := String(entry.get("id", ""))
		var env := String(entry.get("env", ""))
		var asset_path := String(entry.get("path", ""))
		var status := String(entry.get("status", ""))
		if id.is_empty() or seen_ids.has(id):
			_error("asset manifest: missing or duplicate id '%s'" % id)
		seen_ids[id] = true
		if not KNOWN_ENVIRONMENTS.has(env) and env != "overlay":
			_error("asset manifest: unknown environment '%s' on '%s'" % [env, id])
		if not asset_path.begins_with("res://assets/"):
			_error("asset manifest: bad path '%s' on '%s'" % [asset_path, id])
		if not ["ready", "planned", "optional"].has(status):
			_error("asset manifest: bad status '%s' on '%s'" % [status, id])
			continue
		var present := ResourceLoader.exists(asset_path) or FileAccess.file_exists(asset_path)
		if status == "ready":
			ready += 1
			if not present:
				_error("asset manifest: ready asset missing: " + asset_path)
			else:
				_validate_asset_image(asset_path, id)
		else:
			if status == "planned":
				planned += 1
			if present:
				_warn("asset manifest: '%s' exists — mark it ready" % asset_path)
				_validate_asset_image(asset_path, id)
	print("\n── Art manifest — %d ready, %d planned" % [ready, planned])

## Import check for art that is present: transparent RGBA PNG at the agreed
## size (holds and state overlays 3000 x 3000, Free Solo banner 1600 x 400,
## Free Solo icon 512 x 512).
func _validate_asset_image(asset_path: String, id: String) -> void:
	var image := Image.load_from_file(ProjectSettings.globalize_path(asset_path))
	if image == null:
		_error("asset manifest: cannot read image '%s' (%s)" % [id, asset_path])
		return
	var expected := _expected_asset_size(asset_path)
	if expected != Vector2i.ZERO and Vector2i(image.get_width(), image.get_height()) != expected:
		_error("asset manifest: '%s' is %dx%d, expected %dx%d" % [
			id, image.get_width(), image.get_height(), expected.x, expected.y
		])
	if image.detect_alpha() == Image.ALPHA_NONE:
		_error("asset manifest: '%s' has no alpha channel" % id)

func _expected_asset_size(asset_path: String) -> Vector2i:
	if asset_path.contains("/free_solo/banner"):
		return Vector2i(1600, 400)
	if asset_path.contains("/free_solo/icon"):
		return Vector2i(512, 512)
	if asset_path.contains("/holds/"):
		return Vector2i(3000, 3000)
	return Vector2i.ZERO

func _validate_weekly_routes() -> int:
	print("\n── Weekly routes — target %d" % WEEKLY_ROUTE_TARGET)
	var files := _list_level_files(WEEKLY_LEVELS_DIR)
	if files.is_empty():
		_error("weekly: no route files found in " + WEEKLY_LEVELS_DIR)
		return 0
	if files.size() != WEEKLY_ROUTE_TARGET:
		_error("weekly: expected %d routes, found %d" % [WEEKLY_ROUTE_TARGET, files.size()])
	_used_modifiers.clear()
	_used_weather.clear()
	_used_top_edge = false
	_declared_mechanics.clear()  # weekly routes are not tied to one collection
	for path in files:
		_validate_level(path, "", {})
	return files.size()

func _list_level_files(dir_path: String) -> Array[String]:
	var files: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return files
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if not dir.current_is_dir() and entry.ends_with(".json"):
			files.append(dir_path + entry)
		entry = dir.get_next()
	dir.list_dir_end()
	files.sort()
	return files

func _load_collections() -> Array:
	if not FileAccess.file_exists(COLLECTIONS_PATH):
		return []
	var file := FileAccess.open(COLLECTIONS_PATH, FileAccess.READ)
	if file == null:
		return []
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		printerr("JSON parse error: " + json.get_error_message())
		file.close()
		return []
	file.close()
	if not json.data is Dictionary:
		return []
	var entries: Array = json.data.get("collections", [])
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("order", 0)) < int(b.get("order", 0))
	)
	return entries

func _validate_collection(def: Dictionary) -> int:
	var id := String(def.get("id", "?"))
	var name := String(def.get("name", id))
	var level_dir := String(def.get("level_dir", ""))
	var target := int(def.get("target_levels", 0))
	var expected_env := String(def.get("environment", ""))
	var dir_path := LEVELS_ROOT + level_dir + "/"

	print("\n── %s (%s) — target %d" % [name, id, target])

	if not KNOWN_ENVIRONMENTS.has(expected_env):
		_error("%s: unknown environment '%s'" % [id, expected_env])

	if DirAccess.open(dir_path) == null:
		_warn("%s: no levels folder yet (%s)" % [id, dir_path])
		return 0
	var files := _list_level_files(dir_path)

	if files.size() < target:
		_warn("%s: %d/%d levels authored" % [id, files.size(), target])
	elif files.size() > target:
		_warn("%s: %d levels on disk exceeds target %d" % [id, files.size(), target])

	_used_modifiers.clear()
	_used_weather.clear()
	_used_top_edge = false
	_declared_mechanics.clear()
	for mechanic in def.get("mechanics", []):
		_declared_mechanics[String(mechanic)] = true

	var grade_range: Dictionary = def.get("grade_range", {})
	for path in files:
		_validate_level(path, expected_env, grade_range)

	_check_mechanic_coverage(id, def.get("mechanics", []))
	return files.size()

## Every mechanic a collection advertises must actually appear in one of its
## routes. Weather is single-valued per level, so only hold/top-edge mechanics
## are coverage-checked here.
func _check_mechanic_coverage(id: String, mechanics: Array) -> void:
	for mechanic in mechanics:
		var name := String(mechanic)
		if name == "top_edge":
			if not _used_top_edge:
				_warn("%s: declares 'top_edge' but no route tops out on an edge" % id)
		elif KNOWN_MODIFIERS.has(name):
			if not _used_modifiers.has(name):
				_warn("%s: declares '%s' but no route uses that modifier" % [id, name])

func _validate_level(path: String, expected_env: String, grade_range: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_error("%s: cannot open" % path)
		return
	var raw := file.get_as_text()
	file.close()

	var json := JSON.new()
	if json.parse(raw) != OK:
		_error("%s: invalid JSON (line %d): %s" % [
			path, json.get_error_line(), json.get_error_message()
		])
		return
	if not json.data is Dictionary:
		_error("%s: root is not an object" % path)
		return

	var data: Dictionary = json.data
	_levels_seen += 1
	var label := path.get_file()

	for cut_field in CUT_ROUTE_FIELDS:
		if data.has(cut_field):
			_error("%s: cut route field '%s' is not allowed" % [label, cut_field])

	if String(data.get("name", "")).strip_edges().is_empty():
		_error("%s: missing 'name'" % label)

	var env := String(data.get("environment", ""))
	if not KNOWN_ENVIRONMENTS.has(env):
		_error("%s: unknown environment '%s'" % [label, env])
	elif not expected_env.is_empty() and env != expected_env:
		_warn("%s: environment '%s' differs from collection '%s'" % [label, env, expected_env])

	var discipline := String(data.get("discipline", "bouldering"))
	if not KNOWN_DISCIPLINES.has(discipline):
		_warn("%s: unknown discipline '%s'" % [label, discipline])

	var weather := int(data.get("weather", 0))
	if weather != 0 and not expected_env.is_empty():
		var weather_name := String(WEATHER_NAMES.get(weather, ""))
		if not weather_name.is_empty() and not _declared_mechanics.has(weather_name):
			_warn("%s: weather '%s' is not declared by the collection" % [label, weather_name])
	if weather < 0 or weather > MAX_WEATHER_INDEX:
		_error("%s: weather index %d out of range 0..%d" % [label, weather, MAX_WEATHER_INDEX])
	else:
		_used_weather[WEATHER_NAMES[weather]] = true

	_validate_grade(label, String(data.get("grade", "")), grade_range)

	var holds: Array = data.get("holds", [])
	if holds.is_empty():
		_error("%s: has no holds" % label)
	var has_start := false
	var has_top := false
	for hold in holds:
		if not hold is Dictionary:
			_error("%s: hold entry is not an object" % label)
			continue
		var hold_type := String(hold.get("type", ""))
		if not KNOWN_HOLD_TYPES.has(hold_type):
			_error("%s: unknown hold type '%s'" % [label, hold_type])
		# A route may mark its start with `custom_spawn` on any hold instead of
		# using a START hold — both are valid spawn declarations.
		if hold_type == "START" or bool(hold.get("custom_spawn", false)):
			has_start = true
		if hold_type == "TOP":
			has_top = true
		for modifier in hold.get("modifiers", []):
			# Modifiers are objects ({"type": ...}) in level JSON — the loader
			# rejects non-dictionaries. Accept a bare string too so hand-edited
			# files still get validated instead of crashing the tool.
			var modifier_name := ""
			if modifier is Dictionary:
				modifier_name = String(modifier.get("type", ""))
			elif modifier is String:
				modifier_name = modifier
			else:
				_error("%s: modifier entry is neither an object nor a string" % label)
				continue
			if modifier_name.is_empty():
				_error("%s: modifier entry has no 'type'" % label)
				continue
			if not KNOWN_MODIFIERS.has(modifier_name):
				_error("%s: unknown modifier '%s'" % [label, modifier_name])
			else:
				_used_modifiers[modifier_name] = true

	# A route may legitimately top out on the rock's edge instead of a hold,
	# so a missing TOP is only a problem when no edge is configured.
	var wall: Dictionary = data.get("wall_polygon", {})
	var top_edges: Array = wall.get("top_edge_indices", []) if wall is Dictionary else []
	if not top_edges.is_empty():
		_used_top_edge = true

	if not has_start:
		_warn("%s: no START hold and no custom_spawn" % label)
	if not has_top and top_edges.is_empty():
		_warn("%s: no TOP hold and no top_edge_indices" % label)

	_validate_hold_geometry(label, holds, wall)

## Holds that sit off the wall are unplayable even though the JSON is valid: the
## climber can never reach them and the route becomes unsolvable.
func _validate_hold_geometry(label: String, holds: Array, wall: Dictionary) -> void:
	var points: Array = wall.get("points", []) if wall is Dictionary else []
	if points.size() < 3:
		return

	var min_x := INF
	var max_x := -INF
	var top_y := INF
	var ground_y := -INF
	for point in points:
		if not point is Dictionary:
			continue
		var px := float(point.get("x", 0.0))
		var py := float(point.get("y", 0.0))
		min_x = minf(min_x, px)
		max_x = maxf(max_x, px)
		top_y = minf(top_y, py)
		ground_y = maxf(ground_y, py)

	# Allow a small margin so a hold may sit right on the edge of the rock.
	min_x += 12.0
	max_x -= 12.0
	top_y += 12.0
	ground_y -= 12.0

	var off_wall := 0
	for hold in holds:
		if not hold is Dictionary:
			continue
		var hx := float(hold.get("x", 0.0))
		var hy := float(hold.get("y", 0.0))
		if hx < min_x or hx > max_x or hy < top_y or hy > ground_y:
			off_wall += 1
	if off_wall > 0:
		_warn("%s: %d hold(s) outside the wall polygon" % [label, off_wall])

func _validate_grade(label: String, grade: String, range: Dictionary) -> void:
	if grade.strip_edges().is_empty():
		_warn("%s: missing grade" % label)
		return

	var v_range: Array = range.get("v", [])
	if v_range.size() == 2 and grade.begins_with("V"):
		var value := _v_grade_value(grade)
		var low := _v_grade_value(String(v_range[0]))
		var high := _v_grade_value(String(v_range[1]))
		if value < low or value > high:
			_warn("%s: grade %s outside %s–%s" % [label, grade, v_range[0], v_range[1]])
		return

	var yds_range: Array = range.get("yds", [])
	if yds_range.size() == 2 and grade.begins_with("5."):
		var value := _yds_value(grade)
		var low := _yds_value(String(yds_range[0]))
		var high := _yds_value(String(yds_range[1]))
		if value < low or value > high:
			_warn("%s: grade %s outside %s–%s" % [label, grade, yds_range[0], yds_range[1]])

## "VB" → 0, "V0" → 1, "V10" → 11 — a monotonic integer for range comparison.
func _v_grade_value(grade: String) -> int:
	var body := grade.substr(1)
	if body.to_upper() == "B":
		return 0
	if body.is_valid_int():
		return int(body) + 1
	return -999

## "5.10" → 100, "5.10a" → 100, "5.9" → 90 — ignores letter suffixes.
func _yds_value(grade: String) -> int:
	var body := grade.trim_prefix("5.")
	var digits := ""
	for i in range(body.length()):
		var c := body[i]
		if c >= "0" and c <= "9":
			digits += c
		else:
			break
	if digits.is_empty():
		return -999
	return int(digits) * 10 + (0 if digits.length() > 1 else 0)

func _error(message: String) -> void:
	_errors += 1
	printerr("  ERROR  " + message)

func _warn(message: String) -> void:
	_warnings += 1
	print("  warn   " + message)
