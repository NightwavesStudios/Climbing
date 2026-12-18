extends "res://scripts/climbing/dynamic_wall_backdrop.gd"

func _draw_gym_interior() -> void:
	var bl      := _bg_left(); var br := _bg_right()
	var width   := br - bl
	var vis_top := wall_min.y
	var vis_bot := ground_y if ground_y > vis_top + 10.0 else vis_top + (wall_max.y - wall_min.y)
	var vis_h   := vis_bot - vis_top
	if width < 1.0 or vis_h < 10.0: return

	for i in 12:
		var t := float(i) / 12.0
		draw_rect(Rect2(Vector2(bl, vis_top+t*vis_h), Vector2(width, vis_h/12.0+2.0)),
				  Color(0.93-t*0.025, 0.93-t*0.022, 0.94-t*0.018), true)

	var win_top := vis_top + vis_h * 0.10
	var win_h   := vis_h * 0.78
	var win_bot := win_top + win_h
	var win_w   := 400.0; var win_gap := 150.0
	var win_stride := win_w + win_gap
	var win_count  := int(ceil(width / win_stride)) + 2
	var wall_col   := Color(0.93, 0.93, 0.94)

	var ct   := get_viewport().get_canvas_transform()
	var zoom := ct.x.x; var cam_x := -ct.origin.x / zoom
	var rb   := _get_weather_blend()
	var tod  : int = _env.get("gym_time_of_day", 0)

	var stc : Color = _env.get("gym_sky_top",   Color(0.20,0.45,0.78))
	var smc : Color = _env.get("gym_sky_mid",   Color(0.44,0.70,0.93))
	var shc : Color = _env.get("gym_sky_haze",  Color(0.70,0.86,0.97))
	var rain_sky := Color(0.18,0.20,0.26)
	stc = stc.lerp(rain_sky, rb); smc = smc.lerp(rain_sky.lightened(0.06), rb); shc = shc.lerp(rain_sky.lightened(0.12), rb)

	var sun_wx     := wall_min.x + (wall_max.x-wall_min.x)*0.68 + cam_x*0.03
	var gsc        : Color = _env.get("gym_sun_color", Color(1.0,0.96,0.78))
	var sun_y_frac := 0.72 if tod == 1 else 0.15
	var mtns       : Array = _env.get("gym_mtn_colors", [Color(0.72,0.82,0.91),Color(0.54,0.67,0.80),Color(0.38,0.52,0.66),Color(0.24,0.38,0.53)])
	var grass_c    : Color = (_env.get("gym_grass_color", Color(0.18,0.26,0.19)) as Color).lerp(Color(0.12,0.18,0.14), rb*0.5)

	for wi in win_count:
		var wx  := bl + float(wi)*win_stride + win_gap*0.5
		var wx2 := wx + win_w
		for gi in 12:
			var gt := float(gi)/12.0
			var sky_c := stc.lerp(smc, gt*2.0) if gt < 0.5 else smc.lerp(shc,(gt-0.5)*2.0)
			draw_rect(Rect2(Vector2(wx, win_top+gt*win_h), Vector2(win_w, win_h/12.0+1.0)), sky_c, true)
		if _env.get("has_gym_stars", false):
			for si in 30:
				var ss := (_scenery_seed^0xCAFE)+wi*97+si*13
				var tw := 0.7+0.3*sin(_cloud_time*(1.5+_hf(ss+4)*3.0)+float(si))
				draw_circle(Vector2(wx+_hf(ss)*win_w, win_top+_hf(ss+1)*win_h*0.6),
							1.0+_hf(ss+3)*1.6, Color(1.0,1.0,1.0,(0.35+_hf(ss+2)*0.50)*tw*(1.0-rb)))
		var moon_idx: int = (_scenery_seed^0xF00F)%max(win_count,1)
		if _env.get("has_gym_moon",false) and wi == moon_idx:
			var ms := _scenery_seed^0xF00F
			var mx2 := wx+win_w*(0.35+_hf(ms)*0.30); var my2 := win_top+win_h*(0.12+_hf(ms+1)*0.22)
			var mr := 20.0+_hf(ms+2)*10.0
			for gi in 3: draw_circle(Vector2(mx2,my2), mr+float(gi)*14.0, Color(0.7,0.75,0.9,0.04))
			draw_circle(Vector2(mx2,my2), mr, Color(0.88,0.90,0.95,0.92*(1.0-rb)))
			draw_circle(Vector2(mx2+mr*0.35,my2-mr*0.1), mr*0.82, stc)
		if tod != 2 and gsc.r+gsc.g+gsc.b > 0.05 and rb < 0.85 and sun_wx >= wx+20.0 and sun_wx <= wx2-20.0:
			var sun_y := win_top+win_h*sun_y_frac; var sf := 1.0-rb
			for ri in 7:
				draw_circle(Vector2(sun_wx,sun_y), 7.0+ri*18.0,
							Color(gsc.r,gsc.g,gsc.b,(0.042-ri*0.005)*sf))
			draw_circle(Vector2(sun_wx,sun_y), 10.0,
						Color(gsc.r+0.05,gsc.g+0.02,gsc.b*0.8,0.70*sf))
			if tod == 1:
				for gsi in 8:
					var gt := float(gsi)/8.0
					_draw_grad_quad(wx, sun_y-4.0+gt*40.0, win_w, sun_y-4.0+(gt+1.0/8.0)*40.0,
						Color(gsc.r,gsc.g*0.6,0.05,lerp(0.18,0.0,gt)*sf),
						Color(gsc.r,gsc.g*0.6,0.05,lerp(0.18,0.0,(gt+1.0/8.0))*sf))
		if rb > 0.05: _draw_window_rain_streaks(wx, wx2, win_top, win_bot, rb)
		var mtn_span := win_w*8.0; var msegs := 80
		for mi in 4:
			var ms   := (_scenery_seed^(0xC001+mi*0x999))+wi*61
			var mpar := cam_x*(0.04+mi*0.055)
			var mhmin := win_h*(0.06+mi*0.09); var mhmax := win_h*(0.20+mi*0.11)
			var mleft := wx+win_w*0.5-mtn_span*0.5+mpar
			var mbase := win_bot+6.0; var mstep := mtn_span/float(msegs)
			var mcol  : Color = (mtns[mi] if mi < mtns.size() else Color(0.24,0.38,0.53))
			mcol = mcol.lerp(Color(0.22,0.24,0.30), rb*0.6)
			var ridge: Array = []
			for si in msegs+1:
				var px := mleft+si*mstep
				if px < wx-mstep or px > wx2+mstep: continue
				var mh0 := _hf(ms+(si-1)*7)*(mhmax-mhmin)+mhmin
				var mh1 := _hf(ms+si*7)*(mhmax-mhmin)+mhmin
				var mh2 := _hf(ms+(si+1)*7)*(mhmax-mhmin)+mhmin
				ridge.append(Vector2(clampf(px,wx,wx2), mbase-(mh0*0.2+mh1*0.6+mh2*0.2)))
			if ridge.size() < 2: continue
			var mpts := PackedVector2Array(); mpts.append(Vector2(wx,mbase))
			for rp in ridge: mpts.append(rp)
			mpts.append(Vector2(wx2,mbase))
			_safe_draw_polygon(mpts, mcol)
		var gnd_h := win_h*0.09; var gsegs := 40; var gstep := win_w/float(gsegs)
		var gpts  := PackedVector2Array(); gpts.append(Vector2(wx, win_bot+4.0))
		for gi2 in gsegs+1:
			var gs := (_scenery_seed^0x9F01)+wi*37+gi2*5
			gpts.append(Vector2(clampf(wx+gi2*gstep,wx,wx2), win_bot-gnd_h*(0.6+_hf(gs)*0.4)))
		gpts.append(Vector2(wx2,win_bot+4.0))
		_safe_draw_polygon(gpts, grass_c)
		draw_rect(Rect2(Vector2(wx,win_bot-gnd_h*0.6), Vector2(win_w,gnd_h*0.6+6.0)), grass_c.darkened(0.16), true)
		draw_rect(Rect2(Vector2(wx,win_top), Vector2(win_w,win_h)), Color(1.0,1.0,1.0,0.06), true)
		draw_rect(Rect2(Vector2(wx,win_top), Vector2(win_w*0.08,win_h)), Color(1.0,1.0,1.0,0.05), true)

	for wi in win_count+1:
		var gx := bl+float(wi)*win_stride+win_gap*0.5-win_gap
		draw_rect(Rect2(Vector2(gx,vis_top), Vector2(win_gap+4.0,vis_h)), wall_col, true)
	draw_rect(Rect2(Vector2(bl,vis_top), Vector2(width,win_top-vis_top+1.0)), wall_col, true)
	draw_rect(Rect2(Vector2(bl,win_bot-1.0), Vector2(width,vis_bot-win_bot+2.0)), wall_col, true)
	for wi in win_count:
		var wx := bl+float(wi)*win_stride+win_gap*0.5
		draw_line(Vector2(wx,win_top), Vector2(wx+win_w,win_top), Color(0.55,0.57,0.62,0.35), 1.5, true)
		draw_line(Vector2(wx,win_top), Vector2(wx,win_bot),       Color(0.55,0.57,0.62,0.35), 1.5, true)
	draw_rect(Rect2(Vector2(bl,vis_bot-28.0), Vector2(width,28.0)), Color(0.22,0.22,0.24), true)

