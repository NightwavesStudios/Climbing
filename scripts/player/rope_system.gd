extends "res://scripts/player/rope_pose.gd"
class_name RopeSystem

func _draw() -> void:
	if not is_setup: return
	_draw_anchor()
	_draw_belayer()


func _draw_anchor() -> void:
	var al := to_local(anchor_position)
	draw_circle(al, 10.0, Color("867b41ff"))
	draw_circle(al,  7.0, Color("c9ad52ff"))

# =============================================================================
#  BELAYER DRAW
# =============================================================================

func _draw_belayer() -> void:
	const OW  = OUTLINE_WIDTH
	const TW  = 28.0
	var oc_skin  := _outline_color(SKIN_COLOR)
	var oc_shirt := _outline_color(SHIRT_COLOR)
	var oc_pants := _outline_color(PANTS_COLOR)
	var oc_shoe  := _outline_color(SHOE_COLOR)

	var neck  := to_local(_b_neck)
	var hips  := to_local(_b_hips)
	var nsh   := to_local(_b_near_sh)
	var fsh   := to_local(_b_far_sh)
	var nhip  := to_local(_b_near_hip)
	var fhip  := to_local(_b_far_hip)
	var gej   := to_local(_b_guide_elbow)
	var gh    := to_local(_b_guide_hand)
	var bej   := to_local(_b_brake_elbow)
	var bh    := to_local(_b_brake_hand)
	var nk    := to_local(_b_near_knee)
	var nf    := to_local(_b_near_foot)
	var fk    := to_local(_b_far_knee)
	var ff    := to_local(_b_far_foot)
	var head  := to_local(_b_head_center)

	# ── OUTLINE ───────────────────────────────────────────────────────────────

	draw_line(nhip, nk,  oc_pants, 13.0 + OW)
	draw_circle(nk,  6.0 + OW * 0.5, oc_pants)
	draw_line(nk,   nf,  oc_pants, 12.0 + OW)
	draw_circle(nf,  9.0 + OW * 0.5, oc_shoe)
	draw_line(fhip, fk,  oc_pants, 13.0 + OW)
	draw_circle(fk,  6.0 + OW * 0.5, oc_pants)
	draw_line(fk,   ff,  oc_pants, 12.0 + OW)
	draw_circle(ff,  9.0 + OW * 0.5, oc_shoe)

	draw_line(nsh,  gej, oc_skin, 13.0 + OW)
	draw_circle(gej, 6.5 + OW * 0.5, oc_skin)
	draw_line(gej,  gh,  oc_skin, 11.0 + OW)
	draw_circle(gh,  7.0 + OW * 0.5, oc_skin)
	draw_line(fsh,  bej, oc_skin, 13.0 + OW)
	draw_circle(bej, 6.5 + OW * 0.5, oc_skin)
	draw_line(bej,  bh,  oc_skin, 11.0 + OW)
	draw_circle(bh,  7.0 + OW * 0.5, oc_skin)

	draw_line(hips, neck, oc_shirt, TW + OW)
	draw_circle(head, HEAD_RADIUS + OW * 0.5, oc_skin)

	# ── FILL ──────────────────────────────────────────────────────────────────

	draw_line(nhip, nk,  PANTS_COLOR, 13.0)
	draw_circle(nk,  6.0, PANTS_COLOR)
	draw_line(nk,   nf,  PANTS_COLOR, 12.0)
	draw_circle(nf,  9.0, SHOE_COLOR)
	draw_line(fhip, fk,  PANTS_COLOR, 13.0)
	draw_circle(fk,  6.0, PANTS_COLOR)
	draw_line(fk,   ff,  PANTS_COLOR, 12.0)
	draw_circle(ff,  9.0, SHOE_COLOR)

	draw_line(nhip, fhip, PANTS_COLOR,   18.0)
	draw_line(nhip, fhip, HARNESS_COLOR,  4.0)

	draw_line(nsh,  gej, SKIN_COLOR, 13.0)
	draw_circle(gej, 6.5, SKIN_COLOR)
	draw_line(gej,  gh,  SKIN_COLOR, 11.0)
	draw_circle(gh,  7.0, SKIN_COLOR)
	draw_line(fsh,  bej, SKIN_COLOR, 13.0)
	draw_circle(bej, 6.5, SKIN_COLOR)
	draw_line(bej,  bh,  SKIN_COLOR, 11.0)
	draw_circle(bh,  7.0, SKIN_COLOR)

	draw_line(hips, neck, SHIRT_COLOR, TW)
	draw_circle(head, HEAD_RADIUS, SKIN_COLOR)

	if _rope_tension > 0.05:
		var device_color := HARNESS_COLOR.lerp(Color("#FF8C00"), _rope_tension * 0.6)
		device_color.a   = clamp(_rope_tension * 2.0, 0.3, 0.85)
		draw_circle(bh, 4.5, device_color)

