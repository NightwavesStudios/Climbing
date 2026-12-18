extends "res://scripts/environment/weather_update.gd"

func _draw() -> void:
	if _blend < 0.01: return
	match weather:
		WeatherType.RAIN:
			_draw_rain_fog()
			_draw_rain_streaks()
			_draw_splashes()
			_draw_puddles()
			_draw_scene_overlay()
		WeatherType.SNOW:
			_draw_snow_fog()
			_draw_snowflakes()
			_draw_snow_accumulation()
			_draw_scene_overlay()
		WeatherType.LIGHTNING:
			_draw_lightning_flash()
			_draw_rain_fog()
			_draw_rain_streaks()
			_draw_splashes()
			_draw_lightning_bolt()
			_draw_lightning_afterglow()
			_draw_puddles()
			_draw_scene_overlay()
		WeatherType.FOG:
			_draw_fog_ambient()
			_draw_fog_layers()
			_draw_fog_ground()
			_draw_fog_vignette()
			_draw_scene_overlay()
		WeatherType.HAIL:
			_draw_hail_fog()
			_draw_hailstones()
			_draw_hail_bounces()
			_draw_splashes()
			_draw_puddles()
			_draw_scene_overlay()
		WeatherType.SANDSTORM:
			_draw_sandstorm()
			_draw_scene_overlay()
		WeatherType.WIND:
			_draw_wind()
			_draw_scene_overlay()
		WeatherType.NONE:
			pass


# =============================================================================
# RAIN DRAW
# =============================================================================

func _draw_rain_streaks() -> void:
	for layer in range(LAYERS):
		var lines := _rain_lines[layer]
		if lines.size() < 2: continue
		var alpha_scale = lerp(0.45, 1.0, float(layer) / float(LAYERS - 1))
		var a = 0.75 * alpha_scale * _blend * intensity
		if a < 0.02: continue
		draw_multiline(
			lines,
			Color(rain_color.r, rain_color.g, rain_color.b, a),
			lerp(1.0, 2.2, float(layer) / float(LAYERS - 1)))

func _draw_splashes() -> void:
	var rc := Color(rain_color.r + 0.10, rain_color.g + 0.05, rain_color.b + 0.03)
	for s in _splashes:
		var t_norm = clamp(s["t"] / splash_duration, 0.0, 1.0)
		var ring_r  = t_norm * splash_radius * 2.2
		var ring_a  = (1.0 - t_norm) * s["alpha"] * _blend * 0.55
		if ring_r > 0.3 and ring_a > 0.01:
			_draw_ellipse_ring(s["x"], s["gy"], ring_r, ring_r * 0.28, ring_a, rc, 1.0)

func _draw_ellipse_ring(cx: float, cy: float, rx: float, ry: float,
						alpha: float, color: Color, line_w: float) -> void:
	if rx < 0.5 or ry < 0.5 or alpha < 0.01: return
	const STEPS := 14
	var pts := PackedVector2Array()
	pts.resize(STEPS + 1)
	for i in range(STEPS + 1):
		var angle := (float(i) / float(STEPS)) * TAU
		pts[i] = Vector2(cx + cos(angle) * rx, cy + sin(angle) * ry)
	draw_polyline(pts, Color(color.r, color.g, color.b, alpha), line_w, true)

# Single non-overlapping gradient quad helper (used by multiple weather types)
func _draw_grad_quad(x: float, y0: float, w: float, y1: float, c_top: Color, c_bot: Color) -> void:
	var tl := Vector2(x,     y0); var tr_ := Vector2(x + w, y0)
	var br := Vector2(x + w, y1); var bl := Vector2(x,     y1)
	draw_polygon(PackedVector2Array([tl, tr_, br]), PackedColorArray([c_top, c_top, c_bot]))
	draw_polygon(PackedVector2Array([tl, br, bl]), PackedColorArray([c_top, c_bot, c_bot]))

