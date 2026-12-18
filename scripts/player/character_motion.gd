extends "res://scripts/player/character_control.gd"

func simulate_physics(delta: float) -> void:
	var held_hand_count = _count_held_array(_hands)
	var held_foot_count = _count_held_array(_feet)
	var total_held      = held_hand_count + held_foot_count

	if total_held < last_held_limbs:
		com_velocity += Vector2(randf_range(-20, 20), 30) * 0.05
	last_held_limbs = total_held

	if held_hand_count > 0:
		com_velocity.y += GRAVITY * delta * (0.15 if held_foot_count > 0 else 0.18)
	else:
		com_velocity.y += GRAVITY * delta * 1.4
		for s in _feet:
			if s.hold: release_limb(s)

	if rope_system != null and not is_instance_valid(rope_system):
		rope_system = null
		if current_discipline == 1 and rope_system != null:
			if rope_system.has_method("apply_rope_force_to_player"):
				com_velocity = rope_system.apply_rope_force_to_player(com_velocity)

	_apply_hip_shift(delta, held_hand_count, held_foot_count)
	_pin_held_limbs()
	_apply_limb_gravity(delta)

	if use_mouse_aim and not selected_limbs.is_empty():
		_apply_mouse_control(delta)

	if ENABLE_ADAPTIVE_LEGS:
		_apply_adaptive_leg_assistance(delta)

	for s in _limbs:
		s.previous_pos = s.node.global_position

	if held_foot_count > 0 and held_hand_count > 0:
		_apply_foot_support(delta)

	if held_foot_count > 0 and abs(com_velocity.x) > FOOT_CUT_THRESHOLD:
		for s in _feet:
			if s.hold: release_limb(s)

	_apply_limb_tension(delta, held_foot_count)

	com_position    += com_velocity * delta
	global_position  = com_position + Vector2(0, -COM_OFFSET_Y)

	# Re-anchor mouse-controlled limbs so parent-body drift doesn't pull them
	if use_mouse_aim:
		for s in _limbs:
			if s in selected_limbs and s.hold == null and not s.is_grabbing:
				s.node.global_position = s.ghost

	_apply_limb_velocities(delta)
	_check_leg_overstretch()
	_check_limb_overload()

	for _i in range(5):
		_apply_joint_constraints()

	_apply_natural_limb_positions(delta)
	_update_grab_animations()
	_pin_held_limbs()

	com_velocity *= pow(BODY_DRAG, delta * 60.0)
	_apply_limb_drag(delta)


func _apply_hip_shift(delta: float, held_hand_count: int, held_foot_count: int) -> void:
	if held_hand_count == 0:
		_hip_shift_offset = _hip_shift_offset.lerp(Vector2.ZERO, 3.0 * delta)
		_commit_hip_shift_bias(); return
	var mouse_global = _get_aim_target()
	var to_mouse     = mouse_global - global_position
	var dist         = to_mouse.length()
	if not selected_limbs.is_empty():
		_hip_shift_offset = _hip_shift_offset.lerp(Vector2.ZERO, 0.8 * delta)
		_commit_hip_shift_bias(); return
	if dist < HIP_SHIFT_DEADZONE:
		_hip_shift_offset = _hip_shift_offset.lerp(Vector2.ZERO, 2.5 * delta)
		_commit_hip_shift_bias(); return
	var desired = to_mouse.normalized() * minf(dist - HIP_SHIFT_DEADZONE, HIP_SHIFT_MAX_RADIUS)
	if held_foot_count == 0: desired *= 0.4
	_hip_shift_offset = _hip_shift_offset.lerp(desired, HIP_SHIFT_STRENGTH * delta * 60.0)
	_commit_hip_shift_bias()


func _commit_hip_shift_bias() -> void:
	if _hip_shift_offset.length() < 1.0: return
	var bias_force = _hip_shift_offset * 0.18
	if bias_force.length() > HIP_SHIFT_MAX_SPEED:
		bias_force = bias_force.normalized() * HIP_SHIFT_MAX_SPEED
	com_velocity += bias_force


func _apply_limb_gravity(delta: float) -> void:
	for s in _limbs:
		if s.hold != null or s not in selected_limbs or s.is_grabbing: continue
		var gs = 0.18 if s.is_hand() else 0.22
		var gj = 0.12 if s.is_hand() else 0.16
		s.velocity.y       += GRAVITY * delta * gs
		s.joint_velocity.y += GRAVITY * delta * gj


