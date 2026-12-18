extends "res://scripts/editor/level_loader_world.gd"

func load_level(path: String) -> bool:
	clear_holds()
	clear_crashpads()

	# ── Tear down old wall and create a fresh one ─────────────────────────────
	# Must happen synchronously before any awaits so nothing touches the old
	# wall reference during the async hold-spawning phase.
	_free_dynamic_wall()
	var wall_script = preload("res://scripts/climbing/dynamic_wall.gd")
	dynamic_wall = wall_script.new()
	dynamic_wall.name    = "DynamicWall"
	dynamic_wall.z_index = -10
	get_parent().add_child(dynamic_wall)

	if not FileAccess.file_exists(path):
		print("ERROR: Level file not found: " + path)
		return false

	var file = FileAccess.open(path, FileAccess.READ)
	if not file:
		print("ERROR: Could not open: " + path)
		return false

	var json_string = file.get_as_text()
	file.close()

	var json  = JSON.new()
	var error = json.parse(json_string)
	if error != OK:
		print("ERROR: Invalid JSON in: " + path)
		return false

	var level_data = json.data
	if not "holds" in level_data:
		print("ERROR: No 'holds' array in: " + path)
		return false

	# ── Metadata ──────────────────────────────────────────────────────────────
	current_level_name        = level_data.get("name",        "")
	current_level_grade       = level_data.get("grade",       "")
	current_level_environment = level_data.get("environment", "gym")
	current_level_discipline  = level_data.get("discipline",  "bouldering")

	if "belayer_position" in level_data:
		var bd = level_data.belayer_position
		rope_belayer_position = Vector2(bd.get("x", 0), bd.get("y", 0))
	else:
		rope_belayer_position = Vector2.ZERO

	print("Setting environment to: " + current_level_environment)
	set_environment_from_string(current_level_environment)

	print("Discipline: " + current_level_discipline)
	if current_level_discipline == "roped":
		print("  Belayer position: " + str(rope_belayer_position))

	await get_tree().process_frame

	var game_state = get_node_or_null("/root/GameState")
	if game_state and game_state.has_method("set_climb_metadata"):
		game_state.set_climb_metadata(path, current_level_name, current_level_grade)

	print("\n=== SPAWNING HOLDS ===")

	# ── Diagnostic: dump raw hold data before spawning ────────────────────────
	print("  Raw holds in JSON: ", level_data.holds.size())
	for i in range(level_data.holds.size()):
		var hd = level_data.holds[i]
		var has_mods = "modifiers" in hd and (hd["modifiers"] as Array).size() > 0
		print("  [%d] type=%s  custom_spawn=%s  has_modifiers=%s  modifier_count=%d" % [
			i,
			hd.get("type", "?"),
			hd.get("custom_spawn", false),
			has_mods,
			(hd["modifiers"] as Array).size() if has_mods else 0,
		])

	for hold_data in level_data.holds:
		spawn_hold(hold_data)
		await get_tree().process_frame

	# ── Extra frames so all holds have valid global_position ──────────────────
	await get_tree().process_frame
	await get_tree().process_frame

	# ── Resolve and cache the custom spawn world position NOW ─────────────────
	_resolve_custom_spawn_position()

	for hold in get_tree().get_nodes_in_group("holds"):
		if hold.has_method("_update_sprite_for_environment"):
			hold._update_sprite_for_environment()

	load_crashpads(level_data)

	# ── Wall polygon ──────────────────────────────────────────────────────────
	var has_custom_polygon = false
	if "wall_polygon" in level_data and dynamic_wall:
		if dynamic_wall.has_method("set_polygon_data"):
			await get_tree().process_frame
			dynamic_wall.set_polygon_data(level_data.wall_polygon)
			has_custom_polygon = true
			print("  Loaded wall polygon with ",
				  level_data.wall_polygon.get("points", []).size(), " points")
			if "top_edge_indices" in level_data.wall_polygon:
				print("  Polygon has top edge indices: ",
					  level_data.wall_polygon.top_edge_indices)

	update_wall_bounds()

	if has_custom_polygon and dynamic_wall:
		await get_tree().process_frame
		await get_tree().process_frame
		if dynamic_wall.has_method("_create_top_edge_holds"):
			print("  Creating top edge holds...")
			dynamic_wall._create_top_edge_holds()
			var top_hold_count = 0
			for child in dynamic_wall.get_children():
				if child.has_meta("is_top_edge_hold"):
					top_hold_count += 1
					print("    - Created top hold at: ", child.global_position)
			if top_hold_count > 0:
				print("  Created ", top_hold_count, " top edge holds")
			elif "top_edge_indices" in dynamic_wall and not dynamic_wall.top_edge_indices.is_empty():
				print("  WARNING: top_edge_indices exist but no holds created!")
				print("    Indices: ", dynamic_wall.top_edge_indices)

	# ── Time of day ───────────────────────────────────────────────────────────
	var time_of_day := int(level_data.get("time_of_day", -1))
	if dynamic_wall and dynamic_wall.has_method("set_time_of_day"):
		dynamic_wall.set_time_of_day(time_of_day)
		if time_of_day >= 0:
			print("  Time-of-day override: variant=", time_of_day)
		else:
			print("  Time-of-day: random (seed-based)")

	# ── Weather ───────────────────────────────────────────────────────────────
	var weather_type      := int(level_data.get("weather",           0))
	var weather_intensity := float(level_data.get("weather_intensity", 1.0))
	if dynamic_wall and dynamic_wall.has_method("set_weather"):
		dynamic_wall.set_weather(weather_type, weather_intensity)
		if weather_type > 0:
			print("  Weather set: type=", weather_type,
				  " intensity=", weather_intensity)
		else:
			print("  Weather: none")

	print("\n═══════════════════════════════════════")
	print("LEVEL LOADED: " + path)
	if current_level_name != "":
		print("  Name: " + current_level_name + " (" + current_level_grade + ")")
	print("  Environment: " + current_level_environment)
	print("  Discipline:  " + current_level_discipline)
	if current_level_discipline == "roped":
		print("    Belayer at: " + str(rope_belayer_position))
	print("  Holds: " + str(level_data.holds.size()))
	if "crashpads" in level_data:
		print("  Crashpads: " + str(level_data.crashpads.size()))
	if "wall_polygon" in level_data:
		print("  Wall: Custom polygon shape")
		if "top_edge_indices" in level_data.wall_polygon:
			print("  Top edges: " + str(level_data.wall_polygon.top_edge_indices))
	if time_of_day >= 0:
		var tod_names := ["Day", "Dusk", "Night"]
		print("  Time of day: ", tod_names[time_of_day] if time_of_day < tod_names.size() else str(time_of_day))
	else:
		print("  Time of day: random")
	if weather_type > 0:
		print("  Weather: type=", weather_type, " intensity=", weather_intensity)
	if is_instance_valid(custom_spawn_hold):
		print("  Custom spawn hold node pos: ", custom_spawn_hold.global_position)
		print("  Custom spawn resolved pos:  ", _custom_spawn_position)
	print("═══════════════════════════════════════\n")

	return true

