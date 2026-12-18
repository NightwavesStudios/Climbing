extends "res://scripts/climbing/dynamic_wall_surface.gd"
class_name DynamicWall

func _draw_ground() -> void:
	if not wall_valid: return
	match _env.get("ground_type","grass"):
		"grass","grass_dusk","grass_night": _draw_ground_grass()
		"gym_floor":                        _draw_ground_gym()
		"city_street":                      _draw_ground_city()
		"sand","sand_dusk","sand_night":    _draw_ground_sand()
		"ice_snow":                         _draw_ground_ice_snow()
		_:                                  _draw_ground_grass()

func _draw_ground_grass() -> void:
	var left  := _bg_left(); var right := _bg_right(); var width := right - left
	var rb    := _weather_blend_current
	var ct: Color = (_env.get("ground_top",  Color(0.22,0.52,0.14)) as Color).lerp(Color(0.14,0.28,0.10),rb*0.55)
	var cm: Color = (_env.get("ground_mid",  Color(0.32,0.22,0.12)) as Color).lerp(Color(0.20,0.16,0.10),rb*0.40)
	var cd: Color = (_env.get("ground_deep", Color(0.20,0.14,0.08)) as Color).lerp(Color(0.14,0.12,0.08),rb*0.30)
	draw_rect(Rect2(Vector2(left,ground_y), Vector2(width,99999.0)), cd, true)
	_draw_grad_quad(left,ground_y,        width,ground_y+38.0,    ct.lightened(0.06),ct)
	_draw_grad_quad(left,ground_y+38.0,   width,ground_y+128.0,   ct,cm)
	_draw_grad_quad(left,ground_y+128.0,  width,ground_y+368.0,   cm,cd)
	var pts := PackedVector2Array(); var hs := _scenery_seed^0x6A55
	pts.append(Vector2(left,ground_y+44.0))
	for i in 81:
		var h0:=_hf(hs+(i-1)*11)*7.0; var h1:=_hf(hs+i*11)*7.0; var h2:=_hf(hs+(i+1)*11)*7.0
		pts.append(Vector2(left+float(i)*(width/80.0), ground_y-(h0*0.2+h1*0.6+h2*0.2)))
	pts.append(Vector2(right,ground_y+44.0))
	_safe_draw_polygon(pts, ct)
	var sh : Color = _rain_lerp_color(_env.get("sky_horizon",background_color.lightened(0.15)),"sky_horizon",rb)
	# ── Wider, softer sky-bleed above the grass line (Alto-style horizon glow) ──
	_draw_grad_quad(left,ground_y-40.0,width,ground_y,
		Color(sh.r,sh.g,sh.b,0.0),Color(sh.r,sh.g,sh.b,0.28*(1.0-rb)))
	_draw_grad_quad(left,ground_y-1.0,width,ground_y+18.0,Color(sh.r,sh.g,sh.b,0.18*(1.0-rb*0.5)),Color(sh.r,sh.g,sh.b,0.0))
	var hc := ct.darkened(wall_outline_darken); hc.a=minf(wall_outline_darken*2.6,1.0)
	draw_line(Vector2(left,ground_y),Vector2(right,ground_y),hc,wall_outline_width,true)
	if rb > 0.1: _draw_ground_puddles(left,right,rb)
	# ── Grass blade detail ──────────────────────────────────────────────────
	# Grass blade detail — halve density when weather is light, skip when heavy
	if rb < 0.4:
		var density_mult := 4.0 if rb < 0.15 else 6.0  # fewer blades when weather
		for bi in int(width / (130.0 * density_mult)) + 1:
			var bs := _scenery_seed ^ (0xB1E2 + bi * 13)
			var bx := left + _hf(bs) * width
			for ti in 3:
				var tx := bx + (_hf(bs + ti * 7 + 1) - 0.5) * 12.0
				var tlen := 4.0 + _hf(bs + ti * 7 + 2) * 10.0
				var tangle := -1.2 + _hf(bs + ti * 7 + 3) * 1.0
				var gc := ct.lightened(0.08 + _hf(bs + ti * 7 + 4) * 0.18)
				draw_line(Vector2(tx, ground_y + 1.0),
					Vector2(tx + sin(tangle) * tlen, ground_y - 1.0 - cos(tangle) * tlen * 0.6),
					Color(gc.r, gc.g, gc.b, 0.30 + _hf(bs + ti * 7 + 5) * 0.25), 0.8)
		if rb < 0.2:
			for fi in int(width / 600.0) + 1:  # fewer flowers
				var fs := _scenery_seed ^ (0xC3D4 + fi * 27)
				var fx := left + _hf(fs) * width
				var fy := ground_y + 2.0 + _hf(fs + 1) * 16.0
				var fd := 2.0 + _hf(fs + 2) * 3.0
				var flower := Color(0.92 + _hf(fs + 3) * 0.07, 0.65 + _hf(fs + 4) * 0.20, 0.30 + _hf(fs + 5) * 0.30, 0.35)
				draw_circle(Vector2(fx, fy), fd, flower)