func _draw_window_rain_streaks(wx: float, wx2: float, win_top: float, win_bot: float, blend: float) -> void:
	var win_h := win_bot-win_top; var win_w := wx2-wx
	for i in 5:
		var t0 := float(i)/5.0; var t1 := float(i+1)/5.0
		_draw_grad_quad(wx, win_top+t0*win_h, win_w, win_top+t1*win_h,
			Color(0.08,0.11,0.18, blend*0.24*t0*t0), Color(0.10,0.14,0.22, blend*0.24*t1*t1))
	var mist_h := win_h*0.14*blend
	for i in 4:
		var t0 := float(i)/4.0; var t1 := float(i+1)/4.0
		_draw_grad_quad(wx, win_bot-t0*mist_h, win_w, win_bot-t1*mist_h,
			Color(0.55,0.64,0.78, blend*0.10*(1.0-t0)),
			Color(0.55,0.64,0.78, blend*0.10*(1.0-t1)))
	for si in int(6.0*blend):
		var ss := (_scenery_seed^0xF00D)+si*41
		var sx := wx+_hf(ss)*win_w; var slen := 16.0+_hf(ss+2)*26.0
		var per := win_h/(40.0+_hf(ss+4)*30.0)
		var ay  := fmod(_cloud_time/per+_hf(ss+1),1.0)*win_h
		if ay+slen>win_bot-win_top: continue
		draw_line(Vector2(sx,win_top+ay), Vector2(sx+1.2,win_top+ay+slen),
				  Color(0.65,0.75,0.92,(0.06+_hf(ss+3)*0.11)*blend), 1.0, true)