func _apply_limb_velocities(delta: float) -> void:
	for s in _limbs:
		if s.hold == null and s in selected_limbs and not s.is_grabbing:
			s.node.global_position  += s.velocity       * delta
			s.joint.global_position += s.joint_velocity * delta


func _apply_limb_drag(delta: float) -> void:
	var scaled_drag = pow(LIMB_DRAG, delta * 60.0)
	for s in _limbs:
		if s.hold == null and s in selected_limbs:
			s.velocity       *= scaled_drag
			s.joint_velocity *= scaled_drag


func _pin_held_limbs() -> void:
	for s in _limbs:
		if s.hold and not s.is_grabbing:
			s.node.global_position = s.pin if s.pin != Vector2.ZERO else s.hold.get_limb_anchor(s.node)
			s.reset_velocity()


func _apply_limb_tension(_delta: float, held_foot_count: int) -> void:
	var target_pos   = Vector2.ZERO
	var total_weight = 0.0
	for s in _hands:
		if s.hold: target_pos += s.hold.get_limb_anchor(s.node) * 2.0; total_weight += 2.0
	for s in _feet:
		if s.hold: target_pos += s.hold.get_limb_anchor(s.node) * 0.5; total_weight += 0.5
	if total_weight > 0:
		target_pos /= total_weight
		target_pos += Vector2(0, 60.0 if held_foot_count == 0 else 30.0)
		var fat = _get_body_fatigue_t()
		target_pos   += Vector2(0, fat * P2_MAX_SAG_PX)
		com_velocity += (target_pos - com_position) * BODY_PULL_STRENGTH * _get_grip_force_scalar(fat * PRESSURE_FAIL)


func _apply_foot_support(delta: float) -> void:
	var foot_center      = Vector2.ZERO
	var total_foot_count = 0
	for s in _feet:
		if s.hold: foot_center += s.hold.get_limb_anchor(s.node); total_foot_count += 1
	if total_foot_count > 0: foot_center /= total_foot_count

	var max_arm_reach  = ARM_UPPER_LENGTH + ARM_LOWER_LENGTH
	var hand_reach_sum = 0.0; var hand_count = 0
	for s in _hands:
		if s.hold:
			hand_reach_sum += clamp((com_position.y - s.hold.get_limb_anchor(s.node).y) / max_arm_reach, 0.0, 1.0)
			hand_count     += 1
	var reach_factor = smoothstep(0.0, 0.6, hand_reach_sum / max(hand_count, 1) + 0.25)

	if not has_meta("foot_push_smooth"): set_meta("foot_push_smooth", reach_factor)
	var prev_smooth: float = float(get_meta("foot_push_smooth"))
	var smoothed_reach = lerp(prev_smooth, reach_factor, (0.6 if reach_factor > prev_smooth else 0.35) * delta)
	set_meta("foot_push_smooth", smoothed_reach)

	var support_force      = Vector2.ZERO
	var effective_strength = FOOT_SUPPORT_STRENGTH * smoothed_reach
	for s in _feet:
		if s.hold:
			var foot_rel_y = s.hold.get_limb_anchor(s.node).y - com_position.y
			if foot_rel_y > FOOT_SUPPORT_MIN_Y:
				support_force.y -= effective_strength * clamp(foot_rel_y, 0.0, FOOT_SUPPORT_MAX_PUSH)

	if total_foot_count > 0:
		support_force.x += FOOT_LATERAL_ASSIST * (foot_center.x - com_position.x)
		if com_velocity.y > 0: com_velocity.y *= lerp(0.995, 0.96, smoothed_reach)

	support_force.y  = max(support_force.y, -max(0.0, com_velocity.y * 0.6))
	com_velocity    += support_force