func _draw_ground_puddles(left: float, right: float, blend: float) -> void:
	for pi in int(6.0*blend):
		var ps := (_scenery_seed^0xAB12)+pi*53
		var px := left+_hf(ps)*(right-left); var pw := 60.0+_hf(ps+1)*140.0*blend; var ph := 6.0+_hf(ps+2)*10.0
		var shimmer := sin(_cloud_time*1.8+float(pi)*2.1)*0.05
		var ov := PackedVector2Array()
		for si in 12: ov.append(Vector2(px+cos(float(si)/12.0*TAU)*pw, ground_y+2.0+sin(float(si)/12.0*TAU)*ph))
		_safe_draw_polygon(ov, Color(0.38+shimmer,0.48+shimmer,0.62,0.20*blend))
		draw_line(Vector2(px-pw*0.3,ground_y+1.0),Vector2(px+pw*0.3,ground_y+1.0),Color(0.55,0.65,0.80,0.20*blend*0.35),1.2,true)

func _draw_ground_gym() -> void:
	var left  := _bg_left(); var right := _bg_right(); var width := right - left
	var ct : Color = _env.get("ground_top",  Color(0.22,0.22,0.24))
	var cd : Color = _env.get("ground_deep", Color(0.11,0.11,0.12))
	draw_rect(Rect2(Vector2(left,ground_y), Vector2(width,99999.0)), ct, true)
	_draw_grad_quad(left,ground_y,     width,ground_y+120.0,ct.lightened(0.03),ct.lerp(cd,0.5))
	_draw_grad_quad(left,ground_y+120.0,width,ground_y+420.0,ct.lerp(cd,0.5),cd)
	_draw_grad_quad(left,ground_y,width,ground_y+7.0,Color(1,1,1,0.045),Color(1,1,1,0.0))
	# ── Floor joint pattern (concrete slab seams) ──────────────────────────
	var tc := int(ceil(width/200.0))+1
	for ti in tc: draw_line(Vector2(left+float(ti)*200.0,ground_y),Vector2(left+float(ti)*200.0,ground_y+85.0),Color(cd.r,cd.g,cd.b,0.11),0.7,true)
	for hy in [18.0,42.0,80.0,145.0,245.0]: draw_line(Vector2(left,ground_y+hy),Vector2(left+width,ground_y+hy),Color(cd.r,cd.g,cd.b,0.07),0.6,true)
	# ── Subtle floor wear/sheen near the wall base ─────────────────────────
	for wi in int(width / 300.0) + 1:
		var ws2 := _scenery_seed ^ (0x9A1B + wi * 21)
		var wx := left + _hf(ws2) * width
		var wear := Color(1, 1, 1, 0.02 + _hf(ws2 + 1) * 0.02)
		draw_rect(Rect2(Vector2(wx, ground_y + 1.0), Vector2(12.0 + _hf(ws2 + 2) * 20.0, 4.0)), wear, true)
	var fc := ct.darkened(wall_outline_darken); fc.a=minf(wall_outline_darken*2.4,1.0)
	draw_line(Vector2(left,ground_y),Vector2(right,ground_y),fc,wall_outline_width,true)

func _draw_ground_city() -> void:
	var left  := _bg_left(); var right := _bg_right(); var width := right - left
	var rb := _weather_blend_current; var tod : int = _env.get("city_time",0)
	var ct: Color; var cd: Color
	match tod:
		1: ct=Color(0.20,0.17,0.13); cd=Color(0.10,0.08,0.06)
		2: ct=Color(0.12,0.12,0.14); cd=Color(0.06,0.06,0.08)
		_: ct=Color(0.26,0.26,0.28); cd=Color(0.13,0.13,0.14)
	ct=ct.lerp(Color(0.16,0.18,0.20),rb*0.45)
	draw_rect(Rect2(Vector2(left,ground_y),Vector2(width,99999.0)),cd,true)
	_draw_grad_quad(left,ground_y,width,ground_y+220.0,ct.lightened(0.04),cd)
	var sh : Color = _rain_lerp_color(_env.get("sky_horizon",background_color),"sky_horizon",rb)
	_draw_grad_quad(left,ground_y,width,ground_y+22.0,Color(sh.r,sh.g,sh.b,0.25*(1.0-rb*0.4)),Color(sh.r,sh.g,sh.b,0.0))
	var cc := ct.darkened(wall_outline_darken); cc.a=minf(wall_outline_darken*2.4,1.0)
	draw_line(Vector2(left,ground_y),Vector2(right,ground_y),cc,wall_outline_width,true)
	# ── Street markings (center lines, crosswalks) ─────────────────────────
	var sa: float = lerp(0.15 if tod==0 else 0.24, (0.15 if tod==0 else 0.24)*1.6, rb*0.5)
	var ssx: float = floor(left/150.0)*150.0
	while ssx < right:
		draw_rect(Rect2(ssx,ground_y+14.0,22.0,2.0),Color(0.55,0.52,0.22,sa),true)
		if rb>0.2: draw_rect(Rect2(ssx,ground_y+9.0,18.0,3.0),Color(0.50,0.52,0.56,rb*0.12),true)
		# Crosswalk stripe
		if int(ssx / 150.0) % 6 == 0:
			draw_rect(Rect2(ssx - 10.0, ground_y + 4.0, 6.0, 12.0), Color(0.55, 0.51, 0.28, sa * 0.5), true)
			draw_rect(Rect2(ssx + 6.0, ground_y + 4.0, 6.0, 12.0), Color(0.55, 0.51, 0.28, sa * 0.5), true)
		ssx+=150.0
	if rb>0.1: _draw_ground_puddles(left,right,rb)

