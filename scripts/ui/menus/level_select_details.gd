extends "res://scripts/ui/menus/level_select_setup.gd"

func _tod_game_to_diagram(tod: int) -> float:
	match tod:
		0: return 0.25   # day → noon
		1: return 0.5    # dusk → sunset
		2: return 0.75   # night
		_: return 0.5    # random/default → noon

## Returns a human-readable label for a time_of_day value (0–1, 0.5 = noon).
## Returns "" when it's close enough to midday that no label is warranted.
func _time_of_day_label(tod: float) -> String:
	# Normalise to 0–24 h
	var hour := fmod(tod * 24.0, 24.0)
	if   hour >= 5.0  and hour < 8.0:  return "Dawn"
	elif hour >= 8.0  and hour < 11.5: return "Morning"
	elif hour >= 11.5 and hour < 13.5: return ""         # midday — unremarkable, no tag
	elif hour >= 13.5 and hour < 17.0: return "Afternoon"
	elif hour >= 17.0 and hour < 20.0: return "Dusk"
	elif hour >= 20.0 and hour < 22.0: return "Evening"
	else:                               return "Night"

# =============================================================================
# TAG / STAT HELPERS
# =============================================================================

func _add_tag(parent: HBoxContainer, text: String, bg: Color) -> void:
	if text == "":
		return
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left",   8)
	m.add_theme_constant_override("margin_right",  8)
	m.add_theme_constant_override("margin_top",    3)
	m.add_theme_constant_override("margin_bottom", 3)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	m.add_child(lbl)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.corner_radius_top_left     = 3
	style.corner_radius_top_right    = 3
	style.corner_radius_bottom_left  = 3
	style.corner_radius_bottom_right = 3
	panel.add_theme_stylebox_override("panel", style)
	panel.add_child(m)
	parent.add_child(panel)

func _add_stat(parent: VBoxContainer, label_text: String, value_text: String, value_color: Color) -> void:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 2)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.28))
	var val := Label.new()
	val.text = value_text
	val.add_theme_font_size_override("font_size", 14)
	val.add_theme_color_override("font_color", value_color)
	val.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(lbl)
	row.add_child(val)
	parent.add_child(row)

# =============================================================================
# GRAYSCALE DESATURATION  — makes the route diagram fully monotone
# =============================================================================

func _desaturate_diagram(diagram_root: Control) -> void:
	# The diagram wrapper has a SubViewportContainer as its first child.
	# Apply the grayscale shader to the SubViewportContainer so every pixel
	# (wall, holds, crashpads, weather) renders in pure grayscale.
	var svc := diagram_root.get_child(0) as SubViewportContainer
	if not svc:
		return
	var shader := preload("res://scripts/shaders/grayscale.gdshader")
	if not shader:
		return
	var mat := ShaderMaterial.new()
	mat.shader = shader
	svc.material = mat

# =============================================================================
# LOCKED OVERLAY  — applied on top of the full route diagram for locked routes
# =============================================================================

func _apply_locked_overlay(parent: Control) -> void:
	# ── Muted gray veil ────────────────────────────────────────────────────
	var veil := ColorRect.new()
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.color = Color(0.25, 0.25, 0.25, 0.35)
	veil.mouse_filter = Control.MOUSE_FILTER_PASS
	parent.add_child(veil)

	# ── Lock icon via res://assets/locked.png ─────────────────────────────────
	var lock_tex = load("res://assets/locked.png")
	if lock_tex:
		var tex_rect := TextureRect.new()
		tex_rect.name         = "LockIcon"
		tex_rect.texture      = lock_tex
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.size         = lock_tex.get_size()
		var s := LOCK_SIZE / maxf(lock_tex.get_size().x, lock_tex.get_size().y)
		tex_rect.scale        = Vector2(s, s)
		tex_rect.anchor_left   = 0.5
		tex_rect.anchor_top    = 0.5
		tex_rect.anchor_right  = 0.5
		tex_rect.anchor_bottom = 0.5
		tex_rect.offset_left   = -LOCK_SIZE / 2.0
		tex_rect.offset_top    = -LOCK_SIZE / 2.0
		tex_rect.offset_right  =  LOCK_SIZE / 2.0
		tex_rect.offset_bottom =  LOCK_SIZE / 2.0
		tex_rect.modulate      = Color(1, 1, 1, 0.60)
		parent.add_child(tex_rect)
	else:
		# Fallback: procedural drawn lock
		var lock_canvas := Control.new()
		lock_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lock_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock_canvas.draw.connect(func():
			var cs := lock_canvas.size
			var cx  := cs.x * 0.5
			var cy  := cs.y * 0.45
			var _scale = clamp(min(cs.x, cs.y) / 220.0, 0.7, 1.6)
			var body_w    = 40.0 * _scale
			var body_h    = 30.0 * _scale
			var shackle_r = 16.0 * _scale
			var lc  := Color(1, 1, 1, 0.60)
			var lc2 := Color(1, 1, 1, 0.10)
			var shackle_cy = cy - body_h * 0.5
			lock_canvas.draw_arc(Vector2(cx, shackle_cy), shackle_r, PI, TAU, 40, lc, 4.5 * _scale)
			lock_canvas.draw_rect(Rect2(cx - body_w*0.5, cy - body_h*0.5, body_w, body_h), lc)
			lock_canvas.draw_rect(Rect2(cx - body_w*0.5, cy - body_h*0.5, body_w, body_h), lc2, true)
			lock_canvas.draw_circle(Vector2(cx, cy - 2*_scale), 5.5*_scale, Color(0,0,0,0.4))
			lock_canvas.draw_rect(Rect2(cx - 3*_scale, cy + 4*_scale, 6*_scale, 8*_scale), Color(0,0,0,0.4))
		)
		parent.add_child(lock_canvas)

