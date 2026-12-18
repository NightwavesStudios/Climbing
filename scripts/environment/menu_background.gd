extends "res://scripts/environment/menu_background_sky.gd"
class_name MenuBackground

func _draw_mountains(vp: Rect2, pal: Dictionary) -> void:
	var mtn : Array  = pal["mtn_layers"]
	var ground_y     := vp.size.y * 0.82
	var w            := vp.size.x
	var horiz        : Color = pal["sky_horiz"]
	var sky_t        : Color = pal["sky_top"]

	# Layer configs: [base_y_frac, min_h, max_h, segs, parallax_frac, seed_xor, atmos_persp]
	var layers := [
		[0.78, 200.0, 520.0, 30,  0.04, 0x0A1B2C, 0.55],
		[0.80, 140.0, 360.0, 28,  0.08, 0x1A2B3C, 0.40],
		[0.81,  80.0, 210.0, 24,  0.14, 0x4D5E6F, 0.25],
		[0.82,  38.0, 100.0, 18,  0.20, 0x7F8A9B, 0.10],
	]

	for li in layers.size():
		var lc: Array = layers[li]
		var base_y := vp.size.y * float(lc[0])
		var px_off := _parallax_offset.x * float(lc[4])
		var col    : Color = mtn[li] if li < mtn.size() else Color(0.15, 0.15, 0.20)
		# ── Atmospheric perspective: blend the mountain colour with the sky ──
		var atmos := float(lc[6])
		col = col.lerp(sky_t.lerp(horiz, 0.5), atmos * 0.4)

		var left   := -200.0 + px_off
		var right  := w + 200.0 + px_off
		var count  := int(lc[3])
		var step   := (right - left) / float(count)
		var min_h2 := float(lc[1]); var max_h2 := float(lc[2])

		# Compute crest points to find peaks for snow caps
		var crest_pts := PackedVector2Array()
		for i in count + 1:
			var h0 := _hf(_scenery_seed ^ int(lc[5]) + (i-1)*7) * (max_h2 - min_h2) + min_h2
			var h1 := _hf(_scenery_seed ^ int(lc[5]) + i*7)     * (max_h2 - min_h2) + min_h2
			var h2 := _hf(_scenery_seed ^ int(lc[5]) + (i+1)*7) * (max_h2 - min_h2) + min_h2
			crest_pts.append(Vector2(left + i * step, base_y - (h0*0.2 + h1*0.6 + h2*0.2)))

		# Draw the mountain layer
		var pts  := PackedVector2Array()
		var cols := PackedColorArray()
		var min_y3 := INF
		for cp in crest_pts:
			if cp.y < min_y3: min_y3 = cp.y
		var crest_range := maxf(base_y - min_y3, 1.0)

		pts.append(Vector2(left, base_y + 600.0))
		cols.append(col)
		for i in crest_pts.size():
			pts.append(crest_pts[i])
			var height_t := (base_y - crest_pts[i].y) / crest_range
			var fade := height_t * 0.35
			cols.append(Color(col.r, col.g, col.b, col.a * (1.0 - fade)))
		pts.append(Vector2(right, base_y + 600.0))
		cols.append(col)
		if _polygon_valid(pts):
			draw_polygon(pts, cols)

		# ── Snow caps on high peaks ──────────────────────────────────────
		if li <= 1:  # only further layers get snow
			var snow_col := Color(0.90, 0.93, 0.97, 0.45)
			snow_col = snow_col.lerp(horiz.lightened(0.2), 0.15)
			for i in range(1, crest_pts.size() - 1):
				var p  := crest_pts[i]
				var pp := crest_pts[i - 1]
				var pn := crest_pts[i + 1]
				if p.y >= pp.y or p.y >= pn.y: continue
				var prominence: float = (min(pp.y, pn.y) - p.y) / 180.0
				if prominence < 0.10: continue
				var cap_w: float = 10.0 + prominence * 35.0
				var cap_h: float = 5.0  + prominence * 16.0
				var spread: float = clampf(prominence * 1.5, 0.3, 1.0)
				_draw_soft_puff(p.x, p.y - cap_h * 0.2, cap_w * spread, cap_h,
					Color(snow_col.r, snow_col.g, snow_col.b, snow_col.a * minf(prominence * 2.0, 0.6)), 0.5)
				# Wind-drift accumulation
				_draw_soft_puff(p.x + cap_w * 0.15, p.y - cap_h * 0.1, cap_w * 0.35, cap_h * 0.4,
					Color(snow_col.r, snow_col.g, snow_col.b, snow_col.a * 0.3), 0.4)

	# Broad atmospheric haze — softens mountain crests into the sky
	_draw_vgrad(0.0, ground_y - 280.0, w, ground_y - 40.0,
		Color(sky_t.r * 0.5 + horiz.r * 0.5, sky_t.g * 0.5 + horiz.g * 0.5, sky_t.b * 0.5 + horiz.b * 0.5, 0.0),
		Color(horiz.r, horiz.g, horiz.b, 0.18))
	# Richer horizon haze
	_draw_vgrad(0.0, ground_y - 40.0, w, ground_y + 10.0,
		Color(horiz.r, horiz.g, horiz.b, 0.18),
		Color(horiz.r, horiz.g, horiz.b, 0.44))
	_draw_vgrad(0.0, ground_y + 10.0, w, ground_y + 40.0,
		Color(horiz.r, horiz.g, horiz.b, 0.44),
		Color(horiz.r, horiz.g, horiz.b, 0.0))