func _draw_ground_sand() -> void:
	var left  := _bg_left(); var right := _bg_right(); var width := right - left
	var rb    := _weather_blend_current
	var ct := (_env.get("ground_top",  Color(0.82,0.62,0.32)) as Color).lerp(Color(0.58,0.44,0.20),rb*0.40)
	var cm := (_env.get("ground_mid",  Color(0.62,0.40,0.16)) as Color).lerp(Color(0.44,0.28,0.10),rb*0.30)
	var cd : Color = _env.get("ground_deep",Color(0.42,0.24,0.08))
	draw_rect(Rect2(Vector2(left,ground_y),Vector2(width,99999.0)),cd,true)
	_draw_grad_quad(left,ground_y,    width,ground_y+28.0, ct.lightened(0.08),ct)
	_draw_grad_quad(left,ground_y+28.0,width,ground_y+98.0, ct,cm)
	_draw_grad_quad(left,ground_y+98.0,width,ground_y+298.0,cm,cd)
	var pts:=PackedVector2Array(); var ds:=_scenery_seed^0xD4A7
	pts.append(Vector2(left,ground_y+38.0))
	for i in 91:
		var h0:=_hf(ds+(i-1)*13)*10.0; var h1:=_hf(ds+i*13)*10.0; var h2:=_hf(ds+(i+1)*13)*10.0
		pts.append(Vector2(left+float(i)*(width/90.0),ground_y-(h0*0.15+h1*0.70+h2*0.15)))
	pts.append(Vector2(right,ground_y+38.0))
	_safe_draw_polygon(pts,ct)
	# ── Sand dune ripple detail ────────────────────────────────────────────
	var sand_detail: bool = _env.get("has_sand_wind", true)
	if sand_detail and rb < 0.35:
		for ri in int(width / 200.0) + 1:
			var rs := _scenery_seed ^ (0xD4A8 + ri * 23)
			var rx := left + _hf(rs) * width
			var rw := 60.0 + _hf(rs + 1) * 120.0
			var rd := 1.5 + _hf(rs + 2) * 4.0
			var ripple_col := ct.darkened(0.06 + _hf(rs + 3) * 0.10)
			draw_line(Vector2(rx, ground_y + 6.0 + _hf(rs + 4) * 25.0),
				Vector2(rx + rw, ground_y + 6.0 + _hf(rs + 5) * 25.0),
				Color(ripple_col.r, ripple_col.g, ripple_col.b, 0.12 + _hf(rs + 6) * 0.15), rd)
	# ── Small pebble/clast detail ───────────────────────────────────────────
	for pi in int(width / 400.0) + 1:
		var ps := _scenery_seed ^ (0xE5B6 + pi * 31)
		var px := left + _hf(ps) * width
		var py := ground_y + 4.0 + _hf(ps + 1) * 12.0
		var pr := 1.0 + _hf(ps + 2) * 2.5
		draw_circle(Vector2(px, py), pr, ct.darkened(0.12 + _hf(ps + 3) * 0.15))
	var sh:Color=_rain_lerp_color(_env.get("sky_horizon",Color(0.88,0.70,0.40)),"sky_horizon",rb)
	_draw_grad_quad(left,ground_y-1.0,width,ground_y+22.0,Color(sh.r,sh.g,sh.b,0.22*(1.0-rb*0.4)),Color(sh.r,sh.g,sh.b,0.0))
	var hc:=ct.darkened(wall_outline_darken); hc.a=minf(wall_outline_darken*2.6,1.0)
	draw_line(Vector2(left,ground_y),Vector2(right,ground_y),hc,wall_outline_width,true)