# ─────────────────────────────────────────────────────────────────────────────
# SCAFFOLD
# ─────────────────────────────────────────────────────────────────────────────

func _draw_scaffold() -> void:
	var pc := Color(0.42,0.32,0.20); var ph := Color(0.55,0.44,0.28)
	var ps := Color(0.28,0.20,0.12); var bc := Color(0.38,0.28,0.17)
	var lx := wall_min.x-28.0; var rx := wall_max.x+28.0
	var ty := wall_min.y-36.0; var by := ground_y+14.0
	for px in [lx,rx]:
		draw_rect(Rect2(Vector2(px-9.0,ty), Vector2(18.0,by-ty)), pc, true)
		draw_rect(Rect2(Vector2(px-9.0,ty), Vector2(5.0,by-ty)),  ps, true)
		draw_rect(Rect2(Vector2(px+5.0, ty), Vector2(4.0,by-ty)), ph, true)
	draw_rect(Rect2(Vector2(lx-18.0,ty-14.0), Vector2(rx-lx+36.0,14.0)), bc, true)
	draw_line(Vector2(lx-18.0,ty-14.0), Vector2(rx+18.0,ty-14.0), ph, 1.5, true)
	var my := ty+(ground_y-ty)*0.5
	draw_rect(Rect2(Vector2(lx-9.0,my-7.0), Vector2(rx-lx+18.0,14.0)), bc, true)
	draw_line(Vector2(lx-9.0,my-7.0), Vector2(rx+9.0,my-7.0), ph, 1.0, true)
	var brc := Color(0.35,0.26,0.15,0.9)
	for sx in [lx,rx]:
		var dir := -1.0 if sx == lx else 1.0
		draw_line(Vector2(sx,ty+60.0), Vector2(sx+dir*70.0,my),    brc, 9.0, true)
		draw_line(Vector2(sx,my+30.0), Vector2(sx+dir*70.0,ground_y), brc, 9.0, true)
	for px in [lx,rx]:
		draw_rect(Rect2(Vector2(px-22.0,ground_y-8.0), Vector2(44.0,22.0)), Color(0.50,0.50,0.52), true)

