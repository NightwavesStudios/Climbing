extends "res://scripts/climbing/dynamic_wall_runtime.gd"

func _draw() -> void:
	if not wall_valid: return
	var rb := _weather_blend_current

	_draw_sky()
	_draw_atmospheric_haze()
	if _env.get("has_stars", false) and rb < 0.85: _draw_stars()
	if _env.get("has_sun", false) and rb < 0.85: _draw_sun()
	if _env.get("has_moon", false) and rb < 0.85: _draw_moon()
	if _env.get("has_mountains", false): _draw_mountains()
	if _env.get("has_city", false): _draw_city_silhouette()
	_draw_fog()
	if _env.get("has_gym_interior", false): _draw_gym_interior()
	if _env.get("has_scaffold", false): _draw_scaffold()
	_draw_clouds()
	if use_polygon_mode and control_points.size() >= 3: _draw_polygon_wall()
	else:                                               _draw_rectangle_wall()
	_draw_wall_depth_shading()
	_draw_wall_tonal_outline()
	if rb < 0.80:  # skip material texture when weather nearly opaque
		_draw_wall_material_texture()
	if current_environment == "ice" and _env.get("has_ice_sheen", false) and rb < 0.85:
		_draw_ice_wall_sheen()
	if show_bolt_holes:
		if use_polygon_mode and control_points.size() >= 3: draw_bolt_holes_on_polygon()
		else:                                               draw_bolt_holes(wall_min, wall_max)
	if is_granite and not use_polygon_mode and rb < 0.80: draw_granite_texture()
	if ground_enabled: _draw_ground()
	if is_in_editor and use_polygon_mode and control_points.size() > 0: _draw_control_points()
	if is_in_editor and edit_mode and use_polygon_mode:                  _draw_edge_highlights()

# ─────────────────────────────────────────────────────────────────────────────
# SKY
# ─────────────────────────────────────────────────────────────────────────────

func _draw_sky() -> void:
	var bl    := _bg_left()
	var br    := _bg_right()
	var st    := _bg_top()
	var sw    := br - bl
	var rb    := _get_weather_blend()
	var ctop  := _rain_lerp_color(_env.get("sky_top",    background_color),                "sky_top",    rb)
	var choriz := _rain_lerp_color(_env.get("sky_horizon", background_color.lightened(0.15)),"sky_horizon",rb)
	var total_h := ground_y - st

	# ── Upper atmosphere (darken zenith for natural depth) ──────────────────
	# Rayleigh scattering makes the sky darker at the zenith and brighter
	# near the horizon during the day; at night the gradient inverts slightly.
	var dayness := clampf((ctop.r + ctop.g + ctop.b) * 0.6, 0.0, 1.0)
	for i in 8:
		var t0 := float(i)     / 8.0
		var t1 := float(i + 1) / 8.0
		var f0 := t0 * t0 * (1.0 - t0 * 0.15)
		var f1 := t1 * t1 * (1.0 - t1 * 0.15)
		_draw_grad_quad(bl, st + t0 * total_h, sw, st + t1 * total_h,
			ctop.lerp(choriz, f0), ctop.lerp(choriz, f1))

	# ── Subtle zenith darkening band (daytime only) ─────────────────────────
	if dayness > 0.15:
		var zenith_strength := dayness * 0.06
		for i in 3:
			var t0 := float(i) / 3.0
			var t1 := float(i + 1) / 3.0
			var fade0 := (1.0 - t0) * zenith_strength
			var fade1 := (1.0 - t1) * zenith_strength
			_draw_grad_quad(bl, st + t0 * total_h * 0.18, sw, st + t1 * total_h * 0.18,
				Color(ctop.r - fade0, ctop.g - fade0 * 0.6, ctop.b, ctop.a),
				Color(ctop.r - fade1, ctop.g - fade1 * 0.6, ctop.b, ctop.a))

	draw_rect(Rect2(Vector2(bl, ground_y), Vector2(sw, 99999.0)), choriz, true)

