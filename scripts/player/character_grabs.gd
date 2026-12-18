extends "res://scripts/player/character_motion.gd"

func attempt_grab(s: LimbState, from_rope_reach: bool = false) -> void:
	var is_foot = s.is_foot()
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	var circle = CircleShape2D.new()
	var grab_radius := GRAB_RADIUS * (1.0 - WIND_GRAB_RADIUS_PENALTY * _wind_influence)
	circle.radius = grab_radius
	query.shape = circle; query.transform = Transform2D(0, s.node.global_position)
	query.collision_mask = 2; query.collide_with_areas = true; query.collide_with_bodies = false
	var results = space_state.intersect_shape(query, 16)
	if results.is_empty(): return

	var best: Area2D = null; var bd: float = INF; var bp: Vector2 = Vector2.ZERO
	for result in results:
		var hold: Area2D = result.collider
		if not hold.can_grab(s.node, is_foot): continue
		var hp = hold.get_node_or_null("HoldPoint")
		var hp_pos: Vector2 = hp.global_position if hp else hold.global_position
		# replace: if hp == null: continue
		var m: float
		if hold.get("snap_to_point"):
			m = s.node.global_position.distance_to(hp_pos)
		else:
			var sn = hold.get_node_or_null("CollisionShape2D")
			m = s.node.global_position.distance_to(hold.to_global(sn.position) if sn else hold.global_position)
		if m < bd: bd = m; best = hold; bp = hp_pos
	if best == null: return

	var occupants = _limbs.filter(func(o): return o != s and o.hold == best)
	var registry = get_node_or_null("/root/HoldRegistry")
	var max_limbs = 2  # safe default
	if registry:
		var type_key = best.get("hold_type")
		if type_key != null:
			var type_name = ClimbingHold.HoldType.keys()[type_key]
			max_limbs = registry.get_config_value(type_name, "max_limbs", 2)
	if occupants.size() >= max_limbs:
		return

	var grab_pos = _calculate_grab_position(s, best, bp) if best.get("snap_to_point") else s.node.global_position
	if not best.try_claim(s.node, is_foot, grab_pos): return

	var resolved  = best.get_limb_anchor(s.node)
	s.hold        = best; s.grab_target = resolved; s.pin = resolved
	s.is_grabbing = true; s.reset_velocity()

	s.ghost      = resolved
	s.ghost_init = true

	if s.is_hand():
		# Top-out reset: clear all pressure/fatigue so the hand is fresh on the finish.
		if (best.has_method("is_top_out") and best.is_top_out()):
			var hs := s as HandState
			hs.pressure = 0.0
			hs.fail_stage = FailureStage.NONE
			hs.struggle_timer = 0.0
			hs.catch_boost = 1.0
			hs.catch_timer = 0.0
		elif from_rope_reach:
			# A recovery grab while the rope holds the climber: grip HARD and
			# fresh. The fall-catch penalty would otherwise spike pressure to
			# failure and rip the hand straight back off.
			var hs := s as HandState
			hs.pressure      = 0.0
			hs.fail_stage    = FailureStage.NONE
			hs.struggle_timer = 0.0
			hs.catch_boost   = ROPE_CATCH_GRIP_BOOST
			hs.catch_timer   = ROPE_CATCH_GRIP_TIME
		else:
			_apply_catch_penalty(s as HandState)
	if not climb_started:
		climb_started = true
		var gs = get_tree().get_current_scene()
		if gs and gs.has_method("on_climb_start"): gs.on_climb_start()

