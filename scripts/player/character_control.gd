extends "res://scripts/player/character_base.gd"

func _ready() -> void:
	z_index = 10
	add_to_group("player")
	# Make sure the weather modifier knows about us right away (it re-caches
	# periodically anyway, but this avoids the first ~2s without wind).
	var wm := get_tree().get_first_node_in_group("weather_modifier")
	if wm and wm.has_method("_cache_player_nodes"):
		wm._cache_player_nodes()
	spawn_position = global_position
	_build_limbs()
	_set_default_local_positions()
	for area in [_lh_area, _rh_area, _lf_area, _rf_area]:
		area.collision_mask = 2
	com_position = global_position + Vector2(0, COM_OFFSET_Y)
	for s in _limbs:
		s.previous_pos = s.node.global_position
	_weather_modifier = get_tree().get_first_node_in_group("weather_modifier")
	# Loop the heartbeat so it pulses continuously while the climber is tired.
	if _heartbeat_audio and _heartbeat_audio.stream:
		_heartbeat_audio.stream.loop = true
	await get_tree().process_frame
	call_deferred("initial_grab")
	# Input method tracking is handled locally via _input()


func _build_limbs() -> void:
	lh = HandState.new(); lh.is_left = true;  lh.node = _lh_node; lh.joint = _lh_joint
	rh = HandState.new(); rh.is_left = false; rh.node = _rh_node; rh.joint = _rh_joint
	lf = FootState.new(); lf.is_left = true;  lf.node = _lf_node; lf.joint = _lf_joint
	rf = FootState.new(); rf.is_left = false; rf.node = _rf_node; rf.joint = _rf_joint
	_limbs = [lh, rh, lf, rf]
	_hands = [lh, rh]
	_feet  = [lf, rf]


func _set_default_local_positions() -> void:
	_lh_joint.position = Vector2(-SHOULDER_OFFSET, 10)
	_rh_joint.position = Vector2( SHOULDER_OFFSET, 10)
	_lh_node.position  = Vector2(-SHOULDER_OFFSET, 10 + ARM_LOWER_LENGTH)
	_rh_node.position  = Vector2( SHOULDER_OFFSET, 10 + ARM_LOWER_LENGTH)
	_lf_joint.position = Vector2(-HIP_OFFSET, HIP_DOWN + 20)
	_rf_joint.position = Vector2( HIP_OFFSET, HIP_DOWN + 20)
	_lf_node.position  = Vector2(-HIP_OFFSET, HIP_DOWN + LEG_UPPER_LENGTH + LEG_LOWER_LENGTH / 2)
	_rf_node.position  = Vector2( HIP_OFFSET, HIP_DOWN + LEG_UPPER_LENGTH + LEG_LOWER_LENGTH / 2)
	_ensure_shadow_node()

# =============================================================================
#  INPUT GATE (called by main.gd during route preview)
# =============================================================================

func set_input_enabled(enabled: bool) -> void:
	_input_enabled = enabled
	if not enabled:
		# Clean up any in-flight selection so the character isn't left dangling
		selected_limbs.clear()
		use_mouse_aim = false

func set_hands_enabled(enabled: bool) -> void:
	_hands_enabled = enabled
	if not enabled:
		# Release any selected hands
		for s in _hands:
			if s in selected_limbs:
				release_limb(s)
				s.is_grabbing = false
		selected_limbs.clear()
		use_mouse_aim = false

func set_feet_enabled(enabled: bool) -> void:
	_feet_enabled = enabled
	if not enabled:
		# Release any selected feet
		for s in _feet:
			if s in selected_limbs:
				release_limb(s)
				s.is_grabbing = false
		selected_limbs.clear()
		use_mouse_aim = false

func are_hands_enabled() -> bool:
	return _hands_enabled

func are_feet_enabled() -> bool:
	return _feet_enabled

# =============================================================================
#  CONTROLLER / MOUSE DETECTION
# =============================================================================

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_is_using_controller = true
	elif event is InputEventMouseMotion:
		_is_using_controller = false

