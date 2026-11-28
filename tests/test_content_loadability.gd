## test_content_loadability.gd
## Engine-side confirmation that the shipped content actually loads: every level
## file in every collection must parse, use hold types the HoldRegistry has a
## scene for, use modifier types the HoldModifierRegistry can instantiate, and
## name an environment that EnvironmentConfig actually defines.
##
## This complements tools/validate_content.gd: the validator is static analysis,
## this runs against the live autoloads.

extends Node

var _checks: int = 0
var _failures: int = 0
var _log: String = ""

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		_log += "PASS: " + msg + "\n"
	else:
		_failures += 1
		_log += "FAIL: " + msg + "\n"

func _root() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	return tree.root if tree != null else null

func _finish() -> void:
	_log += "RESULT: " + str(_checks - _failures) + "/" + str(_checks) + " checks passed, " + str(_failures) + " failed"
	print("==============================================")
	print(_log)
	assert(_failures == 0, "CONTENT_LOADABILITY_TESTLOG: " + _log.replace("\n", " | "))

func _read_json(path: String):
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var raw := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(raw) != OK:
		return null
	return json.data

func test_every_level_loads_and_resolves() -> void:
	var root := _root()
	_check(root != null, "scene tree available")
	if root == null:
		_finish()
		return

	var game_state: Node = root.get_node_or_null("GameState")
	var hold_registry: Node = root.get_node_or_null("HoldRegistry")
	var modifier_registry: Node = root.get_node_or_null("HoldModifierRegistry")
	var env_config: Node = root.get_node_or_null("EnvironmentConfig")

	_check(game_state != null, "GameState autoload present")
	_check(hold_registry != null, "HoldRegistry autoload present")
	_check(modifier_registry != null, "HoldModifierRegistry autoload present")
	_check(env_config != null, "EnvironmentConfig autoload present")
	if game_state == null or hold_registry == null or modifier_registry == null or env_config == null:
		_finish()
		return

	# Lowercase display names are what level JSON stores.
	var environment_keys: Dictionary = {}
	for env_type in env_config.get_all_environment_types():
		environment_keys[String(env_config.get_environment_name(env_type)).to_lower()] = true

	# The catalogue is the expectation. Hardcoding the count here would just
	# fail every time content is added or trimmed back.
	var declared_count := 0
	var declared_levels := 0
	var catalogue := FileAccess.open("res://data/collections.json", FileAccess.READ)
	if catalogue:
		var parsed: Variant = JSON.parse_string(catalogue.get_as_text())
		if parsed is Dictionary:
			for entry in (parsed as Dictionary).get("collections", []):
				declared_count += 1
				declared_levels += int((entry as Dictionary).get("target_levels", 0))

	var collection_ids: Array = game_state.get_all_collection_ids()
	_check(declared_count > 0 and collection_ids.size() == declared_count,
		"%d collections registered (got %d)" % [declared_count, collection_ids.size()])

	var total_levels := 0
	for collection_id in collection_ids:
		var data: Dictionary = game_state.get_collection_data(collection_id)
		var levels: Array = data.get("levels", [])
		var problems: Array[String] = []

		if levels.is_empty():
			problems.append("no levels resolved")

		for path in levels:
			total_levels += 1
			var level = _read_json(String(path))
			if level == null:
				problems.append("%s: missing or invalid JSON" % path)
				continue
			if not level is Dictionary:
				problems.append("%s: root is not an object" % path)
				continue

			var env := String(level.get("environment", ""))
			if not environment_keys.has(env):
				problems.append("%s: unknown environment '%s'" % [path.get_file(), env])

			var holds: Array = level.get("holds", [])
			if holds.is_empty():
				problems.append("%s: no holds" % path.get_file())
			for hold in holds:
				if not hold is Dictionary:
					problems.append("%s: non-object hold" % path.get_file())
					continue
				var hold_type := String(hold.get("type", ""))
				if not hold_registry.hold_scenes.has(hold_type):
					problems.append("%s: no scene for hold '%s'" % [path.get_file(), hold_type])
				for modifier in hold.get("modifiers", []):
					var type_key := ""
					if modifier is Dictionary:
						type_key = String(modifier.get("type", ""))
					else:
						type_key = String(modifier)
					var instance: Node = modifier_registry.create_modifier(type_key)
					if instance == null:
						problems.append("%s: unresolvable modifier '%s'" % [path.get_file(), type_key])
					else:
						instance.free()

		_check(problems.is_empty(), "%s: %d levels load cleanly%s" % [
			collection_id, levels.size(),
			"" if problems.is_empty() else " — " + ", ".join(problems.slice(0, 3))
		])

	_check(total_levels == declared_levels,
		"%d routes resolved (got %d)" % [declared_levels, total_levels])

	_finish()
