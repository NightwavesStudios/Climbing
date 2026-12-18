extends Node2D

const CRASHPAD_SCENE = "res://scenes/props/crashpad.tscn"

var holds_container: Node2D
var crashpads_container: Node2D
var dynamic_wall = null

# Current level metadata
var current_level_name: String        = ""
var current_level_grade: String       = ""
var current_level_environment: String = "gym"

# Discipline metadata
var current_level_discipline: String  = "bouldering"
var rope_belayer_position: Vector2    = Vector2.ZERO

# Custom spawn hold (set via "custom_spawn": true in JSON).
# Node reference is set during spawn_hold(); the world-space position is
# cached after the scene tree has settled via _resolve_custom_spawn_position().
var custom_spawn_hold: Node2D        = null
var _custom_spawn_position: Vector2  = Vector2.ZERO

# =============================================================================
# READY
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func _resolve_custom_spawn_position() -> void:
	pass
func spawn_hold(hold_data: Dictionary) -> Node2D:
	return null