# ─────────────────────────────────────────────────────────────────────────────
# ATMOSPHERIC HAZE
# ─────────────────────────────────────────────────────────────────────────────

func _draw_atmospheric_haze() -> void:
	## Soft atmospheric haze layer — mimics suspended particles scattering
	## light near the horizon.  Gives depth and a "breathing" atmosphere to
	## every environment, just like the painterly clouds.
	var bl  := _bg_left()
	var br  := _bg_right()
	var sw  := br - bl
	var rb  := _get_weather_blend()
	var choriz := _rain_lerp_color(_env.get("sky_horizon", background_color.lightened(0.15)), "sky_horizon", rb)

	# ── Warm haze band (sunlight scattering off particles) ──────────────────
	# A soft golden/pink horizon glow that fades upward.
	var haze_warmth := 0.08 * (1.0 - rb * 0.3)
	if _env.get("has_sun", false):
		var sc: Color = _env.get("sun_color", Color(1.0, 0.95, 0.70))
		var warm := Color(
			choriz.r * 0.5 + sc.r * 0.5,
			choriz.g * 0.5 + sc.g * 0.3,
			choriz.b * 0.5,
			haze_warmth)
		for i in 3:
			var t0 := float(i) / 3.0
			var t1 := float(i + 1) / 3.0
			var a0 := haze_warmth * (1.0 - t0 * t0 * 0.85)
			var a1 := haze_warmth * (1.0 - t1 * t1 * 0.85)
			_draw_grad_quad(bl, ground_y - (1.0 - t0) * 220.0, sw, ground_y - (1.0 - t1) * 220.0,
				Color(warm.r, warm.g, warm.b, a0), Color(warm.r, warm.g, warm.b, a1))
	else:
		# Moonlight/night — cooler, subtler haze
		var cool := Color(
			choriz.r * 0.6, choriz.g * 0.6, choriz.b * 0.8,
			haze_warmth * 0.6)
		for i in 3:
			var t0 := float(i) / 3.0
			var t1 := float(i + 1) / 3.0
			_draw_grad_quad(bl, ground_y - (1.0 - t0) * 160.0, sw, ground_y - (1.0 - t1) * 160.0,
				Color(cool.r, cool.g, cool.b, cool.a * (1.0 - t0 * t0 * 0.7)),
				Color(cool.r, cool.g, cool.b, cool.a * (1.0 - t1 * t1 * 0.7)))

	# ── Distant blue-light scattering layer ─────────────────────────────────
	# A very faint blue-ish veil over the far distance (like Rayleigh scatter)
	var scatter_strength := 0.04 * (1.0 - rb * 0.5)
	if dayness_internal() > 0.3:
		var scatter := Color(0.55, 0.70, 0.95, scatter_strength)
		for i in 4:
			var t0 := float(i) / 4.0
			var t1 := float(i + 1) / 4.0
			_draw_grad_quad(bl, ground_y - (1.0 - t0) * 320.0, sw, ground_y - (1.0 - t1) * 320.0,
				Color(scatter.r, scatter.g, scatter.b, scatter.a * (1.0 - t0 * 0.5)),
				Color(scatter.r, scatter.g, scatter.b, scatter.a * (1.0 - t1 * 0.5)))

func dayness_internal() -> float:
	var ctop: Color = _env.get("sky_top", Color(0.2, 0.4, 0.7))
	return clampf((ctop.r + ctop.g + ctop.b) * 0.6, 0.0, 1.0)

# ─────────────────────────────────────────────────────────────────────────────
# CELESTIAL
# ─────────────────────────────────────────────────────────────────────────────

