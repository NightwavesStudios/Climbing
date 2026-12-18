extends "res://scripts/environment/menu_background_runtime.gd"

func _draw_sky(vp: Rect2, pal: Dictionary) -> void:
	var top   : Color = pal["sky_top"]
	var horiz : Color = pal["sky_horiz"]

	var ground_y := vp.size.y * 0.82
	var bands    := 12
	var total_h  := ground_y
	for i in bands:
		var t0 := float(i)     / float(bands)
		var t1 := float(i + 1) / float(bands)
		var f0 := t0 * t0
		var f1 := t1 * t1
		var c0 := top.lerp(horiz, f0)
		var c1 := top.lerp(horiz, f1)
		_draw_vgrad(0.0, t0 * total_h, vp.size.x, t1 * total_h, c0, c1)

	# ── Atmospheric haze band (warm scattering near horizon) ──────────────
	var dayness := clampf((top.r + top.g + top.b) * 0.5, 0.0, 1.0)
	if dayness > 0.15:
		var sc: Color = pal.get("sun", Color(1.0, 0.95, 0.70))
		if sc.r + sc.g + sc.b > 0.05:
			var warm := Color(
				horiz.r * 0.4 + sc.r * 0.6,
				horiz.g * 0.5 + sc.g * 0.3,
				horiz.b * 0.6,
				0.08)
			for i in 6:
				var t0 := float(i) / 6.0
				var t1 := float(i + 1) / 6.0
				var a0 := 0.08 * (1.0 - t0 * t0 * 0.85)
				var a1 := 0.08 * (1.0 - t1 * t1 * 0.85)
				_draw_vgrad(0.0, ground_y - (1.0 - t0) * 180.0, vp.size.x,
					ground_y - (1.0 - t1) * 180.0,
					Color(warm.r, warm.g, warm.b, a1),
					Color(warm.r, warm.g, warm.b, a0))
		# Blue Rayleigh scatter veil
		var scatter := Color(0.50, 0.68, 0.92, 0.035)
		for i in 4:
			var t0 := float(i) / 4.0
			var t1 := float(i + 1) / 4.0
			_draw_vgrad(0.0, ground_y - (1.0 - t0) * 320.0, vp.size.x,
				ground_y - (1.0 - t1) * 320.0,
				Color(scatter.r, scatter.g, scatter.b, scatter.a * (1.0 - t0 * 0.5)),
				Color(scatter.r, scatter.g, scatter.b, scatter.a * (1.0 - t1 * 0.5)))
	else:
		# Night/moon haze — cooler, subtler
		var cool := Color(horiz.r * 0.4, horiz.g * 0.4, horiz.b * 0.7, 0.04)
		for i in 4:
			var t0 := float(i) / 4.0
			var t1 := float(i + 1) / 4.0
			_draw_vgrad(0.0, ground_y - (1.0 - t0) * 150.0, vp.size.x,
				ground_y - (1.0 - t1) * 150.0,
				Color(cool.r, cool.g, cool.b, cool.a * (1.0 - t0 * 0.6)),
				Color(cool.r, cool.g, cool.b, cool.a * (1.0 - t1 * 0.6)))

	# Below horizon fill
	draw_rect(Rect2(0.0, ground_y, vp.size.x, vp.size.y - ground_y + 10.0), horiz, true)

# ─────────────────────────────────────────────────────────────────────────────
# STARS
# ─────────────────────────────────────────────────────────────────────────────

func _draw_stars(vp: Rect2, pal: Dictionary) -> void:
	var night_t := 0.0
	# Stars fade in after t=0.62 and before t=0.10
	if _cycle_t > 0.65:
		night_t = clampf((_cycle_t - 0.65) / 0.10, 0.0, 1.0)
	elif _cycle_t < 0.08:
		night_t = clampf((0.08 - _cycle_t) / 0.08, 0.0, 1.0)
	if night_t < 0.02: return

	var sky_top : Color = pal["sky_top"]
	for i in 50:
		var ss  := (_scenery_seed ^ 0xBEEF) + i * 17
		var sx  := _hf(ss)     * vp.size.x
		var sy  := _hf(ss + 1) * vp.size.y * 0.70
		var br  := (0.45 + _hf(ss + 2) * 0.55) * night_t
		var sz  := 0.8 + _hf(ss + 3) * 1.6
		var tw  := 0.72 + 0.28 * sin(_cloud_time * (1.4 + _hf(ss + 4) * 2.8) + float(i))
		# Only draw against dark sky
		if sky_top.v > 0.35: continue
		draw_circle(Vector2(sx, sy), sz, Color(1.0, 0.98, 0.95, br * tw))

