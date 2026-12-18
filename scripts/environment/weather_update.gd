extends "res://scripts/environment/weather_setup.gd"

func _process(delta: float) -> void:
	if weather == WeatherType.NONE and _blend <= 0.0:
		return

	_time += delta

	var target_blend := intensity if weather != WeatherType.NONE else 0.0
	_blend = move_toward(_blend, target_blend, BLEND_SPEED * delta)

	# ── Wind gust system (used by rain, snow, lightning, sandstorm) ─────────
	_gust_time += delta
	if _gust_time >= GUST_CHANGE_INTERVAL:
		_gust_time = 0.0
		_gust_target = _drop_rng.randf_range(-1.0, 1.0)
	_gust_strength = move_toward(_gust_strength, _gust_target, 4.0 * delta)

	match weather:
		WeatherType.RAIN:
			_update_rain(delta)
			_update_rain_audio(delta)
			_puddle_alpha = min(_puddle_alpha + PUDDLE_RAMP_SPEED * _blend * delta, PUDDLE_MAX_ALPHA)
			_puddle_ripple_time += delta * (0.6 + _gust_strength * 0.3)
		WeatherType.SNOW:
			_update_snow(delta)
		WeatherType.LIGHTNING:
			_update_rain(delta)
			_update_rain_audio(delta)
			_update_lightning(delta)
			_puddle_alpha = min(_puddle_alpha + PUDDLE_RAMP_SPEED * _blend * delta * 1.4, PUDDLE_MAX_ALPHA)
			_puddle_ripple_time += delta * (0.8 + _gust_strength * 0.3)
			# Lightning afterglow decays
			if _lightning_afterglow > 0.0:
				_lightning_afterglow = max(_lightning_afterglow - AFTERGLOW_DECAY * delta, 0.0)
		WeatherType.FOG:
			_update_fog(delta)
		WeatherType.HAIL:
			_update_hail(delta)
			_puddle_alpha = min(_puddle_alpha + PUDDLE_RAMP_SPEED * _blend * delta * 0.5, PUDDLE_MAX_ALPHA * 0.5)
			_puddle_ripple_time += delta * 0.3
		WeatherType.SANDSTORM:
			_update_sandstorm(delta)
			_puddle_alpha = max(_puddle_alpha - PUDDLE_DECAY_SPEED * delta, 0.0)
		WeatherType.WIND:
			_update_wind(delta)
			_puddle_alpha = max(_puddle_alpha - PUDDLE_DECAY_SPEED * delta, 0.0)

	# If no rain/hail, puddles gradually dry
	if weather not in [WeatherType.RAIN, WeatherType.LIGHTNING, WeatherType.HAIL]:
		_puddle_alpha = max(_puddle_alpha - PUDDLE_DECAY_SPEED * delta, 0.0)

	# Cull expired splashes in-place (no alloc)
	if not _splashes.is_empty():
		var new_count := _cull_splashes(delta)
		if new_count < _splashes.size():
			_splashes.resize(new_count)

	# Cull expired hail bounces in-place (no alloc)
	if not _hail_bounces.is_empty():
		var new_count := _cull_hail_bounces(delta)
		if new_count < _hail_bounces.size():
			_hail_bounces.resize(new_count)

	# Compute atmospheric scene tint from weather
	_scene_tint_color = _compute_scene_tint()

	# Re-cache player nodes periodically (handles reparenting / scene changes)
	if Engine.get_process_frames() % 120 == 0:
		_cache_player_nodes()

	# Emit current wind so external systems can react
	var wf := get_wind_force()
	if wf != Vector2.ZERO or weather == WeatherType.NONE:
		wind_force_changed.emit(wf)

	# Redraw every frame for smooth 60 fps rain/weather visuals
	queue_redraw()

