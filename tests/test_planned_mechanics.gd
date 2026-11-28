## test_planned_mechanics.gd
## Covers the behaviours added for the release roadmap: switching, hidden,
## slippery, hot, fragile, and the shared pressure chain in ClimbingHold.
##
## Like the other tests, everything is built off-tree (no _ready, no await) and
## driven by calling modifier methods directly.

extends Node

var _checks: int = 0
var _failures: int = 0
var _log: String = ""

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
	assert(_failure_count() == 0, "PLANNED_MECHANICS_TESTLOG: " + _log.replace("\n", " | "))

func _failure_count() -> int:
	return _failures

func _limb() -> Node2D:
	return Node2D.new()

# ── SWITCHING ───────────────────────────────────────────────────────────────

func test_switching_cycles_off_and_on() -> void:
	var hold: Node2D = Node2D.new()
	var mod := SwitchingHoldModifier.new()
	hold.add_child(mod)
	mod.on_time = 1.0
	mod.off_time = 1.0
	mod.start_on = true
	mod._ready()
	mod.on_hold_ready()

	_check(mod.is_on(), "switching hold starts on")
	_check(mod.allow_grab(_limb(), false), "an on hold can be grabbed")

	mod.on_process(0.5)
	_check(mod.is_on(), "still on inside the on window")

	mod.on_process(0.75)          # cycle_t = 1.25 → past on_time
	_check(not mod.is_on(), "switches off after on_time")
	_check(not mod.allow_grab(_limb(), false), "an off hold rejects grabs")
	_check(hold.get("modulate") != null, "visual root exists for alpha control")

	mod.on_process(0.75)          # cycle_t = 2.0 → wraps into a new on window
	_check(mod.is_on(), "switches back on after off_time")

	_finish()


func test_switching_releases_limbs_when_it_turns_off() -> void:
	var hold: Node2D = Node2D.new()
	var mod := SwitchingHoldModifier.new()
	hold.add_child(mod)
	mod.on_time = 0.5
	mod.off_time = 0.5
	mod.start_on = true
	mod._ready()
	mod.on_hold_ready()

	var limb: Node2D = _limb()
	mod.on_grab(limb)
	_check(mod.claimed_limbs.size() == 1, "limb is claimed while on")

	mod.on_process(0.75)
	_check(not mod.is_on(), "hold switched off")
	_check(mod.claimed_limbs.is_empty(), "turning off releases the gripping limb")

	_finish()

# ── HIDDEN ──────────────────────────────────────────────────────────────────

func test_hidden_starts_invisible_and_rejects_grabs() -> void:
	var hold: Node2D = Node2D.new()
	var mod := HiddenHoldModifier.new()
	hold.add_child(mod)
	mod._ready()
	mod.on_hold_ready()

	mod.on_process(0.2)
	_check(not mod.is_revealed(), "hidden hold starts unrevealed off-tree")
	_check(not mod.allow_grab(_limb(), false), "unrevealed hold rejects grabs")

	mod.set_revealed(true)
	_check(mod.is_revealed(), "can be revealed explicitly")
	_check(mod.allow_grab(_limb(), false), "revealed hold accepts grabs")

	mod.set_revealed(false)
	_check(not mod.allow_grab(_limb(), false), "hidden again rejects grabs")

	_finish()

# ── SLIPPERY ────────────────────────────────────────────────────────────────

func test_slippery_multiplies_pressure_and_never_rests() -> void:
	var hold: Node2D = Node2D.new()
	var mod := SlipperyHoldModifier.new()
	hold.add_child(mod)
	mod.pressure_mult = 2.0
	mod.recovery_mult = 0.0
	mod._ready()

	_check(is_equal_approx(mod.modify_pressure(1.0, 0.1), 2.0), "pressure is multiplied")
	_check(is_equal_approx(mod.modify_recovery(10.0, 0.1), 0.0), "a wet hold gives no rest")

	_finish()