func _draw_hill_layer(left: float, right: float, base_y: float,
					  min_h: float, max_h: float, segs: int,
					  color: Color, hill_seed: int) -> void:
	## Draws mountain silhouette with a soft vertex gradient so the crest
	## fades gently into the sky, matching the painterly cloud style.
	if segs < 1 or right <= left: return
	var step := (right - left) / float(segs)

	# Compute crest points first to find the peak range
	var crest_pts := PackedVector2Array()
	var min_y: float = INF
	for i in segs + 1:
		var h0 := _hf(hill_seed + (i - 1) * 7) * (max_h - min_h) + min_h
		var h1 := _hf(hill_seed + i       * 7) * (max_h - min_h) + min_h
		var h2 := _hf(hill_seed + (i + 1) * 7) * (max_h - min_h) + min_h
		var y := base_y - (h0 * 0.2 + h1 * 0.6 + h2 * 0.2)
		crest_pts.append(Vector2(left + i * step, y))
		if y < min_y: min_y = y

	var pts  := PackedVector2Array()
	var cols := PackedColorArray()
	var crest_range := maxf(base_y - min_y, 1.0)

	# Bottom-left (fully opaque)
	pts.append(Vector2(left, base_y + 600.0))
	cols.append(color)

	# Crest points with vertical fade: higher up = more transparent
	for i in crest_pts.size():
		pts.append(crest_pts[i])
		var height_t := (base_y - crest_pts[i].y) / crest_range
		var fade := height_t * 0.35
		cols.append(Color(color.r, color.g, color.b, color.a * (1.0 - fade)))

	# Bottom-right (fully opaque)
	pts.append(Vector2(right, base_y + 600.0))
	cols.append(color)

	if _polygon_valid(pts):
		draw_polygon(pts, cols)

# ─────────────────────────────────────────────────────────────────────────────
# CLOUDS
# ─────────────────────────────────────────────────────────────────────────────

func _draw_clouds(pal: Dictionary) -> void:
	var cc : Color = pal["cloud"]
	if cc.a < 0.02: return

	var sc : Color = Color(cc.r * 0.68, cc.g * 0.65, cc.b * 0.70, cc.a * 0.42)

	for layer in CLOUD_LAYERS:
		for c in _clouds:
			if c["layer"] != layer: continue
			var ba: float = minf(c["alpha"] * cc.a, 0.90)

			var cloud_col := Color(cc.r, cc.g, cc.b, ba)
			var shadow_col := Color(sc.r, sc.g, sc.b, ba * 0.40)

			# Subtle top warmer / bottom cooler variation based on layer
			var warmth := 1.0 + float(layer) * 0.06
			var top_tint := Color(
				minf(cloud_col.r * warmth, 1.0),
				minf(cloud_col.g * warmth, 1.0),
				cloud_col.b,
				ba * 0.92)
			var bot_tint := Color(
				cloud_col.r * 0.85,
				cloud_col.g * 0.82,
				minf(cloud_col.b * 1.12, 1.0),
				ba * 0.80)

			_draw_painterly_cloud(c["x"], c["y"], c["sx"], c["sy"],
								  top_tint, bot_tint, shadow_col, c["seed"], layer)

