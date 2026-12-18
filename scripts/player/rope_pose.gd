extends "res://scripts/player/rope_control.gd"

func _update_pose() -> void:
	var bob_y := sin(anim_breath) * lerpf(1.2, 0.25, _alert_level)
	var shake  := sin(anim_catch_shake * TAU * 8.0) * anim_catch_shake * 5.0 * anim_shake_dir

	var root := belayer_position + Vector2(0, bob_y + shake)

	_b_neck = root + Vector2(0, -20)
	_b_hips = root + Vector2(0,  22)

	_b_head_center = _b_neck + Vector2(0, -HEAD_RADIUS)

	var shoulder_y := _b_neck.y + 10.0
	_b_near_sh = Vector2(belayer_position.x - 9,  shoulder_y)
	_b_far_sh  = Vector2(belayer_position.x + 9,  shoulder_y)

	_b_near_hip = Vector2(belayer_position.x - 8, _b_hips.y)
	_b_far_hip  = Vector2(belayer_position.x + 8, _b_hips.y)

	# ── Arms (clamp forearm length so it doesn't visually stretch) ───────────
	var guide_raise := lerpf(0.0, -24.0, _guide_elbow_raise + _rope_tension * 0.4)
	_b_guide_elbow  = _b_near_sh + Vector2(-20, 16)
	_b_guide_hand   = _b_near_sh + Vector2(-22, guide_raise + anim_guide_pull)
	if _b_guide_hand.distance_to(_b_guide_elbow) > ARM_LOWER:
		_b_guide_hand = _b_guide_elbow + (_b_guide_hand - _b_guide_elbow).normalized() * ARM_LOWER

	_b_brake_elbow  = _b_far_sh + Vector2( 20, 16)
	_b_brake_hand   = _b_far_sh + Vector2( 16, 28 + _brake_tension_pull)
	if _b_brake_hand.distance_to(_b_brake_elbow) > ARM_LOWER:
		_b_brake_hand = _b_brake_elbow + (_b_brake_hand - _b_brake_elbow).normalized() * ARM_LOWER

	var spread := lerpf(8.0, 14.0, _foot_brace_lerp)
	_b_near_knee = _b_near_hip + Vector2(-2, LEG_UPPER - 6)
	_b_near_foot = _b_near_hip + Vector2(-spread, LEG_UPPER + LEG_LOWER - 10)
	_b_far_knee  = _b_far_hip  + Vector2( 2, LEG_UPPER - 6)
	_b_far_foot  = _b_far_hip  + Vector2( spread, LEG_UPPER + LEG_LOWER - 10)

	b_guide_hand_joint = _b_guide_elbow
	b_guide_hand       = _b_guide_hand
	b_brake_hand_joint = _b_brake_elbow
	b_brake_hand       = _b_brake_hand
	b_near_foot_joint  = _b_near_knee
	b_near_foot        = _b_near_foot
	b_far_foot_joint   = _b_far_knee
	b_far_foot         = _b_far_foot


func _solve_elbow(shoulder: Vector2, hand: Vector2, upper: float, lower: float, bend_sign: float) -> Vector2:
	var to_h := hand - shoulder
	var dist  = clamp(to_h.length(), abs(upper - lower) + 0.5, upper + lower - 0.5)
	var dir   := to_h.normalized()
	var ca    = clamp((upper * upper + dist * dist - lower * lower) / (2.0 * upper * dist), -1.0, 1.0)
	var ang   := acos(ca)
	return shoulder + dir * (upper * cos(ang)) + Vector2(-dir.y, dir.x) * (upper * sin(ang)) * bend_sign


func _solve_knee(hip: Vector2, foot: Vector2, upper: float, lower: float, bend_sign: float) -> Vector2:
	var to_f := foot - hip
	var dist  = clamp(to_f.length(), abs(upper - lower) + 0.5, upper + lower - 0.5)
	var dir   := to_f.normalized()
	var ca    = clamp((upper * upper + dist * dist - lower * lower) / (2.0 * upper * dist), -1.0, 1.0)
	var ang   := acos(ca)
	return hip + dir * (upper * cos(ang)) + Vector2(-dir.y, dir.x) * (upper * sin(ang)) * bend_sign

# =============================================================================
#  ROPE PHYSICS
# =============================================================================

func _simulate_rope(delta: float) -> void:
	if rope_points.size() < 3: return
	var chest := _player_harness()

	for i in range(1, rope_points.size() - 1):
		rope_velocities[i].y += ROPE_GRAVITY * delta
		if catch_state == CatchState.FALLING:
			rope_velocities[i].y += fall_vel * delta * 0.12
		elif catch_state == CatchState.STRETCHING:
			rope_velocities[i].y += fall_vel * delta * 0.20
		rope_velocities[i] *= SEGMENT_DRAG
		rope_points[i]     += rope_velocities[i] * delta

	var ai := _anchor_index()
	var up  := b_guide_hand.distance_to(anchor_position) / maxf(float(ai), 1.0)
	var dn  := anchor_position.distance_to(chest) / maxf(float(rope_points.size() - ai - 1), 1.0)

	for _pass in range(15):
		rope_points[0]                       = b_guide_hand
		rope_points[rope_points.size() - 1]  = chest
		rope_points[ai]                      = anchor_position
		_constrain_segment(0, ai, up)
		_constrain_segment(ai, rope_points.size() - 1, dn)

	_smooth_rope()


func _constrain_segment(from: int, to: int, seg_len: float) -> void:
	for i in range(from, to):
		var dv := rope_points[i + 1] - rope_points[i]
		var d  := dv.length()
		if d < 0.1: continue
		var cv := dv.normalized() * (d - seg_len) * ROPE_STIFFNESS * 0.5
		if i > from and rope_points[i].distance_to(anchor_position) >= 5.0:
			rope_points[i] += cv
		if i + 1 < to:
			rope_points[i + 1] -= cv


func _smooth_rope() -> void:
	for i in range(1, rope_points.size() - 1):
		if rope_points[i].distance_to(anchor_position) >= 5.0:
			rope_points[i] = rope_points[i - 1] * 0.2 + rope_points[i] * 0.6 + rope_points[i + 1] * 0.2


func _anchor_index() -> int:
	var best  := 0
	var min_d := rope_points[0].distance_to(anchor_position)
	for i in range(1, rope_points.size()):
		var d := rope_points[i].distance_to(anchor_position)
		if d < min_d: min_d = d; best = i
	return best

# =============================================================================
#  ROPE VISUAL
# =============================================================================

func _update_rope_visual() -> void:
	if not is_instance_valid(rope_line) or rope_points.size() < 2: return
	var ai := _anchor_index()
	var up  := PackedVector2Array()
	var dn  := PackedVector2Array()
	for i in range(ai + 1):                  up.append(rope_points[i])
	for i in range(ai, rope_points.size()): dn.append(rope_points[i])
	rope_line.points  = up
	rope_lower.points = dn

# =============================================================================
#  DRAW
# =============================================================================

# --- Forward declarations for methods defined in the child layer ---
func _player_harness() -> Vector2:
	return Vector2.ZERO