func test_slippery_slips_after_too_long() -> void:
	var hold: Node2D = Node2D.new()
	var mod := SlipperyHoldModifier.new()
	hold.add_child(mod)
	mod.slip_after = 1.0
	mod._ready()

	var limb: Node2D = _limb()
	mod.on_grab(limb)
	_check(mod.claimed_limbs.size() == 1, "limb gripping")

	mod.on_process(0.6)
	_check(mod.claimed_limbs.size() == 1, "still holding before slip time")

	mod.on_process(0.6)
	_check(mod.claimed_limbs.is_empty(), "slips off after slip_after")

	_finish()

# ── HOT ─────────────────────────────────────────────────────────────────────

func test_hot_ramps_pressure_while_held() -> void:
	var hold: Node2D = Node2D.new()
	var mod := HotHoldModifier.new()
	hold.add_child(mod)
	mod.base_heat = 1.0
	mod.ramp_per_second = 2.0
	mod.max_extra = 6.0
	mod._ready()

	var cold := mod.modify_pressure(0.0, 1.0)
	_check(is_equal_approx(cold, 1.0), "base heat applies immediately")

	var limb: Node2D = _limb()
	mod.on_grab(limb)
	mod.on_process(1.0)
	_check(mod.get_heat() > 0.0, "heat builds while held")

	var hot := mod.modify_pressure(0.0, 1.0)
	_check(hot > cold, "pressure cost grows the longer you hang on")

	mod.on_release(limb)
	mod.on_process(1.0)
	_check(mod.get_heat() < mod.max_extra, "hold cools once released")

	_finish()

# ── FRAGILE ─────────────────────────────────────────────────────────────────

func test_fragile_breaks_under_sustained_load() -> void:
	var hold: Node2D = Node2D.new()
	var mod := FragileHoldModifier.new()
	hold.add_child(mod)
	mod.break_pressure = 50.0
	mod.grace_time = 0.3
	mod.pressure_override = 80.0
	mod._ready()
	mod.on_hold_ready()

	var limb: Node2D = _limb()
	mod.on_grab(limb)
	_check(mod.allow_grab(_limb(), false), "intact fragile hold accepts grabs")

	mod.on_process(0.2)
	_check(not mod.is_broken(), "does not break instantly under overload")

	mod.on_process(0.2)
	_check(mod.is_broken(), "breaks after sustained overload")
	_check(mod.claimed_limbs.is_empty(), "breaking releases the limb")
	_check(not mod.allow_grab(_limb(), false), "broken hold cannot be grabbed")

	_finish()


func test_fragile_survives_light_load() -> void:
	var hold: Node2D = Node2D.new()
	var mod := FragileHoldModifier.new()
	hold.add_child(mod)
	mod.break_pressure = 50.0
	mod.pressure_override = 10.0
	mod._ready()
	mod.on_hold_ready()

	mod.on_grab(_limb())
	for i in range(10):
		mod.on_process(0.2)
	_check(not mod.is_broken(), "light load never breaks the hold")

	_finish()

# ── PRESSURE CHAIN (ClimbingHold → modifiers) ───────────────────────────────

func test_pressure_chain_applies_modifiers_in_order() -> void:
	var hold := ClimbingHold.new()
	var slippery := SlipperyHoldModifier.new()
	slippery.pressure_mult = 2.0
	slippery.pressure_flat = 0.0
	hold.add_child(slippery)

	var hot := HotHoldModifier.new()
	hot.base_heat = 1.0
	hot.max_extra = 6.0
	hold.add_child(hot)

	var chained := hold._chain_modifiers(&"modify_pressure", 1.0, 0.1)
	# slippery: 1.0 * 2.0 = 2.0 ; hot: 2.0 + (1.0 + 0) * 0.1 = 2.1
	_check(is_equal_approx(chained, 2.1), "modifiers compose in child order")

	# A hold with no modifiers must be unchanged.
	var plain := ClimbingHold.new()
	_check(is_equal_approx(plain._chain_modifiers(&"modify_pressure", 1.0, 0.1), 1.0),
		"no modifiers = no change")

	_finish()
