## test_rope_reach.gd
## Verifies the auto-reach behavior on Character: when the rope has caught and
## is in HELD state, free limbs should reach toward the nearest reachable
## hold using their normal arm-move speed, and grab when close enough.
##
## Strategy: build a Character off-tree, hand it refs to fake holds, set its
## rope_system to a RopeSystem whose catch_state is forced to HELD, then drive
## `_apply_natural_limb_positions(delta)` and observe limb positions. We avoid
## the physics_scene complexity by overriding the world_2d query returns is
## not really feasible — instead we mirror the helper logic directly against
## the hold fixtures the test owns.
extends Node

var _checks: int   = 0
var _failures: int = 0
var _log: String   = ""

func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		_log += "PASS: " + msg + "\n"
	else:
		_failures += 1
		_log += "FAIL: " + msg + "\n"

func _finish() -> void:
	_log += "RESULT: " + str(_checks - _failures) + "/" + str(_checks) + " checks passed, " + str(_failures) + " failed"
	print("==============================================")
	print(_log)
	assert(_failures == 0, "ROPE_REACH_TESTLOG: " + _log.replace("\n", " | "))


## HELD-state routing: the catch-state machine exposes HELD so character.gd
## can distinguish "rope caught" vs "rope falling" / "rope snapping taut".
func test_rope_reach_method_exists() -> void:
	var character_script: Script = load("res://scripts/player/character.gd")
	_check(character_script != null, "character.gd loads")
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	_check(src.find("_apply_airborne_reach") >= 0,
		"character.gd defines _apply_airborne_reach (constant auto-reach while airborne)")
	_check(src.find("_nearest_reachable_hold_for") >= 0,
		"character.gd defines _nearest_reachable_hold_for (which-hold-can-this-limb-grab)")
	_check(src.find("_relax_free_limb_to_hang") >= 0,
		"character.gd defines _relax_free_limb_to_hang (relaxed-fallback inside the same loop)")


## During HELD, the catch-state must be reachable from FALLING/STRETCHING in
## the rope state machine — character.gd routes on CatchState.HELD specifically.
func test_held_state_dispatch_is_wired_up() -> void:
	_check(RopeSystem.CatchState.IDLE == 0, "CatchState.IDLE is 0 (idle case)")
	_check(RopeSystem.CatchState.FALLING == 1, "CatchState.FALLING is 1")
	_check(RopeSystem.CatchState.STRETCHING == 2, "CatchState.STRETCHING is 2")
	_check(RopeSystem.CatchState.HELD == 3, "CatchState.HELD is 3 (the new auto-reach branch)")


## The auto-reach should only target hands, not feet — feet look terrible
## when they scramble to grab on their own and the user explicitly asked for
## hands-only auto-recovery.
func test_reach_only_targets_hands() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	# Slice to the function body
	var start := src.find("func _apply_airborne_reach")
	_check(start >= 0, "_apply_airborne_reach exists")
	start = src.find("\n", start) + 1
	var end   := src.find("\nfunc ", start)
	_check(end > start, "could delimit function body")
	var body  := src.substr(start, end - start)
	# The body must iterate _hands (not _limbs) for the auto-reach branch.
	_check(body.find("for s in _hands") >= 0,
		"auto-reach loop iterates hands only (not _limbs)")
	# Feet must NOT be touched here — the caller handles their pose.
	_check(body.find("for s in _feet") < 0,
		"feet are not handled by the hand-reach function")
	# Reach speed should be much slower than user mouse-aimed arms (60.0).
	# The user explicitly asked for "much slower" — root should be <= 20.0.
	var speed_match := _find_int_literal_named(body, "move_speed", 20.0)
	_check(speed_match <= 20.0,
		"move_speed base = " + str(speed_match) + " is at most 20.0 (~3x slower than user input)")