# =============================================================================
# CUSTOM SPAWN RESOLUTION
# Call after holds are in the scene tree and at least two frames have passed.
# =============================================================================
func _resolve_custom_spawn_position() -> void:
	_custom_spawn_position = Vector2.ZERO
	if not is_instance_valid(custom_spawn_hold):
		print("  [custom_spawn] No custom spawn hold — nothing to resolve.")
		return

	var hold_point = custom_spawn_hold.get_node_or_null("HoldPoint")
	# The spawn hold root is a wrapper Node2D — the HoldPoint lives on the
	# script-bearing Area2D child, so look there if the root has no direct one.
	if hold_point == null:
		for child in custom_spawn_hold.get_children():
			if child is Area2D:
				hold_point = child.get_node_or_null("HoldPoint")
				break
	var world_pos: Vector2
	if hold_point:
		world_pos = hold_point.global_position
		print("  [custom_spawn] Via HoldPoint: ", world_pos)
	else:
		world_pos = custom_spawn_hold.global_position
		print("  [custom_spawn] Via hold root (no HoldPoint): ", world_pos)

	if world_pos == Vector2.ZERO:
		push_warning("LevelLoader: _resolve_custom_spawn_position got ZERO. " +
					 "Hold may not be in scene tree yet.")

	_custom_spawn_position = world_pos

# =============================================================================
# ENVIRONMENT
# =============================================================================
func set_environment_from_string(env_name: String):
	if not has_node("/root/EnvironmentConfig"):
		print("WARNING: EnvironmentConfig not available")
		return

	var env_config = get_node("/root/EnvironmentConfig")
	var matched    = false

	for env_type in env_config.get_all_environment_types():
		if env_config.get_environment_name(env_type).to_lower() == env_name.to_lower():
			env_config.set_environment(env_type)
			print("Level environment set to: " +
				  env_config.get_environment_name(env_type).to_upper())
			matched = true
			break

	if not matched:
		print("WARNING: Unknown environment '" + env_name +
			  "', defaulting to first registered environment")
		var all_types = env_config.get_all_environment_types()
		if not all_types.is_empty():
			env_config.set_environment(all_types[0])

	if dynamic_wall and dynamic_wall.has_method("update_environment_settings"):
		dynamic_wall.update_environment_settings()

