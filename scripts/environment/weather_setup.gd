extends "res://scripts/environment/weather_base.gd"

func _ready() -> void:
	# Render above all world nodes (characters, holds, etc.) but below CanvasLayer UI.
	# CanvasLayer UI ignores Node2D z_index entirely, so 100 is safe.
	z_index = 100
	add_to_group("weather_modifier")
	_wall_ref = get_parent() if get_parent().has_method("get_bounds") else null
	_drop_rng.randomize()
	_cache_player_nodes()
	_setup_audio()
	_setup_particle_textures()
	_setup_lightning_audio()
	set_weather(weather)

func _cache_player_nodes() -> void:
	_cached_players.clear()
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(PLAYER_GROUP):
		if node is Node2D:
			_cached_players.append(node)

func _setup_audio() -> void:
	_audio = AudioStreamPlayer.new()
	_audio.name = "RainSFX"
	add_child(_audio)
	if not ResourceLoader.exists(RAIN_SFX_PATH):
		push_warning("WeatherModifier: rain SFX not found at " + RAIN_SFX_PATH)
		return
	_audio.stream    = load(RAIN_SFX_PATH)
	_audio.bus       = "Master"
	_audio.volume_db = -80.0
	_audio.autoplay  = false

func _setup_lightning_audio() -> void:
	_lightning_audio = AudioStreamPlayer.new()
	_lightning_audio.name = "ThunderSFX"
	add_child(_lightning_audio)
	if not ResourceLoader.exists(LIGHTNING_SFX_PATH):
		# push_warning("WeatherModifier: thunder SFX not found at " + LIGHTNING_SFX_PATH)
		return
	_lightning_audio.stream    = load(LIGHTNING_SFX_PATH)
	_lightning_audio.bus       = "Master"
	_lightning_audio.volume_db = -2.0

func _setup_particle_textures() -> void:
	# Pre-generate a small white circle texture for GPU-batched snowflake rendering.
	# This avoids 800+ expensive draw_circle CPU calls each frame.
	var tex_size := 16
	var img := Image.create(tex_size, tex_size, false, Image.FORMAT_RGBA8)
	var centre := Vector2(tex_size * 0.5, tex_size * 0.5)
	var radius := tex_size * 0.5 - 0.5
	for y in range(tex_size):
		for x in range(tex_size):
			var d := Vector2(x, y).distance_to(centre)
			var a := 1.0 - smoothstep(radius - 0.5, radius + 0.5, d)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	_snowflake_tex = ImageTexture.create_from_image(img)

	# Hail texture — slightly different shade (set at runtime)
	_hailstone_tex = _snowflake_tex


# =============================================================================
# WEATHER SWITCHING
# =============================================================================

func set_weather(new_weather: int) -> void:
	weather = new_weather
	_rain_count = 0
	_snow_count = 0
	_rain_x.clear()
	_rain_y.clear()
	_rain_speed.clear()
	_rain_alpha.clear()
	_rain_len.clear()
	_rain_width.clear()
	_rain_wx.clear()
	_rain_layer.clear()
	_snow_x.clear()
	_snow_y.clear()
	_snow_radius.clear()
	_snow_speed.clear()
	_snow_phase.clear()
	_snow_drift.clear()
	_snow_alpha.clear()
	_snow_layer.clear()
	_splashes.clear()
	_hailstones.clear()
	_hail_bounces.clear()
	_sand_particles.clear()
	_wind_particles.clear()
	_lightning_active      = false
	_lightning_bolt_points = []
	_lightning_branches    = []
	_fog_offsets           = []
	_gust_time            = 0.0
	_gust_strength        = 0.0
	_gust_target          = 0.0
	_puddle_alpha         = 0.0
	_puddle_ripple_time   = 0.0
	_lightning_afterglow  = 0.0
	_scene_tint_color     = Color.TRANSPARENT

	for i in range(LAYERS):
		_rain_lines[i].clear()
		_sand_lines[i].clear()
		_wind_lines[i].clear()
		_hail_points[i].clear()
		_hail_radii[i].clear()
		_hail_streaks[i].clear()

	match weather:
		WeatherType.RAIN:
			_cache_rain_angle()
			_init_rain()
			if _audio and _audio.stream and not _audio.playing:
				_audio.volume_db    = -80.0
				_audio.play()
				_audio_fading_in    = true
				_audio_fade_elapsed = 0.0
		WeatherType.SNOW:
			_init_snow()
			if _audio and _audio.playing:
				_audio.stop()
			_audio_fading_in = false
		WeatherType.LIGHTNING:
			_cache_rain_angle()
			_init_lightning()
			_init_rain()
			if _audio and _audio.stream and not _audio.playing:
				_audio.volume_db    = -80.0
				_audio.play()
				_audio_fading_in    = true
				_audio_fade_elapsed = 0.0
		WeatherType.FOG:
			_init_fog()
			if _audio and _audio.playing:
				_audio.stop()
			_audio_fading_in = false
		WeatherType.HAIL:
			_cache_hail_angle()
			_init_hail()
			if _audio and _audio.playing:
				_audio.stop()
			_audio_fading_in = false
		WeatherType.SANDSTORM:
			_cache_sand_angle()
			_init_sandstorm()
			if _audio and _audio.playing:
				_audio.stop()
			_audio_fading_in = false
		WeatherType.WIND:
			_cache_wind_angle()
			_init_wind()
			if _audio and _audio.playing:
				_audio.stop()
			_audio_fading_in = false
		_:  # NONE
			if _audio and _audio.playing:
				_audio.stop()
			_audio_fading_in = false

	queue_redraw()