func _apply_mouse_control(delta: float) -> void:
	var snap_threshold := 2.0
	for s in _limbs:
		if s not in selected_limbs or s.hold != null or s.is_grabbing: continue
		var org   = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		var max_r = s.reach(ARM_UPPER_LENGTH, ARM_LOWER_LENGTH, LEG_UPPER_LENGTH, LEG_LOWER_LENGTH)
		var to_m  = mouse_aim_position - org
		var dist  = to_m.length()
		var clamped_tgt = org + to_m.normalized() * max_r if dist > max_r else mouse_aim_position
		if not s.ghost_init: s.ghost = s.node.global_position; s.ghost_init = true
		# Snap directly when already near target to prevent body-settle oscillation
		if s.ghost.distance_squared_to(clamped_tgt) < snap_threshold * snap_threshold:
			s.ghost = clamped_tgt
		else:
			var mods        = _get_hand_modifiers(s.grip) if s.is_hand() else {"speed_mult": 1.0}
			var prox_slow   = lerp(1.0, 0.45, smoothstep(0.6, 1.0, clamp(dist / max_r, 0.0, 1.0)))
			var move_speed  = clamp(60.0 * mods.speed_mult * prox_slow * (0.8 if s.is_foot() else 1.0) * delta, 0.0, 1.0)
			s.ghost                = s.ghost.lerp(clamped_tgt, move_speed)
		s.node.global_position = s.ghost
		var upper = ARM_UPPER_LENGTH if s.is_hand() else LEG_UPPER_LENGTH
		s.joint.global_position = s.joint.global_position.lerp(org + (s.ghost - org).normalized() * upper, 0.35)
		s.reset_velocity()


func _apply_adaptive_leg_assistance(_delta: float) -> void:
	if not use_mouse_aim: return
	if not (lh in selected_limbs or rh in selected_limbs): return
	var reach_dir      = (mouse_aim_position - global_position).normalized()
	var reach_distance = global_position.distance_to(mouse_aim_position)
	var reach_ratio    = clamp(reach_distance / (ARM_UPPER_LENGTH + ARM_LOWER_LENGTH), 0.0, 1.5)
	if reach_ratio < LEG_ASSIST_THRESHOLD: return
	var assist_amount = clamp((reach_ratio - LEG_ASSIST_THRESHOLD) / (1.5 - LEG_ASSIST_THRESHOLD), 0.0, 1.0) * LEG_ASSIST_STRENGTH
	for s in _feet:
		if s.hold:
			var hip = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
			if hip.distance_to(s.hold.get_limb_anchor(s.node)) / (LEG_UPPER_LENGTH + LEG_LOWER_LENGTH) < LEG_ASSIST_MAX_EXTENSION:
				com_velocity += reach_dir * assist_amount * LEG_ASSIST_SPEED * 100.0
	if lf.hold and rf.hold:
		com_velocity += reach_dir * assist_amount * LEG_ASSIST_SPEED * 50.0


func _apply_natural_limb_positions(delta: float) -> void:
	var rope_state := _rope_state()
	# Gentle pendulum sway while the rope holds the climber, so the body (and
	# the reaching arms) swing side to side — letting hands find holds to the
	# side as well as overhead.
	_update_rope_swing(rope_state, delta)
	# The INITIAL big fall: a pure fall sprawl — no reaching yet. The climber
	# has to get through the fall itself before they start hunting for holds.
	# We also clear each hand's arm cursor here so that when the reach does
	# start it re-seeds from where the hand actually IS now (low, after the
	# fall) instead of snapping back to a stale on-wall cursor up where the
	# climber fell FROM.
	if rope_state == RopeSystem.CatchState.FALLING:
		for s in _hands:
			s.ghost_init = false
		_apply_falling_posture()
		return
	# Rope snapping taut on the catch: still settling, keep the hang pose.
	if rope_state == RopeSystem.CatchState.STRETCHING:
		for s in _hands:
			s.ghost_init = false
		_apply_hanging_posture()
		return
	# The rope has caught and is now HOLDING the climber — i.e. after the
	# initial big fall is over. Hang a beat first (reach delay), THEN the free
	# hands constantly reach for nearby holds IN REACH and try to grab them.
	if rope_state == RopeSystem.CatchState.HELD:
		if _rope_reach_delay > 0.0:
			# Still settling — arms rest on the rope, no hold-hunting yet.
			_apply_hanging_posture()
			return
		_relax_legs_to_hang()
		_apply_airborne_reach(delta)
		return
	# ── On the wall (or idle): natural resting limb pose ──
	for s in _hands:
		if s.hold != null or s in selected_limbs or s.is_grabbing: continue
		var shoulder  = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		var sx        = -1.0 if s.is_left else 1.0
		# Natural hang: elbows slightly out, hands angled outward (not crossed).
		var tgt_elbow = shoulder + Vector2(sx * 12.0, ARM_UPPER_LENGTH * 0.60)
		var tgt_hand  = tgt_elbow + Vector2(sx * 4.0,  ARM_LOWER_LENGTH * 0.85)
		s.joint.global_position = s.joint.global_position.lerp(tgt_elbow, FREE_ARM_RELAXATION_SPEED)
		s.node.global_position  = s.node.global_position.lerp(tgt_hand,  FREE_ARM_RELAXATION_SPEED)
		s.reset_velocity()
	var leg_splay := 8.0
	for s in _feet:
		if s.hold != null or s in selected_limbs or s.is_grabbing: continue
		var hip      = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		var sx       = -1.0 if s.is_left else 1.0
		var tgt_knee = hip + Vector2(sx * leg_splay, LEG_UPPER_LENGTH)
		s.joint.global_position = s.joint.global_position.lerp(tgt_knee, FREE_LEG_RELAXATION_SPEED)
		s.node.global_position  = s.node.global_position.lerp(tgt_knee + Vector2(sx * leg_splay * 0.5, LEG_LOWER_LENGTH), FREE_LEG_RELAXATION_SPEED)
		s.reset_velocity()