func _calculate_grab_position(s: LimbState, hold: Area2D, hold_point: Vector2) -> Vector2:
	var others = _limbs.filter(func(o): return o != s and o.hold == hold and not o.is_grabbing)
	if others.is_empty(): return hold_point
	var side = -SHARED_HOLD_HAND_OFFSET if s.is_left else SHARED_HOLD_HAND_OFFSET
	if s.is_foot():
		for o in others:
			if o.is_foot(): return hold_point + Vector2(side, 0)
		return hold_point + Vector2((-SHARED_HOLD_HAND_FOOT_OFFSET if s.is_left else SHARED_HOLD_HAND_FOOT_OFFSET), SHARED_HOLD_HAND_FOOT_OFFSET)
	else:
		for o in others:
			if o.is_hand(): return hold_point + Vector2(side, 0)
		return hold_point + Vector2((-SHARED_HOLD_HAND_FOOT_OFFSET if s.is_left else SHARED_HOLD_HAND_FOOT_OFFSET), -SHARED_HOLD_HAND_FOOT_OFFSET)


func release_limb(s: LimbState) -> void:
	if s.hold: s.hold.release(s.node); s.hold = null
	s.pin = Vector2.ZERO
	if s.is_foot(): (s as FootState).manual = false

# =============================================================================
#  DYNO IMPULSE
# =============================================================================

func _fire_dyno_impulse() -> void:
	if not use_mouse_aim: return
	var aim_dir  = (mouse_aim_position - com_position).normalized()
	var hand_vel = Vector2.ZERO
	for s in selected_limbs:
		if s.is_hand() and s.hold == null: hand_vel += s.node.global_position - s.previous_pos
	var dt    = get_process_delta_time()
	var speed = hand_vel.length() / dt if dt > 0 else 0.0
	if speed < 30.0: return
	var dot = clamp(hand_vel.normalized().dot(aim_dir) if hand_vel.length() > 1.0 else 0.5, 0.0, 1.0)
	com_velocity += aim_dir * clamp(speed * 0.18, 60.0, 420.0) * dot

# =============================================================================
#  SPAWN / RESET
# =============================================================================

func _find_nearest_hold_radius(from: Vector2, radius: float) -> Area2D:
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	var circle = CircleShape2D.new()
	circle.radius = radius
	query.shape = circle
	query.transform = Transform2D(0, from)
	query.collision_mask = 2
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var nearest: Area2D = null
	var nd = INF
	for result in space_state.intersect_shape(query, 32):
		var hold: Area2D = result.collider
		if not hold.can_grab(lh.node, false): continue  # hand-grabbable only
		var hp = hold.get_node_or_null("HoldPoint")
		var sn = hold.get_node_or_null("CollisionShape2D")
		var pos: Vector2 = hp.global_position if hp else (hold.to_global(sn.position) if sn else hold.global_position)
		var d = from.distance_to(pos)
		if d < nd:
			nd = d
			nearest = hold
	return nearest