func _cache_rain_angle() -> void:
	var deg := lightning_rain_angle_deg if weather == WeatherType.LIGHTNING else rain_angle_deg
	var rad := deg_to_rad(deg)
	_rain_udx = sin(rad)
	_rain_udy = cos(rad)

func _cache_hail_angle() -> void:
	var rad := deg_to_rad(hail_angle_deg)
	_hail_udx = sin(rad)
	_hail_udy = cos(rad)

func _cache_sand_angle() -> void:
	# Very shallow angle — sand blows almost horizontally
	var rad := deg_to_rad(sandstorm_angle_deg)
	_sand_udx = cos(rad)   # dominant horizontal component
	_sand_udy = sin(rad)   # tiny downward component

func _cache_wind_angle() -> void:
	# Nearly horizontal airflow
	var rad := deg_to_rad(wind_angle_deg)
	_wind_udx = cos(rad)   # dominant horizontal component
	_wind_udy = sin(rad)   # tiny downward component


# =============================================================================
# RAIN INIT — flat arrays for 600 drops
# =============================================================================

func _init_rain() -> void:
	var density := lightning_rain_density if weather == WeatherType.LIGHTNING else rain_density
	var count   := int(density * clamp(intensity, 0.05, 1.0))
	_rain_count = count
	_rain_x.resize(count)
	_rain_y.resize(count)
	_rain_speed.resize(count)
	_rain_alpha.resize(count)
	_rain_len.resize(count)
	_rain_width.resize(count)
	_rain_wx.resize(count)
	_rain_layer.resize(count)

	var b := _get_draw_bounds()
	var spd := lightning_rain_speed if weather == WeatherType.LIGHTNING else rain_speed
	for i in range(count):
		var layer := _drop_rng.randi() % LAYERS
		var speed_scale = lerp(0.6, 1.0, float(layer) / float(LAYERS - 1))
		var alpha_scale = lerp(0.45, 1.0, float(layer) / float(LAYERS - 1))
		_rain_x[i]      = _drop_rng.randf_range(b.x - 200.0, b.x + b.z + 200.0)
		_rain_y[i]      = _drop_rng.randf_range(b.y, b.y + b.w)
		_rain_speed[i]  = spd * speed_scale * (0.82 + _drop_rng.randf() * 0.36)
		_rain_alpha[i]  = (0.55 + _drop_rng.randf() * 0.45) * alpha_scale
		_rain_len[i]    = rain_streak_len * speed_scale * (0.7 + _drop_rng.randf() * 0.6)
		_rain_width[i]  = lerp(1.0, 2.2, float(layer) / float(LAYERS - 1))
		_rain_wx[i]     = (_drop_rng.randf() - 0.5) * 0.04
		_rain_layer[i]  = layer

	_build_rain_lines()


# =============================================================================
# SNOW INIT — flat arrays for 800 flakes
# =============================================================================

