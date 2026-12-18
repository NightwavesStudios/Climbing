extends "res://scripts/editor/level_loader_level.gd"

func clear_holds():
	custom_spawn_hold      = null
	_custom_spawn_position = Vector2.ZERO
	if holds_container:
		for child in holds_container.get_children():
			child.queue_free()

func get_hold_count() -> int:
	return holds_container.get_child_count() if holds_container else 0

func get_start_holds() -> Array[Node2D]:
	var starts: Array[Node2D] = []
	# Hold scenes are wrapper Node2D roots whose script-bearing Area2D child is
	# added to the "holds" group. Iterating the child roots fails because the
	# root has no script (and thus no is_start_hold()), so query the group
	# instead — this is what fixes spawn detection for all levels.
	for hold in get_tree().get_nodes_in_group("holds"):
		if hold is Area2D and hold.has_method("is_start_hold") and hold.is_start_hold():
			starts.append(hold)
	return starts

func get_top_holds() -> Array[Node2D]:
	var tops: Array[Node2D] = []
	for hold in get_tree().get_nodes_in_group("holds"):
		if hold is Area2D and hold.has_method("is_top_out") and hold.is_top_out():
			tops.append(hold)
	if dynamic_wall:
		for child in dynamic_wall.get_children():
			if child.has_meta("is_top_edge_hold"):
				tops.append(child)
	return tops

func get_player_spawn_position() -> Vector2:
	print("\n=== GET_PLAYER_SPAWN_POSITION ===")
	print("  custom_spawn_hold valid: ", is_instance_valid(custom_spawn_hold))
	print("  _custom_spawn_position:  ", _custom_spawn_position)

	# ── Custom spawn takes absolute priority ──────────────────────────────────
	var spawn_pos: Vector2
	if is_instance_valid(custom_spawn_hold):
		if _custom_spawn_position != Vector2.ZERO:
			spawn_pos = _custom_spawn_position + Vector2(0, 80)
			print("  → Custom spawn (cached): ", spawn_pos)
			print("================================\n")
			return spawn_pos

		print("  [custom_spawn] Cache is zero — resolving on-the-fly now...")
		_resolve_custom_spawn_position()

		if _custom_spawn_position != Vector2.ZERO:
			spawn_pos = _custom_spawn_position + Vector2(0, 80)
			print("  → Custom spawn (on-the-fly): ", spawn_pos)
			print("================================\n")
			return spawn_pos

		var hold_point = custom_spawn_hold.get_node_or_null("HoldPoint")
		var raw: Vector2 = hold_point.global_position if hold_point else custom_spawn_hold.global_position
		print("  [custom_spawn] Last-resort direct read: ", raw)
		if raw != Vector2.ZERO:
			spawn_pos = raw + Vector2(0, 80)
			print("  → Custom spawn (last-resort): ", spawn_pos)
			print("================================\n")
			return spawn_pos

		push_warning("LevelLoader: custom_spawn_hold exists but ALL position reads returned ZERO." +
					 " Falling back to START holds.")

	# ── Fall back to START holds ──────────────────────────────────────────────
	var starts = get_start_holds()
	print("  No custom spawn — checking START holds. Found: %d" % starts.size())

	if starts.size() == 0:
		print("WARNING: No START holds found and no valid custom spawn!")
		if holds_container:
			for i in min(10, holds_container.get_child_count()):
				var hold       = holds_container.get_child(i)
				var has_method_flag = hold.has_method("is_start_hold")
				var is_start   = has_method_flag and hold.is_start_hold()
				var hold_type  = hold.get("hold_type") if "hold_type" in hold else "NO_TYPE"
				print("  [%d] hold_type='%s', has_method_flag=%s, is_start=%s, pos=(%.1f, %.1f)" % [
					i, hold_type, has_method_flag, is_start,
					hold.global_position.x, hold.global_position.y])
		print("================================\n")
		return Vector2.ZERO

	if starts.size() == 1:
		var hold_point = starts[0].get_node_or_null("HoldPoint")
		spawn_pos  = (hold_point.global_position if hold_point
						  else starts[0].global_position) + Vector2(0, 80)
		print("  Single START hold spawn: (%.1f, %.1f)" % [spawn_pos.x, spawn_pos.y])
		print("================================\n")
		return spawn_pos

	var sum = Vector2.ZERO
	for hold in starts:
		var hold_point = hold.get_node_or_null("HoldPoint")
		if hold_point:
			sum += hold_point.global_position
			print("  START hold (HoldPoint) at: (%.1f, %.1f)" % [
				hold_point.global_position.x, hold_point.global_position.y])
		else:
			sum += hold.global_position
			print("  START hold at: (%.1f, %.1f)" % [
				hold.global_position.x, hold.global_position.y])

	spawn_pos = sum / starts.size() + Vector2(0, 80)
	print("  Averaged START spawn: (%.1f, %.1f)" % [spawn_pos.x, spawn_pos.y])
	print("================================\n")
	return spawn_pos