# Applies wind push directly to cached player nodes.
# This runs at physics rate for smooth, frame-rate-independent force application.
# Uses cached node references instead of scanning group every frame.
func _physics_process(delta: float) -> void:
	if _blend < 0.01:
		return
	var wf := get_wind_force()
	if wf.is_zero_approx():
		return
	for node in _cached_players:
		if not is_instance_valid(node):
			continue
		# Preferred: custom hook the player exposes
		if node.has_method("apply_wind_force"):
			node.apply_wind_force(wf * delta)
			continue
		# CharacterBody2D: add to velocity directly
		if node is CharacterBody2D:
			node.velocity.x += wf.x * delta
			# Optionally push vertically too (e.g. strong sandstorm lifts slightly)
			if wf.y != 0.0:
				node.velocity.y += wf.y * delta
			continue
		# RigidBody2D: apply as central impulse
		if node is RigidBody2D:
			(node as RigidBody2D).apply_central_impulse(wf * delta)

func _get_ground_y() -> float:
	if _wall_ref and "ground_y" in _wall_ref:
		return _wall_ref.ground_y
	var b := _get_draw_bounds()
	return b.y + b.w

func _compute_scene_tint() -> Color:
	# Returns a subtle atmospheric tint color that blends into the scene
	# based on the current weather type and intensity.
	if _blend < 0.02:
		return Color.TRANSPARENT
	var t := _blend * intensity * 0.12  # very subtle — 12% max
	match weather:
		WeatherType.RAIN:
			return Color(0.08, 0.10, 0.16, t)
		WeatherType.SNOW:
			return Color(0.12, 0.14, 0.18, t * 0.5)
		WeatherType.LIGHTNING:
			return Color(0.06, 0.08, 0.14, t * 1.2)
		WeatherType.FOG:
			return Color(0.14, 0.14, 0.16, t * 0.6)
		WeatherType.HAIL:
			return Color(0.10, 0.12, 0.18, t)
		WeatherType.SANDSTORM:
			return Color(0.18, 0.10, 0.04, t * 1.4)
		WeatherType.WIND:
			return Color(0.10, 0.12, 0.16, t * 0.6)
		_:
			return Color.TRANSPARENT


# =============================================================================
# RAIN UPDATE — flat arrays, in-place line building
# =============================================================================

func _update_rain(delta: float) -> void:
	var gust_dx := _gust_strength * 0.04
	var dx  := _rain_udx + rain_wind / rain_speed + gust_dx
	var dy  := _rain_udy
	var b   := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var count := _rain_count

	for i in range(count):
		_rain_x[i] += (dx + _rain_wx[i]) * _rain_speed[i] * delta
		_rain_y[i] += dy * _rain_speed[i] * delta

		var out_bottom = _rain_y[i] >= ground_y
		var out_sides  = _rain_x[i] > b.x + b.z + 300.0 or _rain_x[i] < b.x - 300.0

		if out_bottom or out_sides:
			if out_bottom:
				_spawn_splash(_rain_x[i], ground_y, _rain_alpha[i], _rain_layer[i])
			# Respawn drop at top of screen
			var layer := _drop_rng.randi() % LAYERS
			var speed_scale = lerp(0.6, 1.0, float(layer) / float(LAYERS - 1))
			var alpha_scale = lerp(0.45, 1.0, float(layer) / float(LAYERS - 1))
			var spd := lightning_rain_speed if weather == WeatherType.LIGHTNING else rain_speed
			_rain_x[i]      = _drop_rng.randf_range(b.x - 200.0, b.x + b.z + 200.0)
			_rain_y[i]      = b.y - _drop_rng.randf() * 150.0
			_rain_speed[i]  = spd * speed_scale * (0.82 + _drop_rng.randf() * 0.36)
			_rain_alpha[i]  = (0.55 + _drop_rng.randf() * 0.45) * alpha_scale
			_rain_len[i]    = rain_streak_len * speed_scale * (0.7 + _drop_rng.randf() * 0.6)
			_rain_width[i]  = lerp(1.0, 2.2, float(layer) / float(LAYERS - 1))
			_rain_wx[i]     = (_drop_rng.randf() - 0.5) * 0.04
			_rain_layer[i]  = layer

	# Build line arrays in-place from updated flat data
	_build_rain_lines()