# Input method is tracked locally via _input() — see CONTROLLER / MOUSE DETECTION above.


func _get_aim_target() -> Vector2:
	"""Return the effective aim position: controller virtual cursor or mouse."""
	if _is_using_controller:
		# Clamp controller aim to a reasonable radius around the player
		var dist := _controller_aim_pos.distance_to(global_position)
		var max_dist := (ARM_UPPER_LENGTH + ARM_LOWER_LENGTH) * 2.5
		if dist > max_dist:
			var dir := (_controller_aim_pos - global_position).normalized()
			_controller_aim_pos = global_position + dir * max_dist
		return _controller_aim_pos
	return get_global_mouse_position()


# =============================================================================
#  MAIN LOOP
# =============================================================================

## Simulation runs at Godot's fixed physics tick (60 Hz by default) so the
## climb is identical no matter the render FPS. Visual-only updates stay in
## _process() so the camera and drawing remain smooth at any frame rate.
func _physics_process(delta: float) -> void:
	_frame_delta = delta
	if not _grab_initialized or _ragdoll_active:
		return

	handle_input()
	update_grip_states(delta)
	update_shake_effects(delta)
	simulate_physics(delta)
	_update_load_distribution(delta)
	check_fall_detection(delta)
	check_climb_completion()


func _process(delta: float) -> void:
	if not _grab_initialized:
		queue_redraw()
		if _shadow_node and is_instance_valid(_shadow_node):
			_shadow_node.queue_redraw()
		return

	if _ragdoll_active:
		_ragdoll_elapsed += delta
		if _ragdoll_elapsed >= _ragdoll_max_time:
			_ragdoll_active = false
		_stop_heartbeat()
		update_camera()
		queue_redraw()
		if _shadow_node and is_instance_valid(_shadow_node):
			_shadow_node.queue_redraw()
		return

	_update_heartbeat()
	update_camera()
	_update_wind_influence(delta)
	_update_draw_scales(delta)
	queue_redraw()
	if _shadow_node and is_instance_valid(_shadow_node):
		_shadow_node.queue_redraw()

# =============================================================================
#  INPUT
# =============================================================================

func handle_input() -> void:
	# Bail out when main.gd has locked input (e.g. during route preview)
	if not _input_enabled:
		return

	# Only the dedicated "restart" action resets the climb. "ui_cancel" (Esc /
	# controller Start) is handled by the pause menu, so it must NOT reset the
	# climb here — otherwise pausing would also restart the run.
	if Input.is_action_just_pressed("restart"):
		var main = get_tree().current_scene
		if main and main.has_method("on_player_reset"):
			main.on_player_reset()
		else:
			reset_climb()
		return

	building_momentum = false

	# ── Rest mode: automatic when a hand is on a restable hold (jug, start, top) ──
	var lh_restable: bool = lh.hold != null and "rest_value" in lh.hold and lh.hold.rest_value > 0.0
	var rh_restable: bool = rh.hold != null and "rest_value" in rh.hold and rh.hold.rest_value > 0.0
	rest_mode_active = selected_limbs.is_empty() and (lh_restable or rh_restable)

	# ── Controller left-stick aiming ────────────────────────────────────────
	var joypads := Input.get_connected_joypads()
	if not joypads.is_empty():
		var device := joypads[0]
		var lx := Input.get_joy_axis(device, JOY_AXIS_LEFT_X)
		var ly := Input.get_joy_axis(device, JOY_AXIS_LEFT_Y)
		var stick := Vector2(lx, ly)
		if stick.length() > 0.2:
			_controller_aim_pos += stick * CONTROLLER_AIM_SPEED * _frame_delta
			_is_using_controller = true

	if _hands_enabled:
		_sel_press("select_left",       lh, false)
		_sel_press("select_right",      rh, false)
	if _feet_enabled:
		_sel_press("select_left_foot",  lf, true)
		_sel_press("select_right_foot", rf, true)

	if MOUSE_CONTROL_ENABLED and not selected_limbs.is_empty():
		var aim_target := _get_aim_target()
		var centroid     = _selected_centroid()
		if centroid.distance_to(aim_target) > MOUSE_DEADZONE:
			use_mouse_aim      = true
			mouse_aim_position = aim_target
			building_momentum  = true
		elif not use_mouse_aim:
			use_mouse_aim = true
	else:
		use_mouse_aim = false

	if _hands_enabled:
		_sel_release("select_left",       lh, false)
		_sel_release("select_right",      rh, false)
	if _feet_enabled:
		_sel_release("select_left_foot",  lf, true)
		_sel_release("select_right_foot", rf, true)