func _draw_ground_ice_snow() -> void:
	var left  := _bg_left(); var right := _bg_right(); var width := right - left
	var rb    := _weather_blend_current
	var ct:=(_env.get("ground_top", Color(0.90,0.94,0.98)) as Color).lerp(Color(0.80,0.86,0.94),rb*0.35)
	var cm:Color=_env.get("ground_mid", Color(0.70,0.80,0.92))
	var cd:Color=_env.get("ground_deep",Color(0.46,0.60,0.78))
	draw_rect(Rect2(Vector2(left,ground_y),Vector2(width,99999.0)),cd,true)
	_draw_grad_quad(left,ground_y,    width,ground_y+40.0, ct.lightened(0.06),ct)
	_draw_grad_quad(left,ground_y+40.0,width,ground_y+110.0,ct,cm)
	_draw_grad_quad(left,ground_y+110.0,width,ground_y+300.0,cm,cd)
	var pts:=PackedVector2Array(); var ss2:=_scenery_seed^0xF1E2
	pts.append(Vector2(left,ground_y+50.0))
	for i in 101:
		var h0:=_hf(ss2+(i-1)*9)*14.0; var h1:=_hf(ss2+i*9)*14.0; var h2:=_hf(ss2+(i+1)*9)*14.0
		pts.append(Vector2(left+float(i)*(width/100.0),ground_y-(h0*0.2+h1*0.6+h2*0.2)))
	pts.append(Vector2(right,ground_y+50.0))
	_safe_draw_polygon(pts,ct)
	# ── Ice crack/fracture detail ──────────────────────────────────────────
	for ci in 12:
		var cs:=(_scenery_seed^0x2F3A)+ci*53
		draw_line(Vector2(left+_hf(cs)*width,ground_y+3.0+_hf(cs+3)*20.0),
				  Vector2(left+_hf(cs)*width+(_hf(cs+2)-0.5)*(40.0+_hf(cs+1)*120.0)*2.0, ground_y+3.0+_hf(cs+3)*20.0+(_hf(cs+4)-0.5)*14.0),
				  Color(0.48,0.62,0.82,0.28+_hf(cs+5)*0.18),0.8,true)
	# ── Frost crystal sparkle dots ─────────────────────────────────────────
	if rb < 0.4:
		for si in int(width / 300.0) + 1:
			var ss3 := _scenery_seed ^ (0x4F5A + si * 17)
			var sx := left + _hf(ss3) * width
			var sy := ground_y + 2.0 + _hf(ss3 + 1) * 40.0
			var sparkle := sin(_cloud_time * (1.2 + _hf(ss3 + 2) * 2.5) + float(si)) * 0.5 + 0.5
			var sr := 1.0 + _hf(ss3 + 3) * 3.0
			var sc3 := Color(0.92, 0.96, 1.0, sparkle * (0.15 + _hf(ss3 + 4) * 0.25))
			draw_circle(Vector2(sx, sy), sr, sc3)
			# Tiny cross sparkle
			if sr > 2.5:
				draw_line(Vector2(sx - sr * 1.5, sy), Vector2(sx + sr * 1.5, sy), Color(sc3.r, sc3.g, sc3.b, sc3.a * 0.3), 0.6)
				draw_line(Vector2(sx, sy - sr * 1.5), Vector2(sx, sy + sr * 1.5), Color(sc3.r, sc3.g, sc3.b, sc3.a * 0.3), 0.6)
	# ── Snow drift lines ───────────────────────────────────────────────────
	for di in int(width / 250.0) + 1:
		var ds3 := _scenery_seed ^ (0x8B9C + di * 29)
		var dx := left + _hf(ds3) * width
		var dw := 40.0 + _hf(ds3 + 1) * 100.0
		var drift_ct := ct.lightened(0.08 + _hf(ds3 + 2) * 0.14)
		draw_line(Vector2(dx, ground_y + 2.0 + _hf(ds3 + 3) * 10.0),
			Vector2(dx + dw, ground_y + 2.0 + _hf(ds3 + 4) * 8.0),
			Color(drift_ct.r, drift_ct.g, drift_ct.b, 0.18 + _hf(ds3 + 5) * 0.20), 1.5 + _hf(ds3 + 6) * 2.0)
	var sc2:Color=_env.get("ice_sheen_color",Color(0.88,0.96,1.00))
	_draw_grad_quad(left,ground_y-2.0,width,ground_y+8.0,Color(sc2.r,sc2.g,sc2.b,0.22),Color(sc2.r,sc2.g,sc2.b,0.0))
	var sh:Color=_rain_lerp_color(_env.get("sky_horizon",Color(0.70,0.88,0.98)),"sky_horizon",rb)
	_draw_grad_quad(left,ground_y-1.0,width,ground_y+18.0,Color(sh.r,sh.g,sh.b,0.20*(1.0-rb*0.4)),Color(sh.r,sh.g,sh.b,0.0))
	var hc:=ct.darkened(wall_outline_darken+0.05); hc.a=minf(wall_outline_darken*2.4,1.0)
	draw_line(Vector2(left,ground_y),Vector2(right,ground_y),hc,wall_outline_width,true)

