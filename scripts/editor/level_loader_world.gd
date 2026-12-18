extends "res://scripts/editor/level_loader_base.gd"

func _ready():
	if not has_node("Holds"):
		holds_container = Node2D.new()
		holds_container.name = "Holds"
		add_child(holds_container)
	else:
		holds_container = get_node("Holds")

	if not has_node("Crashpads"):
		crashpads_container = Node2D.new()
		crashpads_container.name = "Crashpads"
		add_child(crashpads_container)
	else:
		crashpads_container = get_node("Crashpads")

	call_deferred("_create_dynamic_wall")

# =============================================================================
# HOLD REGISTRY HELPERS
# =============================================================================
func _get_registry() -> Node:
	var registry = get_node_or_null("/root/HoldRegistry")
	if registry == null:
		push_error("LevelLoader: HoldRegistry autoload not found!")
	return registry

func _get_hold_scene(type_name: String) -> PackedScene:
	var registry = _get_registry()
	if registry == null:
		return null
	var scene = registry.get_hold_scene(type_name)
	if scene == null:
		push_warning("LevelLoader: HoldRegistry has no scene for type '%s'" % type_name)
	return scene

# =============================================================================
# DYNAMIC WALL
# =============================================================================
func _create_dynamic_wall():
	# Guard: if a valid wall already exists, don't create a second one.
	# This can happen if load_level() is called without unload_level() first.
	if is_instance_valid(dynamic_wall):
		print("LevelLoader: dynamic_wall already exists — skipping creation")
		return

	var wall_script = preload("res://scripts/climbing/dynamic_wall.gd")
	dynamic_wall = wall_script.new()
	assert(dynamic_wall != null, "dynamic_wall.gd must extend Node2D")
	dynamic_wall.name    = "DynamicWall"
	dynamic_wall.z_index = -10
	get_parent().add_child(dynamic_wall)

func _free_dynamic_wall() -> void:
	if dynamic_wall == null:
		return
	if not is_instance_valid(dynamic_wall):
		dynamic_wall = null
		return
	# Notify main_scene so it doesn't hold a stale reference
	var ms = get_parent()
	if is_instance_valid(ms) and "dynamic_wall" in ms:
		ms.dynamic_wall = null
	# Synchronous removal so load_level() never sees the old node
	if dynamic_wall.get_parent():
		dynamic_wall.get_parent().remove_child(dynamic_wall)
	dynamic_wall.free()
	dynamic_wall = null

func update_wall_bounds():
	if dynamic_wall:
		dynamic_wall.calculate_bounds_from_holds(holds_container)

func get_wall_bounds() -> Dictionary:
	if dynamic_wall and dynamic_wall.has_method("get_bounds"):
		return dynamic_wall.get_bounds()
	return {"min": Vector2.ZERO, "max": Vector2.ZERO, "valid": false}

func get_dynamic_wall() -> Node2D:
	return dynamic_wall

# =============================================================================
# LEVEL LOADING
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func load_level(path: String) -> bool:
	return false
func unload_level() -> void:
	pass