func _set_press_time(s: LimbState, t: float) -> void:
	if   s == lh: _lh_press_time = t
	elif s == rh: _rh_press_time = t
	elif s == lf: _lf_press_time = t
	elif s == rf: _rf_press_time = t

func _get_press_time(s: LimbState) -> float:
	if   s == lh: return _lh_press_time
	elif s == rh: return _rh_press_time
	elif s == lf: return _lf_press_time
	elif s == rf: return _rf_press_time
	return 0.0

func _sel_press(action: String, s: LimbState, is_foot: bool) -> void:
	if not Input.is_action_just_pressed(action):
		return
	_set_press_time(s, Time.get_ticks_msec() * 0.001)
	selected_limbs.clear()
	selected_limbs.append(s)
	if is_foot:
		(s as FootState).user_override = true
	s.ghost      = s.node.global_position
	s.ghost_init = true
	if s.hold != null and s in selected_limbs:
		# ── Prevent releasing the last hand when the other hand is off ──
		if s.is_hand():
			var other: LimbState = rh if s == lh else lh
			if other.hold == null and not other.is_grabbing:
				return  # Can't release the last hand — would cause a fall
		release_limb(s)
		s.is_grabbing = false


func _sel_release(action: String, s: LimbState, is_foot: bool) -> void:
	if not Input.is_action_just_released(action):
		return
	if s in selected_limbs:
		var held_secs: float = Time.get_ticks_msec() * 0.001 - _get_press_time(s)
		if held_secs < QUICK_TAP_THRESHOLD:
			# ── Prevent releasing the last hand when the other hand is off ──
			var can_release := true
			if s.is_hand() and s.hold != null:
				var other: LimbState = rh if s == lh else lh
				if other.hold == null and not other.is_grabbing:
					can_release = false
			if can_release:
				release_limb(s)
				s.is_grabbing = false
		else:
			if s.is_hand():
				_fire_dyno_impulse()
			attempt_grab(s)
			if is_foot:
				(s as FootState).manual = true
	selected_limbs.clear()
	use_mouse_aim = false
	if is_foot:
		var fs = s as FootState
		fs.user_override = false
		if fs.hold == null:
			fs.manual = false


 
func _selected_centroid() -> Vector2:
	if selected_limbs.is_empty():
		return global_position
	var sum = Vector2.ZERO
	for s in selected_limbs:
		sum += s.node.global_position
	return sum / selected_limbs.size()

# =============================================================================
#  GRIP STATES
# =============================================================================

func update_grip_states(delta: float) -> void:
	_leg_bonus_smooth = lerp(_leg_bonus_smooth, _compute_leg_bonus_target(), P3_LEG_BONUS_RAMP * delta)
	for s in _limbs:
		_update_limb_grip(s, delta)