# ─────────────────────────────────────────────────────────────────────────────
# WALL TEXTURE & GRANITE
# ─────────────────────────────────────────────────────────────────────────────

func draw_textured_wall(start_pos: Vector2, size: Vector2) -> void:
	var tile:=128.0; var cols:=int(ceil(size.x/tile))+1; var rows:=int(ceil(size.y/tile))+1
	var gx: float = floor(start_pos.x/tile)*tile; var gy: float = floor(start_pos.y/tile)*tile
	for x in cols:
		for y in rows:
			var ts:=int(gx/tile+x)+int(gy/tile+y)*1000
			var v:=(_hf(ts)-0.5)*texture_variation
			var cl:=Rect2(Vector2(gx+x*tile,gy+y*tile),Vector2(tile,tile)).intersection(Rect2(wall_min,wall_max-wall_min))
			if cl.has_area():
				draw_rect(cl,Color(current_wall_color.r+v,current_wall_color.g+v,current_wall_color.b+v,current_wall_color.a))

func draw_bolt_holes(_start_pos: Vector2, _end_pos: Vector2) -> void: pass
func draw_bolt_holes_on_polygon() -> void: pass

func draw_granite_texture() -> void:
	## Draws granite wall texture. Uses a cached ImageTexture so the noise
	## pattern is rendered once and blitted each frame instead of drawing
	## dozens of individual lines.
	if not wall_valid: return
	var ws := wall_max - wall_min
	var tw := int(ceil(ws.x))
	var th := int(ceil(ws.y))
	if tw < 4 or th < 4: return

	# Rebuild cache if size changed or flagged dirty
	if _granite_cache == null or _granite_cache.get_width() != tw or \
	   _granite_cache.get_height() != th or _granite_cache_dirty:
		_build_granite_cache(tw, th)

	if _granite_cache:
		draw_texture_rect(_granite_cache, Rect2(wall_min, ws), false)

func _build_granite_cache(tw: int, th: int) -> void:
	var img := Image.create(tw, th, false, Image.FORMAT_RGBA8)
	var rs := int(wall_min.x + wall_min.y)
	var base := current_wall_color
	var line_count := maxi(int(tw / 200.0) + 2, 3)

	for i in line_count:
		var frac := float(i) / float(line_count - 1)
		var xp := wall_min.x + frac * (wall_max.x - wall_min.x) + (hash(rs + i) % 50 - 25)
		var lx := int(round(xp - wall_min.x))
		if lx < 0 or lx >= tw:
			continue
		# Draw a subtle vertical crack line across the full height
		for py in th:
			var bright := 0.45 + (hash(rs + i + py) % 50) / 200.0 * 0.3
			# Get existing pixel or base color
			var existing := img.get_pixel(lx, py) if img.get_pixel(lx, py).a > 0 else base
			var line_col := Color(bright - 0.1, bright - 0.12, bright - 0.15, 0.22)
			# Blend line with existing
			var blended := existing.lerp(line_col, line_col.a)
			img.set_pixel(lx, py, Color(blended.r, blended.g, blended.b, 1.0))

	# Also add subtle noise across the whole texture
	for px in tw:
		for py in range(0, th, 3):
			var noise_val := (hash(rs + px * 31 + py * 7) % 40) / 200.0 - 0.1
			if abs(noise_val) > 0.04:
				var existing := img.get_pixel(px, py) if img.get_pixel(px, py).a > 0 else base
				var noise_col := Color(
					clampf(existing.r + noise_val, 0.0, 1.0),
					clampf(existing.g + noise_val, 0.0, 1.0),
					clampf(existing.b + noise_val, 0.0, 1.0),
					1.0)
				img.set_pixel(px, py, noise_col)

	_granite_cache = ImageTexture.create_from_image(img)
	_granite_cache_dirty = false

func _point_in_polygon(point: Vector2) -> bool:
	var inside:=false; var j:=control_points.size()-1
	for i in control_points.size():
		var pi:=control_points[i]; var pj:=control_points[j]
		if ((pi.y>point.y)!=(pj.y>point.y)) and (point.x<(pj.x-pi.x)*(point.y-pi.y)/(pj.y-pi.y)+pi.x):
			inside=not inside
		j=i
	return inside

