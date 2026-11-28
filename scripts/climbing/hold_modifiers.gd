# hold_modifiers.gd
# ═══════════════════════════════════════════════════════════════════════════════
# HoldModifierBase — base class, extend this for every modifier.
# Concrete modifiers (e.g. FallingHoldModifier) live in their own files.
# ═══════════════════════════════════════════════════════════════════════════════

class_name HoldModifierBase
extends Node

var modifier_type: String = "base"
var hold: Node2D = null

## Limbs currently gripping this hold. Maintained by the default `on_grab` /
## `on_release` implementations — subclasses that override them must call
## `super` or the bookkeeping (and `force_release_all`) breaks.
var claimed_limbs: Array[Node2D] = []

func _ready() -> void:
	hold = get_parent() as Node2D
	if hold == null:
		push_error("HoldModifierBase (%s): parent must be a Node2D hold." % modifier_type)

## The node that carries a hold's visible transform. Hold scenes often wrap
## the scripted Area2D in a plain Node2D; moving the wrapper is what the player
## sees, so modifiers animate this instead of `hold` directly.
func visual_root() -> Node2D:
	if hold == null:
		return null
	var parent := hold.get_parent()
	if parent is Node2D and parent.get_script() == null:
		return parent as Node2D
	return hold

## Enable/disable every collision shape on the hold (grab on/off, broken holds).
func set_hold_collision_enabled(enabled: bool) -> void:
	if hold == null:
		return
	for child in hold.get_children():
		if child is CollisionShape2D:
			child.disabled = not enabled

## Release every limb currently gripping this hold. Used when a hold switches
## off, slips, or breaks — the climber must not be left hanging on nothing.
func force_release_all() -> void:
	var to_release: Array = claimed_limbs.duplicate()
	claimed_limbs.clear()
	for limb: Node2D in to_release:
		if not is_instance_valid(limb):
			continue
		if hold != null and hold.has_method("release"):
			hold.release(limb)
		var climber: Node = limb.get_parent()
		if climber != null and climber.has_method("_reset_limb_ghost"):
			climber._reset_limb_ghost(limb)

func on_hold_ready() -> void:
	pass

func on_process(_delta: float) -> void:
	pass

func allow_grab(_limb_node: Node2D, _is_foot: bool) -> bool:
	return true

func on_grab(limb_node: Node2D) -> void:
	if limb_node not in claimed_limbs:
		claimed_limbs.append(limb_node)

func on_release(limb_node: Node2D) -> void:
	claimed_limbs.erase(limb_node)

func modify_pressure(raw: float, _delta: float) -> float:
	return raw

func modify_recovery(raw: float, _delta: float) -> float:
	return raw

func serialize() -> Dictionary:
	return {"type": modifier_type}

func deserialize(_data: Dictionary) -> void:
	pass

func get_display_name() -> String:
	return modifier_type.capitalize()