func _draw_stars() -> void:
	var bl := _bg_left(); var br := _bg_right(); var st := _bg_top()
	var sw := br - bl
	var rb := _get_weather_blend()
	for i in 50:
		var ss     := (_scenery_seed ^ 0xBEEF) + i * 17
		var bright := (0.5 + _hf(ss + 2) * 0.5) * (1.0 - rb)
		var tw     := 0.7 + 0.3 * sin(_cloud_time * (1.5 + _hf(ss + 4) * 3.0) + float(i))
		draw_circle(Vector2(bl + _hf(ss) * sw, st + _hf(ss+1) * (ground_y - st - 80.0)),
					1.0 + _hf(ss + 3) * 1.8, Color(1.0, 1.0, 1.0, bright * tw * 0.85))

func _draw_sun() -> void:
	var bl := _bg_left(); var br := _bg_right(); var st := _bg_top()
	var sx := bl + (br - bl) * 0.78
	var sy := st + 180.0
	var sc : Color = _env.get("sun_color", Color(1.0,0.95,0.70))
	var fade := 1.0 - _get_weather_blend()
	for gi in 8:
		draw_circle(Vector2(sx, sy), 45.0 + float(gi) * 28.0,
					Color(sc.r, sc.g, sc.b, (0.05 - float(gi) * 0.005) * fade))
	draw_circle(Vector2(sx, sy), 45.0, Color(sc.r, sc.g, sc.b, sc.a * fade))
	draw_circle(Vector2(sx, sy), 32.0, Color(1.0, 1.0, 0.97, fade * 0.9))

func _draw_moon() -> void:
	var bl := _bg_left(); var br := _bg_right(); var st := _bg_top()
	var mx := bl + (br - bl) * 0.72
	var my := st + 220.0
	var mr := 36.0
	for gi in 5:
		draw_circle(Vector2(mx, my), mr + float(gi) * 20.0, Color(0.7,0.75,0.9, 0.04))
	draw_circle(Vector2(mx, my), mr, Color(0.88, 0.90, 0.95, 1.0))
	draw_circle(Vector2(mx + mr*0.35, my - mr*0.1), mr * 0.82, _env.get("sky_top", Color(0.02,0.02,0.08)))
	for ci in 4:
		var cs := 6000 + ci * 37
		draw_circle(Vector2(mx - mr*0.3 + _hf(cs)*mr*0.5, my - mr*0.2 + _hf(cs+1)*mr*0.4),
					2.0 + _hf(cs+2)*4.0, Color(0.70,0.72,0.78,0.35))

# ─────────────────────────────────────────────────────────────────────────────
# MOUNTAINS  —  painterly, with atmospheric perspective, snow caps & ridge detail
# ─────────────────────────────────────────────────────────────────────────────

