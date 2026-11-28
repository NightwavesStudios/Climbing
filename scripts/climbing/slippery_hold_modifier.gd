class_name SlipperyHoldModifier
extends HoldModifierBase
## Slippery Hold Modifier
##
## Wet or polished rock: pressure builds much faster and the hold offers no
## rest. Hang on too long and the hand simply skates off.
##
## Used by Deep Water Solo, Ice, Desert and Jungle.

# ── Tunable parameters ────────────────────────────────────────────────────
## Multiplier applied to the hold's per-frame pressure build.
var pressure_mult: float = 2.0
## Recovery multiplier. 0 = wet holds never let you rest.
var recovery_mult: float = 0.0
## Seconds of continuous grip before the hand slips off. 0 = never slip.
var slip_after:    float = 1.6
## Extra pressure per second on top of the multiplier (constant "wetness").
var pressure_flat: float = 0.0

# ── Internal state ────────────────────────────────────────────────────────
var _grip_time: float = 0.0

func _ready() -> void:
	modifier_type = "slippery"
	super._ready()

# ── Pressure hooks ────────────────────────────────────────────────────────

func modify_pressure(raw: float, delta: float) -> float:
	return raw * pressure_mult + pressure_flat * delta

func modify_recovery(raw: float, _delta: float) -> float:
	return raw * recovery_mult

# ── Per-frame ─────────────────────────────────────────────────────────────

func on_process(delta: float) -> void:
	if claimed_limbs.is_empty():
		_grip_time = 0.0
		return
	_grip_time += delta
	if slip_after > 0.0 and _grip_time >= slip_after:
		_grip_time = 0.0
		force_release_all()

func on_grab(limb_node: Node2D) -> void:
	super.on_grab(limb_node)
	_grip_time = 0.0

func on_release(limb_node: Node2D) -> void:
	super.on_release(limb_node)
	if claimed_limbs.is_empty():
		_grip_time = 0.0

func seconds_until_slip() -> float:
	if slip_after <= 0.0:
		return INF
	return maxf(0.0, slip_after - _grip_time)

# ── Serialization ─────────────────────────────────────────────────────────

func serialize() -> Dictionary:
	return {
		"type":          "slippery",
		"pressure_mult": pressure_mult,
		"recovery_mult": recovery_mult,
		"slip_after":    slip_after,
		"pressure_flat": pressure_flat,
	}

func deserialize(data: Dictionary) -> void:
	pressure_mult = float(data.get("pressure_mult", pressure_mult))
	recovery_mult = float(data.get("recovery_mult", recovery_mult))
	slip_after    = float(data.get("slip_after",    slip_after))
	pressure_flat = float(data.get("pressure_flat", pressure_flat))

func get_display_name() -> String:
	return "Slippery (x%.1f)" % pressure_mult