## Damped pendulum sway of the body while the rope holds the climber. Kicks off
## sideways the moment the rope catches (HELD entry), then springs back around
## the catch point, so the climber visibly swings — and the reaching arms pass
## over holds to the sides. Frozen and reset whenever the rope lets go.
func _update_rope_swing(rope_state: int, delta: float) -> void:
	if rope_state != RopeSystem.CatchState.HELD:
		_rope_swing_active = false
		_rope_reach_delay  = 0.0
		return
	if not _rope_swing_active:
		# Fresh catch — remember where we caught and give a sideways nudge so
		# the pendulum starts swinging instead of hanging dead still. Also arm
		# the reach delay so the climber hangs a beat before hunting for holds.
		_rope_swing_active   = true
		_rope_swing_center_x = com_position.x
		com_velocity.x      += ROPE_SWING_KICK * (-1.0 if randf() < 0.5 else 1.0)
		_rope_reach_delay    = ROPE_REACH_DELAY
	var dx := com_position.x - _rope_swing_center_x
	com_velocity.x += (-ROPE_SWING_K * dx - ROPE_SWING_DAMP * com_velocity.x) * delta * 60.0
	if _rope_reach_delay > 0.0:
		_rope_reach_delay = maxf(0.0, _rope_reach_delay - delta)


## Current rope catch state, or -1 if no rope is active. Used to pick a
## climber posture while airborne/hanging so the character never looks like
## a limp, dead figure.
func _rope_state() -> int:
	if rope_system == null or not is_instance_valid(rope_system):
		return -1
	var rs := rope_system as RopeSystem
	return rs.catch_state if rs != null else -1


## Free-fall sprawl — arms out to the sides, legs split wide. Used for the
## whole initial big fall, before the rope has caught the climber.
func _apply_falling_posture() -> void:
	var spd := 0.22
	for s in _hands:
		if s.hold != null or s in selected_limbs or s.is_grabbing: continue
		var shoulder  = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		var sx        = -1.0 if s.is_left else 1.0
		var tgt_elbow = shoulder + Vector2(sx * 22.0, -ARM_UPPER_LENGTH * 0.15)
		var tgt_hand  = tgt_elbow + Vector2(sx * 30.0, ARM_LOWER_LENGTH * 0.15)
		s.joint.global_position = s.joint.global_position.lerp(tgt_elbow, spd)
		s.node.global_position  = s.node.global_position.lerp(tgt_hand,  spd)
		s.reset_velocity()
	for s in _feet:
		if s.hold != null or s in selected_limbs or s.is_grabbing: continue
		var hip      = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		var sx       = -1.0 if s.is_left else 1.0
		var tgt_knee = hip + Vector2(sx * 20.0, LEG_UPPER_LENGTH * 0.55)
		var tgt_foot = tgt_knee + Vector2(sx * 26.0, LEG_LOWER_LENGTH * 0.55)
		s.joint.global_position = s.joint.global_position.lerp(tgt_knee, spd)
		s.node.global_position  = s.node.global_position.lerp(tgt_foot, spd)
		s.reset_velocity()