func initial_grab() -> void:
	# Bail out if the level's holds aren't in the scene yet. This runs deferred
	# from _ready(), which races with the async level loading (holds are spawned
	# over many frames). Grabbing nothing here would leave the player floating
	# with no hand/foot holds — main_scene calls reset_climb() once the level is
	# fully loaded, which performs the real initial grab and foot snap.
	if get_tree().get_nodes_in_group("holds").is_empty():
		return
	_zero_all()
	global_position = spawn_position
	com_position    = spawn_position + Vector2(0, COM_OFFSET_Y)
	await get_tree().process_frame
	await get_tree().process_frame
	for s in _limbs:
		if s.hold: release_limb(s)
		s.is_grabbing = false
	_zero_all()

	var start_holds = _find_start_holds()
	if start_holds.size() == 1:
		var hold = start_holds[0]
		var hp = hold.get_node_or_null("HoldPoint") as Marker2D
		var pos = hp.global_position if hp else hold.global_position
		# Try to place both hands with slight offsets so _max_limbs=1 isn't hit twice
		var offsets = [Vector2(-SHARED_HOLD_HAND_OFFSET, 0), Vector2(SHARED_HOLD_HAND_OFFSET, 0)]
		var hand_idx = 0
		for s in _hands:
			if hold.can_grab(s.node, false):
				var grab_pos = pos + offsets[hand_idx] if hand_idx < offsets.size() else pos
				if hold.try_claim(s.node, false, grab_pos):
					s.hold = hold
					s.node.global_position = hold.get_limb_anchor(s.node)
					s.anchor = s.node.global_position
					s.pin    = s.node.global_position
			hand_idx += 1
		# Position body below whichever hand(s) grabbed
		global_position = Vector2(pos.x, pos.y + 80)
	elif start_holds.size() >= 2:
		var ha = start_holds[0].get_node_or_null("HoldPoint") as Marker2D
		var hb = start_holds[1].get_node_or_null("HoldPoint") as Marker2D
		if not ha or not hb: return
		var ls = start_holds[0] if ha.global_position.x <= hb.global_position.x else start_holds[1]
		var rs = start_holds[1] if ha.global_position.x <= hb.global_position.x else start_holds[0]
		var lp = (ls.get_node("HoldPoint") as Marker2D).global_position
		var rp = (rs.get_node("HoldPoint") as Marker2D).global_position
		if ls.can_grab(lh.node, false) and ls.try_claim(lh.node, false, lp):
			lh.hold = ls; lh.node.global_position = lp; lh.anchor = lp; lh.pin = lp
		if rs.can_grab(rh.node, false) and rs.try_claim(rh.node, false, rp):
			rh.hold = rs; rh.node.global_position = rp; rh.anchor = rp; rh.pin = rp
		global_position = Vector2((lp.x + rp.x) / 2.0, lp.y + 80)
	else:
		# No tagged start holds — search near spawn position for any grabbable hand hold
		for s in _hands:
			var other = rh if s == lh else lh
			# Search from spawn position, not default hand position
			var nearest = _find_nearest_hold(com_position)
			if nearest == null:
				# Widen search
				nearest = _find_nearest_hold_radius(com_position, 400.0)
			# NOTE: nearest != other.hold check removed — both hands must be able to grab the
			# same hold. can_grab() handles _max_limbs checks internally.
			if nearest and nearest.can_grab(s.node, false):
				var hp = nearest.get_node_or_null("HoldPoint")
				var sn = nearest.get_node_or_null("CollisionShape2D")
				var grab_pos: Vector2
				if hp:
					grab_pos = hp.global_position
				elif sn:
					grab_pos = nearest.to_global(sn.position)
				else:
					grab_pos = nearest.global_position
				# Offset hands slightly so both can claim if _max_limbs=1
				var side_offset = Vector2(-SHARED_HOLD_HAND_OFFSET if s.is_left else SHARED_HOLD_HAND_OFFSET, 0)
				var final_pos = grab_pos + side_offset
				if nearest.try_claim(s.node, false, final_pos):
					s.hold = nearest
					s.node.global_position = nearest.get_limb_anchor(s.node)
					s.anchor = s.node.global_position
					s.pin = s.node.global_position

	com_position = global_position + Vector2(0, COM_OFFSET_Y)
	_snap_feet_on_spawn()
	for _i in range(15): _apply_joint_constraints()
	_pin_held_limbs(); _zero_all(); _reset_ghost_targets()
	for hold in get_tree().get_nodes_in_group("holds"):
		if hold.has_method("notify_climb_start"): hold.notify_climb_start()
	_grab_initialized = true


func _snap_feet_on_spawn() -> void:
	var saved = {}
	for s in _feet: saved[s] = s.node.global_position
	for s in _feet: s.node.global_position = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
	for s in _feet:
		var other = rf if s == lf else lf
		var best  = _find_best_foot_hold(s, s.node.global_position)
		s.node.global_position = saved[s]
		if best == null or best == lh.hold or best == rh.hold: continue
		# Prefer a distinct foothold per foot, but if the only reachable foothold
		# is already claimed by the other foot, still snap to it so BOTH feet land
		# on footholds at spawn (FOOT holds allow up to 2 limbs). This covers
		# levels whose start only has a single foothold nearby.
		if best == other.hold:
			var alt := _find_best_foot_hold(s, s.node.global_position, [best])
			if alt != null:
				continue
		if not best.can_grab(s.node, true): continue
		var hp       = best.get_node_or_null("HoldPoint")
		var snap_pos = hp.global_position if hp else best.global_position
		if best.try_claim(s.node, true, snap_pos):
			s.hold = best; s.node.global_position = best.get_limb_anchor(s.node)
			s.anchor = s.node.global_position; s.pin = s.node.global_position; s.reset_velocity()


