class_name HiddenHoldModifier
extends HoldModifierBase
## Hidden Hold Modifier
##
## The hold is invisible and ungrabbable until the climber gets close, then
## fades in. Used by Jungle, where part of the puzzle is finding the line rather
## than executing it.
##
## Reveal is proximity-based on the climber's body position, not on the cursor,
## so a player cannot sweep the mouse to map the wall.

# ── Tunable parameters ────────────────────────────────────────────────────
## How close (px) the climber must get before the hold appears.
var reveal_radius: float = 150.0
## Fade duration in seconds.
var fade_time:     float = 0.18
## Once seen, stay visible for the rest of the climb (memory aid).
var stay_revealed: bool = true
## Start visible — useful for the first hold of a route.
var start_revealed: bool = false

# ── Internal state ────────────────────────────────────────────────────────
var _revealed:      bool    = false
var _ever_revealed: bool    = false
var _alpha:         float   = 0.0
var _climber:       Node2D  = null

func _ready() -> void:
	modifier_type = "hidden"
	super._ready()
	_revealed = start_revealed
	_ever_revealed = start_revealed
	_alpha = 1.0 if start_revealed else 0.0

func on_hold_ready() -> void:
	_revealed = start_revealed
	_ever_revealed = start_revealed
	_alpha = 1.0 if start_revealed else 0.0
	_apply_visual()

# ── Per-frame ─────────────────────────────────────────────────────────────

func on_process(delta: float) -> void:
	if stay_revealed and _ever_revealed:
		_approach_alpha(1.0, delta)
		return

	var climber := _find_climber()
	if climber != null and hold != null:
		var distance := climber.global_position.distance_to(hold.global_position)
		var should_reveal := start_revealed or distance <= reveal_radius
		if should_reveal and not _ever_revealed:
			_ever_revealed = true
		_revealed = should_reveal or (stay_revealed and _ever_revealed)
	else:
		_revealed = start_revealed or (stay_revealed and _ever_revealed)

	_approach_alpha(1.0 if _revealed else 0.0, delta)

func _approach_alpha(target: float, delta: float) -> void:
	if fade_time <= 0.0:
		_alpha = target
	else:
		var step := delta / fade_time
		_alpha = move_toward(_alpha, target, step)
	_apply_visual()

func _apply_visual() -> void:
	var root := visual_root()
	if root != null:
		root.modulate.a = _alpha
	# Grabbable only once it has mostly faded in, so the player always sees
	# where their hand is going.
	set_hold_collision_enabled(_alpha >= 0.5)

func _find_climber() -> Node2D:
	if _climber != null and is_instance_valid(_climber):
		return _climber
	var tree := get_tree()
	if tree == null:
		return null
	var players := tree.get_nodes_in_group("player")
	if not players.is_empty():
		_climber = players[0] as Node2D
		return _climber
	var scene := tree.current_scene
	if scene != null:
		for child in scene.get_children():
			if child is CharacterBody2D:
				_climber = child as Node2D
				return _climber
	return null

# ── Grab gate ─────────────────────────────────────────────────────────────

func allow_grab(_limb_node: Node2D, _is_foot: bool) -> bool:
	return _alpha >= 0.5

func is_revealed() -> bool:
	return _revealed

## Force a reveal state — used by the level editor and by tests.
func set_revealed(value: bool) -> void:
	_revealed = value
	_ever_revealed = _ever_revealed or value
	_alpha = 1.0 if value else 0.0
	_apply_visual()

# ── Serialization ─────────────────────────────────────────────────────────

func serialize() -> Dictionary:
	return {
		"type":            "hidden",
		"reveal_radius":   reveal_radius,
		"fade_time":       fade_time,
		"stay_revealed":   stay_revealed,
		"start_revealed":  start_revealed,
	}

func deserialize(data: Dictionary) -> void:
	reveal_radius  = float(data.get("reveal_radius",  reveal_radius))
	fade_time      = float(data.get("fade_time",      fade_time))
	stay_revealed  = bool( data.get("stay_revealed",  stay_revealed))
	start_revealed = bool( data.get("start_revealed", start_revealed))

func get_display_name() -> String:
	return "Hidden (%.0fpx)" % reveal_radius