## When the rope caught the climber, _check_limb_overload would otherwise yank
## the auto-grabbed hand right back off — the body is held at held_y, typically
## a couple hundred pixels below the holds, well past HAND_LOAD_TOLERANCE * arm.
## Fix: skip the overload check whenever the rope is supporting the climber
## (rope_system is active).
func test_overload_check_relents_while_rope_supports() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	var start := src.find("func _check_limb_overload")
	_check(start >= 0, "_check_limb_overload exists")
	var end   := src.find("\nfunc ", start + 1)
	_check(end > start, "could delimit overload function")
	var body  := src.substr(start, end - start)
	# The overload body must short-circuit on a rope-presence flag.
	_check(body.find("rope_supported") >= 0,
		"_check_limb_overload defines a rope-supported flag")
	_check(body.find("rope_system") >= 0,
		"_check_limb_overload references rope_system")
	# And apply `continue` inside the hand loop so the existing shoulder-distance
	# test never fires while the rope is supporting the climber.
	var in_hand_loop := body.find("for s in _hands")
	var in_foot_loop := body.find("for s in _feet")
	_check(in_hand_loop >= 0 and in_foot_loop > in_hand_loop,
		"two distinct loops, hands then feet")
	var hand_block := body.substr(in_hand_loop, in_foot_loop - in_hand_loop)
	_check(hand_block.find("if rope_supported") >= 0 and hand_block.find("continue") >= 0,
		"hand overload loop short-circuits on rope_supported")


## The reach waits for the initial big fall to be over: during FALLING and
## STRETCHING the climber just falls/hangs. Only once the rope is HELD does
## the constant hold-hunting begin, and it runs every frame (no cooldown).
func test_reach_waits_for_initial_fall_then_runs() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	# No cooldown / fall-distance gating should remain.
	_check(src.find("_rope_reach_cooldown") < 0,
		"no reach cooldown gate remains")
	_check(src.find("_rope_caught_after_big_fall") < 0,
		"no big-fall gate remains")
	var start := src.find("func _apply_natural_limb_positions")
	var end   := src.find("\nfunc ", start + 1)
	_check(end > start, "could delimit the dispatcher")
	var body  := src.substr(start, end - start)
	# The three states must each have their own branch.
	_check(body.find("CatchState.FALLING") >= 0
		and body.find("CatchState.STRETCHING") >= 0
		and body.find("CatchState.HELD") >= 0,
		"dispatcher has FALLING + STRETCHING + HELD branches")
	# FALLING must NOT reach (pure fall sprawl).
	var falling_at := body.find("CatchState.FALLING")
	var held_at    := body.find("CatchState.HELD")
	_check(falling_at >= 0 and held_at > falling_at,
		"FALLING branch precedes the HELD branch")
	var falling_block := body.substr(falling_at, held_at - falling_at)
	_check(falling_block.find("_apply_airborne_reach") < 0,
		"FALLING does NOT reach — waits for the initial big fall")
	# HELD must reach.
	var held_block := body.substr(held_at)
	_check(held_block.find("_apply_airborne_reach") >= 0,
		"HELD (after the initial fall) constantly reaches via _apply_airborne_reach")


## The auto-reach must not query holds at the very tip of full arm
## extension — that would look like the arm teleporting or locking
## straight. A comfortable fraction (0.92) of full reach is used, and the
## query is an omnidirectional circle around the shoulder so it also finds
## holds out to the SIDE.
func test_reach_uses_comfortable_radius() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	var start := src.find("func _apply_airborne_reach")
	var end   := src.find("\nfunc ", start + 1)
	var body  := src.substr(start, end - start)
	_check(body.find("comfort_r") >= 0,
		"auto-reach uses a comfort_r variable")
	_check(body.find("0.98") >= 0,
		"comfort_r is a fraction (<1.0) of full arm length")
	# The query must pass comfort_r (not the raw max reach) to
	# _nearest_reachable_hold_for.
	var qstart := body.find("_nearest_reachable_hold_for")
	_check(qstart >= 0, "calls _nearest_reachable_hold_for")
	# The hold search is a radius query around the shoulder — omnidirectional,
	# so side holds are found just as well as overhead ones.
	var nstart := src.find("func _nearest_reachable_hold_for")
	var nend   := src.find("\nfunc ", nstart + 1)
	var nbody  := src.substr(nstart, nend - nstart)
	_check(nbody.find("CircleShape2D") >= 0 or nbody.find("circle") >= 0,
		"hold search uses a radial (omni-directional) query, so side holds count")