func _draw_mountains() -> void:
	var bl := _bg_left(); var br := _bg_right()
	var rb  := _get_weather_blend()
	var hs : Color = _rain_lerp_color(_env.get("sky_horizon", background_color), "sky_horizon", rb)
	var ht : Color = _rain_lerp_color(_env.get("sky_top",     background_color), "sky_top",     rb)
	var choriz := hs

	# ── Atmospheric perspective: further layers (higher index) get MORE sky
	# colour blended in, mimicking how air scatters light over distance.
	var mtn_colors_arr: Array = _env.get("mtn_colors", [])

	var layer_configs := [
		# [base_y_offset, min_h, max_h, segs, atmos_persp_strength, seed]
		{ "by": -60.0, "min": 240.0, "max": 600.0, "segs": 30, "atmos": 0.55, "seed": 0x0A1B2C },
		{ "by": -40.0, "min": 200.0, "max": 500.0, "segs": 28, "atmos": 0.47, "seed": 0x2C3D4E },
		{ "by": -20.0, "min": 160.0, "max": 420.0, "segs": 25, "atmos": 0.40, "seed": 0x1A2B3C },
	]

	# Extra layers for menu_sunset
	if current_environment == "menu_sunset":
		layer_configs.append_array([
			{ "by": -120.0, "min": 280.0, "max": 680.0, "segs": 110, "atmos": 0.65, "seed": 0x111222 },
			{ "by": -70.0,  "min": 200.0, "max": 520.0, "segs": 95,  "atmos": 0.50, "seed": 0x333444 },
		])

	var crest_data: Array[Dictionary] = []
	var li := 0
	for lc in layer_configs:
		var base_col := hs.lerp(ht, lc["atmos"]).darkened(lerpf(0.05, 0.20, lc["atmos"] * 0.5))
		if not mtn_colors_arr.is_empty() and li < mtn_colors_arr.size():
			base_col = mtn_colors_arr[li] as Color
		li += 1
		var count   := int(lc["segs"])
		var step    := (br - bl) / float(count)
		var pts     := PackedVector2Array()
		var crests  := PackedVector2Array()  # crest-point positions for snow caps

		pts.append(Vector2(bl, ground_y + lc["by"] + 500.0))
		for i in count + 1:
			var h0: float = _hf(int(lc["seed"])+(i-1)*7) * (lc["max"] - lc["min"]) + lc["min"]
			var h1: float = _hf(int(lc["seed"])+i*7)     * (lc["max"] - lc["min"]) + lc["min"]
			var h2: float = _hf(int(lc["seed"])+(i+1)*7) * (lc["max"] - lc["min"]) + lc["min"]
			var y: float  = ground_y + lc["by"] - (h0*0.2 + h1*0.6 + h2*0.2)
			var x: float  = bl + i * step
			pts.append(Vector2(x, y))
			crests.append(Vector2(x, y))
		pts.append(Vector2(br, ground_y + lc["by"] + 500.0))

		_safe_draw_polygon(pts, base_col)

		# ── Snow caps on high peaks (only for non-city, non-ice already has sheen)
		if current_environment != "building":
			_draw_mountain_snow_caps(crests, base_col, choriz, rb)

		# ── Subtle ridge shadow for depth ──────────────────────────────────
		_draw_mountain_ridge_shadows(crests, base_col, choriz, rb)

		# Store for the foreground haze step below
		crest_data.append({ "crests": crests, "color": base_col, "atmos": lc["atmos"] })

	# ── Foreground atmospheric haze over mountain base ──────────────────────
	var sw := br - bl
	_draw_grad_quad(bl, ground_y - 40.0, sw, ground_y - 10.0,
		Color(choriz.r, choriz.g, choriz.b, 0.14 * (1.0 - rb * 0.4)),
		Color(choriz.r, choriz.g, choriz.b, 0.40 * (1.0 - rb * 0.4)))

	# ── Closest two hill layers (no snow, more silhouette) ──────────────────
	var front_configs := [
		{ "by": -5.0, "min": 90.0, "max": 230.0, "segs": 18, "seed": 0x4D5E6F, "dark": 0.22 },
		{ "by":  0.0, "min": 40.0, "max": 110.0, "segs": 15, "seed": 0x7F8A9B, "dark": 0.38 },
	]
	for lc in front_configs:
		var front_col := choriz.darkened(lc["dark"])
		if not mtn_colors_arr.is_empty() and li < mtn_colors_arr.size():
			front_col = mtn_colors_arr[li] as Color
		li += 1
		var count   := int(lc["segs"])
		var step    := (br - bl) / float(count)
		var pts     := PackedVector2Array()
		pts.append(Vector2(bl, ground_y + lc["by"] + 500.0))
		for i in count + 1:
			var h0: float = _hf(int(lc["seed"])+(i-1)*7) * (lc["max"] - lc["min"]) + lc["min"]
			var h1: float = _hf(int(lc["seed"])+i*7)     * (lc["max"] - lc["min"]) + lc["min"]
			var h2: float = _hf(int(lc["seed"])+(i+1)*7) * (lc["max"] - lc["min"]) + lc["min"]
			pts.append(Vector2(bl + i * step, ground_y + lc["by"] - (h0*0.2 + h1*0.6 + h2*0.2)))
		pts.append(Vector2(br, ground_y + lc["by"] + 500.0))
		_safe_draw_polygon(pts, front_col)

