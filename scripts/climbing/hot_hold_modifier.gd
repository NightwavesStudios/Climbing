class_name HotHoldModifier
extends HoldModifierBase
## Hot Hold Modifier
##
## Sun-baked rock in the desert: the longer a hand stays on, the faster stamina
## drains. Leaving the hold lets it cool again, so the mechanic rewards quick,
## committed movement rather than resting.
##
## Distinct from slippery: nothing forces a release, the cost is purely stamina.

# ── Tunable parameters ────────────────────────────────────────────────────
## Extra pressure per second applied as soon as the hold is gripped.
var base_heat:      float = 1.0
## Additional pressure/sec gained for every second the hold is held.
var ramp_per_second: float = 1.2
## Cap on the ramp (pressure/sec), so a long rest is punishing but survivable.
var max_extra:      float = 6.0
## How fast the hold cools while ungripped, in "extra heat" units per second.
var cool_rate:      float = 1.5
## Recovery multiplier on a hot hold — you can rest, but not well.
var recovery_mult:  float = 0.5

# ── Internal state ────────────────────────────────────────────────────────
var _heat: float = 0.0
var _held_time: float = 0.0

func _ready() -> void:
	modifier_type = "hot"
	super._ready()

# ── Pressure hooks ────────────────────────────────────────────────────────

func modify_pressure(raw: float, delta: float) -> float:
	var extra := base_heat + minf(_heat, max_extra)
	return raw + extra * delta

func modify_recovery(raw: float, _delta: float) -> float:
	return raw * recovery_mult

# ── Per-frame ─────────────────────────────────────────────────────────────

func on_process(delta: float) -> void:
	if claimed_limbs.is_empty():
		_held_time = 0.0
		_heat = maxf(0.0, _heat - cool_rate * delta)
		return
	_held_time += delta
	_heat = minf(max_extra, _heat + ramp_per_second * delta)

func on_grab(limb_node: Node2D) -> void:
	super.on_grab(limb_node)
	_held_time = 0.0

func on_release(limb_node: Node2D) -> void:
	super.on_release(limb_node)
	if claimed_limbs.is_empty():
		_held_time = 0.0

func get_heat() -> float:
	return _heat

func reset_heat() -> void:
	_heat = 0.0
	_held_time = 0.0

func on_climb_reset() -> void:
	reset_heat()

# ── Serialization ─────────────────────────────────────────────────────────

func serialize() -> Dictionary:
	return {
		"type":            "hot",
		"base_heat":       base_heat,
		"ramp_per_second": ramp_per_second,
		"max_extra":       max_extra,
		"cool_rate":       cool_rate,
		"recovery_mult":   recovery_mult,
	}

func deserialize(data: Dictionary) -> void:
	base_heat       = float(data.get("base_heat",       base_heat))
	ramp_per_second = float(data.get("ramp_per_second", ramp_per_second))
	max_extra       = float(data.get("max_extra",       max_extra))
	cool_rate       = float(data.get("cool_rate",       cool_rate))
	recovery_mult   = float(data.get("recovery_mult",   recovery_mult))

func get_display_name() -> String:
	return "Hot (+%.1f/s)" % base_heat
