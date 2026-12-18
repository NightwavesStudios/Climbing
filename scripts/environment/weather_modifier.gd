extends "res://scripts/environment/weather_draw.gd"
class_name WeatherModifier

func get_blend() -> float:
	return _blend

func get_weather() -> int:
	return weather

func get_active_sky_override() -> Dictionary:
	## Returns the sky colour overrides for the current weather type.
	## Each weather type stores its sky colours in a member dict keyed by weather type.
	match weather:
		WeatherType.RAIN:
			return _build_sky_dict(rain_sky_top, rain_sky_horizon, rain_cloud_color, rain_cloud_shadow, rain_fog_color)
		WeatherType.SNOW:
			return _build_sky_dict(snow_sky_top, snow_sky_horizon, snow_cloud_color, snow_cloud_shadow, snow_fog_color)
		WeatherType.LIGHTNING:
			return _build_sky_dict(lightning_sky_top, lightning_sky_horizon, lightning_cloud_color, lightning_cloud_shadow, lightning_fog_color)
		WeatherType.FOG:
			return _build_sky_dict(fog_sky_top, fog_sky_horizon, fog_cloud_color, fog_cloud_shadow, fog_fog_color)
		WeatherType.HAIL:
			return _build_sky_dict(hail_sky_top, hail_sky_horizon, hail_cloud_color, hail_cloud_shadow, hail_fog_color)
		WeatherType.SANDSTORM:
			return _build_sky_dict(sandstorm_sky_top, sandstorm_sky_horizon, sandstorm_cloud_color, sandstorm_cloud_shadow, sandstorm_fog_sky)
		WeatherType.WIND:
			return _build_sky_dict(wind_sky_top, wind_sky_horizon, wind_cloud_color, wind_cloud_shadow, wind_fog_sky)
		_:
			return {}

static func _build_sky_dict(sky_top: Color, sky_horizon: Color, cloud_color: Color, cloud_shadow: Color, fog_color: Color) -> Dictionary:
	return {
		"sky_top": sky_top, "sky_horizon": sky_horizon,
		"cloud_color": cloud_color, "cloud_shadow": cloud_shadow,
		"fog_color": fog_color,
	}

func get_hold_friction_modifier() -> float:
	match weather:
		WeatherType.RAIN:      return lerp(1.0, 0.60, _blend)
		WeatherType.SNOW:      return lerp(1.0, 0.50, _blend)
		WeatherType.LIGHTNING: return lerp(1.0, 0.58, _blend)
		WeatherType.FOG:       return lerp(1.0, 0.82, _blend)
		WeatherType.HAIL:      return lerp(1.0, 0.45, _blend)
		WeatherType.SANDSTORM: return lerp(1.0, 0.72, _blend)
		WeatherType.WIND:      return lerp(1.0, 0.72, _blend)
		_:                     return 1.0

func get_stamina_drain_modifier() -> float:
	match weather:
		WeatherType.RAIN:      return lerp(1.0, 1.28, _blend)
		WeatherType.SNOW:      return lerp(1.0, 1.35, _blend)
		WeatherType.LIGHTNING: return lerp(1.0, 1.40, _blend)
		WeatherType.FOG:       return lerp(1.0, 1.15, _blend)
		WeatherType.HAIL:      return lerp(1.0, 1.45, _blend)
		WeatherType.SANDSTORM: return lerp(1.0, 1.32, _blend)
		WeatherType.WIND:      return lerp(1.0, 1.32, _blend)
		_:                     return 1.0

func get_gravity_modifier() -> float:
	return 1.0

func get_wind_force() -> Vector2:
	# Values are in pixels/sec² effectively — tuned so a CharacterBody2D
	# with typical move_and_slide feels a noticeable but not overwhelming push.
	var gust_factor := _gust_strength * 0.3  # ±30% gust modulation
	match weather:
		WeatherType.RAIN:
			# Light sideways push — modulated by gusts for dynamic feel
			return Vector2(120.0 * _blend * intensity * (1.0 + gust_factor), 0.0)
		WeatherType.SNOW:
			# Gentle swaying gust with gust overlay
			var sway := sin(_time * snow_sway_frequency * TAU) * 0.6 \
					  + sin(_time * snow_sway_frequency * TAU * 2.3) * 0.4
			return Vector2(sway * 80.0 * _blend * intensity * (1.0 + gust_factor * 0.8), 0.0)
		WeatherType.LIGHTNING:
			# Strong, gusty — erratic direction changes with gust layer
			var gust := sin(_time * 1.3) * 0.5 \
					  + sin(_time * 3.1) * 0.3 \
					  + sin(_time * 7.4) * 0.2
			return Vector2(gust * 280.0 * _blend * intensity * (1.0 + gust_factor), 0.0)
		WeatherType.HAIL:
			# Steady strong push in hail_wind direction, gusted
			return Vector2(hail_wind * 1.8 * _blend * intensity * (1.0 + gust_factor * 0.5), 0.0)
		WeatherType.SANDSTORM:
			# Very strong constant push — sandstorm is the windiest weather
			return Vector2(sandstorm_wind * 2.2 * _blend * intensity * (1.0 + gust_factor), 0.0)
		WeatherType.WIND:
			# Same strong constant push as sandstorm — pure wind, no sand
			return Vector2(wind_wind_val * 2.2 * _blend * intensity * (1.0 + gust_factor * 1.2), 0.0)
		_:
			return Vector2.ZERO

func _get_draw_bounds() -> Vector4:
	# Always derive bounds from the actual camera viewport in world space.
	# This covers any zoom level — zooming out just makes the viewport rect larger
	# in world coords, so the weather always fills it with a safety margin.
	var vp := get_viewport()
	if vp:
		var ct      := vp.get_canvas_transform()
		var vp_size := vp.get_visible_rect().size
		# Inverse of canvas transform gives the world-space rect of the visible area.
		var ct_inv   := ct.affine_inverse()
		var tl_world := ct_inv * Vector2.ZERO
		var br_world := ct_inv * vp_size
		# Add a generous margin so particles don't pop in at screen edges.
		const MARGIN := 400.0
		var x := tl_world.x - MARGIN
		var y := tl_world.y - MARGIN
		var w := (br_world.x - tl_world.x) + MARGIN * 2.0
		var h := (br_world.y - tl_world.y) + MARGIN * 2.0
		return Vector4(x, y, w, h)
	# Fallback: wall bounds with large expansion
	if _wall_ref and _wall_ref.has_method("get_bounds"):
		var b: Dictionary = _wall_ref.get_bounds()
		if b.get("valid", false):
			const EXP := 2000.0
			return Vector4(b["min"].x - EXP, b["min"].y - EXP,
						   (b["max"].x - b["min"].x) + EXP * 2.0,
						   (b["max"].y - b["min"].y) + EXP * 2.0)
	if is_inside_tree():
		var vs := get_viewport_rect().size
		return Vector4(-vs.x * 2.0, -vs.y * 2.0, vs.x * 4.0, vs.y * 4.0)
	# Node not in tree — return a safe large rect
	return Vector4(-2000.0, -2000.0, 4000.0, 4000.0)