func _draw_rain_fog() -> void:
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var total_h  := ground_y - b.y + 300.0
	var w        := b.z

	# Single full-height gradient — no overlapping bands
	var haze_top = lerp(0.0, 0.10, intensity * _blend)
	var haze_bot = lerp(0.0, 0.35, intensity * _blend)
	_draw_grad_quad(b.x, b.y, w, b.y + total_h,
		Color(0.08, 0.11, 0.18, haze_top),
		Color(0.10, 0.14, 0.22, haze_bot))

	# Ground mist — single gradient strip
	var mist_max_a = lerp(0.0, 0.20, intensity * _blend)
	var mist_h     = lerp(30.0, 110.0, intensity)
	_draw_grad_quad(b.x, ground_y - mist_h, w, ground_y,
		Color(0.55, 0.64, 0.78, 0.0),
		Color(0.55, 0.64, 0.78, mist_max_a))


# =============================================================================
# SNOW DRAW — draw_circle for natural-looking flakes
# =============================================================================

func _draw_snow_fog() -> void:
	var b  := _get_draw_bounds()
	# Single gradient top-to-bottom — no overlapping bands
	var a0 = lerp(0.0, 0.0,  intensity * _blend)
	var a1 = lerp(0.0, 0.10, intensity * _blend)
	_draw_grad_quad(b.x, b.y, b.z, b.y + b.w,
		Color(snow_fog_color_top.r, snow_fog_color_top.g, snow_fog_color_top.b, a0),
		Color(snow_fog_color_mid.r, snow_fog_color_mid.g, snow_fog_color_mid.b, a1))

func _draw_snowflakes() -> void:
	var count := _snow_count
	if count == 0: return
	var a = _blend * intensity
	if a < 0.02: return
	var color := Color(snow_color.r, snow_color.g, snow_color.b, 0.60 * a)
	var tex := _snowflake_tex
	# Batch all snowflakes using GPU-friendly draw_texture_rect instead of CPU draw_circle
	for i in range(count):
		var r := _snow_radius[i] * 2.0
		var sz := Vector2(r, r)
		var pos := Vector2(_snow_x[i] - r * 0.5, _snow_y[i] - r * 0.5)
		draw_texture_rect(tex, Rect2(pos, sz), false, color)

func _draw_snow_accumulation() -> void:
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var strip_h  = snow_accum_height * clamp(intensity, 0.2, 1.0)
	_draw_grad_quad(b.x, ground_y - strip_h, b.z, ground_y,
		Color(snow_color.r, snow_color.g, snow_color.b, 0.0),
		Color(snow_color.r, snow_color.g, snow_color.b, snow_accum_alpha * _blend * intensity))


# =============================================================================
# LIGHTNING DRAW
# =============================================================================

func _draw_lightning_flash() -> void:
	if _lightning_flash_timer <= 0.0: return
	var b   := _get_draw_bounds()
	var t   = clamp(_lightning_flash_timer / lightning_flash_duration, 0.0, 1.0)
	draw_rect(Rect2(b.x, b.y, b.z, b.w),
		Color(lightning_flash_color.r, lightning_flash_color.g, lightning_flash_color.b,
			  t * t * 0.55 * _blend * intensity))

func _draw_lightning_bolt() -> void:
	if not _lightning_active or _lightning_bolt_points.size() < 2: return
	var t     = clamp(_lightning_bolt_timer / lightning_bolt_duration, 0.0, 1.0)
	var alpha = t * _blend * intensity
	_draw_bolt_path(_lightning_bolt_points,
		Color(lightning_glow_color.r, lightning_glow_color.g, lightning_glow_color.b, alpha * 0.5),
		lightning_glow_width)
	_draw_bolt_path(_lightning_bolt_points,
		Color(lightning_bolt_color.r, lightning_bolt_color.g, lightning_bolt_color.b, alpha),
		lightning_bolt_width)
	for branch in _lightning_branches:
		if branch.size() < 2: continue
		_draw_bolt_path(branch,
			Color(lightning_glow_color.r, lightning_glow_color.g, lightning_glow_color.b, alpha * 0.25),
			lightning_glow_width * 0.6)
		_draw_bolt_path(branch,
			Color(lightning_bolt_color.r, lightning_bolt_color.g, lightning_bolt_color.b, alpha * 0.65),
			lightning_bolt_width * 0.55)

