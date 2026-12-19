# weather_modifier.gd
extends Node2D

enum WeatherType {
	NONE = 0,
	RAIN = 1,
	FOG = 2,
	SANDSTORM = 3,
	SNOW = 4,
	HAIL = 5,
	LIGHTNING = 6,
	WIND = 7,
}

## Emitted every physics frame with the current world-space wind vector.
## Connect in your player script, or rely on automatic push to "player" group.
signal wind_force_changed(force: Vector2)

# Nodes in this group receive automatic wind velocity push each physics frame.
const PLAYER_GROUP := "player"

var weather: int = WeatherType.NONE : set = set_weather
var intensity: float = 1.0

# ── Rain parameters ────────────────────────────────────────────────────────────
var rain_color       := Color(0.72, 0.82, 0.95, 0.72)
var rain_streak_len  := 80.0
var rain_angle_deg   := 12.0
var rain_speed       := 1100.0
var rain_density     := 300
var rain_wind        := 0.0

var splash_duration  := 0.30
var splash_radius    := 6.0

var rain_sky_top      := Color(0.14, 0.16, 0.22)
var rain_sky_horizon  := Color(0.28, 0.30, 0.36)
var rain_cloud_color  := Color(0.30, 0.32, 0.38, 1.0)
var rain_cloud_shadow := Color(0.18, 0.20, 0.26)
var rain_fog_color    := Color(0.22, 0.24, 0.30, 0.28)

# ── Snow parameters ────────────────────────────────────────────────────────────
var snow_density        := 800
var snow_speed          := 160.0
var snow_drift_speed    := 40.0
var snow_sway_frequency := 0.6
var snow_min_radius     := 1.5
var snow_max_radius     := 4.5
var snow_color          := Color(0.92, 0.95, 1.00, 0.88)
var snow_accum_height   := 18.0
var snow_accum_alpha    := 0.55
var snow_fog_color_top  := Color(0.80, 0.85, 0.95, 0.0)
var snow_fog_color_mid  := Color(0.82, 0.87, 0.96, 0.07)

var snow_sky_top      := Color(0.62, 0.68, 0.78)
var snow_sky_horizon  := Color(0.80, 0.84, 0.90)
var snow_cloud_color  := Color(0.88, 0.90, 0.94, 1.0)
var snow_cloud_shadow := Color(0.55, 0.60, 0.68)
var snow_fog_color    := Color(0.78, 0.82, 0.90, 0.22)

# ── Lightning parameters ───────────────────────────────────────────────────────
var lightning_bolt_color       := Color(0.88, 0.92, 1.00, 1.0)
var lightning_glow_color       := Color(0.70, 0.78, 1.00, 0.35)
var lightning_flash_color      := Color(0.82, 0.88, 1.00, 0.0)
var lightning_min_interval     := 2.5
var lightning_max_interval     := 9.0
var lightning_flash_duration   := 0.12
var lightning_bolt_duration    := 0.22
var lightning_bolt_width       := 2.5
var lightning_glow_width       := 7.0
var lightning_segments         := 10
var lightning_jitter           := 55.0
var lightning_branch_chance    := 0.30
var lightning_rain_density     := 350
var lightning_rain_speed       := 1300.0
var lightning_rain_angle_deg   := 18.0

var lightning_sky_top      := Color(0.08, 0.08, 0.14)
var lightning_sky_horizon  := Color(0.18, 0.18, 0.26)
var lightning_cloud_color  := Color(0.20, 0.20, 0.28, 1.0)
var lightning_cloud_shadow := Color(0.10, 0.10, 0.16)
var lightning_fog_color    := Color(0.16, 0.16, 0.24, 0.32)

# ── Fog parameters ─────────────────────────────────────────────────────────────
var fog_color            := Color(0.78, 0.80, 0.84, 1.0)
var fog_layers           := 6
var fog_scroll_speeds    := [18.0, 28.0, 12.0, 22.0, 9.0, 35.0]
var fog_layer_alphas     := [0.18, 0.13, 0.20, 0.11, 0.16, 0.09]
var fog_layer_heights    := [0.18, 0.24, 0.14, 0.30, 0.10, 0.22]
var fog_ground_alpha     := 0.60
var fog_ground_height    := 120.0
var fog_vignette_alpha   := 0.28
var fog_ambient_darken   := 0.22

var fog_sky_top      := Color(0.62, 0.64, 0.68)
var fog_sky_horizon  := Color(0.74, 0.76, 0.80)
var fog_cloud_color  := Color(0.80, 0.82, 0.86, 1.0)
var fog_cloud_shadow := Color(0.54, 0.56, 0.60)
var fog_fog_color    := Color(0.76, 0.78, 0.82, 0.45)

