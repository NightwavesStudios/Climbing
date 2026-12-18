class_name EditorModifierTools
extends RefCounted
## Modifier attach/detach/sync helpers used by the level editor. Kept out of
## level_editor.gd so the editor UI and route logic stay separate.

const FALLING_NODE_NAME := "_FallingModifier"


static func attach_all(hold: Node2D, mods: Array, registry: Node) -> void:
	for md in mods:
		attach_component(hold, md, registry)


static func attach_component(hold: Node2D, data: Dictionary, registry: Node) -> void:
	var type_key: String = data.get("type", "")
	match type_key:
		"falling":
			attach_falling(hold, data, registry)
		_:
			if registry and registry.has_method("attach_modifier"):
				registry.attach_modifier(hold, data)


static func detach_component(hold: Node2D, type_key: String, registry: Node) -> void:
	match type_key:
		"falling":
			var existing = hold.get_node_or_null(FALLING_NODE_NAME)
			if existing:
				existing.queue_free()
		_:
			if registry and registry.has_method("detach_modifier"):
				registry.detach_modifier(hold, type_key)


static func sync_component(hold: Node2D, data: Dictionary, registry: Node) -> void:
	var type_key: String = data.get("type", "")
	if type_key == "falling":
		var comp = hold.get_node_or_null(FALLING_NODE_NAME)
		if comp and "fall_delay" in comp: comp.fall_delay = float(data.get("fall_delay", 2.2))
		if comp and "fall_gravity" in comp: comp.fall_gravity = float(data.get("fall_gravity", 1800.0))
	if type_key == "soft_hold":
		if registry:
			var comp = registry.find_modifier(hold, "soft_hold")
			if comp and "max_uses" in comp: comp.max_uses = int(data.get("max_uses", 4))
	if type_key == "moving":
		if registry:
			var comp = registry.find_modifier(hold, "moving")
			if comp:
				if "start_point" in comp:
					comp.start_point = Vector2(float(data.get("start_x", 0.0)), float(data.get("start_y", 0.0)))
				if "end_point" in comp:
					comp.end_point = Vector2(float(data.get("end_x", 0.0)), float(data.get("end_y", 0.0)))
				if "speed" in comp: comp.speed = float(data.get("speed", 80.0))
				if "pause_at_ends" in comp: comp.pause_at_ends = bool(data.get("pause", false))
				if "pause_time" in comp: comp.pause_time = float(data.get("pause_time", 0.5))


static func attach_falling(hold: Node2D, data: Dictionary, registry: Node) -> void:
	var old = hold.get_node_or_null(FALLING_NODE_NAME)
	if old:
		old.queue_free()

	if hold.has_method("apply_modifier") and hold.has_method("has_modifier"):
		if not hold.has_modifier("falling"):
			hold.apply_modifier(data)
		return

	if registry == null:
		push_error("level_editor: HoldModifierRegistry autoload not found")
		return
	var payload: Dictionary = data.duplicate(true)
	payload["type"] = "falling"
	var comp: Node = registry.attach_modifier(hold, payload)
	if comp != null:
		comp.name = FALLING_NODE_NAME
