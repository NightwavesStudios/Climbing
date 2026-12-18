extends "res://scripts/levels/main_scene_base.gd"

func _get_route_overview_position() -> Vector2:
	if dynamic_wall and dynamic_wall.has_method("get_bounds"):
		var bounds = dynamic_wall.get_bounds()
		if bounds.valid:
			return Vector2(
				(bounds.min.x + bounds.max.x) * 0.5,
				(bounds.min.y + bounds.max.y) * 0.5
			)
	if player:
		return player.global_position + Vector2(0.0, -400.0)
	return camera.global_position


func _get_route_zoom() -> Vector2:
	if dynamic_wall and dynamic_wall.has_method("get_bounds"):
		var bounds = dynamic_wall.get_bounds()
		if bounds.valid:
			var route_h = bounds.max.y - bounds.min.y + 200.0
			var route_w = bounds.max.x - bounds.min.x + 200.0
			var vp      := get_viewport().get_visible_rect().size
			var zoom_v  = vp.y / route_h
			var zoom_h  = vp.x / route_w
			return Vector2.ONE * clamp(min(zoom_v, zoom_h), PREVIEW_ZOOM_MIN, PREVIEW_ZOOM_MAX)
	return Vector2.ONE * PREVIEW_ZOOM_MIN


## The route-planning phase (free camera + hold hover) is only available on
## roped climbs, which the player first meets at level 5 (tutorial_05).
## Bouldering and earlier levels don't get the planning phase.
func _is_planning_enabled() -> bool:
	return current_discipline == ClimbingDiscipline.Type.ROPED


func begin_planning() -> void:
	"""Enter the planning phase: zoom out to the route overview, lock the
	climber, and show the planning UI (free camera + hold hover)."""
	if not _is_planning_enabled():
		return
	if _planning_active or not camera or not is_instance_valid(camera):
		return
	_planning_active = true

	# Disable player input so the climber is locked while planning.
	_set_player_input(false)

	# Disable position smoothing so the snap to the overview is exact.
	_smoothing_was_enabled = camera.position_smoothing_enabled
	camera.position_smoothing_enabled = false
	camera.reset_smoothing()

	_cam_mode = CameraMode.ROUTE_PREVIEW

	# Take ownership of the camera away from the player's follow-lerp so it
	# doesn't keep snapping back toward the climber while the player pans around
	# the route in planning mode. Toggled back to false on exit/reset/cleanup.
	camera_owned_by_main = true

	if _preview_tween and _preview_tween.is_valid():
		_preview_tween.kill()
	if _return_tween and _return_tween.is_valid():
		_return_tween.kill()

	var overview_pos  := _get_route_overview_position()
	var overview_zoom := _get_route_zoom()

	# Tween the camera out to the route overview (smooth zoom-out) instead of
	# snapping. The planning UI activates once the camera has landed.
	_preview_tween = create_tween() \
		.set_ease(Tween.EASE_IN_OUT) \
		.set_trans(Tween.TRANS_CUBIC)
	_preview_tween.set_parallel(true)
	_preview_tween.tween_property(camera, "zoom", overview_zoom, TAB_ZOOM_OUT_TIME)
	_preview_tween.tween_property(camera, "global_position", overview_pos, TAB_ZOOM_OUT_TIME)
	_preview_tween.set_parallel(false)
	_preview_tween.tween_callback(func() -> void:
		if planning_phase:
			planning_phase.enter(camera, overview_pos, overview_zoom)
	)

