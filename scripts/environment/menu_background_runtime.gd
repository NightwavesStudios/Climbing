extends "res://scripts/environment/menu_background_base.gd"

func _ready() -> void:
	z_index = -100
	_scenery_seed = randi()
	_clouds.clear()
	_cloud_rng.randomize()
	for _i in CLOUD_COUNT:
		_clouds.append(_make_cloud(_cloud_rng, true))

func _process(delta: float) -> void:
	_cycle_t = fmod(_cycle_t + delta / cycle_duration, 1.0)
	_cloud_time += delta

	# Update cloud positions every frame (cheap)
	_update_clouds(delta)

	# Redraw every frame — smooth cloud/sun/star animation.
	queue_redraw()

	# Mouse parallax — update every frame for smooth response
	var vp   := get_viewport_rect().size
	var mp   := get_viewport().get_mouse_position()
	var norm := (mp / vp - Vector2(0.5, 0.5)) * 2.0
	var tgt  := Vector2(-norm.x * parallax_strength.x, -norm.y * parallax_strength.y)
	_parallax_offset = _parallax_offset.lerp(tgt, delta * parallax_speed)

# ─────────────────────────────────────────────────────────────────────────────
# PUBLIC API
# ─────────────────────────────────────────────────────────────────────────────

## Jump to a specific moment in the cycle.  0 = dawn, 0.25 = midday, 0.5 = sunset, 0.75 = night.
func set_time_of_day(t: float) -> void:
	_cycle_t = clampf(t, 0.0, 1.0)

# ─────────────────────────────────────────────────────────────────────────────
# COLOR PALETTE — derived entirely from cycle position
# ─────────────────────────────────────────────────────────────────────────────