# =============================================================================
#  OUTLINE HELPER
# =============================================================================

func _outline_color(col: Color) -> Color:
	var lum := col.r * 0.299 + col.g * 0.587 + col.b * 0.114
	var r   := lerpf(lerpf(col.r, lum, OUTLINE_DARKEN * 0.3), 0.0, OUTLINE_DARKEN)
	var g   := lerpf(lerpf(col.g, lum, OUTLINE_DARKEN * 0.3), 0.0, OUTLINE_DARKEN)
	var b   := lerpf(lerpf(col.b, lum, OUTLINE_DARKEN * 0.3), 0.0, OUTLINE_DARKEN)
	return Color(r, g, b, OUTLINE_ALPHA)

# =============================================================================
#  HELPERS
# =============================================================================

func _has_hand_hold() -> bool:
	if not is_instance_valid(player): return false
	return player.lh.hold != null or player.rh.hold != null


func _player_chest() -> Vector2:
	return player.global_position + Vector2(0, -10) if is_instance_valid(player) \
		else belayer_position + Vector2(0, 100)


## Where the rope attaches to the climber: the harness at the waist, not the
## neck. Attaching at the neck makes a caught hang read as a noose; the waist
## is both realistic (top-rope catches the harness) and far less gorey.
func _player_harness() -> Vector2:
	if not is_instance_valid(player):
		return belayer_position + Vector2(0, 100)
	var hdown: float = float(player.get("HIP_DOWN")) if player.get("HIP_DOWN") != null else 20.0
	return player.global_position + Vector2(0, hdown)


func _find_anchor() -> Vector2:
	for wall in get_tree().get_nodes_in_group("environment_walls"):
		if wall.has_method("get_anchor_position_for_x"):
			return wall.get_anchor_position_for_x(
				player.global_position.x if is_instance_valid(player) else 0.0)
	var best_y   := INF
	var best_pos := belayer_position + Vector2(0, -200)
	for hold in get_tree().get_nodes_in_group("holds"):
		if hold.global_position.y < best_y:
			best_y = hold.global_position.y
			best_pos = hold.global_position
	return best_pos + Vector2(0, -30)


func _init_rope() -> void:
	rope_points.clear()
	rope_velocities.clear()
	var waypoints := [b_guide_hand, anchor_position, _player_harness()]
	var total     := 0.0
	for i in range(waypoints.size() - 1):
		total += waypoints[i].distance_to(waypoints[i + 1])
	var seg_len := total / float(ROPE_SEGMENTS - 1)
	var seg_i   := 0
	var accum   := 0.0
	var seg_s   = waypoints[0]
	var seg_e   = waypoints[1]
	var seg_l   = seg_s.distance_to(seg_e)
	for i in range(ROPE_SEGMENTS):
		var td := i * seg_len
		while td > accum + seg_l and seg_i < waypoints.size() - 2:
			accum += seg_l
			seg_i += 1
			seg_s  = waypoints[seg_i]
			seg_e  = waypoints[seg_i + 1]
			seg_l  = seg_s.distance_to(seg_e)
		rope_points.append(seg_s.lerp(seg_e,
			clamp((td - accum) / maxf(seg_l, 0.001), 0.0, 1.0)))
		rope_velocities.append(Vector2.ZERO)

# =============================================================================
#  EXTERNAL API
# =============================================================================

func get_belayer_guide_hand_world() -> Vector2:
	return _b_guide_hand


func apply_rope_force_to_player(vel: Vector2) -> Vector2:
	return vel


func cleanup() -> void:
	is_setup = false
	set_process(false)
	set_physics_process(false)
	if is_instance_valid(rope_line):  rope_line.queue_free();  rope_line  = null
	if is_instance_valid(rope_lower): rope_lower.queue_free(); rope_lower = null