func reset_climb() -> void:
	_grab_initialized = false
	global_position   = spawn_position
	com_position      = spawn_position + Vector2(0, COM_OFFSET_Y)
	com_velocity      = Vector2.ZERO; body_velocity = Vector2.ZERO
	_hip_shift_offset = Vector2.ZERO; last_held_limbs = 0
	fall_timer = 0.0; _ragdoll_active = false; _ragdoll_elapsed = 0.0
	climb_started = false; climb_completed = false
	rest_mode_active = false; _leg_bonus_smooth = 1.0
	_wind_influence  = 0.0
	_load = [0.0, 0.0, 0.0, 0.0]; selected_limbs.clear(); use_mouse_aim = false
	_lh_draw_scale = 1.0; _rh_draw_scale = 1.0
	_lf_draw_scale = 1.0; _rf_draw_scale = 1.0
	_lh_hover_jitter = Vector2.ZERO; _rh_hover_jitter = Vector2.ZERO
	_lf_hover_jitter = Vector2.ZERO; _rf_hover_jitter = Vector2.ZERO
	_lh_press_time = 0.0; _rh_press_time = 0.0
	_lf_press_time = 0.0; _rf_press_time = 0.0
	_input_enabled = true
	for s in _limbs:
		if s.hold: s.hold.release(s.node)
		s.reset_all()
	_set_default_local_positions(); _reset_ghost_targets()
	if not is_instance_valid(rope_system):
		rope_system = null
	elif rope_system.has_method("setup_rope"):
		var loader = get_tree().current_scene.get_node_or_null("LevelLoader")
		if loader and loader.has_method("get_belayer_position"):
			rope_system.setup_rope(loader.get_belayer_position(), self)

	_weather_modifier = get_tree().get_first_node_in_group("weather_modifier")

	# ── Synchronous initial grab — no frame delays so player appears at start holds immediately ──
	_zero_all()
	global_position = spawn_position
	com_position    = spawn_position + Vector2(0, COM_OFFSET_Y)

	for s in _limbs:
		if s.hold: release_limb(s)
		s.is_grabbing = false
	_zero_all()

	var start_holds := _find_start_holds()
	if start_holds.size() == 1:
		var hold := start_holds[0]
		var hp := hold.get_node_or_null("HoldPoint") as Marker2D
		var pos := hp.global_position if hp else hold.global_position
		var offsets: Array[Vector2] = [Vector2(-SHARED_HOLD_HAND_OFFSET, 0), Vector2(SHARED_HOLD_HAND_OFFSET, 0)]
		var hand_idx := 0
		for s in _hands:
			if hold.can_grab(s.node, false):
				var grab_pos: Vector2 = pos + offsets[hand_idx] if hand_idx < offsets.size() else pos
				if hold.try_claim(s.node, false, grab_pos):
					s.hold = hold
					s.node.global_position = hold.get_limb_anchor(s.node)
					s.anchor = s.node.global_position
					s.pin    = s.node.global_position
			hand_idx += 1
		global_position = Vector2(pos.x, pos.y + 80)
	elif start_holds.size() >= 2:
		var ha := start_holds[0].get_node_or_null("HoldPoint") as Marker2D
		var hb := start_holds[1].get_node_or_null("HoldPoint") as Marker2D
		if ha and hb:
			var ls := start_holds[0] if ha.global_position.x <= hb.global_position.x else start_holds[1]
			var rs := start_holds[1] if ha.global_position.x <= hb.global_position.x else start_holds[0]
			var lp := (ls.get_node("HoldPoint") as Marker2D).global_position
			var rp := (rs.get_node("HoldPoint") as Marker2D).global_position
			if ls.can_grab(lh.node, false) and ls.try_claim(lh.node, false, lp):
				lh.hold = ls; lh.node.global_position = lp; lh.anchor = lp; lh.pin = lp
			if rs.can_grab(rh.node, false) and rs.try_claim(rh.node, false, rp):
				rh.hold = rs; rh.node.global_position = rp; rh.anchor = rp; rh.pin = rp
			global_position = Vector2((lp.x + rp.x) / 2.0, lp.y + 80)
	else:
		for s in _hands:
			var other := rh if s == lh else lh
			var nearest := _find_nearest_hold(com_position)
			if nearest == null:
				nearest = _find_nearest_hold_radius(com_position, 400.0)
			# NOTE: nearest != other.hold check removed — both hands must be able to grab the
			# same hold. can_grab() handles _max_limbs checks internally.
			if nearest and nearest.can_grab(s.node, false):
				var hp := nearest.get_node_or_null("HoldPoint")
				var sn := nearest.get_node_or_null("CollisionShape2D")
				var grab_pos: Vector2
				if hp:
					grab_pos = hp.global_position
				elif sn:
					grab_pos = nearest.to_global(sn.position)
				else:
					grab_pos = nearest.global_position
				var side_offset := Vector2(-SHARED_HOLD_HAND_OFFSET if s.is_left else SHARED_HOLD_HAND_OFFSET, 0)
				var final_pos := grab_pos + side_offset
				if nearest.try_claim(s.node, false, final_pos):
					s.hold = nearest
					s.node.global_position = nearest.get_limb_anchor(s.node)
					s.anchor = s.node.global_position
					s.pin = s.node.global_position

	com_position = global_position + Vector2(0, COM_OFFSET_Y)
	_snap_feet_on_spawn()
	for _i in range(15): _apply_joint_constraints()
	_pin_held_limbs(); _zero_all(); _reset_ghost_targets()
	for hold in get_tree().get_nodes_in_group("holds"):
		if hold.has_method("notify_climb_start"): hold.notify_climb_start()
	_grab_initialized = true


