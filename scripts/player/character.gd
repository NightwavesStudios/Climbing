extends "res://scripts/player/character_grabs.gd"

func _draw() -> void:
	if aesthetic:
		_draw_stick_figure()

# =============================================================================
#  SHADOW CHILD NODE
# =============================================================================

func _ensure_shadow_node() -> void:
	if _shadow_node != null and is_instance_valid(_shadow_node):
		return
	_shadow_node = CharacterShadowDrawer.new()
	_shadow_node.z_index = -1
	_shadow_node.name    = "ShadowLayer"
	add_child(_shadow_node)
	_shadow_node.owner_ref = self


# =============================================================================
#  STICK FIGURE + TONAL OUTLINE
# =============================================================================

func _outline_color(col: Color) -> Color:
	return CharacterFigure.outline_color(self, col)


func _draw_stick_figure() -> void:
	CharacterFigure.draw_stick_figure(self)

# =============================================================================
#  ENVIRONMENT
# =============================================================================

# =============================================================================
#  WIND (weather)
# =============================================================================

func _ensure_weather_modifier() -> void:
	if _weather_modifier == null or not is_instance_valid(_weather_modifier):
		_weather_modifier = get_tree().get_first_node_in_group("weather_modifier")


func _get_wind_force_world() -> Vector2:
	_ensure_weather_modifier()
	if _weather_modifier and _weather_modifier.has_method("get_wind_force"):
		return _weather_modifier.get_wind_force()
	return Vector2.ZERO


func _get_attached_limb_count() -> int:
	var n := 0
	for s in _limbs:
		if s.hold != null and not s.is_grabbing:
			n += 1
	return n


## 0..1 — how much of the wind the body catches right now.
## Fewer limbs on the wall means more exposed to the wind.
func _get_wind_exposure() -> float:
	return WIND_EXPOSURE_BY_ATTACHED[clampi(_get_attached_limb_count(), 0, 4)]


## Smoothly tracks how strongly the wind currently affects the climber,
## combining raw wind strength with limb exposure. Drives grip pressure and
## grab-radius penalties so the sandstorm genuinely makes climbing harder.
func _update_wind_influence(delta: float) -> void:
	var wf := _get_wind_force_world()
	var target := 0.0
	if not wf.is_zero_approx():
		var strength := clampf(wf.length() / WIND_FULL_FORCE, 0.0, 1.0)
		target = strength * _get_wind_exposure()
	_wind_influence = lerpf(_wind_influence, target, minf(1.0, delta * 4.0))


## True while the climber is in a fall: airborne with no holds and falling fast,
## or currently hanging on the rope after a catch. Wind must not shove the body
## sideways during a fall — with the rope engaged the sandstorm otherwise keeps
## pushing the dangling player indefinitely.
func _is_in_fall_state() -> bool:
	if _count_held_limbs() == 0 and com_velocity.y > FALL_VELOCITY_THRESHOLD:
		return true
	if rope_system == null or not is_instance_valid(rope_system):
		return false
	var rs := rope_system as RopeSystem
	return rs != null and rs.catch_state != RopeSystem.CatchState.IDLE


## Called every physics frame by the WeatherModifier with this frame's wind
## impulse (px/s). Pushes the whole body to the right — the fewer limbs attached
## to the wall, the more the wind moves the climber.
func apply_wind_force(force: Vector2) -> void:
	if _is_in_fall_state():
		return
	var exposure := _get_wind_exposure()
	if exposure <= 0.0:
		return
	com_velocity += force * exposure


## Visual-only downwind drift for a FREE limb, in px. Purely cosmetic — never
## touches physics. Makes legs/arms visibly trail sideways and flutter in the
## wind, so the storm reads clearly even before it moves the body. Held limbs
## stay planted. Direction follows the actual wind force vector.
func _get_wind_limb_drift(s: LimbState, t: float) -> Vector2:
	if _wind_influence <= 0.01 or s.hold != null:
		return Vector2.ZERO
	var wx := _get_wind_force_world().x
	if absf(wx) < 1.0:
		return Vector2.ZERO
	var dir := signf(wx)
	var phase := 0.0 if s.is_left else PI * 0.7
	var fl := Vector2(
		sin(t * WIND_VISUAL_FLUTTER_RATE + phase),
		cos(t * WIND_VISUAL_FLUTTER_RATE * 0.8 + phase) * 0.7)
	return (Vector2(dir, 0.0) * WIND_VISUAL_DRIFT + fl * WIND_VISUAL_FLUTTER) * _wind_influence


func _get_light_info() -> Dictionary:
	var env_wall: Node2D = get_tree().get_first_node_in_group("environment_walls")
	if not env_wall:
		return {"direction": Vector2(0.3, 1.0).normalized(), "intensity": 0.38, "ambient": 0.14}
	var env: Dictionary = env_wall.get("_env") if env_wall.get("_env") != null else {}
	var wmod: Node        = _weather_modifier
	var weather_type: int = 0
	if wmod and "weather" in wmod: weather_type = int(wmod.weather)
	if weather_type == 4:  # fog
		var blend: float = float(wmod.get_blend()) if wmod.has_method("get_blend") else 1.0
		return {"direction": Vector2(0.0, 1.0), "intensity": lerp(0.34, 0.07, blend), "ambient": lerp(0.12, 0.20, blend)}
	var weather_shadow_mult: float = 1.0
	if weather_type in [1, 3, 5]:  # rain, lightning, hail
		var blend: float = float(wmod.get_blend()) if wmod.has_method("get_blend") else 0.0
		weather_shadow_mult = lerp(1.0, 0.42, blend)
	if not env.get("has_sun", true):
		return {"direction": Vector2(0.0, 1.0), "intensity": 0.11 * weather_shadow_mult, "ambient": 0.07}
	var sun_color: Color = env.get("sun_color", Color(1.0, 0.95, 0.70)) as Color
	var sun_lum:   float = sun_color.r * 0.299 + sun_color.g * 0.587 + sun_color.b * 0.114
	var sky_top:   Color = env.get("sky_top",   Color(0.20, 0.45, 0.78)) as Color
	var sky_lum:   float = sky_top.r * 0.299 + sky_top.g * 0.587 + sky_top.b * 0.114
	var sky_horiz: Color = env.get("sky_horizon", Color(0.72, 0.85, 0.95)) as Color
	var is_dusk:   bool  = sky_horiz.r > sky_horiz.b + 0.15
	var direction: Vector2; var intensity: float; var ambient: float
	if is_dusk:
		direction = Vector2(0.55, 0.95).normalized(); intensity = 0.44 * sun_lum * weather_shadow_mult; ambient = 0.17
	elif sky_lum < 0.15:
		direction = Vector2(0.0, 1.0); intensity = 0.05 * weather_shadow_mult; ambient = 0.03
	else:
		direction = Vector2(0.28, 0.96).normalized(); intensity = clamp(sun_lum * 0.54, 0.20, 0.54) * weather_shadow_mult; ambient = 0.11
	if env.get("has_gym_interior", false):
		direction = Vector2(0.12, 1.0).normalized(); intensity = 0.18 * weather_shadow_mult; ambient = 0.22
	return {"direction": direction, "intensity": intensity, "ambient": ambient}

# =============================================================================
#  EXTERNAL API
# =============================================================================

func set_climbing_discipline(discipline: int) -> void:
	current_discipline = discipline

func set_rope_system(rope: Node2D) -> void:
	if rope == null or not is_instance_valid(rope):
		rope_system = null
	else:
		rope_system = rope

func get_climbing_discipline() -> int:        return current_discipline