# ─────────────────────────────────────────────────────────────────────────────
# WALL SURFACE
# ─────────────────────────────────────────────────────────────────────────────

func _draw_rectangle_wall() -> void:
	if current_environment == "building": _draw_building_facade_wall(); return
	var ws := wall_max - wall_min
	draw_rect(Rect2(wall_min, ws), current_wall_color, true)
	var st := current_wall_color.lightened(0.09)
	_draw_grad_quad(wall_min.x, wall_min.y, ws.x, wall_min.y+ws.y*0.15,
		st, Color(st.r,st.g,st.b,0.0))
	_draw_grad_quad(wall_min.x, wall_max.y-ws.y*0.30, ws.x, wall_max.y,
		Color(0,0,0,0.0), Color(0,0,0,0.06))
	var ao_w := minf(ws.x*0.035, 16.0)
	_draw_grad_quad_h(wall_min.x, wall_min.y, wall_min.x+ao_w, wall_max.y,
		Color(0,0,0,0.09), Color(0,0,0,0.0))
	if wall_texture_enabled: draw_textured_wall(wall_min, ws)

func _draw_polygon_wall() -> void:
	var pp := PackedVector2Array(control_points)
	_safe_draw_polygon(pp, current_wall_color)
	if wall_texture_enabled:
		var p2   := PackedVector2Array(); var cols := PackedColorArray()
		for i in pp.size():
			p2.append(pp[i])
			var t := clampf((pp[i].y - wall_min.y) / max(wall_max.y - wall_min.y, 1.0), 0.0, 1.0)
			cols.append(Color(0,0,0, t*t*0.06))
		_safe_draw_vertex_polygon(p2, cols)

# ─────────────────────────────────────────────────────────────────────────────
# WALL MATERIAL TEXTURE  —  environment-specific surface grain
# ─────────────────────────────────────────────────────────────────────────────