# ── Hail parameters ───────────────────────────────────────────────────────────
var hail_density         := 500
var hail_speed           := 900.0
var hail_angle_deg       := 8.0
var hail_min_radius      := 2.0
var hail_max_radius      := 5.5
var hail_color           := Color(0.88, 0.94, 1.00, 0.90)
var hail_bounce_chance   := 0.45
var hail_bounce_speed    := 220.0
var hail_bounce_gravity  := 480.0
var hail_bounce_duration := 0.35
var hail_wind            := 60.0
var hail_impact_color    := Color(0.85, 0.92, 1.00, 0.70)

var hail_sky_top      := Color(0.22, 0.24, 0.30)
var hail_sky_horizon  := Color(0.36, 0.38, 0.44)
var hail_cloud_color  := Color(0.38, 0.40, 0.46, 1.0)
var hail_cloud_shadow := Color(0.20, 0.22, 0.28)
var hail_fog_color    := Color(0.30, 0.32, 0.38, 0.30)

# ── Sandstorm parameters ──────────────────────────────────────────────────────
# Dense horizontal dust — looks like a wall of blowing sand, not rain.
# Streaks are long and nearly flat; particles are tiny elongated specks.
var sandstorm_density      := 900        # number of streak particles
var sandstorm_speed        := 680.0      # horizontal pixels / sec (base)
var sandstorm_wind         := 260.0      # extra horizontal push applied uniformly
var sandstorm_min_len      := 12.0       # shortest streak
var sandstorm_max_len      := 52.0       # longest streak (very horizontal)
var sandstorm_angle_deg    := 4.0        # slight downward angle (not like rain)
var sandstorm_color        := Color(0.80, 0.60, 0.28, 0.65)
var sandstorm_haze_color   := Color(0.76, 0.56, 0.22, 1.0)  # opaque base for flat overlay
var sandstorm_haze_alpha   := 0.62       # max alpha of the uniform amber overlay
var sandstorm_ground_alpha := 0.80       # dense dust roll at ground level
var sandstorm_ground_h     := 160.0      # height of ground dust band

var sandstorm_sky_top      := Color(0.46, 0.28, 0.08)
var sandstorm_sky_horizon  := Color(0.78, 0.54, 0.20)
var sandstorm_cloud_color  := Color(0.72, 0.56, 0.28, 0.90)
var sandstorm_cloud_shadow := Color(0.52, 0.36, 0.14)
var sandstorm_fog_sky      := Color(0.72, 0.52, 0.22, 0.50)

# ── Wind parameters ────────────────────────────────────────────────────────────
# Same physics as sandstorm but visually just faint air-movement streaks.
# No sand, no haze, no ground dust — pure wind.
var wind_density      := 600        # number of streak particles (fewer than sandstorm)
var wind_speed        := 750.0      # horizontal pixels / sec (base)
var wind_wind_val     := 280.0      # extra horizontal push
var wind_min_len      := 18.0       # shortest streak (slightly longer to show air flow)
var wind_max_len      := 60.0       # longest streak
var wind_angle_deg    := 3.0        # nearly horizontal
var wind_color        := Color(0.75, 0.80, 0.88, 0.28)  # very faint blue-grey
var wind_ground_h     := 80.0       # ground-level wind band height

var wind_sky_top      := Color(0.52, 0.56, 0.62)
var wind_sky_horizon  := Color(0.68, 0.72, 0.78)
var wind_cloud_color  := Color(0.72, 0.74, 0.78, 0.70)
var wind_cloud_shadow := Color(0.48, 0.50, 0.54)
var wind_fog_sky      := Color(0.64, 0.68, 0.72, 0.18)

# ── Shared internal state ─────────────────────────────────────────────────────
var _time:       float = 0.0
var _splashes:   Array[Dictionary] = []
var _wall_ref:   Node2D = null

var _blend: float = 0.0
const BLEND_SPEED := 1.2
const LAYERS      := 3

var _audio:              AudioStreamPlayer = null
var _audio_fading_in:    bool  = false
var _audio_fade_elapsed: float = 0.0
const RAIN_SFX_PATH    := "res://assets/audio/sfx/rain_sfx.wav"
const RAIN_VOLUME_DB   := -4.0
const RAIN_VOLUME_MIN  := -18.0
const FADE_IN_DURATION := 2.5

var _drop_rng := RandomNumberGenerator.new()

