extends "res://scripts/climbing/dynamic_wall_base.gd"

func _ready() -> void:
	z_index = -10
	add_to_group("environment_walls")
	_scenery_seed = randi()
	_init_clouds()
	_init_weather()
	_is_ready = true
	await _wait_for_env_config()
	update_environment_settings()

func _process(delta: float) -> void:
	# Update weather blend every frame so draw methods always have current value
	_weather_blend_current = _get_weather_blend()

	# Background (sky, mountains, clouds, wall) stays at 12 fps regardless of weather.
	# Weather effects (rain, snow) are drawn by the separate WeatherModifier node which
	# handles its own redraw rate.  Pushing DynamicWall past 12 fps would be 2.5x more
	# draw calls on a very expensive _draw() — the main cause of 60→30 fps drops.
	var interval: float = REDRAW_INTERVAL

	_redraw_timer += delta
	if _redraw_timer < interval:
		return
	_redraw_timer -= interval  # subtract, don't reset — smooth timing

	# Always advance animated state so clouds keep moving.
	_cloud_time += interval
	_update_clouds(interval)

	# Redraw every tick so background (sky, mountains, clouds, wall) stays
	# in sync with the camera.  The old has_animation gate meant the wall
	# would freeze at the initial camera position in static environments.
	queue_redraw()

# ─────────────────────────────────────────────────────────────────────────────
# BACKGROUND EXTENT HELPER  (replaces _get_view_rect — fixed expansion)
# ─────────────────────────────────────────────────────────────────────────────

func _bg_left()  -> float: return wall_min.x - BACKGROUND_EXPANSION if wall_valid else -3000.0
func _bg_right() -> float: return wall_max.x + BACKGROUND_EXPANSION if wall_valid else  3000.0
func _bg_top()   -> float: return wall_min.y - BACKGROUND_EXPANSION if wall_valid else -2000.0

# ─────────────────────────────────────────────────────────────────────────────
# WEATHER — PUBLIC API
# ─────────────────────────────────────────────────────────────────────────────

func _init_weather() -> void:
	weather_modifier = get_node_or_null("WeatherModifier")
	if weather_modifier == null:
		var script = load("res://scripts/environment/weather_modifier.gd")
		if script:
			weather_modifier = script.new()
			weather_modifier.name = "WeatherModifier"
			add_child(weather_modifier)
		else:
			push_warning("DynamicWall: could not load weather_modifier.gd — weather disabled")

func set_weather(weather_type: int, intensity: float = 1.0) -> void:
	if weather_modifier:
		weather_modifier.intensity = clampf(intensity, 0.0, 1.0)
		weather_modifier.weather   = weather_type

func set_time_of_day(tod: int) -> void:
	"""Override the time-of-day variant. -1 = random (seed-based), 0=day, 1=dusk, 2=night."""
	time_of_day_override = clamp(tod, -1, 2)
	_apply_environment_theme()
	var sky_hint: Color = _env.get("sky_horizon", Color(0.7, 0.85, 0.95))
	current_wall_color = current_wall_color.lerp(sky_hint, 0.06)
	_granite_cache_dirty = true
	queue_redraw()

func get_weather()          -> int:    return weather_modifier.weather if weather_modifier else 0
func get_weather_modifier() -> Node2D: return weather_modifier

func _get_weather_blend() -> float:
	if weather_modifier:
		return weather_modifier.get_blend()
	return 0.0

func _get_rain_override() -> Dictionary:
	if weather_modifier and weather_modifier.has_method("get_active_sky_override"):
		return weather_modifier.get_active_sky_override()
	return {}

func _rain_lerp_color(base: Color, key: String, blend: float) -> Color:
	if blend < 0.01: return base
	var ov := _get_rain_override()
	if ov.is_empty() or not key in ov: return base
	return base.lerp(ov[key], blend)

# ─────────────────────────────────────────────────────────────────────────────
# CLOUD SYSTEM
# ─────────────────────────────────────────────────────────────────────────────