# =============================================================================
# HOLDS
# =============================================================================
func spawn_hold(hold_data: Dictionary) -> Node2D:
	var type_name = hold_data.get("type", "JUG").to_upper()

	var scene = _get_hold_scene(type_name)
	if scene == null:
		print("WARNING: Skipping hold — no scene registered for type: " + type_name)
		return null

	var hold = scene.instantiate()
	hold.global_position = Vector2(hold_data.get("x", 0.0), hold_data.get("y", 0.0))

	# The hold root is a wrapper Node2D; the script-bearing Area2D child owns
	# hold_type. Find it so the warning-free path works for both layouts.
	var hold_type_node: Node = null
	if "hold_type" in hold:
		hold_type_node = hold
	else:
		for child in hold.get_children():
			if child is Area2D and "hold_type" in child:
				hold_type_node = child
				break
	if hold_type_node and hold_type_node.has_method("set_hold_type_from_string"):
		# Use the enum-aware setter, NOT a raw string assignment: assigning
		# "START"/"FOOT" straight to the typed int property converts via
		# String.to_int() and silently zeroes every hold's type.
		hold_type_node.set_hold_type_from_string(type_name)
		print("  Spawned %s hold at (%.1f, %.1f)" % [
			type_name, hold.global_position.x, hold.global_position.y])
	else:
		print("  WARNING: Hold at (%.1f, %.1f) missing 'hold_type' property!" % [
			hold.global_position.x, hold.global_position.y])
		print("  Hold class: %s | script: %s" % [
			hold.get_class(),
			hold.get_script().resource_path if hold.get_script() else "NO SCRIPT"
		])

	holds_container.add_child(hold)
	hold.add_to_group("holds")
	# Also add the Area2D child to the "holds" group so _find_start_holds() can find it
	for child in hold.get_children():
		if child is Area2D:
			child.add_to_group("holds")
			print("  Added Area2D child '", child.name, "' to 'holds' group (type=", hold_data.get("type", "?"), ")")
			break

	# ── Custom spawn flag ─────────────────────────────────────────────────────
	if hold_data.get("custom_spawn", false):
		custom_spawn_hold = hold
		print("  [spawn_hold] custom_spawn flag found on %s hold — node stored." % type_name)

	# ── Attach modifiers ──────────────────────────────────────────────────────
	var modifiers_data: Array = hold_data.get("modifiers", [])
	print("  [spawn_hold] type=%s modifier_count=%d" % [type_name, modifiers_data.size()])
	if not modifiers_data.is_empty():
		_attach_modifiers_to_hold(hold, modifiers_data)
	else:
		print("  [spawn_hold] No modifiers for this hold.")

	return hold

func _attach_modifiers_to_hold(hold: Node2D, modifiers_data: Array) -> void:
	print("  [_attach_modifiers] Attaching %d modifier(s) to hold..." % modifiers_data.size())

	var target: Node2D = hold
	if hold.get_script() == null:
		for child in hold.get_children():
			if child is Area2D and child.get_script() != null:
				target = child
				print("  [_attach_modifiers] Wrapper root — targeting child Area2D: %s" % child.name)
				break

	for mod_data in modifiers_data:
		if not mod_data is Dictionary:
			print("  [_attach_modifiers] Skipping non-Dictionary entry: ", mod_data)
			continue

		var type_key: String = mod_data.get("type", "")

		# Skip duplicates — e.g. an undercling hold auto-attaches its modifier
		# in holds.gd _ready(), so a saved "undercling" modifier must not stack.
		var mod_registry := get_node_or_null("/root/HoldModifierRegistry")
		if mod_registry and mod_registry.has_method("find_modifier") \
				and mod_registry.find_modifier(target, type_key) != null:
			print("  [_attach_modifiers] '%s' already attached — skipping duplicate" % type_key)
			continue

		print("  [_attach_modifiers] Creating modifier type='%s'" % type_key)

		var modifier: Node = null

		match type_key:
			"falling":
				modifier = FallingHoldModifier.new()
			_:
				var registry := get_node_or_null("/root/HoldModifierRegistry")
				if registry:
					modifier = registry.create_modifier(type_key)
				if modifier == null:
					push_warning("LevelLoader: unknown modifier type '%s'" % type_key)
					continue

		if modifier == null:
			push_warning("LevelLoader: failed to instantiate modifier '%s'" % type_key)
			continue

		if modifier.has_method("deserialize"):
			modifier.deserialize(mod_data)

		target.add_child(modifier)

		if not target.is_processing():
			push_warning("LevelLoader: target '%s' _process DISABLED — forcing on." % target.name)
			target.set_process(true)

		if modifier.has_method("on_hold_ready"):
			modifier.on_hold_ready()

		print("  Attached '%s' to '%s' | is_processing=%s" % [
			type_key, target.name, target.is_processing()
		])

# --- Forward declarations for methods defined in the child layer ---
func clear_holds():
	pass
func load_crashpads(level_data: Dictionary) -> void:
	pass
func clear_crashpads():
	pass
