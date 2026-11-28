class_name SwitchingHoldModifier
extends HoldModifierBase
## Switching Hold Modifier
##
## A hold that cycles between solid and unavailable on a fixed rhythm, so the
## climber has to move on the hold's schedule instead of their own.
##
##   ON   → grabbable, full opacity
##   OFF  → collision disabled, ghosted, any gripping limb released
##
## `phase_offset` desynchronises neighbouring holds that would otherwise pulse
## in lockstep, which is what makes a switching wall readable rather than
## frustrating.

# ── Tunable parameters ────────────────────────────────────────────────────
## Seconds the hold stays solid.
var on_time:   float = 3.0
## Seconds the hold stays unavailable.
var off_time:  float = 2.0
## Start the cycle this far in (0..on_time+off_time). Use it to stagger holds.
var phase_offset: float = 0.0
## Opacity of an inactive hold. Kept above zero so the route stays readable.
var off_alpha: float = 0.18
## Start solid (false = start unavailable).
var start_on: bool = true

# ── Internal state ────────────────────────────────────────────────────────
var _cycle_t: float = 0.0
var _is_on:   bool  = true

func _ready() -> void:
	modifier_type = "switching"
	super._ready()
	_is_on   = start_on
	_cycle_t = phase_offset

func on_hold_ready() -> void:
	_cycle_t = phase_offset
	_apply_state(start_on)

# ── Per-frame ─────────────────────────────────────────────────────────────

func on_process(delta: float) -> void:
	var cycle := on_time + off_time
	if cycle <= 0.0:
		return
	_cycle_t = fposmod(_cycle_t + delta, cycle)
	# With start_on == false the cycle begins in the OFF window.
	var on_window_start := 0.0 if start_on else off_time
	var elapsed := fposmod(_cycle_t + on_window_start, cycle)
	var should_be_on := elapsed < on_time
	if should_be_on != _is_on:
		_apply_state(should_be_on)

func _apply_state(on: bool) -> void:
	_is_on = on
	if not on:
		# Let go before the hold vanishes — the climber never hangs on nothing.
		force_release_all()
	set_hold_collision_enabled(on)
	var root := visual_root()
	if root != null:
		root.modulate.a = 1.0 if on else off_alpha

# ── Grab gate ─────────────────────────────────────────────────────────────

func allow_grab(_limb_node: Node2D, _is_foot: bool) -> bool:
	return _is_on

func is_on() -> bool:
	return _is_on

# ── Serialization ─────────────────────────────────────────────────────────

func serialize() -> Dictionary:
	return {
		"type":         "switching",
		"on_time":      on_time,
		"off_time":     off_time,
		"phase_offset": phase_offset,
		"off_alpha":    off_alpha,
		"start_on":     start_on,
	}

func deserialize(data: Dictionary) -> void:
	on_time      = float(data.get("on_time",      on_time))
	off_time     = float(data.get("off_time",     off_time))
	phase_offset = float(data.get("phase_offset", phase_offset))
	off_alpha    = float(data.get("off_alpha",    off_alpha))
	start_on     = bool( data.get("start_on",     start_on))

func get_display_name() -> String:
	return "Switching (%.1fs on / %.1fs off)" % [on_time, off_time]