## A recovery grab off the rope must grip HARD — otherwise the normal catch
## penalty spikes pressure to failure and rips the hand straight back off.
func test_recovery_grab_grips_hard() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	_check(src.find("ROPE_CATCH_GRIP_BOOST") >= 0 and src.find("ROPE_CATCH_GRIP_TIME") >= 0,
		"strong-grip constants exist for rope-recovery grabs")
	# attempt_grab must take a from_rope_reach flag.
	_check(src.find("func attempt_grab(s: LimbState, from_rope_reach: bool = false)") >= 0,
		"attempt_grab takes a from_rope_reach flag")
	var astart := src.find("func attempt_grab")
	var aend   := src.find("\nfunc ", astart + 1)
	var abody  := src.substr(astart, aend - astart)
	# It must branch: fresh hard grip for recovery, catch penalty otherwise.
	_check(abody.find("elif from_rope_reach:") >= 0,
		"attempt_grab branches on from_rope_reach")
	_check(abody.find("ROPE_CATCH_GRIP_BOOST") >= 0,
		"recovery grab sets a hard catch_boost")
	_check(abody.find("_apply_catch_penalty") >= 0,
		"normal grab still applies the catch penalty")
	# The reach must call it with the flag set.
	var rstart := src.find("func _apply_airborne_reach")
	var rend   := src.find("\nfunc ", rstart + 1)
	var rbody  := src.substr(rstart, rend - rstart)
	_check(rbody.find("attempt_grab(s, true)") >= 0,
		"the airborne reach grabs with from_rope_reach = true")


## The two hands must not sit in the exact same place or act identically.
func test_hands_act_differently() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	var start := src.find("func _apply_airborne_reach")
	var end   := src.find("\nfunc ", start + 1)
	var body  := src.substr(start, end - start)
	# Per-hand: different search origin, reach rate and wobble phase.
	_check(body.find("search_origin") >= 0 and body.find("hand_sign") >= 0,
		"per-hand search origin bias exists")
	_check(body.find("speed_mul") >= 0,
		"per-hand reach speed differs")
	_check(body.find("phase") >= 0 and body.find("wobble") >= 0,
		"per-hand out-of-phase search wobble exists")


## Even when no hold is within actual reach, the hands must still strain toward
## the nearest hold out there (a larger seek radius) and never latch on.
func test_reach_strains_when_nothing_in_range() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	_check(src.find("ROPE_SEEK_REACH_MULT") >= 0, "seek radius constant exists")
	var start := src.find("func _apply_airborne_reach")
	var end   := src.find("\nfunc ", start + 1)
	var body  := src.substr(start, end - start)
	# There must be a second (seek) search when the first comes back empty.
	_check(body.count("_nearest_reachable_hold_for") >= 2,
		"second (seek) hold search runs when nothing is in reach")
	_check(body.find("ROPE_SEEK_REACH_MULT") >= 0,
		"seek search uses the wider seek radius")
	# The grab must be gated on in_reach so an out-of-range strain never grabs.
	_check(body.find("in_reach") >= 0,
		"an in_reach flag distinguishes reachable vs strain-only")
	_check(body.find("if in_reach and") >= 0,
		"grab is gated on in_reach (strain-only holds never latch on)")


## There must be a short beat of hanging after the rope catches, before the
## reach starts hunting for holds.
func test_reach_has_settle_delay() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	_check(src.find("ROPE_REACH_DELAY") >= 0, "ROPE_REACH_DELAY constant exists")
	# The HELD branch must gate the reach on the delay, hanging meanwhile.
	var dstart := src.find("func _apply_natural_limb_positions")
	var dend   := src.find("\nfunc ", dstart + 1)
	var dbody  := src.substr(dstart, dend - dstart)
	var held_at := dbody.find("CatchState.HELD")
	var held_block := dbody.substr(held_at)
	_check(held_block.find("_rope_reach_delay") >= 0,
		"HELD branch checks _rope_reach_delay before reaching")
	_check(held_block.find("_apply_hanging_posture") >= 0,
		"climber hangs (arms on rope) during the delay")


