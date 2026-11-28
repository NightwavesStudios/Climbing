class_name FragileHoldModifier
extends HoldModifierBase
## Fragile Hold Modifier
##
## Sandstone that cannot take load: pull too hard (high grip pressure) for too
## long and it breaks off, dropping the limb and removing the hold.
##
## This is the only mechanic that reads *force* rather than adding pressure, so
## it queries the climber through `Character.get_limb_pressure()` instead of
## reaching into limb state.

# ── Tunable parameters ────────────────────────────────────────────────────
## Grip pressure (0..100) the hold tolerates before it starts to give.
var break_pressure: float = 55.0
## Seconds of sustained overload before it actually breaks.
var grace_time:     float = 0.35
## How fast overload decays when the climber eases off (per sec).
var recover_rate:   float = 120.0
## Snap back into place after a delay (false = gone for the rest of the climb).
var auto_reset:     bool  = false
var reset_delay:    float = 4.0
## Break animation.
var fall_gravity:   float = 1800.0

# ── Test/editor hook ──────────────────────────────────────────────────────
## When >= 0 this value is used instead of asking the climber, so the modifier
## can be exercised without a live character.
var pressure_override: float = -1.0

# ── Internal state ────────────────────────────────────────────────────────
var _overload_time: float   = 0.0
var _broken:        bool    = false
var _fall_velocity: float   = 0.0
var _reset_timer:   float   = 0.0
var _origin:        Vector2 = Vector2.ZERO
var _origin_set:    bool    = false

func _ready() -> void:
	modifier_type = "fragile"
	super._ready()

func on_hold_ready() -> void:
	var root := visual_root()
	if root != null:
		_origin = root.global_position
		_origin_set = true

# ── Per-frame ─────────────────────────────────────────────────────────────

func on_process(delta: float) -> void:
	if _broken:
		_tick_broken(delta)
		return

	if claimed_limbs.is_empty():
		_overload_time = maxf(0.0, _overload_time - recover_rate * delta)
		return

	var worst := 0.0
	for limb in claimed_limbs:
		worst = maxf(worst, _read_limb_pressure(limb))

	if worst >= break_pressure:
		_overload_time += delta
		if _overload_time >= grace_time:
			_break_off()
	else:
		_overload_time = maxf(0.0, _overload_time - recover_rate * delta)

func _read_limb_pressure(limb: Node2D) -> float:
	if pressure_override >= 0.0:
		return pressure_override
	if not is_instance_valid(limb):
		return 0.0
	var climber: Node = limb.get_parent()
	if climber != null and climber.has_method("get_limb_pressure"):
		return float(climber.get_limb_pressure(limb))
	return 0.0

func _tick_broken(delta: float) -> void:
	var root := visual_root()
	if root != null:
		_fall_velocity += fall_gravity * delta
		root.global_position += Vector2(0.0, _fall_velocity * delta)
	_reset_timer += delta
	if auto_reset and _reset_timer >= reset_delay:
		_restore()

# ── Break / restore ───────────────────────────────────────────────────────

func _break_off() -> void:
	_broken = true
	_fall_velocity = 0.0
	_reset_timer = 0.0
	force_release_all()
	set_hold_collision_enabled(false)
	# Remember where it was so a manual reset can restore it.
	var root := visual_root()
	if root != null and not _origin_set:
		_origin = root.global_position
		_origin_set = true
	if root != null:
		root.modulate.a = 0.0

func _restore() -> void:
	_broken = false
	_fall_velocity = 0.0
	_reset_timer = 0.0
	_overload_time = 0.0
	var root := visual_root()
	if root != null:
		if _origin_set:
			root.global_position = _origin
		root.modulate.a = 1.0
	set_hold_collision_enabled(true)

func on_climb_reset() -> void:
	if _broken:
		_restore()
	else:
		_overload_time = 0.0

# ── Grab gate ─────────────────────────────────────────────────────────────

func allow_grab(_limb_node: Node2D, _is_foot: bool) -> bool:
	return not _broken

# ── Introspection ─────────────────────────────────────────────────────────

func is_broken() -> bool:
	return _broken

## 0..1 — how close the hold is to giving way, for editor/preview feedback.
func get_stress_ratio() -> float:
	if break_pressure <= 0.0:
		return 0.0
	return clampf(_overload_time / maxf(grace_time, 0.001), 0.0, 1.0)

# ── Serialization ─────────────────────────────────────────────────────────

func serialize() -> Dictionary:
	return {
		"type":           "fragile",
		"break_pressure": break_pressure,
		"grace_time":     grace_time,
		"recover_rate":   recover_rate,
		"auto_reset":     auto_reset,
		"reset_delay":    reset_delay,
		"fall_gravity":   fall_gravity,
	}

func deserialize(data: Dictionary) -> void:
	break_pressure = float(data.get("break_pressure", break_pressure))
	grace_time     = float(data.get("grace_time",     grace_time))
	recover_rate   = float(data.get("recover_rate",   recover_rate))
	auto_reset     = bool( data.get("auto_reset",     auto_reset))
	reset_delay    = float(data.get("reset_delay",    reset_delay))
	fall_gravity   = float(data.get("fall_gravity",   fall_gravity))

func get_display_name() -> String:
	return "Fragile (%.0f)" % break_pressure