## Natural hang pose while the rope snaps taut on the catch — arms reach up to
## grip the rope, legs hang with a slight bend. No hold-hunting yet.
func _apply_hanging_posture() -> void:
	for s in _hands:
		if s.hold != null or s in selected_limbs or s.is_grabbing: continue
		var shoulder  = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		var sx        = -1.0 if s.is_left else 1.0
		var tgt_elbow = shoulder + Vector2(sx * 7.0, -ARM_UPPER_LENGTH * 0.68)
		var tgt_hand  = tgt_elbow + Vector2(sx * 4.0, -ARM_LOWER_LENGTH * 0.85)
		s.joint.global_position = s.joint.global_position.lerp(tgt_elbow, FREE_ARM_RELAXATION_SPEED)
		s.node.global_position  = s.node.global_position.lerp(tgt_hand,  FREE_ARM_RELAXATION_SPEED)
		s.reset_velocity()
	for s in _feet:
		if s.hold != null or s in selected_limbs or s.is_grabbing: continue
		var hip = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		_relax_free_limb_to_hang(s, hip)


## Legs-only relaxed hang while the rope holds the climber. Hands are driven
## by _apply_airborne_reach.
func _relax_legs_to_hang() -> void:
	for s in _feet:
		if s.hold != null or s in selected_limbs or s.is_grabbing: continue
		var hip: Vector2 = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		_relax_free_limb_to_hang(s, hip)


## While the climber is airborne (falling, rope snapping taut, or held on the
## rope) each free hand CONSTANTLY reaches for its own nearest reachable hold
## and tries to grab it. Runs every frame — the climber visibly keeps trying to
## catch themselves the whole way down, rather than giving up after one poke.
##
##   1. Only GRABS holds the limb can reach WITHOUT over-stretching — the query
##      radius is a comfortable fraction of full arm length, so the arm never
##      locks out straight or teleports.
##   2. If nothing is actually reachable, the hand still strains toward the
##      NEAREST hold out there (a larger seek radius), reaching as far as it
##      comfortably can — it looks like a genuine attempt to grab, it just
##      never latches on while out of range.
##   3. The elbow joint uses inverse kinematics so the arm visibly bends as it
##      reaches, instead of snapping straight to the target.
##   4. Feet are handled by the caller (sprawl / hang), never by this function.
func _apply_airborne_reach(delta: float) -> void:
	_reach_time += delta
	for s in _hands:
		if s.hold != null or s in selected_limbs or s.is_grabbing:
			continue
		var shoulder: Vector2 = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
		# Each hand gets its own "personality" so the two arms never sit in the
		# same place or move in lockstep: a different search origin, a different
		# reach rate, and an out-of-phase search wobble.
		var hand_sign: float = -1.0 if s.is_left else 1.0
		var phase: float     = 0.0 if s.is_left else PI * 0.7
		var speed_mul: float = 1.0 if s.is_left else 0.8
		var search_origin: Vector2 = shoulder + Vector2(hand_sign * 10.0, 0.0)
		var wobble: Vector2 = Vector2(sin(_reach_time * 3.1 + phase), cos(_reach_time * 2.4 + phase)) * 4.0
		var full_r: float = s.reach(ARM_UPPER_LENGTH, ARM_LOWER_LENGTH, LEG_UPPER_LENGTH, LEG_LOWER_LENGTH)
		# Comfortable reach = 98% of full arm length — near full extension, so
		# the climber can actually snag holds a good arm's length away, and the
		# radius is also wide enough to find holds out to the SIDE, not just
		# overhead.
		var comfort_r := full_r * 0.98
		var target_pos := _nearest_reachable_hold_for(s, search_origin, comfort_r + 10.0)
		# "In reach" is measured from the real shoulder (that's what the arm can
		# physically span), not the slightly biased search origin.
		var in_reach := target_pos != Vector2.INF and shoulder.distance_to(target_pos) <= comfort_r
		if target_pos == Vector2.INF:
			# Nothing nearby at all — still strain toward the NEAREST hold out
			# there so the arm visibly reaches as if trying to grab, even though
			# it's too far to catch. Only fall back to a limp hang when there is
			# genuinely no hold anywhere nearby.
			target_pos = _nearest_reachable_hold_for(s, search_origin, full_r * ROPE_SEEK_REACH_MULT)
			if target_pos == Vector2.INF:
				_relax_free_limb_to_hang(s, shoulder)
				continue
		# Drive the ghost toward the target using the same shape of formula as
		# the user's mouse-aimed arms (60-Hz-driven lerp + proximity slowdown),
		# but at a fraction of the speed so the recovery reads as deliberate.
		if not s.ghost_init:
			s.ghost      = s.node.global_position
			s.ghost_init = true
		var to_target   = target_pos - shoulder
		var dist_to_org = to_target.length()
		var clamped     = shoulder + to_target.normalized() * comfort_r if dist_to_org > comfort_r else target_pos
		var aim         = clamped + wobble
		if s.ghost.distance_to(aim) < 1.5:
			s.ghost = aim
		else:
			# Slow & smooth: base speed is ~1/5 of user mouse control so the
			# catch looks like a swimmer reaching for the wall, not a snap.
			var prox_slow  = lerp(1.0, 0.55, smoothstep(0.5, 1.0, clamp(dist_to_org / comfort_r, 0.0, 1.0)))
			var move_speed = clamp(12.0 * prox_slow * speed_mul * delta, 0.0, 1.0)
			s.ghost        = s.ghost.lerp(aim, move_speed)
		s.node.global_position = s.ghost
		# --- Inverse-kinematics elbow so the arm visibly bends ---
		# Same math as _constrain_arm: place the elbow offset sideways from the
		# shoulder→hand line using the law of cosines, so the arm curls
		# naturally toward the target.
		var jdir      = (s.ghost - shoulder)
		var d         = jdir.length()
		if d > 0.01:
			var dir   = jdir / d
			var cos_a = clamp((ARM_UPPER_LENGTH * ARM_UPPER_LENGTH + d * d - ARM_LOWER_LENGTH * ARM_LOWER_LENGTH) / (2.0 * ARM_UPPER_LENGTH * d), -1.0, 1.0)
			var ang   = acos(cos_a)
			var bend  = -1.0 if s.is_left else 1.0
			var elbow = shoulder + dir.rotated(ang * bend) * ARM_UPPER_LENGTH
			s.joint.global_position = s.joint.global_position.lerp(elbow, 0.18)
		s.reset_velocity()
		# Only actually grab when the hold was truly IN REACH, and once the
		# HAND has arrived at it — not merely because the target is close to
		# the shoulder. attempt_grab searches for holds around the hand's real
		# position, so firing early would snap the hand onto whatever happens
		# to be near a lagging arm. Out-of-reach holds are only strained toward.
		if in_reach and s.node.global_position.distance_to(target_pos) <= GRAB_RADIUS:
			attempt_grab(s, true)

