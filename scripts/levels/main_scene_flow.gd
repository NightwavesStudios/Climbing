extends "res://scripts/levels/main_scene_camera.gd"

func _build_popup_configs() -> void:
	# PopupManager is initialized in _ready() after nodes are available.
	pass

# =============================================================================
#  READY
# =============================================================================

func _ready():
	print("=== MAIN SCENE READY ===")

	# ── Enforce saved VSync/FPS cap on every level entry ───────────────
	# Guards against an uncapped frame rate leaking in from any menu path
	# (e.g. leaving the main menu mid-animation). Physics runs at a fixed
	# 60 Hz regardless, but this keeps rendering consistent with settings.
	if get_node_or_null("/root/SettingsLoader"):
		SettingsLoader.apply_fps_cap()

	# Hide the menu background — it's persistent at root level and
	# wastes CPU on _process / _draw even when invisible.
	if has_node("/root/MenuBackgroundManager"):
		MenuBackgroundManager.hide()

	_popup_manager = PopupManager.new(instructions, instructions_root, popup_sprite)
	_restart_hint = RestartHintController.new(restart_hint, restart_hint_panel)
	add_to_group("main_scene")

	# Create the planning phase overlay (route overview, free camera, hold hover).
	# Created in code so it doesn't require editing the main scene file.
	planning_phase = PLANNING_PHASE_SCENE.instantiate() as PlanningPhase
	add_child(planning_phase)
	# The planning phase's "Continue" button ends the planning phase and starts
	# the route (zoom back in, unlock the climber, start tutorials if any).
	planning_phase.continue_pressed.connect(end_planning)

	if instructions_root:
		instructions_root.modulate.a = 0.0

	# The popup instructions are hidden by default — don't waste
	# CPU running their internal Button._process every frame.
	instructions.process_mode = Node.PROCESS_MODE_DISABLED

	_setup_level_complete_overlay()
	_setup_pause_menu()

	# Connect to the unified Transition autoload
	var transition_manager := get_node_or_null("/root/Transition")
	if transition_manager:
		transition_manager.transition_started.connect(_on_transition_started)
		transition_manager.transition_finished.connect(_on_transition_finished)

	var initial_level = _get_initial_level()
	print("Initial level to load: ", initial_level)

	await _load_initial_level(initial_level)

	await get_tree().process_frame
	_show_popup_for_level(initial_level)

	_loading_complete = true
	ready_to_show.emit()
	print("=== MAIN SCENE READY COMPLETE ===")

# =============================================================================
#  ROPE RESTART HINT
# =============================================================================

func _process(delta: float) -> void:
	_update_restart_hint(delta)


## While the player is hanging on a roped route (rope caught them after a fall),
## show a small "Press R to restart" widget once they've hung for a moment.
## The hint disappears as soon as they grab a hold again or reset the climb.
func _update_restart_hint(delta: float) -> void:
	_restart_hint.update(delta, rope_system, self)


func _show_restart_hint() -> void:
	_restart_hint.show_hint(self)


func _hide_restart_hint() -> void:
	_restart_hint.hide_hint()

# =============================================================================
#  TRANSITION READY HOOK
# =============================================================================

## Called by Transition autoload after the scene has been added to the tree
## but before the fade-in.  Returns as soon as the level is fully loaded,
## so the reveal shows everything at once.
func _on_before_show() -> void:
	if _loading_complete:
		return
	await ready_to_show


# =============================================================================
#  POPUP ENTRY POINT
# =============================================================================

func _show_popup_for_level(level_path: String) -> void:
	if _popup_manager:
		_popup_manager.show_popup_for_level(level_path)

func _get_env_from_path(level_path: String) -> String:
	# e.g. "res://data/levels/tutorial/tutorial_01.json" -> "tutorial"
	var parts := level_path.split("/")
	return parts[-2]


func _get_next_level_path(current_path: String) -> String:
	var gs := get_node_or_null("/root/GameState")
	if gs and gs.has_method("get_next_level"):
		var nxt: String = gs.get_next_level(current_path)
		if nxt != "":
			return nxt

	if level_loader and level_loader.has_method("get_next_level_path"):
		return level_loader.get_next_level_path()

	return ""