func _update_limb_grip(s: LimbState, delta: float) -> void:
	if s.hold != null and s not in selected_limbs:
		s.static_time += delta
	else:
		s.static_time = 0.0

	# Legs/feet have no stamina — they never fatigue, pump, shake, or pop off from pressure.
	if s.is_foot():
		s.pressure = 0.0
		s.grip = GripState.RELAXED
		return

	# Hands on top-out holds: lock grip as RELAXED, skip all pressure/failure processing.
	if s.is_hand() and s.hold != null \
			and s.hold.has_method("is_top_out") and s.hold.is_top_out():
		var hs := s as HandState
		hs.grip = GripState.RELAXED
		hs.fail_stage = FailureStage.NONE
		hs.struggle_timer = 0.0
		hs.pressure = 0.0
		return

	if s.hold != null:
		var body_offset  = _calculate_body_offset(s)
		var foot_support = _calculate_foot_support_ratio()
		var held_count   = _count_held_limbs()
		var loading_mult = _get_loading_multiplier(held_count)
		var hold_pressure = s.hold.get_state_pressure(delta, body_offset, s.static_time, foot_support, s.node)

		hold_pressure = _apply_hand_pressure_mods(s as HandState, hold_pressure, loading_mult, body_offset, foot_support, delta)

		var sharing = _limbs.any(func(o): return o != s and o.hold == s.hold)
		if sharing:
			hold_pressure *= SHARED_HOLD_PRESSURE_MULT

		hold_pressure *= _leg_bonus_smooth
		hold_pressure *= PRESSURE_BUILD_SCALE
		s.pressure     = clamp(s.pressure + hold_pressure, 0.0, PRESSURE_FAIL)

		var recovery = s.hold.get_recovery_rate(delta, _calculate_body_balance(), foot_support)
		if recovery > 0.0:
			if rest_mode_active and foot_support > 0.0 and s.is_hand():
				recovery *= P2_REST_RECOVERY_SCALE
			s.pressure -= recovery
	else:
		s.force = 0.0
		if s not in selected_limbs:
			s.pressure -= SHAKE_OUT_RECOVERY_RATE * delta

	s.pressure = clamp(s.pressure, 0.0, PRESSURE_FAIL)

	if s.is_hand():
		_update_hand_failure_stage(s as HandState, delta)
		if (s as HandState).fail_stage == FailureStage.FALLING:
			s.grip = GripState.FAIL
			release_limb(s)
			return

	if s.pressure >= PRESSURE_PUMPED:    s.grip = GripState.PUMPED
	elif s.pressure >= PRESSURE_ENGAGED: s.grip = GripState.ENGAGED
	else:                                s.grip = GripState.RELAXED

func _apply_hand_pressure_mods(s: HandState, p: float, loading_mult: float,
		body_offset: float, foot_support: float, delta: float) -> float:
	var pull_force = abs(com_velocity.y) + abs(com_velocity.x) * 0.3
	s.force = pull_force * (1.0 - foot_support)
	var arm_ext = _calculate_arm_extension(s)
	var lockoff = LOCK_OFF_PRESSURE_MULT if arm_ext < LOCK_OFF_THRESHOLD else 1.0
	p *= (1.0 + s.force * 0.01) * lockoff * loading_mult
	p *= _get_hand_exertion_mult(s)
	p *= _tick_catch_boost(s, delta)
	if rest_mode_active:
		if foot_support >= 1.0:   p *= P2_REST_DRAIN_BOTH_FEET
		elif foot_support > 0.0:  p *= P2_REST_DRAIN_ONE_FOOT
	var pressure_floor = EASY_HOLD_BASE_PRESSURE * loading_mult * 0.5 * delta
	if p < pressure_floor: p = pressure_floor
	if body_offset > 0.5:  p *= POOR_POSITION_PRESSURE_MULT
	if _wind_influence > 0.0:
		# Wind drags the body sideways — hands must fight harder to hold on,
		# especially when the feet aren't taking the load.
		p *= 1.0 + WIND_PRESSURE_MULT_MAX * _wind_influence * (1.0 - foot_support)
	return p


func _compute_leg_bonus_target() -> float:
	if not (lf.hold and rf.hold): return 1.0
	var mid_x = (lf.hold.get_limb_anchor(lf.node).x + rf.hold.get_limb_anchor(rf.node).x) * 0.5
	return P3_LEG_BONUS_DRAIN_MULT if abs(com_position.x - mid_x) <= P3_LEG_BONUS_COM_TOL else 1.0