func _zero_all() -> void:
	com_velocity = Vector2.ZERO; body_velocity = Vector2.ZERO
	for s in _limbs: s.reset_velocity()


func _reset_ghost_targets() -> void:
	for s in _limbs: s.ghost = s.node.global_position; s.ghost_init = true

func _reset_limb_ghost(limb_node: Node2D) -> void:
	for s in _limbs:
		if s.node == limb_node:
			s.ghost      = limb_node.global_position
			s.ghost_init = true
			return

# =============================================================================
#  HOLD QUERIES
# =============================================================================

func _find_start_holds() -> Array[Area2D]:
	var out: Array[Area2D] = []
	for hold in get_tree().get_nodes_in_group("holds"):
		if hold is Area2D and hold.has_method("is_start_hold") and hold.is_start_hold():
			out.append(hold)
	# Fallback: if no START holds found, look for JUG holds (handles cases where
	# the hold type wasn't properly detected by the level loader)
	if out.is_empty():
		for hold in get_tree().get_nodes_in_group("holds"):
			if hold is Area2D and hold.has_method("is_jug") and hold.is_jug():
				out.append(hold)
	return out


func _find_nearest_hold(from: Vector2) -> Area2D:
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new()
	var circle = CircleShape2D.new()
	circle.radius = 200.0
	query.shape = circle
	query.transform = Transform2D(0, from)
	query.collision_mask = 2
	query.collide_with_areas = true
	query.collide_with_bodies = false
	var nearest: Area2D = null
	var nd = INF
	for result in space_state.intersect_shape(query, 32):
		var hold: Area2D = result.collider
		# Use HoldPoint if available, otherwise fall back to CollisionShape2D center or hold origin
		var hp = hold.get_node_or_null("HoldPoint")
		var pos: Vector2
		if hp != null:
			pos = hp.global_position
		else:
			var sn = hold.get_node_or_null("CollisionShape2D")
			pos = hold.to_global(sn.position) if sn else hold.global_position
		var d = from.distance_to(pos)
		if d < nd:
			nd = d
			nearest = hold
	return nearest