# =============================================================================
#  PAUSE MENU
# =============================================================================

func _setup_pause_menu() -> void:
	if not pause_menu:
		push_error("PauseMenu node not found — add it to the scene tree")
		return

	pause_menu.resumed.connect(_on_pause_resumed)
	pause_menu.visible = false

func _unhandled_input(event: InputEvent) -> void:
	# Tab → toggle route view.
	if event.is_action_pressed("route_view") or event.is_action_pressed("ui_focus_next"):
		# Tab toggles the planning phase (zoom out + lock, or zoom in + unlock).
		toggle_route_view()
		return

	if event.is_action_pressed("ui_cancel"):
		if pause_menu and not pause_menu.visible:
			_open_pause_menu()

func _open_pause_menu() -> void:
	if not pause_menu:
		return
	if level_complete_overlay and level_complete_overlay.visible:
		return
	if instructions and instructions.visible:
		return
	pause_menu.show_pause_menu()

func _on_pause_resumed() -> void:
	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(true)

# =============================================================================
#  LEVEL COMPLETE OVERLAY
# =============================================================================

func _setup_level_complete_overlay() -> void:
	var overlay_scene = load("res://scenes/menus/level_completed.tscn")
	if not overlay_scene:
		push_error("Could not load level_completed.tscn")
		return

	level_complete_overlay = overlay_scene.instantiate()
	add_child(level_complete_overlay)

	level_complete_overlay.next_level_requested.connect(_on_next_level_requested)
	level_complete_overlay.menu_requested.connect(_on_level_complete_menu_requested)
	level_complete_overlay.restart_requested.connect(_on_level_complete_restart_requested)

# =============================================================================
#  LEVEL LOADING
# =============================================================================

func _get_initial_level() -> String:
	var game_state = get_node_or_null("/root/GameState")
	if game_state and game_state.has_method("get_current_level"):
		var lvl = game_state.get_current_level()
		if lvl and lvl != "":
			return lvl
	return default_level_path

func _load_initial_level(path: String) -> void:
	print("  Loading level: ", path)
	_current_level_path = path

	var success = await level_loader.load_level(path)
	if not success:
		print("  ERROR: Failed to load level: ", path)
		return

	await get_tree().process_frame
	await get_tree().process_frame

	dynamic_wall = level_loader.get_dynamic_wall()

	var validation = level_loader.validate_level()
	if not validation.valid:
		print("  WARNING: Level validation failed")
		for error in validation.errors:
			print("    - " + error)

	await setup_discipline_systems()

	position_player_at_spawn()

	# ── Initial grab / foot snap ───────────────────────────────────────────
	# The character's own initial_grab() runs deferred from _ready(), which is
	# BEFORE the level loader has spawned any holds, so it can't grab the start
	# hold or place feet on footholds. Re-run the full reset_climb() now that
	# the level is fully in the scene tree: it grabs the START hold and snaps
	# the feet onto the nearest footholds at spawn.
	if player and player.has_method("reset_climb"):
		player.reset_climb()

	await get_tree().process_frame
	center_camera_on_route()

	# ── Planning phase ────────────────────────────────────────────────────────
	# Wait one more frame so the camera is positioned, then enter the planning
	# phase: the route stays zoomed out and the climber stays locked until the
	# player presses "Continue" (or Tab / Enter).
	await get_tree().process_frame
	begin_planning()
	# ─────────────────────────────────────────────────────────────────────────

	print("  Level ready: ", path)

# =============================================================================
#  DISCIPLINE SYSTEM SETUP
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func setup_discipline_systems():
	pass
func position_player_at_spawn():
	pass
func center_camera_on_route():
	pass
func _on_next_level_requested(next_level_path: String) -> void:
	pass
func _on_level_complete_menu_requested() -> void:
	pass
func _on_level_complete_restart_requested() -> void:
	pass
func _on_transition_started():
	pass
func _on_transition_finished():
	pass