func _update_hand_failure_stage(s: HandState, delta: float) -> void:
	if s.hold == null:
		s.fail_stage = FailureStage.NONE; s.struggle_timer = 0.0; return
	var t = s.pressure / PRESSURE_FAIL
	if t < P3_SLIP_THRESHOLD:
		s.fail_stage = FailureStage.NONE; s.struggle_timer = 0.0
	elif t < P3_STRUGGLE_THRESHOLD:
		s.fail_stage = FailureStage.SLIP; s.struggle_timer = 0.0
	elif s.fail_stage != FailureStage.STRUGGLE:
		s.fail_stage = FailureStage.STRUGGLE; s.struggle_timer = P3_STRUGGLE_WINDOW
	else:
		s.struggle_timer -= delta
		if s.struggle_timer <= 0.0: s.fail_stage = FailureStage.FALLING


func _get_hand_exertion_mult(s: HandState) -> float:
	if _count_held_limbs() == 1 and s.is_load_bearing(): return SOLE_SUPPORT_DRAIN_MULT
	if com_velocity.y < UPWARD_VELOCITY_THRESHOLD and s.is_load_bearing(): return UPWARD_DRAIN_MULT
	return 1.0


func _tick_catch_boost(s: HandState, delta: float) -> float:
	if s.catch_timer > 0.0:
		s.catch_timer -= delta
		if s.catch_timer <= 0.0: s.catch_timer = 0.0; s.catch_boost = 1.0
	return s.catch_boost


func _apply_catch_penalty(s: HandState) -> void:
	if com_velocity.y < FALL_VELOCITY_THRESHOLD: return
	if _count_held_limbs() == 1:
		s.pressure    = minf(s.pressure + PRESSURE_FAIL * CATCH_BURST_1_LIMB, PRESSURE_FAIL)
		s.catch_boost = CATCH_DRAIN_BOOST_1; s.catch_timer = CATCH_DRAIN_BOOST_DURATION_1
	else:
		s.pressure    = minf(s.pressure + PRESSURE_FAIL * CATCH_BURST_2_LIMB, PRESSURE_FAIL)
		s.catch_boost = CATCH_DRAIN_BOOST_2; s.catch_timer = CATCH_DRAIN_BOOST_DURATION_2


## Public read-only view of a limb's current grip pressure (0..PRESSURE_FAIL).
## Hold modifiers that react to grip force can read this; they are not
## allowed to reach into limb state directly.
func get_limb_pressure(limb_node: Node2D) -> float:
	for s in [lh, rh, lf, rf]:
		if s != null and s.node == limb_node:
			return s.pressure
	return 0.0

func _get_grip_force_scalar(pressure: float) -> float:
	var t = pressure / PRESSURE_FAIL
	if t < P2_FORCE_ONSET:  return 1.0
	elif t < P2_FORCE_MID:  return lerp(1.0,  0.75, (t - P2_FORCE_ONSET) / (P2_FORCE_MID  - P2_FORCE_ONSET))
	elif t < P2_FORCE_HIGH: return lerp(0.75, 0.50, (t - P2_FORCE_MID)   / (P2_FORCE_HIGH - P2_FORCE_MID))
	return lerp(0.50, 0.0, (t - P2_FORCE_HIGH) / (1.0 - P2_FORCE_HIGH))


func _get_body_fatigue_t() -> float:
	var total = 0.0; var count = 0
	for s in _hands:
		if s.hold: total += s.pressure / PRESSURE_FAIL; count += 1
	return total / max(count, 1)

# =============================================================================
#  HEARTBEAT (TIREDNESS AUDIO)
# =============================================================================