# ─────────────────────────────────────────────────────────────────────────────
# SUN
# ─────────────────────────────────────────────────────────────────────────────

func _draw_sun(vp: Rect2, pal: Dictionary) -> void:
	var sc  : Color = pal["sun"]
	if sc.r + sc.g + sc.b < 0.01: return

	# Sun traces a parabolic arc — rises from the left horizon, arcs higher
	# across the sky, and sets off the right horizon. Once it leaves the
	# viewport it disappears — no wrapping back into the screen.
	var horizon_y := vp.size.y * 0.82

	# Map _cycle_t to a 0→1 progress from dawn to sunset (t=0.02→0.58).
	var rise_t: float = 0.02
	var set_t:  float = 0.58
	var progress := clampf((_cycle_t - rise_t) / (set_t - rise_t), 0.0, 1.0)

	# Horizontal: far left off-screen → far right off-screen
	var sx := -vp.size.x * 0.25 + progress * vp.size.x * 1.5

	# Vertical: parabolic arc peaking mid-way, much higher than before.
	var arc_amplitude := vp.size.y * 0.70
	var sy := horizon_y - arc_amplitude * sin(progress * PI)

	# Clip — vanish once fully outside the viewport (no re-entry).
	var sun_radius := 800.0  # accounts for the wide glow texture
	if sx + sun_radius < 0.0 or sx - sun_radius > vp.size.x: return
	if sy + sun_radius < 0.0: return

	# ── Sun glow — soft texture-based halo around the disc ───────────────────
	var center := Vector2(sx, sy)
	var gs := 256.0  # glow texture size (px)

	# 1. Massive atmospheric halo — huge, barely visible, pure white
	draw_texture_rect(SUN_GLOW, Rect2(center - Vector2.ONE * gs * 2.5, Vector2.ONE * gs * 5.0), false, Color(1.0, 1.0, 1.0, 0.030 * sc.a))
	# 2. Outer warm glow — tinted with sun colour
	draw_texture_rect(SUN_GLOW, Rect2(center - Vector2.ONE * gs * 1.25, Vector2.ONE * gs * 2.5), false, Color(sc.r, sc.g, sc.b, 0.07 * sc.a))
	# 3. Inner bright glow — tighter, brighter
	draw_texture_rect(SUN_GLOW, Rect2(center - Vector2.ONE * gs * 0.5, Vector2.ONE * gs * 1.0), false, Color(min(sc.r * 1.3, 1.0), min(sc.g * 1.3, 1.0), min(sc.b * 1.3, 1.0), 0.20 * sc.a))

	# ── Sun disc — crisp yellow core ────────────────────────────────────────
	draw_circle(Vector2(sx, sy), 48.0, Color(sc.r, sc.g, sc.b, sc.a))

# ─────────────────────────────────────────────────────────────────────────────
# MOON
# ─────────────────────────────────────────────────────────────────────────────

func _draw_moon(vp: Rect2, pal: Dictionary) -> void:
	var sky_top : Color = pal["sky_top"]
	var night_t := 0.0
	if _cycle_t > 0.65:
		night_t = clampf((_cycle_t - 0.65) / 0.12, 0.0, 1.0)
	elif _cycle_t < 0.10:
		night_t = clampf((0.10 - _cycle_t) / 0.10, 0.0, 1.0)
	if night_t < 0.02: return

	var mx := vp.size.x * 0.72
	var my := vp.size.y * 0.18
	var mr := 34.0
	for gi in range(3):
		draw_circle(Vector2(mx, my), mr + float(gi) * 18.0, Color(0.72, 0.78, 0.92, 0.035 * night_t))
	draw_circle(Vector2(mx, my), mr, Color(0.88, 0.90, 0.96, night_t))
	draw_circle(Vector2(mx + mr * 0.34, my - mr * 0.10), mr * 0.82, sky_top)
	for ci in range(4):
		var cs := 6100 + ci * 41
		draw_circle(
			Vector2(mx - mr * 0.28 + _hf(cs) * mr * 0.48, my - mr * 0.18 + _hf(cs+1) * mr * 0.38),
			1.8 + _hf(cs + 2) * 3.8, Color(0.68, 0.70, 0.76, 0.32 * night_t))

# ─────────────────────────────────────────────────────────────────────────────
# MOUNTAINS  (4 layers, parallax-shifted)
# ─────────────────────────────────────────────────────────────────────────────

# --- Forward declarations for methods defined in the child layer ---
func _draw_vgrad(x: float, y0: float, w: float, y1: float, c_top: Color, c_bot: Color) -> void:
	pass
func _hf(v: int) -> float:
	return 0.0