## Returns a Dictionary with all scene colors for the current _cycle_t.
## t=0 dawn, t=0.25 midday, t=0.5 sunset, t=0.75 night, t=1 = dawn again.
func _get_palette() -> Dictionary:
	var t := _cycle_t

	# ── Key colour stops (dawn/day/sunset/dusk/night) ──────────────────────
	# sky_top
	var sky_tops := [
		Color(0.25, 0.18, 0.42),   # pre-dawn deep purple
		Color(0.92, 0.58, 0.78),   # dawn soft pink-purple
		Color(0.55, 0.68, 0.92),   # midday cool blue
		Color(0.72, 0.55, 0.85),   # afternoon lavender
		Color(0.95, 0.52, 0.68),   # sunset vibrant rose
		Color(0.65, 0.38, 0.58),   # dusk rich purple
		Color(0.09, 0.08, 0.22),   # night deep indigo
		Color(0.15, 0.12, 0.28),   # late night
		Color(0.25, 0.18, 0.42),   # loop
	]
	# sky_horizon
	var sky_horizons := [
		Color(0.85, 0.48, 0.55),
		Color(0.98, 0.72, 0.68),   # warm dawn
		Color(0.78, 0.85, 0.96),
		Color(0.88, 0.75, 0.92),
		Color(0.98, 0.68, 0.45),   # strong sunset orange-pink
		Color(0.78, 0.42, 0.55),
		Color(0.14, 0.16, 0.28),
		Color(0.18, 0.15, 0.32),
		Color(0.85, 0.48, 0.55),
	]
	# cloud color
	var cloud_colors := [
		Color(0.95, 0.82, 0.88, 0.78),
		Color(1.00, 0.88, 0.92, 0.88),
		Color(0.98, 0.96, 1.00, 0.92),
		Color(0.94, 0.90, 0.96, 0.85),
		Color(1.00, 0.82, 0.75, 0.88),
		Color(0.85, 0.65, 0.78, 0.78),
		Color(0.35, 0.38, 0.52, 0.65),
		Color(0.28, 0.30, 0.45, 0.55),
		Color(0.95, 0.82, 0.88, 0.78),
	]
	# sun / moon — richer golds
	var sun_colors := [
		Color(0.0,  0.0,  0.0 ),  # t=0.00 pre-dawn (black — sun hidden)
		Color(1.00, 0.64, 0.22),  # t=0.12 dawn warm
		Color(1.00, 0.86, 0.54),  # t=0.25 day golden
		Color(1.00, 0.78, 0.36),  # t=0.40
		Color(1.00, 0.52, 0.12),  # t=0.50 sunset deep orange
		Color(0.0,  0.0,  0.0 ),  # t=0.62 dusk (sun gone)
		Color(0.0,  0.0,  0.0 ),  # t=0.75 night
		Color(0.0,  0.0,  0.0 ),  # t=0.90 late night
		Color(0.0,  0.0,  0.0 ),  # t=1.00 loop back (stays black)
	]
	# mountain colors — list of 4 layers per key frame (more purple/gray tones)
	var mtn_palettes := [
		[Color(0.38,0.26,0.40), Color(0.28,0.19,0.30), Color(0.19,0.13,0.22), Color(0.12,0.08,0.16)],
		[Color(0.68,0.48,0.62), Color(0.52,0.36,0.48), Color(0.38,0.26,0.36), Color(0.24,0.16,0.24)],
		[Color(0.58,0.66,0.82), Color(0.44,0.54,0.72), Color(0.32,0.42,0.60), Color(0.20,0.30,0.48)],
		[Color(0.65,0.52,0.70), Color(0.48,0.38,0.55), Color(0.35,0.28,0.42), Color(0.22,0.18,0.28)],
		[Color(0.58,0.42,0.52), Color(0.42,0.28,0.38), Color(0.28,0.18,0.26), Color(0.16,0.10,0.16)],
		[Color(0.42,0.28,0.38), Color(0.30,0.19,0.28), Color(0.20,0.12,0.19), Color(0.12,0.07,0.12)],
		[Color(0.12,0.11,0.20), Color(0.08,0.08,0.15), Color(0.05,0.05,0.10), Color(0.03,0.03,0.07)],
		[Color(0.16,0.14,0.24), Color(0.11,0.10,0.18), Color(0.07,0.07,0.13), Color(0.04,0.04,0.08)],
		[Color(0.38,0.26,0.40), Color(0.28,0.19,0.30), Color(0.19,0.13,0.22), Color(0.12,0.08,0.16)],
	]
	# ground top — grayish purple / rocky tones
	var ground_tops := [
		Color(0.32, 0.26, 0.36),
		Color(0.45, 0.38, 0.45),
		Color(0.38, 0.45, 0.35),
		Color(0.40, 0.42, 0.38),
		Color(0.42, 0.36, 0.40),   # grayish purple
		Color(0.30, 0.25, 0.32),
		Color(0.14, 0.14, 0.19),
		Color(0.12, 0.13, 0.18),
		Color(0.32, 0.26, 0.36),
	]

	# ── Key frame positions ────────────────────────────────────────────────
	var keys := [0.00, 0.12, 0.25, 0.40, 0.50, 0.62, 0.75, 0.90, 1.00]

	# Find surrounding keys
	var ki := 0
	for i in range(keys.size() - 1):
		if t >= keys[i] and t < keys[i + 1]:
			ki = i
			break

	var local_t: float = (t - keys[ki]) / (keys[ki + 1] - keys[ki])
	# Smooth the interpolation
	local_t = local_t * local_t * (3.0 - 2.0 * local_t)

	var pal := {}
	pal["sky_top"]    = (sky_tops[ki]    as Color).lerp(sky_tops[ki + 1],    local_t)
	pal["sky_horiz"]  = (sky_horizons[ki] as Color).lerp(sky_horizons[ki + 1], local_t)
	pal["cloud"]      = (cloud_colors[ki] as Color).lerp(cloud_colors[ki + 1], local_t)
	pal["sun"]        = (sun_colors[ki]   as Color).lerp(sun_colors[ki + 1],   local_t)
	pal["ground_top"] = (ground_tops[ki]  as Color).lerp(ground_tops[ki + 1],  local_t)

	var ml: Array = []
	for li in range(4):
		ml.append((mtn_palettes[ki][li] as Color).lerp(mtn_palettes[ki + 1][li], local_t))
	pal["mtn_layers"] = ml

	# Derived flags
	pal["has_sun"]   = pal["sun"].r + pal["sun"].g + pal["sun"].b > 0.05
	pal["has_moon"]  = t > 0.58 or t < 0.10
	pal["has_stars"] = t > 0.65 or t < 0.08
	pal["sun_angle"] = t * TAU   # sun arc position

	return pal