func _draw_mountain_snow_caps(crests: PackedVector2Array, base_col: Color,
							   sky_horiz: Color, weather_blend: float) -> void:
	## Paints small snow/ice highlights on the highest peaks of a mountain layer.
	if weather_blend > 0.7: return  # too stormy to see snow
	var snow_col := Color(0.92, 0.94, 0.98, 0.55 * (1.0 - weather_blend * 0.5))
	snow_col = snow_col.lerp(sky_horiz.lightened(0.3), 0.15)  # tint with sky
	snow_col = snow_col.lerp(base_col, 0.30)  # ground-tint for integration

	for i in range(1, crests.size() - 1):
		var p  := crests[i]
		var pp := crests[i - 1]
		var pn := crests[i + 1]

		# Only snow on actual peaks (higher than both neighbours)
		if p.y >= pp.y or p.y >= pn.y: continue

		var prominence: float = (min(pp.y, pn.y) - p.y) / 200.0  # how much this peak juts out
		if prominence < 0.08: continue  # too gentle

		var cap_w: float = 12.0 + prominence * 40.0
		var cap_h: float = 6.0  + prominence * 18.0
		var spread := clampf(prominence * 1.5, 0.3, 1.0)

		# Snow cap: a small semi-transparent triangle/oval on the peak
		_draw_soft_puff(p.x, p.y - cap_h * 0.2, cap_w * spread, cap_h,
			Color(snow_col.r, snow_col.g, snow_col.b, snow_col.a * minf(prominence * 2.0, 0.7)), 0.5)

		# Right-side accumulation (wind-blown look)
		_draw_soft_puff(p.x + cap_w * 0.15, p.y - cap_h * 0.1, cap_w * 0.4, cap_h * 0.5,
			Color(snow_col.r, snow_col.g, snow_col.b, snow_col.a * 0.35), 0.4)

func _draw_mountain_ridge_shadows(crests: PackedVector2Array, base_col: Color,
								   _sky_horiz: Color, weather_blend: float) -> void:
	## Subtle shadow lines on right-facing slopes — suggests 3D ridge structure
	## with minimal draw overhead.  Left-facing slopes catch the (implied) light.
	if weather_blend > 0.6: return
	var shadow_col := base_col.darkened(0.12)
	shadow_col.a = 0.20

	for i in range(1, crests.size()):
		var p0 := crests[i - 1]
		var p1 := crests[i]
		var dx := p1.x - p0.x
		var dy := p1.y - p0.y

		# Right-facing slope = shadow (light comes from upper-left)
		if dy > 2.0 and dx > 0:
			var steepness := clampf(dy / (absf(dx) + 1.0), 0.0, 3.0)
			var alpha := minf(steepness * 0.07, 0.22)
			draw_line(p0, p1, Color(shadow_col.r, shadow_col.g, shadow_col.b, alpha), 1.8, true)

# ─────────────────────────────────────────────────────────────────────────────
# CITY SILHOUETTE
# ─────────────────────────────────────────────────────────────────────────────