func _draw_wall_material_texture() -> void:
	## Adds a subtle material-specific surface texture to the wall so it
	## doesn't look like a flat colour fill.  Each environment gets its own
	## visual grain: wood for gym, crack lines for granite, bedding for
	## sandstone, frost for ice, concrete for building.
	if not wall_valid: return
	if use_polygon_mode: return  # polygon walls use the existing shader path
	var rb := _get_weather_blend()

	match current_environment:
		"gym":
			# ── Vertical wood-grain streaks ────────────────────────────────
			var wood := current_wall_color.darkened(0.04)
			for si in int((wall_max.x - wall_min.x) / 80.0) + 1:
				var ss := (_scenery_seed ^ 0xA1B2) + si * 17
				var sx := wall_min.x + _hf(ss) * (wall_max.x - wall_min.x)
				var sw := 1.0 + _hf(ss + 1) * 2.5
				var sv := 0.01 + _hf(ss + 2) * 0.03
				draw_line(Vector2(sx, wall_min.y), Vector2(sx, wall_max.y),
					Color(wood.r + sv, wood.g + sv, wood.b + sv, 0.06), sw, true)
			# Subtle panel joint seam spaced every ~240 pixels
			var jx: float = floor(wall_min.x / 240.0) * 240.0
			while jx <= wall_max.x:
				if jx >= wall_min.x:
					draw_line(Vector2(jx, wall_min.y), Vector2(jx, wall_max.y),
						Color(0, 0, 0, 0.04), 0.8, true)
				jx += 240.0

		"granite":
			# ── Fine crack/fissure lines ───────────────────────────────────
			for ci in int((wall_max.x - wall_min.x) / 150.0) + 1:
				var cs := (_scenery_seed ^ 0xB3C4) + ci * 23
				var cx := wall_min.x + _hf(cs) * (wall_max.x - wall_min.x)
				var cy := wall_min.y + _hf(cs + 1) * (wall_max.y - wall_min.y)
				var clen := 20.0 + _hf(cs + 2) * 60.0
				var crank := (_hf(cs + 3) - 0.5) * 0.8
				var cend := Vector2(cx + sin(crank) * clen, cy + cos(crank) * clen)
				var crack_col := Color(0.38, 0.36, 0.34, 0.07 + _hf(cs + 4) * 0.06)
				draw_line(Vector2(cx, cy), cend, crack_col, 0.8 + _hf(cs + 5) * 1.2, true)
				# Forked branch
				if _hf(cs + 6) > 0.6:
					var fork_end := Vector2(
						cend.x + (_hf(cs + 7) - 0.5) * clen * 0.5,
						cend.y + (_hf(cs + 8) - 0.5) * clen * 0.5)
					draw_line(cend, fork_end, crack_col, 0.6, true)

		"sandstone":
			# ── Horizontal sedimentary bedding lines ───────────────────────
			var bedding_col := current_wall_color.darkened(0.06)
			var by: float = floor(wall_min.y / 60.0) * 60.0
			while by <= wall_max.y:
				if by >= wall_min.y:
					var bv := (_hf(_scenery_seed ^ int(by * 0.1)) - 0.5) * 0.03
					draw_line(Vector2(wall_min.x, by), Vector2(wall_max.x, by),
						Color(bedding_col.r + bv, bedding_col.g + bv, bedding_col.b + bv, 0.05 + absf(bv) * 0.5),
						1.0 + _hf(_scenery_seed ^ (int(by * 0.1) + 5)) * 2.0, true)
				by += 45.0 + _hf(_scenery_seed ^ int(by * 0.01)) * 30.0
			# Subtle undulating layer between beddings
			var uy: float = floor(wall_min.y / 120.0) * 120.0
			while uy <= wall_max.y:
				if uy >= wall_min.y:
					var ux := wall_min.x
					while ux <= wall_max.x:
						var uv := sin(ux * 0.015 + uy * 0.01) * 3.0
						draw_line(Vector2(ux, uy + uv), Vector2(ux + 30.0, uy + sin((ux + 30.0) * 0.015 + uy * 0.01) * 3.0),
							Color(0, 0, 0, 0.02), 0.6, true)
						ux += 30.0
				uy += 120.0

		"ice":
			# ── Frost hex crystal sparkles ─────────────────────────────────
			var frost_col := Color(0.82, 0.94, 1.0, 0.08 * (1.0 - rb * 0.5))
			for fi in int((wall_max.x - wall_min.x) / 200.0) + 1:
				var fs := (_scenery_seed ^ 0xC5D6) + fi * 29
				var fx := wall_min.x + _hf(fs) * (wall_max.x - wall_min.x)
				var fy := wall_min.y + _hf(fs + 1) * (wall_max.y - wall_min.y)
				var fr := 3.0 + _hf(fs + 2) * 8.0
				# Small hexagonal crystal indication
				var twinkle := sin(_cloud_time * (1.1 + _hf(fs + 3) * 2.3) + float(fi)) * 0.5 + 0.5
				draw_line(Vector2(fx - fr, fy), Vector2(fx + fr, fy), Color(frost_col.r, frost_col.g, frost_col.b, frost_col.a * twinkle), 0.8, true)
				draw_line(Vector2(fx - fr * 0.5, fy - fr * 0.87), Vector2(fx + fr * 0.5, fy + fr * 0.87), Color(frost_col.r, frost_col.g, frost_col.b, frost_col.a * twinkle * 0.6), 0.6, true)
				draw_line(Vector2(fx - fr * 0.5, fy + fr * 0.87), Vector2(fx + fr * 0.5, fy - fr * 0.87), Color(frost_col.r, frost_col.g, frost_col.b, frost_col.a * twinkle * 0.6), 0.6, true)

		"building":
			# ── Concrete pour joint detail ─────────────────────────────────
			var bjoint := current_wall_color.darkened(0.05)
			for hi in int((wall_max.y - wall_min.y) / 300.0) + 1:
				var hy2 := wall_min.y + float(hi) * 300.0 + _hf(_scenery_seed ^ (hi * 13)) * 30.0
				if hy2 > wall_max.y: break
				if hy2 >= wall_min.y:
					draw_line(Vector2(wall_min.x, hy2), Vector2(wall_max.x, hy2),
						Color(bjoint.r, bjoint.g, bjoint.b, 0.06), 1.2, true)