func _draw_bolt_path(pts: Array[Vector2], color: Color, width: float) -> void:
	draw_polyline(PackedVector2Array(pts), color, width, true)


# =============================================================================
# FOG DRAW — multi-layer bands + ambient darkening + ground strip + vignettes
# =============================================================================

func _draw_fog_ambient() -> void:
	var b := _get_draw_bounds()
	# Full-screen padded ambient fog
	draw_rect(Rect2(b.x - 500, b.y - 500, b.z + 1000, b.w + 1000),
		Color(fog_color.r * 0.85, fog_color.g * 0.85, fog_color.b * 0.85,
			  fog_ambient_darken * _blend * intensity))

func _draw_fog_layers() -> void:
	if _fog_offsets.is_empty(): return
	var b        := _get_draw_bounds()
	var y_cursor := b.y
	for i in range(fog_layers):
		var layer_h    = b.w * fog_layer_heights[i % fog_layer_heights.size()]
		var base_alpha = fog_layer_alphas[i % fog_layer_alphas.size()] * _blend * intensity
		var offset     := fmod(_fog_offsets[i], b.z + 400.0)
		for tile in range(2):
			var tile_x := b.x - 200.0 + offset + float(tile) * (b.z + 400.0) - (b.z + 400.0)
			var mid_a  = base_alpha * (0.6 + 0.4 * sin(_time * 0.3 + float(i) * 1.7))
			_draw_grad_quad(tile_x, y_cursor, b.z + 400.0, y_cursor + layer_h * 0.5,
				Color(fog_color.r, fog_color.g, fog_color.b, 0.0),
				Color(fog_color.r, fog_color.g, fog_color.b, mid_a))
			_draw_grad_quad(tile_x, y_cursor + layer_h * 0.5, b.z + 400.0, y_cursor + layer_h,
				Color(fog_color.r, fog_color.g, fog_color.b, mid_a),
				Color(fog_color.r, fog_color.g, fog_color.b, 0.0))
		y_cursor += layer_h * 0.55

func _draw_fog_ground() -> void:
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var strip_h  = fog_ground_height * clamp(intensity, 0.2, 1.0)
	_draw_grad_quad(b.x, ground_y - strip_h, b.z, ground_y,
		Color(fog_color.r, fog_color.g, fog_color.b, 0.0),
		Color(fog_color.r, fog_color.g, fog_color.b, fog_ground_alpha * _blend * intensity))

func _draw_fog_vignette() -> void:
	var b  := _get_draw_bounds()
	var va := fog_vignette_alpha * _blend * intensity
	var vw := b.z * 0.22
	var vc := Color(fog_color.r * 0.6, fog_color.g * 0.6, fog_color.b * 0.6)
	_draw_grad_quad(b.x, b.y, vw, b.y + b.w,
		Color(vc.r, vc.g, vc.b, va), Color(vc.r, vc.g, vc.b, 0.0))
	_draw_grad_quad(b.x + b.z - vw, b.y, vw, b.y + b.w,
		Color(vc.r, vc.g, vc.b, 0.0), Color(vc.r, vc.g, vc.b, va))


# =============================================================================
# HAIL DRAW — draw_circle for natural stones
# =============================================================================

func _draw_hail_fog() -> void:
	var b    := _get_draw_bounds()
	var haze = lerp(0.0, 0.12, intensity * _blend)
	# Single flat rect — no gradient overlap
	draw_rect(Rect2(b.x, b.y, b.z, b.w),
		Color(hail_fog_color.r, hail_fog_color.g, hail_fog_color.b, haze * 0.4))

