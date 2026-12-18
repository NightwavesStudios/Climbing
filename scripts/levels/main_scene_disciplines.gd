extends "res://scripts/levels/main_scene_flow.gd"

func setup_discipline_systems():
	if not level_loader:
		return

	var discipline_str = level_loader.get_discipline()
	current_discipline = ClimbingDiscipline.from_string(discipline_str)

	print("\n═══ DISCIPLINE SETUP ═══")
	print("Discipline: " + ClimbingDiscipline.get_display_name(current_discipline))

	if not player:
		return

	if player.has_method("set_climbing_discipline"):
		player.set_climbing_discipline(current_discipline)

	match current_discipline:
		ClimbingDiscipline.Type.BOULDERING:
			setup_bouldering()
		ClimbingDiscipline.Type.ROPED:
			await setup_roped_climbing(level_loader, player)

	# Set up count-up timer for weekly levels (always, regardless of discipline)
	_setup_weekly_timer()

	print("═══════════════════════\n")

func setup_bouldering():
	print("  Mode: Standard bouldering")

func setup_roped_climbing(loader, plyr):
	print("  Mode: Roped climbing")

	var belayer_pos = loader.get_belayer_position()

	if belayer_pos == Vector2.ZERO:
		var wall_bounds = loader.get_wall_bounds()
		if wall_bounds.valid:
			belayer_pos = Vector2(
				(wall_bounds.min.x + wall_bounds.max.x) / 2,
				wall_bounds.max.y - 50
			)
		else:
			belayer_pos = plyr.global_position + Vector2(0, 200)

	if rope_system != null:
		push_warning("setup_roped_climbing: rope_system was not null — forcing cleanup")
		_force_free_node(rope_system)
		rope_system = null

	var RopeSystemScript = load("res://scripts/player/rope_system.gd")
	if not RopeSystemScript:
		print("  ERROR: Could not load rope_system.gd!")
		return

	rope_system = RopeSystemScript.new()
	rope_system.name = "RopeSystem"
	add_child(rope_system)
	await get_tree().process_frame

	if rope_system.has_method("setup_rope"):
		rope_system.setup_rope(belayer_pos, plyr)

	# ── When the rope catches a falling player, refresh fallen holds ─────
	if rope_system.player_caught.is_connected(_on_rope_caught):
		rope_system.player_caught.disconnect(_on_rope_caught)
	rope_system.player_caught.connect(_on_rope_caught)

	if plyr.has_method("set_rope_system"):
		plyr.set_rope_system(rope_system)

	print("  Rope system ready at: ", belayer_pos)

# =============================================================================
#  WEEKLY TIMER
# =============================================================================

func _setup_weekly_timer() -> void:
	# Only show the count-up timer for weekly levels
	if not _current_level_path.begins_with("res://data/levels/weekly/"):
		return

	var WeeklyTimerScript := load("res://scripts/levels/weekly_timer.gd")
	if not WeeklyTimerScript:
		push_error("Could not load weekly_timer.gd!")
		return

	# Clean up any previous instance
	if weekly_timer and is_instance_valid(weekly_timer):
		weekly_timer.queue_free()

	weekly_timer = WeeklyTimerScript.new()
	weekly_timer.name = "WeeklyTimer"
	add_child(weekly_timer)
	await get_tree().process_frame

	print("  Weekly timer ready")


func _get_weekly_elapsed_time() -> float:
	if weekly_timer and is_instance_valid(weekly_timer):
		if weekly_timer.has_method("get_elapsed_time"):
			return weekly_timer.get_elapsed_time()
	return 0.0


# =============================================================================
#  PLAYER SPAWN
# =============================================================================

func position_player_at_spawn():
	if not player or not level_loader:
		return

	var spawn_pos = level_loader.get_player_spawn_position()

	if spawn_pos == Vector2.ZERO:
		print("WARNING: spawn position is zero — check START holds or custom_spawn flag")
		return

	player.global_position = spawn_pos
	player.spawn_position   = spawn_pos

	if player.has_method("set_spawn_position"):
		player.set_spawn_position(spawn_pos)

	print("Player spawned at: ", spawn_pos)

# =============================================================================
#  CAMERA
# =============================================================================

func center_camera_on_route():
	if not camera or not dynamic_wall:
		return
	if not dynamic_wall.has_method("get_bounds"):
		return

	var bounds = dynamic_wall.get_bounds()
	if not bounds.valid:
		return

	camera.position = Vector2(
		(bounds.min.x + bounds.max.x) / 2.0,
		(bounds.min.y + bounds.max.y) / 2.0
	)
	camera.zoom = Vector2(1.0, 1.0)

# =============================================================================
#  TOP-OUT DETECTION
# =============================================================================

# =============================================================================
#  PUBLIC API
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func _on_rope_caught() -> void:
	pass
func _force_free_node(node: Node) -> void:
	pass