func _draw_city_silhouette() -> void:
	var bl  := _bg_left(); var br := _bg_right()
	var rb  := _get_weather_blend()
	var tod : int = _env.get("city_time", 0)

	var sil_colors: Array
	match tod:
		1: sil_colors = [Color(0.10,0.08,0.16),Color(0.16,0.12,0.22),
						  Color(0.24,0.16,0.24),Color(0.34,0.20,0.22)]
		2: sil_colors = [Color(0.04,0.04,0.09),Color(0.06,0.06,0.13),
						  Color(0.09,0.09,0.17),Color(0.13,0.13,0.20)]
		_: sil_colors = [Color(0.50,0.54,0.60),Color(0.40,0.44,0.52),
						  Color(0.30,0.34,0.42),Color(0.20,0.24,0.32)]
	for i in sil_colors.size():
		sil_colors[i] = (sil_colors[i] as Color).lerp(Color(0.18,0.20,0.24), rb * 0.4)

	var layer_configs := [
		[0.72,100.0,280.0, 55.0, 95.0,0xA1B2C3],
		[0.62,150.0,360.0, 65.0,120.0,0xD4E5F6],
		[0.50,200.0,460.0, 85.0,160.0,0x3C4D5E],
		[0.36,250.0,580.0,100.0,200.0,0x7F8A9B],
	]
	var win_warm := Color(1.00,0.86,0.48,0.55)
	var win_cool := Color(0.82,0.90,1.00,0.50)
	var lit_prob: float = [0.0, 0.38, 0.68][tod]

	for li in layer_configs.size():
		var lc: Array = layer_configs[li]
		var h_min     := float(lc[1]); var h_max := float(lc[2])
		var w_min     := float(lc[3]); var w_max := float(lc[4])
		var seed_base := int(lc[5]) ^ _scenery_seed
		var col       : Color = sil_colors[li]
		var x := bl; var bldg_idx := 0

		while x < br + w_max:
			var bs  := seed_base + bldg_idx * 31
			var bw  := w_min + _hf(bs)     * (w_max - w_min)
			var bh  := h_min + _hf(bs + 1) * (h_max - h_min)
			var bx  := x + (_hf(bs + 2) - 0.5) * 20.0
			draw_rect(Rect2(bx, ground_y - bh, bw, bh), col, true)
			draw_rect(Rect2(bx, ground_y - bh, 2.5, bh), Color(col.r+0.07,col.g+0.07,col.b+0.08,col.a*0.55), true)

			if _hf(bs+9) > 0.58:
				var sbw := bw*(0.52+_hf(bs+10)*0.32); var sbh := bh*(0.07+_hf(bs+11)*0.13)
				draw_rect(Rect2(bx+(bw-sbw)*0.5, ground_y-bh-sbh, sbw, sbh), col.darkened(0.06), true)
				draw_rect(Rect2(bx+(bw-sbw)*0.5, ground_y-bh-sbh, sbw, 1.5), Color(col.r+0.10,col.g+0.10,col.b+0.12,0.40), true)

			if _hf(bs+5) > 0.72:
				var ah := 10.0+_hf(bs+6)*22.0
				var ax := bx+bw*(0.38+_hf(bs+7)*0.24)
				draw_line(Vector2(ax,ground_y-bh), Vector2(ax,ground_y-bh-ah), col.darkened(0.10), 1.2)
				if tod == 2 and ah > 28.0:
					var blink := sin(_cloud_time*1.2+float(bldg_idx)*2.3)
					draw_circle(Vector2(ax,ground_y-bh-ah), 2.8, Color(1.0,0.18,0.10, clampf((blink+1.0)*0.5*0.85,0.0,0.85)))

			if li >= 2 and lit_prob > 0.0:
				var win_rows := int(bh/20.0); var win_cols := int(bw/16.0)
				for wr in win_rows:
					for wc in win_cols:
						var ws  := bs+wr*97+wc*31
						if _hf(ws) > lit_prob: continue
						var wlit := (win_warm if _hf(ws+5)>0.42 else win_cool)
						var hv   := (_hf(ws+6)-0.5)*0.10
						wlit = Color(clampf(wlit.r+hv,0,1),clampf(wlit.g-hv*0.3,0,1),clampf(wlit.b-hv*0.5,0,1),wlit.a*(0.75+_hf(ws+7)*0.30))
						draw_rect(Rect2(bx+4.0+wc*16.0, ground_y-bh+7.0+wr*20.0, 7.0, 9.0), wlit, true)
						if tod == 2:
							draw_rect(Rect2(bx+5.0+wc*16.0, ground_y-bh+8.0+wr*20.0, 5.0, 7.0), Color(wlit.r,wlit.g,wlit.b,wlit.a*0.40), true)

			x = bx + bw + _hf(bs+8)*25.0
			bldg_idx += 1

	if tod == 2:
		var sw := br - bl
		for gi in 3:
			draw_rect(Rect2(bl, ground_y-float(gi)*12.0-6.0, sw, 14.0), Color(0.55,0.60,0.90,0.018*(1.0-float(gi)/3.0)), true)

