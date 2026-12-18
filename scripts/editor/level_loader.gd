extends "res://scripts/editor/level_loader_queries.gd"
class_name LevelLoader

func validate_level() -> Dictionary:
	var result = {
		"valid":       false,
		"has_start":   false,
		"has_top":     false,
		"start_count": 0,
		"top_count":   0,
		"total_holds": 0,
		"errors":      []
	}
	result.total_holds = get_hold_count()
	if result.total_holds == 0:
		result.errors.append("No holds in level")
		return result

	var starts = get_start_holds()
	var tops   = get_top_holds()
	result.start_count = starts.size()
	result.top_count   = tops.size()
	result.has_start   = result.start_count > 0 or is_instance_valid(custom_spawn_hold)
	result.has_top     = result.top_count   > 0

	if not result.has_start: result.errors.append("No START holds or custom spawn")
	if not result.has_top:   result.errors.append("No TOP holds")

	result.valid = result.has_start and result.has_top
	return result

# =============================================================================
# CRASHPADS
# =============================================================================
func load_crashpads(level_data: Dictionary) -> void:
	if not "crashpads" in level_data:
		print("  No crashpads in level data")
		return

	if not crashpads_container:
		crashpads_container = Node2D.new()
		crashpads_container.name = "Crashpads"
		add_child(crashpads_container)

	if not ResourceLoader.exists(CRASHPAD_SCENE):
		push_error("Crashpad scene not found at: " + CRASHPAD_SCENE)
		return

	var crashpad_scene = load(CRASHPAD_SCENE)
	var crashpad_count = 0

	print("\n=== SPAWNING CRASHPADS ===")

	for crashpad_data in level_data.crashpads:
		var crashpad_pos = Vector2(crashpad_data.get("x", 0),
								   crashpad_data.get("y", 0))
		var crashpad = crashpad_scene.instantiate()
		crashpads_container.add_child(crashpad)
		crashpad.global_position = crashpad_pos
		crashpad.add_to_group("crashpads")
		crashpad_count += 1
		print("  Spawned crashpad at: " + str(crashpad.global_position))

	await get_tree().process_frame

	for crashpad in crashpads_container.get_children():
		if crashpad.has_method("_update_sprite_for_environment"):
			crashpad._update_sprite_for_environment()

	print("  Loaded " + str(crashpad_count) + " crashpads")

func clear_crashpads():
	if crashpads_container:
		for child in crashpads_container.get_children():
			child.queue_free()

func get_crashpad_count() -> int:
	return crashpads_container.get_child_count() if crashpads_container else 0

# =============================================================================
# DISCIPLINE GETTERS
# =============================================================================

func get_discipline() -> String:
	return current_level_discipline

func get_belayer_position() -> Vector2:
	return rope_belayer_position

func is_bouldering() -> bool:
	return current_level_discipline == "bouldering"

func is_roped() -> bool:
	return current_level_discipline == "roped"

func unload_level() -> void:
	# Free holds and crashpads
	var holds = get_node_or_null("Holds")
	if holds:
		for child in holds.get_children():
			child.queue_free()
	clear_crashpads()
	custom_spawn_hold      = null
	_custom_spawn_position = Vector2.ZERO

	# ── Free the dynamic wall synchronously ───────────────────────────────────
	# The old unload_level() left the wall alive, which meant load_level() would
	# call _create_dynamic_wall() and add a SECOND wall to the scene. main_scene
	# then held a stale reference to the first wall → freed-instance crash.
	_free_dynamic_wall()

	print("LevelLoader: level unloaded")
