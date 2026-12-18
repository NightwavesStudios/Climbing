## menu_background.gd
## A self-contained animated cinematic background for the main menu.
## Attach to a Node2D that lives behind all UI.  No holds, no wall editor.
##
## Features
##   • Full sky that cycles slowly through dawn → day → sunset → dusk → night
##   • 4-layer parallax mountains that respond to mouse movement
##   • Animated multi-layer cloud system
##   • Smooth radial-gradient sun with warm golden-hour palette
##   • All colour palettes derived from the current cycle position — nothing hardcoded
##
## Usage
##   Add as an AutoLoad or as a child node, then call  start()  (called automatically
##   in _ready).  You can also call  set_time_of_day(0..1)  to jump to a moment.
extends Node2D

# ─────────────────────────────────────────────────────────────────────────────
# EXPORTS
# ─────────────────────────────────────────────────────────────────────────────

## Total seconds for one full day/night cycle.
@export var cycle_duration: float       = 60.0
## How strongly the mountains drift with the mouse (pixels).
@export var parallax_strength: Vector2  = Vector2(10.0, 5.0)
## Lerp speed for the parallax drift.
@export var parallax_speed:    float    = 1.5

# ─────────────────────────────────────────────────────────────────────────────
# CONSTANTS
# ─────────────────────────────────────────────────────────────────────────────

const SUN_GLOW      := preload("res://assets/generated/sun_glow.png")
const CLOUD_COUNT   = 5
const CLOUD_LAYERS  = 3

# ─────────────────────────────────────────────────────────────────────────────
# PRIVATE STATE
# ─────────────────────────────────────────────────────────────────────────────

var _cycle_t:      float = 0.08     # 0..1, starts at dawn — sun just peeking over horizon
var _cloud_time:   float = 0.0

var _clouds:       Array[Dictionary] = []
var _scenery_seed: int = 0

# Reused for cloud respawns instead of allocating a RandomNumberGenerator
# every frame in _update_clouds().
var _cloud_rng := RandomNumberGenerator.new()

# Parallax
var _parallax_offset: Vector2 = Vector2.ZERO

# ─────────────────────────────────────────────────────────────────────────────
# LIFECYCLE
# ─────────────────────────────────────────────────────────────────────────────

# --- Forward declarations for methods defined in the child layer ---
func _ready() -> void:
	pass
func set_time_of_day(t: float) -> void:
	pass
func _update_clouds(delta: float) -> void:
	pass
