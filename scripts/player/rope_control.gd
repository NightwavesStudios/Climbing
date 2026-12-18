extends "res://scripts/player/rope_base.gd"

func _ready() -> void:
	global_position = Vector2.ZERO
	z_index = 50
	rope_line  = _make_line()
	rope_lower = _make_line()
	add_child(rope_line)
	add_child(rope_lower)


func _make_line() -> Line2D:
	var l               = Line2D.new()
	l.width             = rope_thickness
	l.default_color     = rope_color
	l.z_index           = 5
	l.top_level         = true
	l.antialiased       = true
	l.begin_cap_mode    = Line2D.LINE_CAP_ROUND
	l.end_cap_mode      = Line2D.LINE_CAP_ROUND
	l.joint_mode        = Line2D.LINE_JOINT_ROUND
	return l


func setup_rope(belayer_pos: Vector2, player_node: Node2D, anchor_pos: Vector2 = Vector2.ZERO) -> void:
	belayer_position = belayer_pos
	player           = player_node
	anchor_position  = anchor_pos if anchor_pos != Vector2.ZERO else _find_anchor()
	facing_target    = 1.0 if _player_chest().x > anchor_position.x else -1.0
	facing           = facing_target
	_reset_anim_state()
	_update_pose()
	_init_rope()
	is_setup = true
	visible  = true
	catch_state = CatchState.IDLE


func _reset_anim_state() -> void:
	_rope_tension       = 0.0
	_alert_level        = 0.0
	_anticipation       = 0.0
	_weight_shift       = 0.0
	_foot_brace_lerp    = 0.0
	_guide_elbow_raise  = 0.0
	_brake_tension_pull = 0.0
	_climber_height_t   = 0.0
	_head_look_angle    = 0.0
	_last_climber_vel_y = 0.0
	anim_lean           = 0.0
	anim_catch_shake    = 0.0
	anim_guide_pull     = 0.0
	anim_breath         = 0.0
	anim_sway           = 0.0
	burst_active        = false
	burst_cooldown      = randf_range(BURST_INTERVAL_MIN, BURST_INTERVAL_MAX)

# =============================================================================
#  MAIN LOOP
# =============================================================================

## Rope physics runs at the fixed 60 Hz physics tick so rope behavior is
## identical regardless of render FPS (see character.gd for the same split).
func _physics_process(delta: float) -> void:
	if not is_setup or not is_instance_valid(player):
		is_setup = false
		return
	_update_catch(delta)
	_update_animation(delta)
	_update_pose()
	_simulate_rope(delta)
	_update_rope_visual()
	queue_redraw()

# =============================================================================
#  CATCH STATE MACHINE
# =============================================================================

func _update_catch(delta: float) -> void:
	var ground_y    := belayer_position.y - 20.0
	var crashpad_y  := ground_y - crashpad_offset   # anything below this = crashpad zone
	var route_start_y := belayer_position.y - 40.0  # lowest point player should ever be lowered to

	match catch_state:

		CatchState.IDLE:
			if not _has_hand_hold() and player.com_velocity.y >= fall_trigger_velocity:
				catch_state   = CatchState.FALLING
				fall_origin_y = player.com_position.y
				fall_vel      = player.com_velocity.y
				_fall_recorded = false

		CatchState.FALLING:
			fall_vel = player.com_velocity.y

			# If the full fall distance would carry them into the crashpad zone,
			# skip the drop entirely and go straight to a slow lower.
			var would_land_y = player.com_position.y + rope_stretch_distance
			if would_land_y >= crashpad_y:
				held_y           = player.com_position.y
				catch_state      = CatchState.HELD
				anim_lean        = 0.4
				anim_catch_shake = 0.2
				anim_shake_dir   = randf_range(-1.0, 1.0)
				_record_player_fall()
				emit_signal("player_caught")
				return

			# Normal fall: allow rope_stretch_distance of drop then catch.
			var fallen         = player.com_position.y - fall_origin_y
			var space_to_crash = crashpad_y - player.com_position.y - 15.0

			if (fallen >= rope_stretch_distance and fall_vel > 0.0) or space_to_crash <= 0.0:
				catch_state      = CatchState.STRETCHING
				fall_vel         = minf(fall_vel, space_to_crash / maxf(delta, 0.001))
				anim_lean        = 1.0
				anim_catch_shake = clamp(fall_vel / 280.0, 0.3, 1.0)
				anim_shake_dir   = randf_range(-1.0, 1.0)
				_record_player_fall()
				emit_signal("player_caught")

			if _has_hand_hold():
				catch_state = CatchState.IDLE

		CatchState.STRETCHING:
			# Hard decel — feels like the rope snapping taut.
			fall_vel = move_toward(fall_vel, 0.0, catch_decel_rate * fall_vel * delta + 60.0 * delta)
			var new_pos  = player.com_position + Vector2(0, fall_vel * delta)
			new_pos.y     = minf(new_pos.y, crashpad_y - 15.0)
			_set_player_pos(new_pos)

			if fall_vel <= 1.0:
				held_y      = player.com_position.y
				catch_state = CatchState.HELD

		CatchState.HELD:
			# Re-grabbing a hold exits immediately.
			if _has_hand_hold():
				catch_state = CatchState.IDLE
				return

			player.com_velocity.y = minf(player.com_velocity.y, 0.0)

			# Very slow drift downward — player has time to read the wall.
			held_y += lower_speed * delta

			# Never lower past the very start of the route.
			held_y = minf(held_y, route_start_y)

			_set_player_pos(Vector2(player.com_position.x, held_y))