func _update_rain_audio(delta: float) -> void:
	var target_db = lerp(RAIN_VOLUME_MIN, RAIN_VOLUME_DB, intensity)
	if _audio_fading_in:
		_audio_fade_elapsed += delta
		var t     = clamp(_audio_fade_elapsed / FADE_IN_DURATION, 0.0, 1.0)
		var eased = 1.0 - (1.0 - t) * (1.0 - t)
		_audio.volume_db = lerp(-80.0, target_db, eased)
		if t >= 1.0:
			_audio.volume_db = target_db
			_audio_fading_in = false
	else:
		_audio.volume_db = move_toward(_audio.volume_db, target_db, 6.0 * delta)

	# Modulate pitch with gust strength for dynamic wind-in-rain effect
	if _audio.playing:
		var gust_pitch := 1.0 + _gust_strength * 0.04
		_audio.pitch_scale = move_toward(_audio.pitch_scale, gust_pitch, 1.5 * delta)

func _update_lightning(delta: float) -> void:
	if _lightning_flash_timer > 0.0: _lightning_flash_timer -= delta
	if _lightning_bolt_timer > 0.0:
		_lightning_bolt_timer -= delta
		if _lightning_bolt_timer <= 0.0: _lightning_active = false

	_lightning_timer -= delta
	if _lightning_timer <= 0.0:
		_lightning_interval = _drop_rng.randf_range(
			lerp(lightning_max_interval, lightning_min_interval, intensity), lightning_max_interval)
		_lightning_timer = _lightning_interval
		_trigger_lightning_strike()

func _update_fog(delta: float) -> void:
	for i in range(_fog_offsets.size()):
		_fog_offsets[i] += fog_scroll_speeds[i % fog_scroll_speeds.size()] * delta


# =============================================================================
# SNOW UPDATE — flat arrays
# =============================================================================

func _update_snow(delta: float) -> void:
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var sway_t   := _time * snow_sway_frequency * TAU
	var gust_dx  := _gust_strength * 8.0 * delta
	var count    := _snow_count

	for i in range(count):
		_snow_y[i] += _snow_speed[i] * delta
		_snow_x[i] += sin(sway_t + _snow_phase[i]) * _snow_drift[i] * delta + gust_dx

		if _snow_y[i] >= ground_y or _snow_x[i] > b.x + b.z + 80.0 or _snow_x[i] < b.x - 80.0:
			# Respawn flake at top
			var layer   := _drop_rng.randi() % LAYERS
			var depth_t := float(layer) / float(LAYERS - 1)
			_snow_x[i]      = _drop_rng.randf_range(b.x - 50.0, b.x + b.z + 50.0)
			_snow_y[i]      = b.y - _drop_rng.randf() * 80.0
			_snow_layer[i]  = layer
			_snow_radius[i] = lerp(snow_min_radius * 0.6, snow_max_radius, depth_t) * (0.7 + _drop_rng.randf() * 0.6)
			_snow_speed[i]  = snow_speed * lerp(0.5, 1.0, depth_t) * (0.75 + _drop_rng.randf() * 0.5)
			_snow_phase[i]  = _drop_rng.randf() * TAU
			_snow_drift[i]  = snow_drift_speed * (0.3 + _drop_rng.randf() * 0.7)
			_snow_alpha[i]  = (0.30 + _drop_rng.randf() * 0.35) * lerp(0.45, 1.0, depth_t)


# =============================================================================
# HAIL UPDATE
# =============================================================================

func _update_hail(delta: float) -> void:
	var dx  := _hail_udx + hail_wind / hail_speed
	var dy  := _hail_udy
	var b   := _get_draw_bounds()
	var ground_y := _get_ground_y()

	for i in range(LAYERS):
		_hail_points[i].clear()
		_hail_radii[i].clear()
		_hail_streaks[i].clear()

	for i in range(_hailstones.size()):
		var s := _hailstones[i]
		s["x"] += dx * s["speed"] * delta
		s["y"] += dy * s["speed"] * delta

		if s["y"] >= ground_y or s["x"] > b.x + b.z + 200.0 or s["x"] < b.x - 200.0:
			if s["y"] >= ground_y and _drop_rng.randf() < hail_bounce_chance * intensity:
				_spawn_hail_bounce(s["x"], ground_y, s["alpha"], s["radius"])
			s = _make_hailstone(false)
			_hailstones[i] = s

		_append_hail_stone(s)


