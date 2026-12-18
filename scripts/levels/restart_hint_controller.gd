class_name RestartHintController
extends RefCounted
## Tracks the rope-hang timer and shows/hides the "Press R to restart" widget.
## Extracted from main_scene.gd so the scene script only wires the call.

const DELAY := 1.5

var timer: float = 0.0
var showing: bool = false
var hint_layer: CanvasLayer = null
var hint_panel: Control = null


func _init(layer: CanvasLayer = null, panel: Control = null) -> void:
	hint_layer = layer
	hint_panel = panel


func update(delta: float, rope_system: Node, host: Node) -> void:
	var hanging := false
	if rope_system != null and is_instance_valid(rope_system):
		var rs := rope_system as RopeSystem
		hanging = rs != null and rs.catch_state != RopeSystem.CatchState.IDLE

	if hanging:
		timer += delta
		if timer >= DELAY and not showing:
			show_hint(host)
	else:
		timer = 0.0
		if showing:
			hide_hint()


func show_hint(host: Node) -> void:
	if hint_layer == null:
		return
	showing = true
	hint_layer.visible = true
	if hint_panel:
		hint_panel.modulate = Color(1, 1, 1, 0)
		if host and host.has_method("create_tween"):
			var tween: Tween = host.create_tween()
			tween.tween_property(hint_panel, "modulate:a", 1.0, 0.25)


func hide_hint() -> void:
	if hint_layer == null:
		return
	showing = false
	hint_layer.visible = false
	timer = 0.0
	if hint_panel:
		hint_panel.modulate = Color.WHITE