func _init_snow() -> void:
	var count := int(snow_density * clamp(intensity, 0.05, 1.0))
	_snow_count = count
	_snow_x.resize(count)
	_snow_y.resize(count)
	_snow_radius.resize(count)
	_snow_speed.resize(count)
	_snow_phase.resize(count)
	_snow_drift.resize(count)
	_snow_alpha.resize(count)
	_snow_layer.resize(count)

	var b := _get_draw_bounds()
	for i in range(count):
		var layer   := _drop_rng.randi() % LAYERS
		var depth_t := float(layer) / float(LAYERS - 1)
		_snow_x[i]      = _drop_rng.randf_range(b.x - 50.0, b.x + b.z + 50.0)
		_snow_y[i]      = _drop_rng.randf_range(b.y, b.y + b.w)
		_snow_layer[i]  = layer
		_snow_radius[i] = lerp(snow_min_radius * 0.6, snow_max_radius, depth_t) * (0.7 + _drop_rng.randf() * 0.6)
		_snow_speed[i]  = snow_speed * lerp(0.5, 1.0, depth_t) * (0.75 + _drop_rng.randf() * 0.5)
		_snow_phase[i]  = _drop_rng.randf() * TAU
		_snow_drift[i]  = snow_drift_speed * (0.3 + _drop_rng.randf() * 0.7)
		_snow_alpha[i]  = (0.30 + _drop_rng.randf() * 0.35) * lerp(0.45, 1.0, depth_t)


# =============================================================================
# LIGHTNING INIT
# =============================================================================

func _init_lightning() -> void:
	_lightning_active   = false
	_lightning_timer    = _drop_rng.randf_range(0.5, 2.0)
	_lightning_interval = _lightning_timer

func _trigger_lightning_strike() -> void:
	var b := _get_draw_bounds()
	var bolt_x := _drop_rng.randf_range(b.x + b.z * 0.1, b.x + b.z * 0.9)
	var top_y  := b.y
	var bot_y  := b.y + b.w * _drop_rng.randf_range(0.5, 0.95)

	_lightning_bolt_points = _generate_bolt(
		Vector2(bolt_x, top_y),
		Vector2(bolt_x + _drop_rng.randf_range(-60.0, 60.0), bot_y),
		lightning_segments)

	_lightning_branches = []
	for i in range(1, _lightning_bolt_points.size() - 1):
		if _drop_rng.randf() < lightning_branch_chance * intensity:
			var branch_len := int(lightning_segments * _drop_rng.randf_range(0.25, 0.55))
			var branch_dir := Vector2(_drop_rng.randf_range(-1.0, 1.0), _drop_rng.randf_range(0.4, 1.0)).normalized()
			var branch_end := _lightning_bolt_points[i] + branch_dir * (bot_y - top_y) * 0.35
			_lightning_branches.append(_generate_bolt(_lightning_bolt_points[i], branch_end, branch_len))

	_lightning_active      = true
	_lightning_bolt_timer  = lightning_bolt_duration
	_lightning_flash_timer = lightning_flash_duration
	_lightning_afterglow   = 1.0

	if _lightning_audio and _lightning_audio.stream:
		var gust_pitch_offset := _gust_strength * 0.08
		_lightning_audio.pitch_scale = _drop_rng.randf_range(0.85, 1.15) + gust_pitch_offset
		_lightning_audio.play()

func _generate_bolt(start: Vector2, end: Vector2, segments: int) -> Array[Vector2]:
	return WeatherParticles.generate_bolt(_drop_rng, start, end, segments, lightning_jitter)


# =============================================================================
# FOG INIT
# =============================================================================

func _init_fog() -> void:
	_fog_offsets.resize(fog_layers)
	for i in range(fog_layers):
		_fog_offsets[i] = _drop_rng.randf_range(0.0, 2000.0)


# =============================================================================
# HAIL INIT / STONE FACTORY
# =============================================================================

func _init_hail() -> void:
	var count := int(hail_density * clamp(intensity, 0.05, 1.0))
	_hailstones.resize(count)
	for i in range(count): _hailstones[i] = _make_hailstone(true)
	_rebuild_hail_packed()

func _make_hailstone(spread: bool) -> Dictionary:
	return WeatherParticles.make_hailstone(_drop_rng, _get_draw_bounds(), LAYERS,
		hail_min_radius, hail_max_radius, hail_speed, spread)

func _rebuild_hail_packed() -> void:
	for i in range(LAYERS):
		_hail_points[i].clear()
		_hail_radii[i].clear()
		_hail_streaks[i].clear()
	for s in _hailstones: _append_hail_stone(s)