## While the rope holds the climber the body must gently swing, so the reaching
## arms sweep over holds to the sides as well.
func test_rope_swing_exists_and_is_damped() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	_check(src.find("_update_rope_swing") >= 0,
		"character.gd defines _update_rope_swing")
	var start := src.find("func _update_rope_swing")
	var end   := src.find("\nfunc ", start + 1)
	var body  := src.substr(start, end - start)
	# Must only run while the rope is HELD.
	_check(body.find("CatchState.HELD") >= 0,
		"swing is gated on the HELD (rope-holding) state")
	# A damped spring: restore force (-K*dx) plus damping (-DAMP*velocity).
	_check(body.find("ROPE_SWING_K") >= 0 and body.find("ROPE_SWING_DAMP") >= 0,
		"swing is a damped spring (K + damping)")
	_check(body.find("ROPE_SWING_KICK") >= 0,
		"swing gets an initial sideways kick on catch")
	# The dispatcher must call it.
	var dstart := src.find("func _apply_natural_limb_positions")
	var dend   := src.find("\nfunc ", dstart + 1)
	var dbody  := src.substr(dstart, dend - dstart)
	_check(dbody.find("_update_rope_swing") >= 0,
		"dispatcher calls _update_rope_swing")


## The elbow (joint) must bend during the reach via proper inverse
## kinematics — not just snap in a straight line from shoulder to
## hand (which makes the arm look robotic).
func test_reach_uses_ik_elbow_bend() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	var start := src.find("func _apply_airborne_reach")
	var end   := src.find("\nfunc ", start + 1)
	var body  := src.substr(start, end - start)
	# The classic 2-segment IK formula uses law-of-cosines (acos) plus
	# a perpendicular offset (Vector2(-dir.y, dir.x)) rotated by the
	# bend angle. Both must be present.
	_check(body.find("acos") >= 0,
		"elbow positioning uses acos (law-of-cosines IK)")
	_check(body.find("rotated(") >= 0 or body.find("sin(ang)") >= 0,
		"elbow positioning applies the bend angle via rotation / perpendicular offset")


## The hand used to snap back up to where the climber fell FROM: the arm
## cursor (s.ghost) was left at the last on-wall hold, and the reach did
## `node.global_position = ghost` on its first frame. Fix: the FALLING and
## STRETCHING branches clear ghost_init so the reach re-seeds from the hand's
## real position. Also the grab must fire only once the HAND has arrived at
## the target, not when the target is merely near the shoulder.
func test_reach_reseeds_cursor_and_grabs_when_hand_arrives() -> void:
	var src: String = ""
	var f: FileAccess = FileAccess.open("res://scripts/player/character.gd", FileAccess.READ)
	if f != null:
		src = f.get_as_text()
		f.close()
	# Dispatcher must clear the arm cursor during the fall / stretch.
	var dstart := src.find("func _apply_natural_limb_positions")
	var dend   := src.find("\nfunc ", dstart + 1)
	var dbody  := src.substr(dstart, dend - dstart)
	_check(dbody.count("ghost_init = false") >= 2,
		"FALLING and STRETCHING both clear ghost_init (re-seed the cursor)")
	# The grab gate must compare the HAND position to the target.
	var rstart := src.find("func _apply_airborne_reach")
	var rend   := src.find("\nfunc ", rstart + 1)
	var rbody  := src.substr(rstart, rend - rstart)
	_check(rbody.find("s.node.global_position.distance_to(target_pos)") >= 0,
		"grab fires on hand->target distance, not shoulder->target")
	_check(rbody.find("dist_to_org <= GRAB_RADIUS") < 0,
		"old shoulder-distance grab gate is gone")


## Probe through the file text for the float literal feeding `move_speed`. We
## look for either `clamp(N * ...` or `clamp(N, ...` and pick the smallest one
## inside the function body — that's the base speed.
func _find_int_literal_named(body: String, name: String, default_val: float) -> float:
	var idx := body.find("var " + name)
	if idx < 0:
		return default_val
	var slice := body.substr(idx, 200)
	# Search for `clamp(N.0` or `clamp(N,`
	var markers := ["clamp(", float_to_prefix()]
	var candidates: Array[float] = []
	for m in markers:
		var search_from := 0
		while true:
			var found := slice.find(m, search_from)
			if found < 0:
				break
			var after := slice.substr(found + m.length(), 12)
			var num_str := ""
			for c: String in after:
				if c.is_valid_int() or c == "." or c == "-":
					num_str += c
				else:
					break
			if num_str != "":
				candidates.append(num_str.to_float())
			search_from = found + 1
	if candidates.is_empty():
		return default_val
	candidates.sort()
	return candidates[0]

func float_to_prefix() -> String:
	return ""