# ─────────────────────────────────────────────────────────────────────────────
# CLOUDS
# ─────────────────────────────────────────────────────────────────────────────

func _draw_clouds() -> void:
	var rb := _get_weather_blend()
	var cc : Color = _rain_lerp_color(_env.get("cloud_color", Color(1,1,1)), "cloud_color",  rb)
	var sc : Color = _rain_lerp_color(_env.get("cloud_shadow",Color(0.78,0.84,0.92)), "cloud_shadow", rb)
	if cc.a < 0.02: return
	if rb > 0.15: _draw_overcast_layer(rb, cc)
	for layer in CLOUD_LAYERS:
		for c in _clouds:
			if c["layer"] != layer: continue
			var ba := minf(c["alpha"] * cc.a * (1.0 + rb * 0.4), 0.55)

			var warmth := 1.0 + float(layer) * 0.05 + rb * 0.08
			var top_col := Color(
				minf(cc.r * warmth, 1.0), minf(cc.g * warmth, 1.0), cc.b, ba * 0.92)
			var bot_col := Color(
				cc.r * 0.82, cc.g * 0.80, minf(cc.b * 1.15, 1.0), ba * 0.78)
			var shadow_col := Color(sc.r, sc.g, sc.b, ba * 0.38)

			_draw_painterly_cloud(c["x"], c["y"], c["sx"], c["sy"],
				top_col, bot_col, shadow_col, c["seed"], layer, rb)

func _draw_overcast_layer(blend: float, cc: Color) -> void:
	var bl   := _bg_left(); var br := _bg_right(); var st := _bg_top()
	var sw   := br - bl
	var h    := blend * BACKGROUND_EXPANSION * 0.55
	var base := st
	for i in 6:
		var t0 := float(i)/6.0; var t1 := float(i+1)/6.0
		_draw_grad_quad(bl, base+t0*h, sw, base+t1*h,
			Color(cc.r,cc.g,cc.b, lerp(blend*0.65,0.0,t0*t0)),
			Color(cc.r,cc.g,cc.b, lerp(blend*0.65,0.0,t1*t1)))

func _draw_painterly_cloud(cx: float, cy: float, sx: float, sy: float,
						   top_col: Color, bot_col: Color, shadow: Color,
						   cseed: int, _layer: int, rb: float = 0.0) -> void:
	var rym := 1.0 + rb * 0.30

	_draw_soft_puff(cx - sx * 0.04, cy + sy * 0.32 * rym, sx * 0.90, sy * 0.50 * rym, shadow, 0.55)
	_draw_soft_puff(cx, cy, sx * 0.92, sy * 0.78 * rym, top_col, 0.65)
	_draw_soft_puff(cx, cy + sy * 0.08 * rym, sx * 0.86, sy * 0.52 * rym, bot_col, 0.50)

	var offsets := [
		Vector2(0.0,     -0.50),
		Vector2(-0.18,  -0.38), Vector2(0.18,  -0.38),
		Vector2(-0.28,   -0.22), Vector2(0.28,   -0.22),
	]
	var sizes := [
		0.42, 0.34, 0.34, 0.36, 0.36,
	]
	var is_top := [
		true,  true,  true,  true,  true,
	]

	for pi in offsets.size():
		var wob: Vector2 = Vector2(
			(_hf(cseed + pi * 7) - 0.50) * sx * 0.14,
			(_hf(cseed + pi * 7 + 3) - 0.50) * sy * 0.16 * rym)
		var px: float = cx + offsets[pi].x * sx + wob.x
		var py: float = cy + offsets[pi].y * sy * rym + wob.y
		var psx: float = sx * sizes[pi]
		var psy: float = sy * (sizes[pi] + 0.18) * rym

		var puff_col: Color = top_col if is_top[pi] else bot_col
		var alpha_mod: float = 0.70 if is_top[pi] else 0.60

		_draw_soft_puff(px, py, psx, psy, puff_col, alpha_mod)