# ─────────────────────────────────────────────────────────────────────────────
# ICE SHEEN
# ─────────────────────────────────────────────────────────────────────────────

func _draw_ice_wall_sheen() -> void:
	if not wall_valid: return
	var sc : Color = _env.get("ice_sheen_color", Color(0.88,0.96,1.00))
	var ws := wall_max - wall_min
	for bi in 3:
		var bs := (_scenery_seed^0xACE0)+bi*37
		var bx := wall_min.x+_hf(bs)*ws.x; var bw := 14.0+_hf(bs+1)*38.0; var ba := 0.04+_hf(bs+2)*0.07
		_draw_grad_quad_h(bx, wall_min.y, bx+bw, wall_max.y, Color(sc.r,sc.g,sc.b,0.0), Color(sc.r,sc.g,sc.b,ba))
		_draw_grad_quad_h(bx+bw, wall_min.y, bx+bw*2.0, wall_max.y, Color(sc.r,sc.g,sc.b,ba), Color(sc.r,sc.g,sc.b,0.0))
	_draw_grad_quad(wall_min.x, wall_min.y, ws.x, wall_min.y+ws.y*0.08,
		Color(sc.r,sc.g,sc.b,0.14), Color(sc.r,sc.g,sc.b,0.0))
	draw_rect(Rect2(wall_min, ws), Color(sc.r,sc.g,sc.b,0.06), true)

# ─────────────────────────────────────────────────────────────────────────────
# WALL DEPTH & OUTLINE
# ─────────────────────────────────────────────────────────────────────────────

func _draw_wall_depth_shading() -> void:
	if not wall_valid: return
	var w := wall_max.x - wall_min.x
	_draw_grad_quad(wall_min.x-40.0, ground_y, w+80.0, ground_y+32.0, Color(0,0,0,0.24), Color(0,0,0,0.0))
	_draw_grad_quad(wall_min.x, ground_y-8.0, w, ground_y+6.0,        Color(0,0,0,0.0),  Color(0,0,0,0.14))
	if not use_polygon_mode:
		_draw_grad_quad(wall_min.x, wall_min.y-3.0, w, wall_min.y+6.0, Color(1,1,1,0.08), Color(1,1,1,0.0))