# ─────────────────────────────────────────────────────────────────────────────
# EDITOR OVERLAYS
# ─────────────────────────────────────────────────────────────────────────────

func _draw_edge_highlights() -> void:
	if hovered_edge<0 or control_points.size()<2: return
	if _is_ground_edge(hovered_edge): return
	var p1:=control_points[hovered_edge]; var p2:=control_points[(hovered_edge+1)%control_points.size()]
	var color:=Color(0.6,0.9,1.0,0.8)
	var lt:="RIGHT-CLICK: Add point | SHIFT+RIGHT-CLICK: Mark as TOP-OUT"
	if hovered_edge in top_edge_indices: color=Color(1.0,0.5,0.0,0.9); lt="MARKED AS TOP-OUT | SHIFT+RIGHT-CLICK: Unmark"
	draw_line(p1,p2,color,6.0,true)
	var mp:=get_global_mouse_position(); var seg:=p2-p1; var slsq:=seg.length_squared()
	if slsq>0:
		var np:=p1+clampf((mp-p1).dot(seg)/slsq,0.0,1.0)*seg; draw_circle(np,6.0,color)
		var lp:=np+Vector2(0,-30); var ls:=ThemeDB.fallback_font.get_string_size(lt,HORIZONTAL_ALIGNMENT_CENTER,-1,14)
		draw_rect(Rect2(lp-Vector2(ls.x/2+8,8),ls+Vector2(16,16)),Color(0,0,0,0.85),true)
		draw_string(ThemeDB.fallback_font,lp,lt,HORIZONTAL_ALIGNMENT_CENTER,-1,14,color)

func _draw_control_points() -> void:
	for i in control_points.size():
		var pt:=control_points[i]; var color: Color = point_color
		if i==ground_left_index or i==ground_right_index: color=ground_point_color
		elif edit_mode:
			if dragging_point==i: color=point_drag_color
			elif hovered_point==i: color=point_hover_color
		draw_circle(pt,POINT_RADIUS+3,Color(0,0,0,0.4)); draw_circle(pt,POINT_RADIUS,color)
		draw_string(ThemeDB.fallback_font,pt+Vector2(-5,6),str(i+1),HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color.WHITE)
	if edit_mode and control_points.size()>0:
		var mk:="" if top_edge_indices.is_empty() else " | MARKED: "+str(top_edge_indices)
		var text:="LEFT-DRAG: Move | RIGHT-CLICK: Add | SHIFT+RIGHT-CLICK on EDGE: Mark Top"+mk
		var pos:=Vector2(wall_min.x,wall_min.y-40)
		var sz:=ThemeDB.fallback_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,16)
		draw_rect(Rect2(pos-Vector2(8,22),sz+Vector2(16,30)),Color(0,0,0,0.8),true)
		draw_string(ThemeDB.fallback_font,pos,text,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color(1,1,0.6))

# ─────────────────────────────────────────────────────────────────────────────
# BOUNDS & POLYGON MANAGEMENT
# ─────────────────────────────────────────────────────────────────────────────

func calculate_bounds_from_holds(holds_container: Node2D) -> void:
	if not holds_container or holds_container.get_child_count()==0:
		wall_valid=false; _granite_cache_dirty=true; queue_redraw(); return
	var mn_x:=INF; var mx_x:=-INF; var mn_y:=INF; var mx_y:=-INF
	for hold in holds_container.get_children():
		if not hold is Node2D: continue
		mn_x=min(mn_x,hold.global_position.x); mx_x=max(mx_x,hold.global_position.x)
		mn_y=min(mn_y,hold.global_position.y); mx_y=max(mx_y,hold.global_position.y)
	wall_min=Vector2(mn_x-WALL_PADDING_SIDES, mn_y-WALL_PADDING_TOP)
	wall_max=Vector2(mx_x+WALL_PADDING_SIDES, mx_y+WALL_PADDING_BOTTOM)
	wall_valid=true; ground_y=wall_max.y; _granite_cache_dirty=true
	if control_points.is_empty():
		control_points=[wall_min,Vector2(wall_max.x,wall_min.y),wall_max,Vector2(wall_min.x,wall_max.y)]
		ground_left_index=3; ground_right_index=2; use_polygon_mode=true
	else:
		if ground_left_index>=0  and ground_left_index<control_points.size():  control_points[ground_left_index].y=ground_y
		if ground_right_index>=0 and ground_right_index<control_points.size(): control_points[ground_right_index].y=ground_y
	if not top_edge_indices.is_empty(): _create_top_edge_holds()
	if weather_modifier: weather_modifier._wall_ref=self
	_init_clouds(); queue_redraw()