# ── Lightning internal state ───────────────────────────────────────────────────
var _lightning_timer:        float = 0.0
var _lightning_interval:     float = 0.0
var _lightning_flash_timer:  float = 0.0
var _lightning_bolt_timer:   float = 0.0
var _lightning_bolt_points:  Array[Vector2] = []
var _lightning_branches:     Array[Array]   = []
var _lightning_active:       bool = false
var _lightning_audio:        AudioStreamPlayer = null
const LIGHTNING_SFX_PATH := "res://assets/audio/sfx/thunder_sfx.wav"

# ── Fog internal state ─────────────────────────────────────────────────────────
var _fog_offsets: Array[float] = []

# ── Hail internal state (dictionaries — moderate count, draw_circle per stone) ─
var _hailstones:   Array[Dictionary] = []
var _hail_bounces: Array[Dictionary] = []

# ── Sandstorm internal state (dictionaries — moderate count, draw_multiline) ──
var _sand_particles: Array[Dictionary] = []
# Per-layer packed line arrays: interleaved [from, to] pairs for draw_multiline.
var _sand_lines: Array[PackedVector2Array] = [
	PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
var _sand_udx: float = 0.0   # precomputed unit direction x
var _sand_udy: float = 0.0   # precomputed unit direction y (slight downward)

# ── Wind internal state (reuses line-drawing pattern from sandstorm) ──────────
var _wind_particles: Array[Dictionary] = []
var _wind_lines: Array[PackedVector2Array] = [
	PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
var _wind_udx: float = 0.0
var _wind_udy: float = 0.0

# ── RAIN: Flat arrays for high-performance particle updates (600 drops) ───────
# Structure-of-arrays eliminates Dictionary key-lookup overhead.
var _rain_count: int = 0
var _rain_x: PackedFloat32Array
var _rain_y: PackedFloat32Array
var _rain_speed: PackedFloat32Array
var _rain_alpha: PackedFloat32Array
var _rain_len: PackedFloat32Array
var _rain_width: PackedFloat32Array
var _rain_wx: PackedFloat32Array
var _rain_layer: PackedByteArray
# Pre-allocated line arrays: filled in-place each frame, no clear+rebuild churn.
var _rain_lines: Array[PackedVector2Array] = [
	PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]

# ── SNOW: Flat arrays for high-performance particle updates (800 flakes) ──────
var _snow_count: int = 0
var _snow_x: PackedFloat32Array
var _snow_y: PackedFloat32Array
var _snow_radius: PackedFloat32Array
var _snow_speed: PackedFloat32Array
var _snow_phase: PackedFloat32Array
var _snow_drift: PackedFloat32Array
var _snow_alpha: PackedFloat32Array
var _snow_layer: PackedByteArray

# ── HAIL: packed draw arrays (dictionaries still store particle state) ────────
var _hail_points:  Array[PackedVector2Array] = [
	PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]
var _hail_radii:   Array[PackedFloat32Array] = [
	PackedFloat32Array(), PackedFloat32Array(), PackedFloat32Array()]
var _hail_streaks: Array[PackedVector2Array] = [
	PackedVector2Array(), PackedVector2Array(), PackedVector2Array()]

# Precomputed angle components
var _rain_udx: float = 0.0
var _rain_udy: float = 0.0
var _hail_udx: float = 0.0
var _hail_udy: float = 0.0

# ── Cached player reference (avoids get_nodes_in_group every physics frame) ──
var _cached_players: Array[Node2D] = []

# ── Wind gust system ─────────────────────────────────────────────────────────
var _gust_time:   float = 0.0
var _gust_strength: float = 0.0
var _gust_target: float = 0.0
const GUST_CHANGE_INTERVAL := 2.5

# ── Puddle accumulation (atmospheric ground pooling for rain/lightning/hail) ──
var _puddle_alpha: float = 0.0          # grows over time while rain is active
var _puddle_ripple_time: float = 0.0
const PUDDLE_MAX_ALPHA := 0.18
const PUDDLE_RAMP_SPEED := 0.04         # per second
const PUDDLE_DECAY_SPEED := 0.03

# ── Lightning afterglow (brief residual light after flash fades) ────────────
var _lightning_afterglow: float = 0.0
const AFTERGLOW_DECAY := 2.5

# ── Rain single-pass scratch (avoids re-creating arrays each frame) ─────────
var _rain_write_idx: Array[int] = [0, 0, 0]

# ── Atmospheric scene tint (weather bleeds color into environment) ──────────
var _scene_tint_color: Color = Color.TRANSPARENT

# ── Cached textures for GPU-batched particle rendering ─────────────────────
var _snowflake_tex: ImageTexture         # small white circle, GPU-friendly
var _hailstone_tex:  ImageTexture        # small light-grey circle for hail


# =============================================================================
# LIFECYCLE
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func set_weather(new_weather: int) -> void:
	pass