func _draw_hailstones() -> void:
	var tex := _hailstone_tex
	for layer in range(LAYERS):
		var pts     := _hail_points[layer]
		var rads    := _hail_radii[layer]
		var streaks := _hail_streaks[layer]
		if pts.is_empty(): continue
		var depth_t := float(layer) / float(LAYERS - 1)
		var a       = lerp(0.55, 0.90, depth_t) * _blend * intensity
		if a < 0.02: continue
		var color        := Color(hail_color.r, hail_color.g, hail_color.b, a)
		var streak_color := Color(hail_color.r, hail_color.g, hail_color.b, a * 0.45)
		# GPU-batched hailstone rendering via cached texture
		for j in range(pts.size()):
			var r := rads[j] * 2.0
			var sz := Vector2(r, r)
			var pos := Vector2(pts[j].x - r * 0.5, pts[j].y - r * 0.5)
			draw_texture_rect(tex, Rect2(pos, sz), false, color)
		if streaks.size() >= 2:
			draw_multiline(streaks, streak_color, rads[0] * 0.5)

func _draw_hail_bounces() -> void:
	for bc in _hail_bounces:
		var t_norm = clamp(bc["t"] / hail_bounce_duration, 0.0, 1.0)
		var a      = (1.0 - t_norm) * bc["alpha"] * _blend
		if a < 0.02: continue
		draw_circle(Vector2(bc["x"], bc["y"]), bc["radius"],
			Color(hail_impact_color.r, hail_impact_color.g, hail_impact_color.b, a))


# =============================================================================
# SANDSTREAM DRAW  — everything in one method for clarity and efficiency
# =============================================================================

func _draw_sandstorm() -> void:
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var total_h  := ground_y - b.y
	var blend    := _blend * intensity

	# ── 1. Full-sky amber haze — ONE flat rect, no overlapping bands ──────────
	draw_rect(Rect2(b.x, b.y, b.z, total_h + 300.0),
		Color(sandstorm_haze_color.r, sandstorm_haze_color.g, sandstorm_haze_color.b,
			  sandstorm_haze_alpha * blend))

	# ── 2. Horizon darkening — single gradient, denser near ground ───────────
	_draw_grad_quad(b.x, b.y, b.z, b.y + total_h,
		Color(sandstorm_haze_color.r * 0.6, sandstorm_haze_color.g * 0.5, sandstorm_haze_color.b * 0.2, 0.0),
		Color(sandstorm_haze_color.r * 0.6, sandstorm_haze_color.g * 0.5, sandstorm_haze_color.b * 0.2, 0.30 * blend))

	# ── 3. Dense ground-level dust roll — single gradient strip ──────────────
	var gh   = sandstorm_ground_h * clamp(intensity, 0.3, 1.0)
	_draw_grad_quad(b.x, ground_y - gh, b.z, ground_y,
		Color(sandstorm_haze_color.r, sandstorm_haze_color.g, sandstorm_haze_color.b, 0.0),
		Color(sandstorm_haze_color.r * 0.8, sandstorm_haze_color.g * 0.65, sandstorm_haze_color.b * 0.25,
			  sandstorm_ground_alpha * blend))

	# ── 4. Sand streaks — batched per layer with draw_multiline ──────────────
	for layer in range(LAYERS):
		if _sand_lines[layer].size() < 2: continue
		var depth_t := float(layer) / float(LAYERS - 1)
		var a = lerp(0.18, 0.55, depth_t) * blend
		if a < 0.02: continue
		var line_w = lerp(0.7, 1.8, depth_t)
		draw_multiline(
			_sand_lines[layer],
			Color(sandstorm_color.r, sandstorm_color.g, sandstorm_color.b, a),
			line_w)

	# ── 5. Edge vignette — left side slightly darker (wind source) ────────────
	var vw := b.z * 0.18
	var vc := Color(sandstorm_haze_color.r * 0.55, sandstorm_haze_color.g * 0.40,
					sandstorm_haze_color.b * 0.15)
	_draw_grad_quad(b.x, b.y, vw, b.y + total_h + 300.0,
		Color(vc.r, vc.g, vc.b, 0.22 * blend), Color(vc.r, vc.g, vc.b, 0.0))
	_draw_grad_quad(b.x + b.z - vw, b.y, vw, b.y + total_h + 300.0,
		Color(vc.r, vc.g, vc.b, 0.0), Color(vc.r, vc.g, vc.b, 0.14 * blend))