func _append_hail_stone(s: Dictionary) -> void:
	var layer: int = s["layer"]
	_hail_points[layer].append(Vector2(s["x"], s["y"]))
	_hail_radii[layer].append(s["radius"])
	var streak_len = s["radius"] * 2.5
	_hail_streaks[layer].append(Vector2(s["x"], s["y"]))
	_hail_streaks[layer].append(Vector2(s["x"] - _hail_udx * streak_len, s["y"] - _hail_udy * streak_len))


# =============================================================================
# SANDSTORM INIT / PARTICLE FACTORY
# =============================================================================

func _init_sandstorm() -> void:
	var count := int(sandstorm_density * clamp(intensity, 0.05, 1.0))
	_sand_particles.resize(count)
	for i in range(count):
		_sand_particles[i] = _make_sand_particle(true)
	_rebuild_sand_packed()

func _make_sand_particle(spread: bool) -> Dictionary:
	return WeatherParticles.make_sand_particle(_drop_rng, _get_draw_bounds(), LAYERS,
		sandstorm_min_len, sandstorm_max_len, sandstorm_speed, spread)

func _rebuild_sand_packed() -> void:
	for i in range(LAYERS): _sand_lines[i].clear()
	for s in _sand_particles: _append_sand_line(s)

func _append_sand_line(s: Dictionary) -> void:
	var layer: int = s["layer"]
	var sx: float  = s["x"]
	var sy: float  = s["y"]
	var slen: float = s["len"]
	_sand_lines[layer].append(Vector2(sx, sy))
	_sand_lines[layer].append(Vector2(sx - _sand_udx * slen, sy - _sand_udy * slen))


# =============================================================================
# WIND INIT / PARTICLE FACTORY — same physics as sandstorm, no sand
# =============================================================================

func _init_wind() -> void:
	var count := int(wind_density * clamp(intensity, 0.05, 1.0))
	_wind_particles.resize(count)
	for i in range(count):
		_wind_particles[i] = _make_wind_particle(true)
	_rebuild_wind_packed()

func _make_wind_particle(spread: bool) -> Dictionary:
	return WeatherParticles.make_wind_particle(_drop_rng, _get_draw_bounds(), LAYERS,
		wind_min_len, wind_max_len, wind_speed, spread)

func _rebuild_wind_packed() -> void:
	for i in range(LAYERS): _wind_lines[i].clear()
	for s in _wind_particles: _append_wind_line(s)

func _append_wind_line(s: Dictionary) -> void:
	var layer: int = s["layer"]
	var sx: float  = s["x"]
	var sy: float  = s["y"]
	var slen: float = s["len"]
	_wind_lines[layer].append(Vector2(sx, sy))
	_wind_lines[layer].append(Vector2(sx - _wind_udx * slen, sy - _wind_udy * slen))


# =============================================================================
# BUILD RAIN LINES (in-place, no alloc)
# =============================================================================

# Fills the pre-allocated _rain_lines arrays from current flat particle data.
# Single-pass: pre-size to max capacity, fill directly, then truncate unused.
# This avoids a separate counting pass over all particles every frame.
func _build_rain_lines() -> void:
	var max_verts := _rain_count * 2
	for i in range(LAYERS):
		_rain_lines[i].resize(max_verts)
		_rain_write_idx[i] = 0

	var dx := _rain_udx
	var dy := _rain_udy
	for i in range(_rain_count):
		var layer: int = _rain_layer[i]
		var idx := _rain_write_idx[layer]
		var sx := _rain_x[i]
		var sy := _rain_y[i]
		var slen := _rain_len[i]
		var lines := _rain_lines[layer]
		var pos := idx * 2
		lines[pos]     = Vector2(sx, sy)
		lines[pos + 1] = Vector2(sx - dx * slen, sy - dy * slen)
		_rain_write_idx[layer] = idx + 1

	# Truncate each layer to actual used vertex count
	for i in range(LAYERS):
		var used := _rain_write_idx[i] * 2
		if _rain_lines[i].size() > used:
			_rain_lines[i].resize(used)


# =============================================================================
# PROCESS — runs every frame; rain is kept smooth at 60 fps
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func _get_draw_bounds() -> Vector4:
	return Vector4.ZERO