func _find_best_foot_hold(s: FootState, search_center: Vector2, exclude: Array = []) -> Area2D:
	var hip   = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
	var max_r = (LEG_UPPER_LENGTH + LEG_LOWER_LENGTH) * 0.95
	var space_state = get_world_2d().direct_space_state
	var query = PhysicsShapeQueryParameters2D.new(); var circle = CircleShape2D.new()
	circle.radius = 110.0; query.shape = circle; query.transform = Transform2D(0, search_center)
	query.collision_mask = 2; query.collide_with_areas = true; query.collide_with_bodies = false
	var results = space_state.intersect_shape(query, 32)
	if results.is_empty(): return null
	var best: Area2D = null; var bs = -INF
	for result in results:
		var hold: Area2D = result.collider
		if hold in exclude: continue
		var hp = hold.get_node_or_null("HoldPoint")
		if hp == null: continue
		var hpos: Vector2 = hp.global_position
		if hip.distance_to(hpos) > max_r: continue
		var rel_y = hpos.y - global_position.y
		if rel_y < -20.0: continue
		var ds    = 1.0 - search_center.distance_to(hpos) / 110.0
		var bels  = 3.0 if rel_y >= 0.0 and rel_y <= 80.0 else (3.0 - (rel_y - 80.0) / 60.0 if rel_y > 80.0 else 0.5)
		var sds   = 1.0 if (s.is_left and (hpos.x - global_position.x) <= 0) or (not s.is_left and (hpos.x - global_position.x) >= 0) else 0.4
		var rr    = hip.distance_to(hpos) / (LEG_UPPER_LENGTH + LEG_LOWER_LENGTH)
		var cs    = 2.0 if rr >= 0.3 and rr <= 0.75 else (rr / 0.3 if rr < 0.3 else 2.0 - (rr - 0.75) / 0.2)
		var ts    = 1.5 if hold.is_foothold() else 0.5
		var sc    = ds + bels + sds * 0.6 + cs + ts
		if sc > bs: bs = sc; best = hold
	return best

# =============================================================================
#  METRICS
# =============================================================================

func _count_held_limbs() -> int:
	var n = 0
	for s in _limbs:
		if s.hold != null and not s.is_grabbing and s not in selected_limbs: n += 1
	return n


func _count_held_array(arr: Array) -> int:
	var n = 0
	for s in arr: if s.hold != null: n += 1
	return n


func _get_loading_multiplier(held: int) -> float:
	match held:
		1: return ONE_ARM_PRESSURE_MULTIPLIER
		2: return TWO_ARM_PRESSURE_MULTIPLIER
		3: return THREE_LIMB_PRESSURE_MULTIPLIER
		4: return FOUR_LIMB_PRESSURE_MULTIPLIER
	return 1.0


func _calculate_arm_extension(s: HandState) -> float:
	var shoulder = s.origin(global_position, SHOULDER_OFFSET, HIP_OFFSET, HIP_DOWN)
	return clamp(shoulder.distance_to(s.node.global_position) / (ARM_UPPER_LENGTH + ARM_LOWER_LENGTH), 0.0, 1.0)


func _calculate_body_offset(s: LimbState) -> float:
	var anc = s.anchor if s.anchor != Vector2.ZERO else s.node.global_position
	if anc == Vector2.ZERO: return 0.0
	return clamp(com_position.distance_to(anc + Vector2(0, 60)) / 100.0, 0.0, 1.0)


func _calculate_body_balance() -> float:
	var balance = 0.0
	if   lf.hold and rf.hold: balance += 0.5
	elif lf.hold or  rf.hold: balance += 0.25
	if lh.hold and rh.hold: balance += 0.3
	return clamp(balance + clamp(1.0 - com_velocity.length() / 100.0, 0.0, 0.2), 0.0, 1.0)