# ─────────────────────────────────────────────────────────────────────────────
# CLOUD SYSTEM
# ─────────────────────────────────────────────────────────────────────────────

func _make_cloud(rng: RandomNumberGenerator, spread: bool) -> Dictionary:
	var vp    := get_viewport_rect()
	var layer := rng.randi() % CLOUD_LAYERS
	var depth_t := float(layer) / float(CLOUD_LAYERS - 1)

	# Layer-based sizing: far (layer 0) smaller → near (layer 2) larger
	var sx := 80.0 + rng.randf() * 160.0 + depth_t * 100.0
	var sy := 26.0 + rng.randf() * 34.0  + depth_t * 24.0

	# Speed parallax: far slow, near fast
	var speed := (0.10 + rng.randf() * 0.18) * (1.0 + depth_t * 0.9) * 42.0

	# Alpha depth cue: far more transparent
	var alpha: float = lerp(0.22, 0.48, depth_t) + rng.randf() * 0.32

	var y := vp.size.y * (0.02 + rng.randf() * 0.42)
	var x := vp.size.x * rng.randf() if spread else vp.size.x + sx + rng.randf() * 200.0

	return {
		"x": x, "y": y, "sx": sx, "sy": sy,
		"speed": speed, "alpha": alpha, "layer": layer, "seed": rng.randi(),
		"phase": rng.randf() * TAU,
	}

func _update_clouds(delta: float) -> void:
	_cloud_rng.seed = int(_cloud_time * 80.0) ^ 0xDEADBEEF
	for i in _clouds.size():
		var c = _clouds[i]
		# Horizontal drift
		c["x"] -= c["speed"] * delta
		# Gentle vertical bob — each cloud on its own phase
		c["y"] += sin(_cloud_time * (0.6 + float(c["layer"]) * 0.3) + c["phase"]) * delta * 3.5 * (1.0 + float(c["layer"]) * 0.4)
		if c["x"] + c["sx"] < -200.0:
			_clouds[i] = _make_cloud(_cloud_rng, false)
		else:
			_clouds[i] = c

# ─────────────────────────────────────────────────────────────────────────────
# DRAW DISPATCH
# ─────────────────────────────────────────────────────────────────────────────

func _draw() -> void:
	var pal := _get_palette()
	var vp  := get_viewport_rect()

	_draw_sky(vp, pal)
	if pal["has_stars"]: _draw_stars(vp, pal)
	if pal["has_moon"]:  _draw_moon(vp, pal)
	if pal["has_sun"]:   _draw_sun(vp, pal)
	_draw_mountains(vp, pal)
	_draw_clouds(pal)
	_draw_fog_base(vp, pal)
	_draw_ground(vp, pal)

# ─────────────────────────────────────────────────────────────────────────────
# SKY
# ─────────────────────────────────────────────────────────────────────────────

# --- Forward declarations for methods defined in the child layer ---
func _draw_sky(vp: Rect2, pal: Dictionary) -> void:
	pass
func _draw_stars(vp: Rect2, pal: Dictionary) -> void:
	pass
func _draw_sun(vp: Rect2, pal: Dictionary) -> void:
	pass
func _draw_moon(vp: Rect2, pal: Dictionary) -> void:
	pass
func _draw_mountains(vp: Rect2, pal: Dictionary) -> void:
	pass
func _draw_clouds(pal: Dictionary) -> void:
	pass
func _draw_fog_base(vp: Rect2, pal: Dictionary) -> void:
	pass
func _draw_ground(vp: Rect2, pal: Dictionary) -> void:
	pass