func _init_clouds() -> void:
	_clouds.clear()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	for _i in CLOUD_COUNT:
		_clouds.append(_make_cloud(rng, true))

func _make_cloud(rng: RandomNumberGenerator, initial_spread: bool) -> Dictionary:
	var layer   := rng.randi() % CLOUD_LAYERS
	var bl      := _bg_left()
	var br      := _bg_right()
	var sky_top := _bg_top()
	var sky_bot := ground_y - 120.0 if wall_valid else -400.0

	var sx    := 70.0 + rng.randf() * 140.0 + float(layer) * 90.0 / float(CLOUD_LAYERS - 1)
	var sy    := 22.0 + rng.randf() * 26.0  + float(layer) * 20.0 / float(CLOUD_LAYERS - 1)
	var speed := (0.08 + rng.randf() * 0.16) * (1.0 + float(layer) * 0.8 / float(CLOUD_LAYERS - 1)) * 10.0
	var alpha = lerp(0.20, 0.45, float(layer) / float(CLOUD_LAYERS - 1)) + rng.randf() * 0.28

	var y_range = max(sky_bot - sky_top - 100.0, 100.0)
	var x: float
	if initial_spread:
		x = bl + rng.randf() * (br - bl)
	else:
		x = br + sx + rng.randf() * 200.0

	return {
		"x": x,
		"y": sky_top + 40.0 + rng.randf() * y_range,
		"sx": sx, "sy": sy, "speed": speed, "alpha": alpha,
		"layer": layer, "seed": rng.randi(),
		"phase": rng.randf() * TAU,
	}

func _update_clouds(delta: float) -> void:
	var bl         := _bg_left()
	var speed_mult := 1.0 + _get_weather_blend() * 0.5
	var rng        := RandomNumberGenerator.new()
	rng.seed        = int(_cloud_time * 100.0) ^ 0xDEADBEEF
	for i in _clouds.size():
		var c = _clouds[i]
		c["x"] -= c["speed"] * delta * speed_mult
		c["y"] += sin(_cloud_time * (0.6 + float(c["layer"]) * 0.3) + c["phase"]) * delta * 0.8 * (1.0 + float(c["layer"]) * 0.35)
		if c["x"] + c["sx"] < bl - 100.0:
			_clouds[i] = _make_cloud(rng, false)
		else:
			_clouds[i] = c

# ─────────────────────────────────────────────────────────────────────────────
# EDITOR API
# ─────────────────────────────────────────────────────────────────────────────

func set_editor_mode(enabled: bool) -> void:
	is_in_editor = enabled
	queue_redraw()

func _wait_for_env_config() -> void:
	var t := 0
	while get_node_or_null("/root/EnvironmentConfig") == null and t < 120:
		await get_tree().process_frame
		t += 1

func update_environment_settings() -> void:
	if get_meta("is_background_wall", false): return
	var ec := get_node_or_null("/root/EnvironmentConfig")
	if ec == null: return
	var data: Dictionary = ec.get_environment_data()
	current_wall_color      = data.get("wall_color",           Color(0.82, 0.75, 0.62))
	background_color        = data.get("background_color",     Color(0.53, 0.81, 0.92))
	show_bolt_holes         = data.get("show_bolt_holes",      false)
	is_granite              = data.get("show_granite_texture", false)
	current_environment     = ec.get_current_environment_name().to_lower()
	_apply_environment_theme()
	# ── Wall color gets a subtle sky-tint so it feels lit by the same sky ──
	var sky_hint: Color = _env.get("sky_horizon", Color(0.7, 0.85, 0.95))
	current_wall_color = current_wall_color.lerp(sky_hint, 0.06)
	if not top_edge_indices.is_empty(): _create_top_edge_holds()
	_granite_cache_dirty = true
	queue_redraw()

# ─────────────────────────────────────────────────────────────────────────────
# ENVIRONMENT THEME DATA
# ─────────────────────────────────────────────────────────────────────────────

