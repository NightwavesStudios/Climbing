## test_planned_mechanics.gd
## Covers the kept hold modifiers and the shared pressure chain in ClimbingHold.
## Cut modifiers (switching, hidden, slippery, hot, fragile) are checked in
## test_phase1_cleanup.gd so they cannot creep back in.

extends Node

var _checks: int = 0
var _failures: int = 0
var _log: String = ""

class PressureFake extends HoldModifierBase:
	var mult: float = 2.0
	var flat: float = 0.5
	func modify_pressure(base: float, _delta: float) -> float:
		return base * mult + flat
	func modify_recovery(base: float, _delta: float) -> float:
		return base * 0.5

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		_log += "PASS: " + msg + "\n"
	else:
		_failures += 1
		_log += "FAIL: " + msg + "\n"

func _finish() -> void:
	_log += "RESULT: " + str(_checks - _failures) + "/" + str(_checks) + " checks passed, " + str(_failures) + " failed"
	print("==============================================")
	print(_log)
	assert(_failures == 0, "PLANNED_MECHANICS_TESTLOG: " + _log.replace("\n", " | "))

func test_kept_modifier_registry() -> void:
	var registry_node := HoldModifierRegistry
	var keys: Array = registry_node.get_all_modifier_types()
	_check(keys.has("falling"), "falling modifier is registered")
	_check(keys.has("soft_hold"), "soft_hold modifier is registered")
	_check(keys.has("moving"), "moving modifier is registered")
	_check(keys.has("undercling"), "undercling modifier is registered")
	_check(keys.size() == 4, "registry exposes exactly the 4 kept modifiers")
	for cut_key in ["switching", "hidden", "slippery", "hot", "fragile"]:
		_check(not keys.has(cut_key), "cut modifier '%s' is not registered" % cut_key)
		_check(registry_node.create_modifier(cut_key) == null, "cut modifier '%s' cannot be created" % cut_key)
	_finish()

func test_pressure_chain_applies_modifiers_in_order() -> void:
	var hold := ClimbingHold.new()
	var first := PressureFake.new()
	first.mult = 2.0
	first.flat = 0.0
	hold.add_child(first)

	var second := PressureFake.new()
	second.mult = 1.0
	second.flat = 1.0
	hold.add_child(second)

	# first: 1.0 * 2.0 + 0.0 = 2.0 ; second: 2.0 * 1.0 + 1.0 = 3.0
	var chained := hold._chain_modifiers(&"modify_pressure", 1.0, 0.1)
	_check(is_equal_approx(chained, 3.0), "modifiers compose in child order")

	var plain := ClimbingHold.new()
	_check(is_equal_approx(plain._chain_modifiers(&"modify_pressure", 1.0, 0.1), 1.0),
		"no modifiers = no change")
	hold.free()
	plain.free()
	_finish()