func _draw_painterly_cloud(cx: float, cy: float, sx: float, sy: float,
						   top_col: Color, bot_col: Color, shadow: Color,
						   cseed: int, _layer: int) -> void:
	## Soft painterly cumulus cloud built from layered soft puffs.
	# ── Shadow base ────────────────────────────────────────────────────────
	_draw_soft_puff(cx - sx * 0.04, cy + sy * 0.32, sx * 0.90, sy * 0.50, shadow, 0.55)

	# ── Main body puff (wider, flatter base) ──────────────────────────────
	_draw_soft_puff(cx, cy, sx * 0.92, sy * 0.78, top_col, 0.65)
	_draw_soft_puff(cx, cy + sy * 0.08, sx * 0.86, sy * 0.52, bot_col, 0.50)

	# ── Sub-puff layout: natural cumulus cluster (reduced for perf) ──────
	var offsets := [
		Vector2(0.0,     -0.50),
		Vector2(-0.18,  -0.38), Vector2(0.18,  -0.38),
		Vector2(-0.28,   -0.22), Vector2(0.28,   -0.22),
		Vector2(-0.40,   -0.06), Vector2(0.40,   -0.06),
	]
	var sizes := [
		0.42, 0.34, 0.34, 0.36, 0.36, 0.32, 0.32,
	]
	var is_top := [
		true,  true,  true,  true,  true,  false, false,
	]

	for pi in offsets.size():
		var wob := Vector2(
			(_hf(cseed + pi * 7) - 0.50) * sx * 0.14,
			(_hf(cseed + pi * 7 + 3) - 0.50) * sy * 0.16)
		var px: float = cx + offsets[pi].x * sx + wob.x
		var py: float = cy + offsets[pi].y * sy + wob.y
		var psx: float = sx * sizes[pi]
		var psy: float = sy * (sizes[pi] + 0.18)

		var puff_col: Color = top_col if is_top[pi] else bot_col
		var alpha_mod: float = 0.70 if is_top[pi] else 0.60

		_draw_soft_puff(px, py, psx, psy, puff_col, alpha_mod)

func _draw_soft_puff(cx: float, cy: float, rx: float, ry: float,
					 color: Color, density: float) -> void:
	## Draws a soft radial-gradient puff by stacking translucent ovals.
	## Outer rings feather the edge; inner rings build density toward the core.
	if rx < 1.5 or ry < 1.5 or color.a < 0.005: return
	var a: float = color.a * density

	# Soft cloud puffs — outer halo fades to denser core (3 layers vs 6 for perf)
	_draw_oval(cx, cy, rx * 1.05, ry * 1.05, Color(color.r, color.g, color.b, a * 0.08))
	_draw_oval(cx, cy, rx * 0.75, ry * 0.75, Color(color.r, color.g, color.b, a * 0.22))
	_draw_oval(cx, cy, rx * 0.40, ry * 0.40, Color(color.r, color.g, color.b, a * 0.55))

func _draw_oval(cx: float, cy: float, rx: float, ry: float, color: Color) -> void:
	if rx < 0.5 or ry < 0.5: return
	# 8-vertex octagon — visually indistinguishable from 22-vertex polygon
	# for soft blurry cloud puffs, but much cheaper to validate & triangulate.
	var steps := 8
	var pts   := PackedVector2Array()
	for i in steps:
		var a := (float(i) / float(steps)) * TAU
		pts.append(Vector2(cx + cos(a) * rx, cy + sin(a) * ry))
	if _polygon_valid(pts): draw_colored_polygon(pts, color)

# ─────────────────────────────────────────────────────────────────────────────
# FOG BASE (always-present low haze)
# ─────────────────────────────────────────────────────────────────────────────

func _draw_fog_base(vp: Rect2, pal: Dictionary) -> void:
	var horiz : Color = pal["sky_horiz"]
	var steps := 4
	var fog_h := vp.size.y * 0.12
	var base  := vp.size.y * 0.74
	for i in steps:
		var t0 := float(i)     / float(steps)
		var t1 := float(i + 1) / float(steps)
		var a0 := 0.08 * sin(t0 * PI)
		var a1 := 0.08 * sin(t1 * PI)
		_draw_vgrad(0.0, base + t0 * fog_h, vp.size.x, base + t1 * fog_h,
			Color(horiz.r, horiz.g, horiz.b, a0),
			Color(horiz.r, horiz.g, horiz.b, a1))

# ─────────────────────────────────────────────────────────────────────────────
# GROUND (simple rolling silhouette)
# ─────────────────────────────────────────────────────────────────────────────