func _apply_environment_theme() -> void:
	_env = WallEnvironmentTheme.apply_for_environment(current_environment, _scenery_seed, _env, time_of_day_override)

# ─────────────────────────────────────────────────────────────────────────────
# INPUT (editor only)
# ─────────────────────────────────────────────────────────────────────────────

func _input(event: InputEvent) -> void:
	if not is_in_editor or not edit_mode: return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed: _try_start_drag()
			else:             _end_drag()
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			var mp := get_global_mouse_position()
			for i in control_points.size():
				if i == ground_left_index or i == ground_right_index: continue
				if mp.distance_to(control_points[i]) < POINT_GRAB_RADIUS:
					remove_point(i); return
			if hovered_edge >= 0:
				if Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_META) or Input.is_key_pressed(KEY_SHIFT):
					toggle_top_edge(hovered_edge)
				else:
					add_point_between_nearest_edge(mp)
	elif event is InputEventMouseMotion:
		if dragging_point >= 0: _update_drag()
		else:                   _update_hover()

func toggle_top_edge(edge_index: int) -> void:
	if _is_ground_edge(edge_index): return
	if edge_index in top_edge_indices: top_edge_indices.erase(edge_index)
	else:                              top_edge_indices.append(edge_index)
	_create_top_edge_holds()
	queue_redraw()

func _try_start_drag() -> void:
	var mp := get_global_mouse_position()
	for i in control_points.size():
		if mp.distance_to(control_points[i]) < POINT_GRAB_RADIUS:
			dragging_point = i; drag_offset = control_points[i] - mp; queue_redraw(); return

func _update_drag() -> void:
	if dragging_point < 0 or dragging_point >= control_points.size(): return
	var np := get_global_mouse_position() + drag_offset
	if dragging_point == ground_left_index or dragging_point == ground_right_index:
		control_points[ground_left_index].y  = np.y
		control_points[ground_right_index].y = np.y
		ground_y = np.y
		if dragging_point == ground_left_index:
			np.x = min(np.x, control_points[ground_right_index].x - 50.0)
		else:
			np.x = max(np.x, control_points[ground_left_index].x + 50.0)
		control_points[dragging_point].x = np.x
	else:
		control_points[dragging_point] = np
	_update_bounds_from_polygon()
	if not top_edge_indices.is_empty(): _create_top_edge_holds()
	queue_redraw()

func _end_drag() -> void:
	dragging_point = -1; queue_redraw()

func _update_hover() -> void:
	var mp  := get_global_mouse_position()
	var ohp := hovered_point; var ohe := hovered_edge
	hovered_point = -1; hovered_edge = -1
	for i in control_points.size():
		if mp.distance_to(control_points[i]) < POINT_GRAB_RADIUS:
			hovered_point = i
			if ohp != hovered_point or ohe != hovered_edge: queue_redraw()
			return
	for i in control_points.size():
		if _is_ground_edge(i): continue
		if _point_to_segment_distance(mp, control_points[i],
				control_points[(i + 1) % control_points.size()]) < EDGE_CLICK_DISTANCE:
			hovered_edge = i; break
	if ohp != hovered_point or ohe != hovered_edge: queue_redraw()

func _is_ground_edge(ei: int) -> bool:
	if ground_left_index < 0 or ground_right_index < 0: return false
	var ni := (ei + 1) % control_points.size()
	return (ei == ground_left_index and ni == ground_right_index) or \
		   (ei == ground_right_index and ni == ground_left_index)

# ─────────────────────────────────────────────────────────────────────────────
# MAIN DRAW DISPATCH
# ─────────────────────────────────────────────────────────────────────────────

# --- Forward declarations for methods defined in the child layer ---
func _draw() -> void:
	pass
func _update_bounds_from_polygon() -> void:
	pass
func add_point_between_nearest_edge(pos: Vector2) -> void:
	pass
func remove_point(index: int) -> void:
	pass
func _create_top_edge_holds() -> void:
	pass
func _point_to_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return 0.0