func _draw_wall_tonal_outline() -> void:
	if not wall_valid: return
	var wc := current_wall_color.darkened(wall_outline_darken)
	wc.a    = wall_outline_darken * 2.8
	if use_polygon_mode and control_points.size() >= 3:
		for i in control_points.size():
			if _is_ground_edge(i): continue
			draw_line(control_points[i], control_points[(i+1)%control_points.size()], wc, wall_outline_width, true)
	else:
		var tl  := wall_min; var tr2 := Vector2(wall_max.x,wall_min.y)
		var bl  := Vector2(wall_min.x,wall_max.y); var br := wall_max
		draw_line(tl,tr2,wc,wall_outline_width,true); draw_line(tl,bl,wc,wall_outline_width,true)
		draw_line(tr2,br,wc,wall_outline_width,true)
		var gc := (_env.get("ground_top",Color(0.22,0.52,0.14)) as Color).darkened(wall_outline_darken)
		gc.a = wc.a * 0.80
		draw_line(bl, br, gc, wall_outline_width, true)

# ─────────────────────────────────────────────────────────────────────────────
# BUILDING FACADE WALL
# ─────────────────────────────────────────────────────────────────────────────

func _draw_building_facade_wall() -> void:
	var tod : int = _env.get("city_time", 0)
	var rb  := _get_weather_blend()
	var base_col: Color; var dark_col: Color; var lite_col: Color
	match tod:
		1: base_col=Color(0.42,0.36,0.30); dark_col=Color(0.28,0.23,0.18); lite_col=Color(0.54,0.46,0.36)
		2: base_col=Color(0.22,0.22,0.26); dark_col=Color(0.14,0.14,0.18); lite_col=Color(0.28,0.28,0.34)
		_: base_col=Color(0.52,0.52,0.54); dark_col=Color(0.38,0.38,0.40); lite_col=Color(0.64,0.64,0.66)
	base_col=base_col.lerp(Color(0.34,0.36,0.40),rb*0.4); lite_col=lite_col.lerp(Color(0.40,0.42,0.46),rb*0.3)
	var w := wall_max.x-wall_min.x; var h := wall_max.y-wall_min.y
	for vi in 8:
		var t0 := float(vi)/8.0; var t1 := float(vi+1)/8.0
		_draw_grad_quad(wall_min.x, wall_min.y+t0*h, w, wall_min.y+t1*h,
			lite_col.lerp(dark_col, t0*t0*0.72+t0*0.28), lite_col.lerp(dark_col, t1*t1*0.72+t1*0.28))
	_draw_grad_quad_h(wall_max.x-minf(w*0.04,18.0), wall_min.y, wall_max.x, wall_max.y,
		Color(0,0,0,0.0), Color(0,0,0,0.10))
	var panel_w := 220.0; var panel_h := 160.0
	var vgx: float = floor(wall_min.x/panel_w)*panel_w
	while vgx <= wall_max.x:
		if vgx >= wall_min.x: draw_line(Vector2(vgx,wall_min.y),Vector2(vgx,wall_max.y),Color(dark_col.r,dark_col.g,dark_col.b,0.28),1.5,true)
		vgx += panel_w
	var hgy: float = floor(wall_min.y/panel_h)*panel_h
	while hgy <= wall_max.y:
		if hgy >= wall_min.y:
			var dt := clampf((hgy-wall_min.y)/h,0.0,1.0)
			draw_line(Vector2(wall_min.x,hgy),Vector2(wall_max.x,hgy),Color(dark_col.r,dark_col.g,dark_col.b,lerp(0.18,0.40,dt)),1.5,true)
		hgy += panel_h
	var win_w2 := panel_w*0.42; var win_h2 := panel_h*0.50
	var wmx := (panel_w-win_w2)*0.5; var wmy := (panel_h-win_h2)*0.5
	var lit_prob: float; var wg: Color; var wf: Color
	match tod:
		1: lit_prob=0.40; wg=Color(0.88,0.64,0.28,0.62); wf=Color(0.22,0.18,0.14)
		2: lit_prob=0.70; wg=Color(0.86,0.82,0.50,0.78); wf=Color(0.10,0.10,0.14)
		_: lit_prob=0.08; wg=Color(0.48,0.66,0.82,0.42); wf=Color(0.28,0.28,0.30)
	wg = wg.lerp(Color(0.38,0.44,0.52,wg.a), rb*0.4)
	var coli := 0; var cpx: float = floor(wall_min.x/panel_w)*panel_w
	while cpx < wall_max.x:
		var rowi := 0; var cpy: float = floor(wall_min.y/panel_h)*panel_h
		while cpy < wall_max.y:
			var wr := Rect2(cpx+wmx,cpy+wmy,win_w2,win_h2)
			var cl := wr.intersection(Rect2(wall_min,wall_max-wall_min))
			if cl.has_area():
				var ws2 := (coli*1117+rowi*337)^_scenery_seed
				_draw_grad_quad(cl.position.x-2.0,cl.position.y-2.0,cl.size.x+4.0,cl.position.y+2.0,
					Color(wf.r,wf.g,wf.b,0.5),Color(wf.r,wf.g,wf.b,0.0))
				if _hf(ws2) < lit_prob:
					var hv := (_hf(ws2+7)-0.5)*0.10
					var wv := Color(clampf(wg.r+hv*0.6,0,1),clampf(wg.g-hv*0.2,0,1),clampf(wg.b-hv*0.4,0,1),wg.a*(0.78+_hf(ws2+8)*0.26))
					draw_rect(cl, wv, true)
					if tod>=1: draw_rect(Rect2(cl.position+Vector2(1.5,1.5),cl.size-Vector2(3.0,3.0)),Color(wv.r,wv.g,wv.b,wv.a*0.38),true)
					if tod==0 and rb<0.5: draw_rect(Rect2(cl.position,Vector2(cl.size.x*0.22,cl.size.y*0.16)),Color(0.78,0.88,0.98,0.14*(1.0-rb*2.0)),true)
				else:
					draw_rect(cl, Color(dark_col.r,dark_col.g,dark_col.b,0.50), true)
			rowi+=1; cpy+=panel_h
		coli+=1; cpx+=panel_w
	draw_rect(Rect2(wall_min.x,wall_min.y,10.0,h),dark_col,true)
	draw_rect(Rect2(wall_max.x-10.0,wall_min.y,10.0,h),dark_col,true)
	var crh := 9.0
	draw_rect(Rect2(wall_min.x-4.0,wall_min.y-crh,w+8.0,crh),lite_col.lightened(0.07),true)
	draw_rect(Rect2(wall_min.x-4.0,wall_min.y,w+8.0,3.0),dark_col.darkened(0.12),true)
	if rb > 0.2:
		for si in int(10.0*rb):
			var ss := (_scenery_seed^0xC0DE)+si*43
			var per := h/(35.0+_hf(ss+3)*25.0)
			var ay  := fmod(_cloud_time/per+_hf(ss+4),1.0)*h
			if ay+18.0+_hf(ss+1)*30.0>h: continue
			draw_line(Vector2(wall_min.x+_hf(ss)*w,wall_min.y+ay),
					  Vector2(wall_min.x+_hf(ss)*w+1.0,wall_min.y+ay+18.0+_hf(ss+1)*30.0),
					  Color(0.60,0.70,0.88,(0.04+_hf(ss+2)*0.07)*rb),1.0,true)

# ─────────────────────────────────────────────────────────────────────────────
# GROUND DISPATCH
# ─────────────────────────────────────────────────────────────────────────────

# --- Forward declarations for methods defined in the child layer ---
func draw_textured_wall(start_pos: Vector2, size: Vector2) -> void:
	pass
func _draw_grad_quad(x: float, y0: float, w: float, y1: float, c_top: Color, c_bot: Color) -> void:
	pass
func _draw_grad_quad_h(x0: float, y0: float, x1: float, y1: float, c_left: Color, c_right: Color) -> void:
	pass
func _safe_draw_polygon(pts: PackedVector2Array, color: Color) -> void:
	pass
func _safe_draw_vertex_polygon(pts: PackedVector2Array, cols: PackedColorArray) -> void:
	pass
func _hf(v: int) -> float:
	return 0.0