func _update_bounds_from_polygon() -> void:
	if control_points.is_empty(): return
	var mn_x:=INF; var mx_x:=-INF; var mn_y:=INF; var mx_y:=-INF
	for p in control_points:
		mn_x=min(mn_x,p.x); mx_x=max(mx_x,p.x); mn_y=min(mn_y,p.y); mx_y=max(mx_y,p.y)
	wall_min=Vector2(mn_x,mn_y); wall_max=Vector2(mx_x,mx_y); wall_valid=true; _granite_cache_dirty=true

func add_point_between_nearest_edge(pos: Vector2) -> void:
	if control_points.size()<2: control_points.append(pos); _update_bounds_from_polygon(); queue_redraw(); return
	var nei:=-1; var ned:=INF
	for i in control_points.size():
		if _is_ground_edge(i): continue
		var d: float = _point_to_segment_distance(pos,control_points[i],control_points[(i+1)%control_points.size()])
		if d<ned: ned=d; nei=i
	if nei<0: return
	control_points.insert(nei+1, pos)
	if ground_left_index>=nei+1:  ground_left_index+=1
	if ground_right_index>=nei+1: ground_right_index+=1
	var ute:Array[int]=[]
	for ei in top_edge_indices: ute.append(ei+1 if ei>=nei else ei)
	top_edge_indices=ute
	_update_bounds_from_polygon()
	if not top_edge_indices.is_empty(): _create_top_edge_holds()
	queue_redraw()

func remove_point(index: int) -> void:
	if index==ground_left_index or index==ground_right_index: push_warning("Cannot remove ground points"); return
	if control_points.size()<=4: push_warning("Need at least 4 points"); return
	if index<0 or index>=control_points.size(): return
	control_points.remove_at(index)
	if ground_left_index>index:  ground_left_index-=1
	if ground_right_index>index: ground_right_index-=1
	if dragging_point==index:    dragging_point=-1
	elif dragging_point>index:   dragging_point-=1
	if hovered_point==index:     hovered_point=-1
	elif hovered_point>index:    hovered_point-=1
	var ute:Array[int]=[]
	for ei in top_edge_indices:
		if ei==index: continue
		ute.append(ei-1 if ei>index else ei)
	top_edge_indices=ute
	_update_bounds_from_polygon()
	if not top_edge_indices.is_empty(): _create_top_edge_holds()
	queue_redraw()

func enable_polygon_mode(enabled: bool=true) -> void:
	use_polygon_mode=enabled
	if enabled and control_points.is_empty() and wall_valid:
		control_points=[wall_min,Vector2(wall_max.x,wall_min.y),wall_max,Vector2(wall_min.x,wall_max.y)]
		ground_left_index=3; ground_right_index=2; ground_y=wall_max.y
	queue_redraw()

func enable_edit_mode(enabled: bool=true) -> void:
	edit_mode=enabled
	if not enabled: dragging_point=-1; hovered_point=-1; hovered_edge=-1
	queue_redraw()

func reset_polygon() -> void:
	use_polygon_mode=false; edit_mode=false; control_points.clear(); top_edge_indices.clear()
	ground_left_index=-1; ground_right_index=-1; dragging_point=-1; hovered_point=-1; hovered_edge=-1
	for child in get_children():
		if child.has_meta("is_top_edge_hold"): child.queue_free()
	queue_redraw()

# ─────────────────────────────────────────────────────────────────────────────
# TOP EDGE HOLDS
# ─────────────────────────────────────────────────────────────────────────────

func _create_top_edge_holds() -> void:
	for child in get_children():
		if child.has_meta("is_top_edge_hold"): child.set_script(null); child.free()
	if not use_polygon_mode or top_edge_indices.is_empty(): return
	for edge_idx in top_edge_indices:
		if edge_idx>=control_points.size(): continue
		var p1:=control_points[edge_idx]; var p2:=control_points[(edge_idx+1)%control_points.size()]
		_create_top_hold_at(p1, p2)

func _create_top_hold_at(p1: Vector2, p2: Vector2) -> void:
	var width := p1.distance_to(p2)
	var hold_position := (p1 + p2) / 2.0
	var top_hold := TopEdgeHold.new()
	top_hold.set_meta("is_top_edge_hold", true)
	top_hold.edge_start = p1
	top_hold.edge_end   = p2
	top_hold.collision_layer = 2
	top_hold.collision_mask = 0
	top_hold.monitoring = false
	top_hold.monitorable = true
	top_hold.name = "TopEdgeHold"
	var shape := RectangleShape2D.new()
	shape.size = Vector2(width, 50)
	var col := CollisionShape2D.new()
	col.shape = shape
	top_hold.add_child(col)
	var hp := Marker2D.new()
	hp.name = "HoldPoint"
	hp.position = Vector2.ZERO
	top_hold.add_child(hp)
	top_hold.global_position = hold_position
	add_child(top_hold)
	top_hold.add_to_group("holds")

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC API
# ─────────────────────────────────────────────────────────────────────────────