func _update_heartbeat() -> void:
	"""Play the looping heartbeat while the climber is tired, scaling its
	volume with how tired they are. Silent (and stopped) when fully rested."""
	if _heartbeat_audio == null or _heartbeat_audio.stream == null:
		return
	var t := _get_body_fatigue_t()
	if t < heartbeat_onset_t:
		_stop_heartbeat()
		return
	# Map tiredness from onset..1 to loudness from min..max dB, then apply the
	# volume change smoothly so the pulse never jumps or clicks.
	var k := clampf((t - heartbeat_onset_t) / (1.0 - heartbeat_onset_t), 0.0, 1.0)
	var target_db := lerpf(heartbeat_min_db, heartbeat_max_db, k)
	_heartbeat_audio.volume_db = lerpf(_heartbeat_audio.volume_db, target_db, clampf(8.0 * get_process_delta_time(), 0.0, 1.0))
	if not _heartbeat_audio.playing:
		_heartbeat_audio.volume_db = heartbeat_min_db
		_heartbeat_audio.play()


func _stop_heartbeat() -> void:
	if _heartbeat_audio == null or not _heartbeat_audio.playing:
		return
	# Fade out quickly so the pulse doesn't cut off abruptly when rested.
	if _heartbeat_fade and _heartbeat_fade.is_valid():
		_heartbeat_fade.kill()
	_heartbeat_fade = create_tween()
	_heartbeat_fade.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_heartbeat_fade.tween_property(_heartbeat_audio, "volume_db", -80.0, 0.25)
	_heartbeat_fade.tween_callback(_heartbeat_audio.stop)

# =============================================================================
#  SHAKE EFFECTS
# =============================================================================

func update_shake_effects(delta: float) -> void:
	var t_now = Time.get_ticks_msec() * 0.001

	for s in _hands:
		var hs   = s as HandState
		var base = _get_pressure_shake_frac(hs.pressure)
		var fadd = 0.0
		if   hs.fail_stage == FailureStage.SLIP:     fadd = 0.15
		elif hs.fail_stage == FailureStage.STRUGGLE: fadd = 0.35
		var tgt = minf(base + fadd, 1.0)
		var spd = P2_SHAKE_LERP_IN if tgt > hs.shake_lerp else P2_SHAKE_LERP_OUT
		hs.shake_lerp = lerp(hs.shake_lerp, tgt, spd * delta)
		if hs.shake_lerp > 0.01:
			var amp  = hs.shake_lerp * P2_SHAKE_MAX_AMP
			var freq = 28.0 + hs.shake_lerp * 8.0
			var ph   = 0.0 if hs.is_left else 0.5
			hs.shake_offset = (Vector2(sin(t_now * freq + ph) * amp,
				sin(t_now * freq * 1.3 + 1.7 + ph) * amp)
				+ _get_pulse_offset(hs.pressure, 0.0 if hs.is_left else PI))
		else:
			hs.shake_offset = Vector2.ZERO

func _get_hand_modifiers(grip: int) -> Dictionary:
	match grip:
		GripState.RELAXED: return {"reach_mult": 1.0,  "speed_mult": 1.0,  "latency": 0.0,  "shake": 0.0}
		GripState.ENGAGED: return {"reach_mult": 0.95, "speed_mult": 0.98, "latency": 0.02, "shake": 0.05}
		GripState.PUMPED:  return {"reach_mult": 0.82, "speed_mult": 0.78, "latency": 0.10, "shake": 0.20}
		GripState.FAIL:    return {"reach_mult": 0.0,  "speed_mult": 0.0,  "latency": 1.0,  "shake": 1.0}
	return _get_hand_modifiers(GripState.RELAXED)


func _get_pressure_shake_frac(p: float) -> float:
	var t = p / PRESSURE_FAIL
	if t < P2_SHAKE_ONSET: return 0.0
	return (t - P2_SHAKE_ONSET) / (1.0 - P2_SHAKE_ONSET)