func _set_player_pos(pos: Vector2) -> void:
	player.com_position    = pos
	player.body_velocity   = Vector2.ZERO
	player.global_position = pos + Vector2(0, -player.COM_OFFSET_Y)

func _record_player_fall() -> void:
	"""Record this fall for achievement tracking. Guards against double-counting."""
	if _fall_recorded:
		return
	_fall_recorded = true
	var game_state := get_node_or_null("/root/GameState")
	if game_state and game_state.has_method("record_fall"):
		game_state.record_fall()

# =============================================================================
#  ANIMATION — reads climber state every frame
# =============================================================================

func _update_animation(delta: float) -> void:
	if not is_instance_valid(player): return

	var chest         := _player_chest()
	var climber_vel_y = player.com_velocity.y
	var climber_accel = (climber_vel_y - _last_climber_vel_y) / maxf(delta, 0.001)
	_last_climber_vel_y = climber_vel_y

	# ── Climber height: how far above the belayer, normalized ────────────────
	var height_diff   := belayer_position.y - chest.y
	_climber_height_t  = clamp(height_diff / 380.0, 0.0, 1.0)

	# ── Rope tension ─────────────────────────────────────────────────────────
	var raw_tension := 0.0
	match catch_state:
		CatchState.FALLING:    raw_tension = clamp(climber_vel_y / 300.0, 0.0, 1.0)
		CatchState.STRETCHING: raw_tension = 1.0
		CatchState.HELD:       raw_tension = 0.85
		CatchState.IDLE:
			raw_tension = clamp(_climber_height_t * 0.35, 0.0, 0.35)
	_rope_tension = lerpf(_rope_tension, raw_tension, ROPE_TENSION_SPEED * delta)

	# ── Anticipation ─────────────────────────────────────────────────────────
	var anticipate_target := 0.0
	if is_instance_valid(player):
		for hand in [player.lh, player.rh]:
			if hand.hold != null:
				match hand.fail_stage:
					1: anticipate_target = maxf(anticipate_target, 0.35)
					2: anticipate_target = maxf(anticipate_target, 0.65)
					3: anticipate_target = maxf(anticipate_target, 0.90)
	_anticipation = lerpf(_anticipation, anticipate_target, 3.5 * delta)

	# ── Alert level ──────────────────────────────────────────────────────────
	var alert_target := 0.0
	match catch_state:
		CatchState.FALLING:    alert_target = clamp(climber_vel_y / fall_trigger_velocity, 0.4, 1.0)
		CatchState.STRETCHING: alert_target = 1.0
		CatchState.HELD:       alert_target = 0.8
		CatchState.IDLE:
			alert_target = _anticipation * 0.85
			if climber_accel > 250.0 and not _has_hand_hold():
				alert_target = maxf(alert_target, 0.55)
	var alert_spd  := ALERT_SPEED if alert_target > _alert_level else ALERT_SPEED * 0.35
	_alert_level    = lerpf(_alert_level, alert_target, alert_spd * delta)

	# ── Facing ───────────────────────────────────────────────────────────────
	facing_target = 1.0 if chest.x > belayer_position.x else -1.0
	facing        = lerpf(facing, facing_target, FACING_LERP_SPEED * delta)

	# ── Head tracking ────────────────────────────────────────────────────────
	var to_climber     := chest - belayer_position
	var look_angle_tgt := atan2(-to_climber.y, to_climber.x * facing)
	look_angle_tgt      = clamp(look_angle_tgt, -PI * 0.42, PI * 0.52)
	_head_look_angle    = lerpf(_head_look_angle, look_angle_tgt, HEAD_TRACK_SPEED * delta)
	anim_head_tilt      = clamp(_climber_height_t * 0.5 + _alert_level * 0.15, 0.0, 0.65)

	# ── Lean back ────────────────────────────────────────────────────────────
	var lean_tgt := (
		_alert_level      * 0.50 +
		_rope_tension     * 0.28 +
		_climber_height_t * HIGH_CLIMBER_LEAN
	)
	var lean_spd := LEAN_ATTACK if lean_tgt > anim_lean else LEAN_DECAY
	anim_lean     = lerpf(anim_lean, lean_tgt, lean_spd * delta)

	# ── Weight shift ─────────────────────────────────────────────────────────
	var shift_tgt := lerpf(-0.12, 0.72, _alert_level)
	_weight_shift  = lerpf(_weight_shift, shift_tgt, WEIGHT_SHIFT_SPEED * delta)

	# ── Foot brace spread ────────────────────────────────────────────────────
	_foot_brace_lerp = lerpf(_foot_brace_lerp, _alert_level, WEIGHT_SHIFT_SPEED * delta)

	# ── Guide arm ────────────────────────────────────────────────────────────
	_guide_elbow_raise = lerpf(_guide_elbow_raise,
		_climber_height_t * 0.65 + _rope_tension * 0.35,
		ROPE_TENSION_SPEED * delta)

	# ── Brake arm ────────────────────────────────────────────────────────────
	var brake_tgt       := _rope_tension * 30.0 + _alert_level * 14.0
	_brake_tension_pull  = lerpf(_brake_tension_pull, brake_tgt, ROPE_TENSION_SPEED * delta)

	# ── Breath ───────────────────────────────────────────────────────────────
	var breath_mult := 1.0 + _alert_level * 1.3
	anim_breath      = fmod(anim_breath + BREATH_SPEED * breath_mult * delta, TAU)

	# ── Sway ─────────────────────────────────────────────────────────────────
	var sway_amt := 1.0 - _alert_level
	anim_sway     = fmod(anim_sway + SWAY_SPEED * sway_amt * delta, TAU)

	# ── Catch shake ──────────────────────────────────────────────────────────
	if catch_state == CatchState.STRETCHING and anim_catch_shake < 0.1:
		anim_catch_shake = clamp(climber_vel_y / 280.0, 0.5, 1.0)
		anim_shake_dir   = randf_range(-1.0, 1.0)
	anim_catch_shake = move_toward(anim_catch_shake, 0.0,
		CATCH_SHAKE_DECAY * anim_catch_shake * delta + 0.3 * delta)

	# ── Slack bursts ─────────────────────────────────────────────────────────
	if catch_state == CatchState.IDLE and _alert_level < 0.22:
		if burst_active:
			burst_timer -= delta
			anim_guide_pull = -sin((1.0 - burst_timer / BURST_DURATION) * PI) * BURST_MAGNITUDE * burst_intensity
			if burst_timer <= 0.0:
				burst_active   = false
				burst_cooldown = randf_range(BURST_INTERVAL_MIN, BURST_INTERVAL_MAX)
		else:
			burst_cooldown  -= delta
			anim_guide_pull  = lerpf(anim_guide_pull, 0.0, ARM_RETURN_SPEED * delta)
			if burst_cooldown <= 0.0:
				burst_active    = true
				burst_timer     = BURST_DURATION
				burst_intensity = randf_range(0.5, 1.0)
	else:
		anim_guide_pull = lerpf(anim_guide_pull,
			-BURST_MAGNITUDE * (0.9 + _alert_level * 0.8), 9.0 * delta)
		if burst_active:
			burst_active   = false
			burst_cooldown = randf_range(BURST_INTERVAL_MIN, BURST_INTERVAL_MAX)

# =============================================================================
#  POSE — all joint positions in world space
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func _update_pose() -> void:
	pass
func _simulate_rope(delta: float) -> void:
	pass
func _update_rope_visual() -> void:
	pass
func _has_hand_hold() -> bool:
	return false
func _player_chest() -> Vector2:
	return Vector2.ZERO
func _find_anchor() -> Vector2:
	return Vector2.ZERO
func _init_rope() -> void:
	pass