## Limb hang pose per individual limb (used when no hold is reachable).
func _relax_free_limb_to_hang(s: LimbState, origin: Vector2) -> void:
	var sx := -1.0 if s.is_left else 1.0
	if s.is_hand():
		var tgt_elbow = origin + Vector2(sx * 7.0, -ARM_UPPER_LENGTH * 0.68)
		var tgt_hand  = tgt_elbow + Vector2(sx * 4.0, -ARM_LOWER_LENGTH * 0.85)
		s.joint.global_position = s.joint.global_position.lerp(tgt_elbow, FREE_ARM_RELAXATION_SPEED)
		s.node.global_position  = s.node.global_position.lerp(tgt_hand,  FREE_ARM_RELAXATION_SPEED)
	else:
		var tgt_knee = origin + Vector2(sx * 9.0, LEG_UPPER_LENGTH * 0.92)
		var tgt_foot = tgt_knee + Vector2(sx * 5.0, LEG_LOWER_LENGTH * 0.95)
		s.joint.global_position = s.joint.global_position.lerp(tgt_knee, FREE_LEG_RELAXATION_SPEED)
		s.node.global_position  = s.node.global_position.lerp(tgt_foot, FREE_LEG_RELAXATION_SPEED)
	s.reset_velocity()

## Find the world position of the closest hold the given limb could actually
## reach at full arm/leg extension. Returns Vector2.INF if nothing in range.
## Filters: must be grabbable by this limb type, and the hold point must lie
## within the limb's max reach from its shoulder/hip so we never fake-grab
## something that would overstretch.
func _nearest_reachable_hold_for(s: LimbState, origin: Vector2, max_r: float) -> Vector2:
	var is_foot := s.is_foot()
	var space_state := get_world_2d().direct_space_state
	if space_state == null:
		return Vector2.INF
	var query := PhysicsShapeQueryParameters2D.new()
	var circle := CircleShape2D.new()
	circle.radius = max_r
	query.shape = circle
	query.transform = Transform2D(0, origin)
	query.collision_mask = 2
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var best_pos := Vector2.INF
	var best_d   := INF
	var results := space_state.intersect_shape(query, 32)
	for result in results:
		var hold: Area2D = result.collider
		if not hold.can_grab(s.node, is_foot):
			continue
		# Don't fight for a hold that's already pinned by another limb.
		var occupied := false
		for o in _limbs:
			if o != s and o.hold == hold and not o.is_grabbing:
				occupied = true
				break
		if occupied:
			continue
		var hp := hold.get_node_or_null("HoldPoint")
		var pos: Vector2
		if hp != null:
			pos = hp.global_position
		else:
			var sn := hold.get_node_or_null("CollisionShape2D")
			pos = hold.to_global(sn.position) if sn else hold.global_position
		var d := origin.distance_to(pos)
		if d > max_r:
			continue
		if d < best_d:
			best_d = d
			best_pos = pos
	return best_pos