func _draw_soft_puff(cx: float, cy: float, rx: float, ry: float,
					 color: Color, density: float) -> void:
	if rx < 1.5 or ry < 1.5 or color.a < 0.005: return
	var a: float = color.a * density
	# Soft, whisper-light cloud puffs — outer halo fades to denser core
	_draw_oval(cx, cy, rx * 1.05, ry * 1.05, Color(color.r, color.g, color.b, a * 0.08))
	_draw_oval(cx, cy, rx * 0.75, ry * 0.75, Color(color.r, color.g, color.b, a * 0.22))
	_draw_oval(cx, cy, rx * 0.40, ry * 0.40, Color(color.r, color.g, color.b, a * 0.55))

func _draw_oval(cx: float, cy: float, rx: float, ry: float, color: Color) -> void:
	if rx < 0.5 or ry < 0.5: return
	var pts := PackedVector2Array()
	for i in 8:
		var a := (float(i)/8.0)*TAU
		pts.append(Vector2(cx+cos(a)*rx, cy+sin(a)*ry))
	_safe_draw_polygon(pts, color)

# ─────────────────────────────────────────────────────────────────────────────
# FOG
# ─────────────────────────────────────────────────────────────────────────────

func _draw_fog() -> void:
	var rb := _get_weather_blend()
	var fc : Color = _rain_lerp_color(_env.get("fog_color",Color(0,0,0,0)),"fog_color",rb)
	if fc.a < 0.01: return
	var bl := _bg_left(); var br := _bg_right(); var st := _bg_top()
	var sw := br - bl
	var total_h := (ground_y + 99999.0) - st
	for i in 3:
		var t0 := float(i)/3.0; var t1 := float(i+1)/3.0
		_draw_grad_quad(bl, st+t0*total_h, sw, st+t1*total_h,
			Color(fc.r,fc.g,fc.b, fc.a*(1.0-t0*0.65)),
			Color(fc.r,fc.g,fc.b, fc.a*(1.0-t1*0.65)))

# ─────────────────────────────────────────────────────────────────────────────
# GYM INTERIOR
# ─────────────────────────────────────────────────────────────────────────────

# --- Forward declarations for methods defined in the child layer ---
func _draw_gym_interior() -> void:
	pass
func _draw_scaffold() -> void:
	pass
func _draw_rectangle_wall() -> void:
	pass
func _draw_polygon_wall() -> void:
	pass
func _draw_wall_material_texture() -> void:
	pass
func _draw_ice_wall_sheen() -> void:
	pass
func _draw_wall_depth_shading() -> void:
	pass
func _draw_wall_tonal_outline() -> void:
	pass
func _draw_ground() -> void:
	pass
func draw_bolt_holes(_start_pos: Vector2, _end_pos: Vector2) -> void:
	pass
func draw_bolt_holes_on_polygon() -> void:
	pass
func draw_granite_texture() -> void:
	pass
func _draw_edge_highlights() -> void:
	pass
func _draw_control_points() -> void:
	pass
func _draw_grad_quad(x: float, y0: float, w: float, y1: float, c_top: Color, c_bot: Color) -> void:
	pass
func _safe_draw_polygon(pts: PackedVector2Array, color: Color) -> void:
	pass
func _hf(v: int) -> float:
	return 0.0