# =============================================================================
# WIND DRAW — just faint air streaks, no haze, no ground dust
# =============================================================================

func _draw_wind() -> void:
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var total_h  := ground_y - b.y
	var blend    := _blend * intensity

	# ── 1. Subtle horizon greying — very faint, just a touch of overcast ─────
	_draw_grad_quad(b.x, b.y, b.z, b.y + total_h,
		Color(wind_sky_top.r, wind_sky_top.g, wind_sky_top.b, 0.0),
		Color(wind_sky_horizon.r * 0.6, wind_sky_horizon.g * 0.6, wind_sky_horizon.b * 0.6, 0.08 * blend))

	# ── 2. Faint ground-level wind band — visible gusts near the surface ──────
	var gh = wind_ground_h * clamp(intensity, 0.3, 1.0)
	_draw_grad_quad(b.x, ground_y - gh, b.z, ground_y,
		Color(wind_color.r, wind_color.g, wind_color.b, 0.0),
		Color(wind_color.r * 0.7, wind_color.g * 0.75, wind_color.b * 0.8, 0.12 * blend))

	# ── 3. Wind streaks — batched per layer with draw_multiline ──────────────
	for layer in range(LAYERS):
		if _wind_lines[layer].size() < 2: continue
		var depth_t := float(layer) / float(LAYERS - 1)
		var a = lerp(0.12, 0.30, depth_t) * blend
		if a < 0.02: continue
		var line_w = lerp(0.5, 1.5, depth_t)
		draw_multiline(
			_wind_lines[layer],
			Color(wind_color.r, wind_color.g, wind_color.b, a),
			line_w)


# =============================================================================
# ATMOSPHERIC OVERLAYS — puddles, afterglow, scene tint
# =============================================================================

func _draw_puddles() -> void:
	# Rainwater pooling at ground level — subtle reflective shimmer
	if _puddle_alpha < 0.005 or _blend < 0.02:
		return
	var b        := _get_draw_bounds()
	var ground_y := _get_ground_y()
	var a := _puddle_alpha * _blend
	if a < 0.005: return

	# Ground-level pooling strip
	var pool_h: float = lerp(4.0, 20.0, a / PUDDLE_MAX_ALPHA)
	var ripple: float = sin(_puddle_ripple_time * 2.0) * 0.15 + sin(_puddle_ripple_time * 3.7) * 0.10

	# Main puddle band — dark reflective blue-grey
	var base_col := Color(0.12, 0.16, 0.25, a * 0.5)
	_draw_grad_quad(b.x, ground_y - pool_h, b.z, ground_y,
		Color(base_col.r, base_col.g, base_col.b, 0.0),
		Color(base_col.r, base_col.g, base_col.b, a * 0.5))

	# Highlight shimmer on top of puddles
	var shimmer_a := a * 0.15 * (0.6 + 0.4 * ripple)
	if shimmer_a > 0.01:
		draw_rect(Rect2(b.x, ground_y - pool_h * 0.4, b.z, pool_h * 0.4),
			Color(0.70, 0.80, 0.95, shimmer_a))

func _draw_lightning_afterglow() -> void:
	# Brief residual illumination after a lightning flash fades
	if _lightning_afterglow <= 0.01 or _blend < 0.02:
		return
	var b   := _get_draw_bounds()
	var a   := _lightning_afterglow * _blend * intensity * 0.06
	if a < 0.005: return
	draw_rect(Rect2(b.x, b.y, b.z, b.w),
		Color(lightning_flash_color.r, lightning_flash_color.g, lightning_flash_color.b, a))

func _draw_scene_overlay() -> void:
	# Very subtle full-scene atmospheric tint that blends weather
	# color into the environment for a unified mood.
	if _scene_tint_color.a < 0.005:
		return
	var b := _get_draw_bounds()
	draw_rect(Rect2(b.x - 500, b.y - 500, b.z + 1000, b.w + 1000), _scene_tint_color)


# =============================================================================
# PUBLIC API
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func _get_draw_bounds() -> Vector4:
	return Vector4.ZERO