func _calculate_foot_support_ratio() -> float:
	return (0.5 if lf.hold else 0.0) + (0.5 if rf.hold else 0.0)


func get_highest_hand_y() -> float:
	var ys: Array[float] = []
	for s in _hands:
		if s.hold: ys.append(s.hold.get_limb_anchor(s.node).y)
	return ys.min() if not ys.is_empty() else global_position.y

# =============================================================================
#  FALL DETECTION & COMPLETION
# =============================================================================

func check_fall_detection(delta: float) -> void:
	if _count_held_limbs() == 0 and com_velocity.y > FALL_VELOCITY_THRESHOLD:
		fall_timer += delta
		if fall_timer >= FALL_DETECTION_TIME:
			# ── Track fall ──────────────────────────────────────────────────
			var game_state := get_node_or_null("/root/GameState")
			if game_state and game_state.has_method("record_fall"):
				game_state.record_fall()

			var main = get_tree().current_scene
			if main and main.has_method("on_player_fell"):
				main.on_player_fell()
			else:
				reset_climb()
	else:
		fall_timer = 0.0


func check_climb_completion() -> void:
	if climb_completed: return
	if lh.hold and rh.hold \
			and lh.hold.has_method("is_top_out") and lh.hold.is_top_out() \
			and rh.hold.has_method("is_top_out") and rh.hold.is_top_out():
		climb_completed = true
		var gs = get_tree().get_current_scene()
		if gs and gs.has_method("on_level_complete"): gs.on_level_complete()

# =============================================================================
#  RAGDOLL
# =============================================================================

func play_crashpad_ragdoll(duration: float) -> void:
	if _ragdoll_active: return
	_ragdoll_active = true; _ragdoll_elapsed = 0.0; _ragdoll_max_time = duration
	for s in _limbs: release_limb(s)
	selected_limbs.clear(); use_mouse_aim = false
	com_velocity = Vector2.ZERO; body_velocity = Vector2.ZERO
	var t = create_tween(); t.set_parallel(true)
	t.tween_property(_lh_joint, "position", Vector2(-55,  5),  0.10)
	t.tween_property(_lh_node,  "position", Vector2(-85, 30),  0.10)
	t.tween_property(_rh_joint, "position", Vector2( 55,  5),  0.10)
	t.tween_property(_rh_node,  "position", Vector2( 85, 30),  0.10)
	t.tween_property(_lf_joint, "position", Vector2(-28, 35),  0.10)
	t.tween_property(_lf_node,  "position", Vector2(-38, 80),  0.10)
	t.tween_property(_rf_joint, "position", Vector2( 28, 35),  0.10)
	t.tween_property(_rf_node,  "position", Vector2( 38, 80),  0.10)
	t.tween_property(_lh_joint, "position", Vector2(-32, 12),  0.5).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	t.tween_property(_lh_node,  "position", Vector2(-48, 52),  0.5).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	t.tween_property(_rh_joint, "position", Vector2( 32, 12),  0.5).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	t.tween_property(_rh_node,  "position", Vector2( 48, 52),  0.5).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	t.tween_property(_lf_joint, "position", Vector2(-14, 28),  0.5).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	t.tween_property(_lf_node,  "position", Vector2(-18, 68),  0.5).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	t.tween_property(_rf_joint, "position", Vector2( 14, 28),  0.5).set_delay(0.3).set_trans(Tween.TRANS_SINE)
	t.tween_property(_rf_node,  "position", Vector2( 18, 68),  0.5).set_delay(0.3).set_trans(Tween.TRANS_SINE)

# =============================================================================
#  CAMERA (defers to main.gd during route preview)
# =============================================================================

func update_camera() -> void:
	var main = get_tree().get_first_node_in_group("main_scene")
	if main and main.get("camera_owned_by_main") == true:
		return
	if cam:
		cam.global_position = cam.global_position.lerp(global_position, CAM_LERP)

# =============================================================================
#  DRAW
# =============================================================================