func _draw_ground(vp: Rect2, pal: Dictionary) -> void:
	var ground_y := vp.size.y * 0.82
	var gt  : Color = pal["ground_top"]
	var gd  : Color = gt.darkened(0.35)

	draw_rect(Rect2(0.0, ground_y, vp.size.x, vp.size.y - ground_y), gd, true)
	# Soft gradient — no bright specular highlight at the top edge
	_draw_vgrad(0.0, ground_y, vp.size.x, ground_y + 48.0, gt, gt.darkened(0.10))
	_draw_vgrad(0.0, ground_y + 48.0, vp.size.x, ground_y + 120.0, gt.darkened(0.10), gd)

	# Subtle rolling surface — low profile, matte finish
	var segs := 40
	var step := vp.size.x / float(segs)
	var pts  := PackedVector2Array()
	pts.append(Vector2(-10.0, ground_y + 40.0))
	for i in segs + 1:
		var gx := float(i) * step
		var h0 := _hf((_scenery_seed ^ 0x6A55) + (i - 1) * 11) * 4.0
		var h1 := _hf((_scenery_seed ^ 0x6A55) + i       * 11) * 4.0
		var h2 := _hf((_scenery_seed ^ 0x6A55) + (i + 1) * 11) * 4.0
		pts.append(Vector2(gx, ground_y - (h0 * 0.2 + h1 * 0.6 + h2 * 0.2)))
	pts.append(Vector2(vp.size.x + 10.0, ground_y + 40.0))
	if _polygon_valid(pts): draw_colored_polygon(pts, gt)

	# ── Vegetation/terrain detail dots ─────────────────────────────────────
	var dayness := clampf((pal["sky_top"].r + pal["sky_top"].g + pal["sky_top"].b) * 0.4, 0.0, 1.0)
	if dayness > 0.3:
		for bi in int(vp.size.x / 140.0):
			var bs := (_scenery_seed ^ 0xC7D8) + bi * 17
			var bx := _hf(bs) * vp.size.x
			var by := ground_y + 2.0 + _hf(bs + 1) * 20.0
			var bh := 3.0 + _hf(bs + 2) * 6.0
			# Small grass tufts
			for ti in 2:
				var tx := bx + (_hf(bs + ti * 7 + 3) - 0.5) * 8.0
				var gc := gt.lightened(0.10 + _hf(bs + ti * 7 + 4) * 0.20)
				draw_line(Vector2(tx, by + 2.0),
					Vector2(tx + (_hf(bs + ti * 7 + 5) - 0.5) * 6.0, by - bh),
					Color(gc.r, gc.g, gc.b, 0.25 + _hf(bs + ti * 7 + 6) * 0.20), 0.7, true)
		# Tiny flower dots
		for fi in int(vp.size.x / 350.0):
			var fs := (_scenery_seed ^ 0xE9F0) + fi * 23
			var fx := _hf(fs) * vp.size.x
			var fy := ground_y + 4.0 + _hf(fs + 1) * 15.0
			var fd := 1.5 + _hf(fs + 2) * 2.5
			var fc := Color(0.88 + _hf(fs + 3) * 0.10, 0.55 + _hf(fs + 4) * 0.20, 0.25 + _hf(fs + 5) * 0.25, 0.30)
			draw_circle(Vector2(fx, fy), fd, fc)

	# Horizon blend
	var horiz : Color = pal["sky_horiz"]
	_draw_vgrad(0.0, ground_y - 1.0, vp.size.x, ground_y + 16.0,
		Color(horiz.r, horiz.g, horiz.b, 0.18), Color(horiz.r, horiz.g, horiz.b, 0.0))

# ─────────────────────────────────────────────────────────────────────────────
# DRAW PRIMITIVES
# ─────────────────────────────────────────────────────────────────────────────

## Vertical gradient quad.
func _draw_vgrad(x: float, y0: float, w: float, y1: float, c_top: Color, c_bot: Color) -> void:
	if w < 0.5 or absf(y1 - y0) < 0.5: return
	var tl  := Vector2(x,     y0); var tr_ := Vector2(x + w, y0)
	var br  := Vector2(x + w, y1); var bl  := Vector2(x,     y1)
	draw_polygon(PackedVector2Array([tl, tr_, br]), PackedColorArray([c_top, c_top, c_bot]))
	draw_polygon(PackedVector2Array([tl, br, bl]), PackedColorArray([c_top, c_bot, c_bot]))

## Deterministic pseudo-random float in 0..1 from integer seed.
func _hf(v: int) -> float:
	return float(hash(v) % 10000) / 10000.0

## Returns true if the polygon has at least one non-degenerate triangle.
func _polygon_valid(pts: PackedVector2Array) -> bool:
	if pts.size() < 3: return false
	for i in pts.size():
		var a := pts[i]; var b := pts[(i + 1) % pts.size()]; var c := pts[(i + 2) % pts.size()]
		if abs((b - a).cross(c - a)) > 0.01: return true
	return false