func end_planning() -> void:
	"""Exit the planning phase: glide the camera back to the player and
	unlock the climber."""
	if not _planning_active or not camera or not is_instance_valid(camera):
		return
	_planning_active = false

	# Stop any in-flight camera zoom-out so it doesn't fight the return tween.
	if _preview_tween and _preview_tween.is_valid():
		_preview_tween.kill()

	if planning_phase:
		planning_phase.exit()

	if not is_instance_valid(player):
		_finish_preview()
		return

	# Capture the player's current position NOW so the tween lands there.
	var player_pos := player.global_position

	_return_tween = create_tween() \
		.set_ease(Tween.EASE_IN_OUT) \
		.set_trans(Tween.TRANS_CUBIC)

	_return_tween.set_parallel(true)
	_return_tween.tween_property(camera, "zoom", _preview_zoom_normal, PREVIEW_RETURN_TIME)
	_return_tween.tween_property(camera, "global_position", player_pos, PREVIEW_RETURN_TIME)
	_return_tween.set_parallel(false)

	_return_tween.tween_callback(_finish_preview)

func _finish_preview() -> void:
	_preview_complete = true
	_cam_mode = CameraMode.FOLLOW_PLAYER
	camera_owned_by_main = false

	# Re-enable player input now that the zoom-in is complete
	_set_player_input(true)

	# Don't snap position/zoom — the tween already landed at the right values.
	# Just restore position_smoothing and call reset_smoothing() to eliminate
	# any smoothing lag, so the rendered position is exactly where the tween
	# left it. The player's own update_camera() lerp takes over from here.
	if is_instance_valid(camera):
		camera.position_smoothing_enabled = _smoothing_was_enabled
		camera.reset_smoothing()

	# Start the interactive tutorial for Route #1 (only if the popup is already dismissed)
	if _current_level_path.ends_with("tutorial_01.json") and _popup_manager and not _popup_manager.has_active_popup():
		_start_tutorial()

	# Start the zoom tutorial for the first roped route if the popup was already seen
	if _current_level_path.ends_with("tutorial_05.json") and _popup_manager and not _popup_manager.has_active_popup():
		_start_zoom_tutorial()

func _start_tutorial() -> void:
	"""Start the interactive tutorial guide for Route #1."""
	if _tutorial_guide:
		return
	_tutorial_guide = TutorialGuide.new()
	_tutorial_guide.name = "TutorialGuide"
	add_child(_tutorial_guide)
	_tutorial_guide.setup(player)
	_tutorial_guide.tutorial_completed.connect(_on_tutorial_completed)


func _on_tutorial_completed() -> void:
	_tutorial_guide = null


func _start_zoom_tutorial() -> void:
	"""Start the interactive zoom tutorial for the first roped route."""
	if _zoom_tutorial_guide or _zoom_tutorial_done:
		return
	_zoom_tutorial_guide = ZoomTutorialGuide.new()
	_zoom_tutorial_guide.name = "ZoomTutorialGuide"
	add_child(_zoom_tutorial_guide)
	_zoom_tutorial_guide.setup(player, self)
	_zoom_tutorial_guide.tutorial_completed.connect(_on_zoom_tutorial_completed)


func _on_zoom_tutorial_completed() -> void:
	_zoom_tutorial_guide = null
	_zoom_tutorial_done = true
	# Re-enable player input in case it was locked
	_set_player_input(true)


func toggle_route_view() -> void:
	"""Tab toggle: enter planning phase (zoom out + lock) or exit it (zoom in + unlock).
	No-op on levels where the planning feature isn't enabled (non-roped)."""
	if not _is_planning_enabled():
		return
	if _planning_active:
		end_planning()
	else:
		begin_planning()

func _force_exit_planning() -> void:
	"""Instantly leave the planning phase (hides UI, unlocks state) without the
	return tween. Used on reset/level-change/cleanup paths."""
	_planning_active = false
	# Give the camera back to the player's follow-lerp on any exit path.
	camera_owned_by_main = false
	if planning_phase and is_instance_valid(planning_phase):
		planning_phase.exit()


func _set_player_input(enabled: bool) -> void:
	if player and player.has_method("set_input_enabled"):
		player.set_input_enabled(enabled)

# =============================================================================
#  POPUP SYSTEM
# =============================================================================

## Maps level file names (e.g. "tutorial_01") to their popup config.
## Only the EXACT match level shows the popup.