func _update_grab_animations() -> void:
	for s in _limbs:
		if s.is_grabbing:
			s.visual_offset        = s.node.global_position - s.grab_target
			s.node.global_position = s.grab_target
			s.is_grabbing          = false
		s.visual_offset = s.visual_offset.lerp(Vector2.ZERO, VISUAL_ANIMATION_SPEED)
		if s.visual_offset.length() < 0.5: s.visual_offset = Vector2.ZERO

# =============================================================================
#  JOINT CONSTRAINTS
# =============================================================================

func _apply_joint_constraints() -> void:
	_constrain_arm(lh, global_position + Vector2(-SHOULDER_OFFSET, 0))
	_constrain_arm(rh, global_position + Vector2( SHOULDER_OFFSET, 0))
	_constrain_leg(lf, global_position + Vector2(-HIP_OFFSET, HIP_DOWN))
	_constrain_leg(rf, global_position + Vector2( HIP_OFFSET, HIP_DOWN))


func _constrain_arm(s: HandState, shoulder: Vector2) -> void:
	var pinned = s.hold != null or s in selected_limbs or s.is_grabbing
	var to_h   = s.node.global_position - shoulder
	var dist   = to_h.length()
	if dist < 0.01: return
	var total = ARM_UPPER_LENGTH + ARM_LOWER_LENGTH
	var max_r = total * MAX_JOINT_STRETCH
	if dist > max_r:
		s.node.global_position = shoulder + to_h.normalized() * max_r
		to_h = s.node.global_position - shoulder; dist = max_r
	if pinned or dist >= total * 0.98:
		if dist >= total * 0.98:
			s.joint.global_position = shoulder + to_h * (ARM_UPPER_LENGTH / total)
		else:
			var dir = to_h.normalized()
			var c   = clamp(dist, abs(ARM_UPPER_LENGTH - ARM_LOWER_LENGTH) + 0.1, total - 0.1)
			var ca  = clamp((ARM_UPPER_LENGTH * ARM_UPPER_LENGTH + c * c - ARM_LOWER_LENGTH * ARM_LOWER_LENGTH) / (2.0 * ARM_UPPER_LENGTH * c), -1.0, 1.0)
			var ang = acos(ca); var bend = -1.0 if s.is_left else 1.0
			s.joint.global_position = shoulder + dir * (ARM_UPPER_LENGTH * cos(ang)) + Vector2(-dir.y, dir.x) * (ARM_UPPER_LENGTH * sin(ang)) * bend
	else:
		_relax_segment(s.joint, s.node, shoulder, ARM_UPPER_LENGTH, ARM_LOWER_LENGTH)


func _constrain_leg(s: FootState, hip: Vector2) -> void:
	var pinned = s.hold != null or s in selected_limbs or s.is_grabbing
	var to_f   = s.node.global_position - hip
	var dist   = to_f.length()
	if dist < 0.01: return
	var total = LEG_UPPER_LENGTH + LEG_LOWER_LENGTH
	var max_r = total * MAX_LEG_TOTAL_STRETCH
	if dist > max_r:
		s.node.global_position = hip + to_f.normalized() * max_r
		to_f = s.node.global_position - hip; dist = max_r
	if pinned or dist >= total * 0.98:
		if dist >= total * 0.98:
			s.joint.global_position = hip + to_f * (LEG_UPPER_LENGTH / total)
		else:
			var dir = to_f.normalized()
			var c   = clamp(dist, abs(LEG_UPPER_LENGTH - LEG_LOWER_LENGTH) + 0.1, total - 0.1)
			var ca  = clamp((LEG_UPPER_LENGTH * LEG_UPPER_LENGTH + c * c - LEG_LOWER_LENGTH * LEG_LOWER_LENGTH) / (2.0 * LEG_UPPER_LENGTH * c), -1.0, 1.0)
			var ang = acos(ca)
			s.joint.global_position = hip + dir * (LEG_UPPER_LENGTH * cos(ang)) + Vector2(-dir.y, dir.x) * (LEG_UPPER_LENGTH * sin(ang))
	else:
		_relax_segment(s.joint, s.node, hip, LEG_UPPER_LENGTH, LEG_LOWER_LENGTH)


