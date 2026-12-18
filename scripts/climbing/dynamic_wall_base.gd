## dynamic_wall.gd NEW AND BROKEN ONE
## Procedural climbing-wall renderer.  Handles sky, mountains, clouds,
## ground, weather, the wall surface itself, and the polygon editor overlay.
##
## All drawing is done in _draw().  No Sprite or Texture nodes are used.
## The wall is rebuilt by calling  calculate_bounds_from_holds()  or
## set_polygon_data().  update_environment_settings()  re-reads EnvironmentConfig
## and triggers a redraw.
extends Node2D

# ─────────────────────────────────────────────────────────────────────────────
# EXPORTS
# ─────────────────────────────────────────────────────────────────────────────

@export var use_polygon_mode:   bool  = false
@export var edit_mode:          bool  = false

@export_group("Wall surface")
@export var wall_texture_enabled: bool  = true
@export var texture_variation:    float = 0.03

@export_group("Outline")
@export var wall_outline_width:                   float = 5.5
@export_range(0.0, 1.0, 0.01) var wall_outline_darken: float = 0.25

@export_group("")

# ─────────────────────────────────────────────────────────────────────────────
# CONSTANTS
# ─────────────────────────────────────────────────────────────────────────────

const WALL_PADDING_TOP    = 100.0
const WALL_PADDING_BOTTOM = 150.0
const WALL_PADDING_SIDES  = 100.0
const BACKGROUND_EXPANSION = 2000.0

const POINT_RADIUS    = 10.0
const POINT_GRAB_RADIUS = 20.0
const EDGE_CLICK_DISTANCE = 15.0

const CLOUD_COUNT  = 10
const CLOUD_LAYERS = 3

const REDRAW_INTERVAL = 1.0 / 12.0   # 12 fps — background doesn't need 60 fps
const REDRAW_INTERVAL_FAST = 1.0 / 30.0  # 30 fps when weather is active (smoother sync with weather_modifier)

# ─────────────────────────────────────────────────────────────────────────────
# STATE
# ─────────────────────────────────────────────────────────────────────────────

var _is_ready: bool = false

# Wall geometry
var wall_min:   Vector2 = Vector2.ZERO
var wall_max:   Vector2 = Vector2.ZERO
var wall_valid: bool    = false

# Polygon editor
var control_points:     Array[Vector2] = []
var ground_y:           float  = 0.0
var ground_left_index:  int    = -1
var ground_right_index: int    = -1
var top_edge_indices:   Array[int] = []

# Editor interaction
var hovered_point: int    = -1
var dragging_point: int   = -1
var drag_offset:   Vector2 = Vector2.ZERO
var hovered_edge:  int    = -1

# Appearance — set by update_environment_settings()
var current_wall_color:  Color  = Color(0.82, 0.75, 0.62)
var background_color:    Color  = Color(0.53, 0.81, 0.92)
var show_bolt_holes:     bool   = false
var is_granite:          bool   = false
var current_environment: String = "gym"
var is_in_editor:        bool   = false

# Ground
var ground_enabled: bool  = true
var ground_color:   Color = Color(0.298, 0.298, 0.298, 1.0)

# Environment theme (populated by _apply_environment_theme)
var _env:          Dictionary = {}
var _scenery_seed: int        = 0

# Time-of-day override: -1 = random (default), 0 = day, 1 = dusk, 2 = night
var time_of_day_override: int = -1

# Clouds
var _clouds:       Array[Dictionary] = []
var _cloud_time:   float             = 0.0

# Weather
var weather_modifier: WeatherModifier = null

# Redraw throttle
var _redraw_timer: float = 0.0

# Per-frame weather blend — refreshed each _process call.
var _weather_blend_current: float = 0.0

# ── Granite noise cache — pre-rendered Image to avoid per-frame line drawing ─
var _granite_cache:     ImageTexture = null
var _granite_cache_dirty: bool       = true

# ── Background frame-skip counter (only redraw static elements every N frames)
# Editor overlay colours
var point_color        = Color(0.7, 0.7, 0.7, 0.6)
var point_hover_color  = Color(1, 0.7, 0, 1.0)
var point_drag_color   = Color(1, 1, 0, 1.0)
var ground_point_color = Color(0.3, 0.8, 0.3, 0.8)
var top_edge_color     = Color(0.9, 0.4, 0.2)

# ─────────────────────────────────────────────────────────────────────────────
# LIFECYCLE
# ─────────────────────────────────────────────────────────────────────────────

# --- Forward declarations for methods defined in the child layer ---
func _process(delta: float) -> void:
	pass
func update_environment_settings() -> void:
	pass
func _apply_environment_theme() -> void:
	pass
func _draw() -> void:
	pass
func calculate_bounds_from_holds(holds_container: Node2D) -> void:
	pass
func set_polygon_data(data: Dictionary) -> void:
	pass