# =============================================================================
# ROUTE DIAGRAM
# =============================================================================

func _build_route_diagram(
		json:              Dictionary,
		weather_int:       int   = 0,
		weather_intensity: float = 1.0,
		_time_of_day:      float = 0.5,
		crashpads_data:    Array = []
) -> Control:

	var holds:        Array      = json.get("holds",        [])
	var wall_polygon: Dictionary = json.get("wall_polygon", {})
	var environment:  String     = json.get("environment",  "gym")

	# ── World bounds ──────────────────────────────────────────────────────────
	var bmin := Vector2(INF, INF)
	var bmax := Vector2(-INF, -INF)
	var poly_points: Array = wall_polygon.get("points", [])
	if poly_points.size() >= 3:
		for pt in poly_points:
			var p := Vector2(pt.get("x", 0.0), pt.get("y", 0.0))
			bmin = bmin.min(p); bmax = bmax.max(p)
	else:
		for hd in holds:
			var p := Vector2(hd.get("x", 0.0), hd.get("y", 0.0))
			bmin = bmin.min(p); bmax = bmax.max(p)
	for cp in crashpads_data:
		var p := Vector2(cp.get("x", 0.0), cp.get("y", 0.0))
		bmin = bmin.min(p); bmax = bmax.max(p)

	if bmin.x == INF:
		bmin = Vector2(-200, -400); bmax = Vector2(200, 0)

	var pad_world := 80.0
	bmin -= Vector2(pad_world, pad_world)
	bmax += Vector2(pad_world, pad_world)
	var world_size := bmax - bmin

	var svc := SubViewportContainer.new()
	svc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	svc.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	svc.stretch = true

	var svp := SubViewport.new()
	svp.size = PREVIEW_VP_SIZE
	svp.transparent_bg = false
	svp.render_target_update_mode = SubViewport.UPDATE_ONCE  # static preview — no need for 60fps re-render
	svc.add_child(svp)

	var zoom_x := float(PREVIEW_VP_SIZE.x) / world_size.x
	var zoom_y := float(PREVIEW_VP_SIZE.y) / world_size.y
	var zoom   = min(zoom_x, zoom_y) * 0.95
	var cam := Camera2D.new()
	cam.position = (bmin + bmax) * 0.5
	cam.zoom = Vector2(zoom, zoom)
	svp.add_child(cam)

	# ── Dynamic wall ──────────────────────────────────────────────────────────
	const WALL_SCRIPT_PATH    := "res://scripts/climbing/dynamic_wall.gd"
	const WEATHER_SCRIPT_PATH := "res://scripts/environment/weather_modifier.gd"

	if not ResourceLoader.exists(WALL_SCRIPT_PATH):
		push_warning("LevelLoader preview: dynamic_wall.gd not found")
	else:
		var wall_script = load(WALL_SCRIPT_PATH)
		var wall: Node2D = wall_script.new()
		wall.z_index = -10

		# ── Pre-wire all properties BEFORE add_child so _ready() sees them ────
		wall.set("wall_min",   Vector2(bmin.x, bmin.y))
		wall.set("wall_max",   Vector2(bmax.x, bmax.y))
		wall.set("ground_y",   bmax.y)
		wall.set("wall_valid", true)
		wall.set("current_environment", environment.to_lower())

		var env_config = get_node_or_null("/root/EnvironmentConfig")
		if env_config:
			for env_type in env_config.get_all_environment_types():
				if env_config.get_environment_name(env_type).to_lower() == environment.to_lower():
					env_config.set_environment(env_type)
					break
			var env_data = env_config.get_environment_data()
			wall.set("current_wall_color", env_data.get("wall_color",          Color(0.82, 0.75, 0.62)))
			wall.set("background_color",   env_data.get("background_color",    Color(0.53, 0.81, 0.92)))
			wall.set("show_bolt_holes",    env_data.get("show_bolt_holes",      false))
			wall.set("is_granite",         env_data.get("show_granite_texture", false))

		# ── Pre-create WeatherModifier and attach it to the wall BEFORE
		#    add_child(wall), so DynamicWall._init_weather() finds it via
		#    get_node_or_null("WeatherModifier") and skips re-creating it.
		#    We set intensity + weather BEFORE the node enters the tree so
		#    WeatherModifier._ready() -> set_weather() fires with the right type.
		if weather_int > 0 and ResourceLoader.exists(WEATHER_SCRIPT_PATH):
			var wm_script = load(WEATHER_SCRIPT_PATH)
			var wm: Node2D = wm_script.new()
			wm.name      = "WeatherModifier"
			wm.set("intensity", clamp(weather_intensity, 0.0, 1.0))
			wm.set("weather",   weather_int)
			# _wall_ref is set in WeatherModifier._ready() as get_parent(),
			# which will be the wall — so no manual wiring needed.
			wall.add_child(wm)

		# ── Now enter the scene tree ──────────────────────────────────────────
		svp.add_child(wall)

		# ── Post-ready setup ──────────────────────────────────────────────────
		if not wall_polygon.is_empty() and wall.has_method("set_polygon_data"):
			wall.set_polygon_data(wall_polygon)

		# ── Time-of-day override ───────────────────────────────────────────
		var tod_int := int(json.get("time_of_day", -1))
		if tod_int >= 0 and wall.has_method("set_time_of_day"):
			wall.set_time_of_day(tod_int)
		elif wall.has_method("_apply_environment_theme"):
			wall._apply_environment_theme()

		wall.queue_redraw()

	# ── Holds ─────────────────────────────────────────────────────────────────
	var registry = get_node_or_null("/root/HoldRegistry")

	for hd in holds:
		var type := (hd.get("type", "JUG") as String).to_upper()

		var hold_scene: PackedScene = null
		if registry:
			hold_scene = registry.get_hold_scene(type)
		if hold_scene == null:
			var scene_path: String = HOLD_SCENE_MAP.get(type, "")
			if scene_path == "" or not ResourceLoader.exists(scene_path):
				push_warning("LevelLoader preview: skipping unknown hold type '%s'" % type)
				continue
			hold_scene = load(scene_path)
		if not hold_scene:
			continue

		var hold_node = hold_scene.instantiate()
		hold_node.position = Vector2(hd.get("x", 0.0), hd.get("y", 0.0))
		if hd.has("rotation"):
			hold_node.rotation = hd.get("rotation")
		if type == "FOOT":
			hold_node.scale    = Vector2(0.2, 0.2)
			hold_node.modulate = Color(1.0, 1.0, 1.0, 0.5)
		svp.add_child(hold_node)

	# ── Crashpads ─────────────────────────────────────────────────────────────
	if crashpads_data.size() > 0 and ResourceLoader.exists(CRASHPAD_SCENE):
		var crashpad_scene: PackedScene = load(CRASHPAD_SCENE)
		if crashpad_scene:
			for cp in crashpads_data:
				var pad = crashpad_scene.instantiate()
				pad.position = Vector2(cp.get("x", 0.0), cp.get("y", 0.0))
				if cp.has("rotation"):
					pad.rotation = cp.get("rotation")
				svp.add_child(pad)

	# Weather animates; everything else in a preview is static. Drive the
	# animated case from a low-rate timer instead of re-rendering every frame.
	if weather_int > 0:
		_start_weather_preview(svp)
	else:
		_defer_freeze_viewport(svp)

	var wrapper := Control.new()
	wrapper.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrapper.size_flags_vertical   = Control.SIZE_EXPAND_FILL
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wrapper.add_child(svc)

	return wrapper

## Keep a weather preview alive at a fixed, low rate. The Timer is parented to
## the viewport, so it dies with the page and can never tick a freed target.

# --- Forward declarations for methods defined in the child layer ---
func _start_weather_preview(svp: SubViewport) -> void:
	pass
func _defer_freeze_viewport(svp: SubViewport) -> void:
	pass