func _relax_segment(jn: Node2D, en: Node2D, origin: Vector2, upper: float, lower: float) -> void:
	var tj = jn.global_position - origin; var jd = tj.length()
	if jd > 0.01:
		var mu = upper * MAX_JOINT_STRETCH
		jn.global_position = (origin + tj.normalized() * mu) if jd > mu else (jn.global_position - tj.normalized() * (jd - upper) * JOINT_STIFFNESS)
	var te = en.global_position - jn.global_position; var ed = te.length()
	if ed > 0.01:
		var ml = lower * MAX_LIMB_STRETCH
		en.global_position = (jn.global_position + te.normalized() * ml) if ed > ml else (en.global_position - te.normalized() * (ed - lower) * LIMB_STIFFNESS)

# =============================================================================
#  OVERSTRETCH / OVERLOAD
# =============================================================================

func _check_leg_overstretch() -> void:
	var max_safe = (LEG_UPPER_LENGTH + LEG_LOWER_LENGTH) * LEG_FORCE_RELEASE_THRESHOLD
	for s in _feet:
		if s.hold and not s.is_grabbing:
			if s.hold.has_method("is_top_out") and s.hold.is_top_out():
				continue
			var hip = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
			if hip.distance_to(s.hold.get_limb_anchor(s.node)) > max_safe:
				release_limb(s)

func _check_limb_overload() -> void:
	# When the rope is active (roped discipline) the rope catches every fall, so
	# the shoulder being below or beyond arm-length of the anchor is fine — the
	# rope carries the climber's weight while hands reattach. Skipping the
	# overload check here lets the auto-recover at rope-catch actually stick:
	# otherwise the hand slides off the very next frame because caught_y is
	# often a couple hundred pixels below the holds.
	var rope_supported := rope_system != null and is_instance_valid(rope_system)
	for s in _hands:
		if s.hold:
			if s.hold.has_method("is_top_out") and s.hold.is_top_out():
				continue
			if rope_supported:
				continue
			var shoulder = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
			if shoulder.distance_to(s.hold.get_limb_anchor(s.node)) > (ARM_UPPER_LENGTH + ARM_LOWER_LENGTH) * HAND_LOAD_TOLERANCE:
				release_limb(s)
	for s in _feet:
		if s.hold:
			if s.hold.has_method("is_top_out") and s.hold.is_top_out():
				continue
			if rope_supported:
				continue
			var hip = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
			if hip.distance_to(s.hold.get_limb_anchor(s.node)) > (LEG_UPPER_LENGTH + LEG_LOWER_LENGTH) * FOOT_RELEASE_THRESHOLD:
				release_limb(s)

# =============================================================================
#  LOAD DISTRIBUTION
# =============================================================================

func _update_load_distribution(delta: float) -> void:
	var anchors: Array[Vector2] = []
	var ids:     Array[int]     = []
	var raw:     Array[float]   = [0.0, 0.0, 0.0, 0.0]
	for i in range(4):
		var s: LimbState = _limbs[i]
		if s.hold and not s.is_grabbing: anchors.append(s.hold.get_limb_anchor(s.node)); ids.append(i)
	match anchors.size():
		0: pass
		1: raw[ids[0]] = 1.0
		2:
			var span = anchors[0].distance_to(anchors[1])
			if span < 1.0: raw[ids[0]] = 0.5; raw[ids[1]] = 0.5
			else:
				var t = clamp((com_position - anchors[0]).dot((anchors[1] - anchors[0]).normalized()) / span, 0.0, 1.0)
				raw[ids[0]] = 1.0 - t; raw[ids[1]] = t
		_:
			var tw = 0.0; var wts: Array[float] = []
			for a in anchors:
				var w = 1.0 / maxf(com_position.distance_to(a), 1.0); wts.append(w); tw += w
			for i in range(anchors.size()): raw[ids[i]] = wts[i] / tw
	for i in range(4): _load[i] = lerp(_load[i], raw[i], LOAD_LERP_SPEED * delta)

# =============================================================================
#  GRAB & RELEASE
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func attempt_grab(s: LimbState, from_rope_reach: bool = false) -> void:
	pass
func release_limb(s: LimbState) -> void:
	pass
func _count_held_array(arr: Array) -> int:
	return 0