func _get_pulse_offset(pressure: float, phase: float) -> Vector2:
	var t = pressure / PRESSURE_FAIL
	if t < P2_PULSE_ONSET: return Vector2.ZERO
	var strength = (t - P2_PULSE_ONSET) / (1.0 - P2_PULSE_ONSET)
	var p = sin(Time.get_ticks_msec() * 0.001 * P2_PULSE_FREQ * TAU + phase) * P2_PULSE_AMP * strength
	return Vector2(p * 0.25, p)


func _get_limb_pump_factor(pressure: float) -> float:
	return clampf(pressure / PRESSURE_FAIL, 0.0, 1.0)

# =============================================================================
#  DRAW SCALE & HOVER JITTER
# =============================================================================

func _update_draw_scales(delta: float) -> void:
	var t_now    = Time.get_ticks_msec() * 0.001
	var aim_tgt  = _get_aim_target()
	_update_one_draw_scale(lh, delta, t_now, aim_tgt, 0.0)
	_update_one_draw_scale(rh, delta, t_now, aim_tgt, 1.1)
	_update_one_draw_scale(lf, delta, t_now, aim_tgt, 2.2)
	_update_one_draw_scale(rf, delta, t_now, aim_tgt, 3.3)


func _update_one_draw_scale(s: LimbState, delta: float, t_now: float,
		mouse_gp: Vector2, phase: float) -> void:
	var is_free = (s.hold == null or s in selected_limbs)
	var tgt     = LIMB_FREE_SCALE_TARGET if is_free else 1.0

	match s:
		lh: _lh_draw_scale = lerp(_lh_draw_scale, tgt, LIMB_SCALE_LERP_SPEED * delta)
		rh: _rh_draw_scale = lerp(_rh_draw_scale, tgt, LIMB_SCALE_LERP_SPEED * delta)
		lf: _lf_draw_scale = lerp(_lf_draw_scale, tgt, LIMB_SCALE_LERP_SPEED * delta)
		rf: _rf_draw_scale = lerp(_rf_draw_scale, tgt, LIMB_SCALE_LERP_SPEED * delta)

	var jitter = Vector2.ZERO
	if s in selected_limbs:
		var dist_to_mouse = s.node.global_position.distance_to(mouse_gp)
		var inner_dead = MOUSE_DEADZONE * 1.8
		var jitter_dist = max(dist_to_mouse - inner_dead, 0.0)
		var proximity   = clamp(1.0 - jitter_dist / HOVER_JITTER_RADIUS, 0.0, 1.0)
		if proximity > 0.01:
			var amp = proximity * HOVER_JITTER_AMP
			jitter = Vector2(
				sin(t_now * HOVER_JITTER_FREQ + phase) * amp,
				sin(t_now * HOVER_JITTER_FREQ * 1.37 + phase + 0.8) * amp
			)

	match s:
		lh: _lh_hover_jitter = jitter
		rh: _rh_hover_jitter = jitter
		lf: _lf_hover_jitter = jitter
		rf: _rf_hover_jitter = jitter

# =============================================================================
#  PHYSICS
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func simulate_physics(delta: float) -> void:
	pass
func _update_load_distribution(delta: float) -> void:
	pass
func attempt_grab(s: LimbState, from_rope_reach: bool = false) -> void:
	pass
func release_limb(s: LimbState) -> void:
	pass
func _fire_dyno_impulse() -> void:
	pass
func initial_grab() -> void:
	pass
func reset_climb() -> void:
	pass
func _count_held_limbs() -> int:
	return 0
func _get_loading_multiplier(held: int) -> float:
	return 0.0
func _calculate_arm_extension(s: HandState) -> float:
	return 0.0
func _calculate_body_offset(s: LimbState) -> float:
	return 0.0
func _calculate_body_balance() -> float:
	return 0.0
func _calculate_foot_support_ratio() -> float:
	return 0.0
func check_fall_detection(delta: float) -> void:
	pass
func check_climb_completion() -> void:
	pass
func update_camera() -> void:
	pass
func _ensure_shadow_node() -> void:
	pass
func _update_wind_influence(delta: float) -> void:
	pass