func get_bounds() -> Dictionary:
	return {"min":wall_min,"max":wall_max,"valid":wall_valid}

func get_top_edge_y() -> float:
	if use_polygon_mode and not top_edge_indices.is_empty():
		var ty:=INF
		for ei in top_edge_indices:
			if ei>=control_points.size(): continue
			ty=min(ty,min(control_points[ei].y,control_points[(ei+1)%control_points.size()].y))
		return ty if ty!=INF else wall_min.y
	return wall_min.y

func get_wall_height() -> float: return ground_y-get_top_edge_y()
func get_wall_width()  -> float: return wall_max.x-wall_min.x

func get_anchor_position_for_x(world_x: float) -> Vector2:
	if use_polygon_mode and control_points.size()>=3:
		var edges = top_edge_indices.duplicate() if not top_edge_indices.is_empty() else []
		if edges.is_empty():
			for i in control_points.size():
				if not _is_ground_edge(i): edges.append(i)
		var best:=Vector2.ZERO; var best_s:=INF
		for ei in edges:
			if ei>=control_points.size(): continue
			var p1:=control_points[ei]; var p2:=control_points[(ei+1)%control_points.size()]
			if absf(p2.x-p1.x)<1.0: continue
			var t:=clampf((world_x-p1.x)/(p2.x-p1.x),0.0,1.0)
			var on:=p1.lerp(p2,t); var score:=on.y+absf(world_x-clampf(world_x,min(p1.x,p2.x),max(p1.x,p2.x)))*0.5
			if score<best_s: best_s=score; best=on
		if best_s<INF: return best
	return Vector2(clampf(world_x,wall_min.x,wall_max.x),wall_min.y)

func get_polygon_data() -> Dictionary:
	if not use_polygon_mode or control_points.is_empty(): return {}
	return {"enabled":true,"points":control_points.map(func(p): return {"x":p.x,"y":p.y}),
			"ground_left_index":ground_left_index,"ground_right_index":ground_right_index,
			"top_edge_indices":top_edge_indices.duplicate()}

func set_polygon_data(data: Dictionary) -> void:
	if not data or data.is_empty() or not data.get("enabled",false): return
	use_polygon_mode=true; control_points.clear()
	for pd in data.get("points",[]): control_points.append(Vector2(pd.get("x",0),pd.get("y",0)))
	if control_points.size()<3: push_warning("DynamicWall.set_polygon_data: fewer than 3 points"); control_points.clear(); use_polygon_mode=false; return
	ground_left_index=data.get("ground_left_index",-1); ground_right_index=data.get("ground_right_index",-1)
	top_edge_indices.clear()
	for ei in data.get("top_edge_indices",[]): if ei is float or ei is int: top_edge_indices.append(int(ei))
	if ground_left_index>=0 and ground_left_index<control_points.size(): ground_y=control_points[ground_left_index].y
	_update_bounds_from_polygon()
	if not top_edge_indices.is_empty(): _create_top_edge_holds()
	if weather_modifier: weather_modifier._wall_ref=self
	_granite_cache_dirty=true; _init_clouds(); queue_redraw()

# ─────────────────────────────────────────────────────────────────────────────
# DRAW PRIMITIVES
# ─────────────────────────────────────────────────────────────────────────────

# Thin wrappers over WallGeometry so existing call sites stay unchanged.
func _draw_grad_quad(x: float, y0: float, w: float, y1: float, c_top: Color, c_bot: Color) -> void:
	WallGeometry.draw_grad_quad(self, x, y0, w, y1, c_top, c_bot)

func _draw_grad_quad_h(x0: float, y0: float, x1: float, y1: float, c_left: Color, c_right: Color) -> void:
	WallGeometry.draw_grad_quad_h(self, x0, y0, x1, y1, c_left, c_right)

func _point_to_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return WallGeometry.point_to_segment_distance(p, a, b)

func _polygon_valid(pts: PackedVector2Array) -> bool:
	return WallGeometry.polygon_valid(pts)

func _safe_draw_polygon(pts: PackedVector2Array, color: Color) -> void:
	WallGeometry.safe_draw_polygon(self, pts, color)

func _safe_draw_vertex_polygon(pts: PackedVector2Array, cols: PackedColorArray) -> void:
	WallGeometry.safe_draw_vertex_polygon(self, pts, cols)

func _segments_intersect(a1: Vector2, b1: Vector2, a2: Vector2, b2: Vector2) -> bool:
	return WallGeometry.segments_intersect(a1, b1, a2, b2)

func _hf(v: int) -> float:
	return WallGeometry.hash_float(v)