# =============================================================================
# SANDSTORM UPDATE
# =============================================================================

func _update_sandstorm(delta: float) -> void:
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var gust_push := _gust_strength * 60.0 * delta

	for i in range(LAYERS): _sand_lines[i].clear()

	for i in range(_sand_particles.size()):
		var s := _sand_particles[i]
		# All sand moves strongly to the right; speed varies by layer
		s["x"] += (_sand_udx * s["speed"] + sandstorm_wind + gust_push) * delta
		s["y"] += _sand_udy * s["speed"] * delta + s["vy"] * delta

		# Recycle when off right edge, above sky, or below ground
		if s["x"] - s["len"] > b.x + b.z + 100.0 \
				or s["y"] < b.y - 40.0 \
				or s["y"] > ground_y + 40.0:
			s = _make_sand_particle(false)
			_sand_particles[i] = s

		_append_sand_line(s)


# =============================================================================
# WIND UPDATE — same horizontal-flow logic as sandstorm
# =============================================================================

func _update_wind(delta: float) -> void:
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var gust_push := _gust_strength * 70.0 * delta

	for i in range(LAYERS): _wind_lines[i].clear()

	for i in range(_wind_particles.size()):
		var s := _wind_particles[i]
		# All wind streaks move strongly to the right; speed varies by layer
		s["x"] += (_wind_udx * s["speed"] + wind_wind_val + gust_push) * delta
		s["y"] += _wind_udy * s["speed"] * delta + s["vy"] * delta

		# Recycle when off right edge, above sky, or below ground
		if s["x"] - s["len"] > b.x + b.z + 100.0 \
				or s["y"] < b.y - 40.0 \
				or s["y"] > ground_y + 40.0:
			s = _make_wind_particle(false)
			_wind_particles[i] = s

		_append_wind_line(s)

func _spawn_splash(sx: float, gy: float, drop_alpha: float, _layer: int) -> void:
	if _drop_rng.randf() > 0.08: return
	_splashes.append({"x": sx, "gy": gy, "t": 0.0, "alpha": drop_alpha * clamp(intensity, 0.3, 0.7)})

func _spawn_hail_bounce(sx: float, gy: float, drop_alpha: float, radius: float) -> void:
	var angle := _drop_rng.randf_range(-PI * 0.6, PI * 0.6)
	_hail_bounces.append({
		"x": sx, "y": gy,
		"vx": cos(angle) * hail_bounce_speed * _drop_rng.randf_range(0.4, 1.0),
		"vy": -hail_bounce_speed * _drop_rng.randf_range(0.3, 0.8),
		"t": 0.0, "alpha": drop_alpha * 0.7, "radius": radius * 0.6,
	})


# =============================================================================
# IN-PLACE CULLING HELPERS — avoids allocating new arrays every frame
# =============================================================================

# Culls expired entries from _splashes in-place. Returns new count.
func _cull_splashes(delta: float) -> int:
	var write: int = 0
	for i in range(_splashes.size()):
		var s := _splashes[i]
		s["t"] += delta
		if s["t"] < splash_duration:
			_splashes[write] = s
			write += 1
	return write

# Culls expired entries from _hail_bounces in-place. Returns new count.
func _cull_hail_bounces(delta: float) -> int:
	var write: int = 0
	for i in range(_hail_bounces.size()):
		var b := _hail_bounces[i]
		b["t"]  += delta
		b["vy"] += hail_bounce_gravity * delta
		b["x"]  += b["vx"] * delta
		b["y"]  += b["vy"] * delta
		if b["t"] < hail_bounce_duration:
			_hail_bounces[write] = b
			write += 1
	return write


# =============================================================================
# DRAW DISPATCH
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func get_wind_force() -> Vector2:
	return Vector2.ZERO
func _get_draw_bounds() -> Vector4:
	return Vector4.ZERO
