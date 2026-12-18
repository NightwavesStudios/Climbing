class_name CharacterFigure
extends RefCounted
## Draws the climber's stick figure (outline pass + fill pass). Extracted from
## Character so the physics script stays focused on movement and grip.

static func outline_color(c, col: Color) -> Color:
	var darken: float = c.figure_outline_darken
	var alpha: float = c.figure_outline_alpha
	var lum = col.r * 0.299 + col.g * 0.587 + col.b * 0.114
	var r   = lerp(col.r, lum, darken * 0.3)
	var g   = lerp(col.g, lum, darken * 0.3)
	var b   = lerp(col.b, lum, darken * 0.3)
	r = lerp(r, 0.0, darken)
	g = lerp(g, 0.0, darken)
	b = lerp(b, 0.0, darken)
	return Color(r, g, b, alpha)


static func draw_stick_figure(c) -> void:
	var skin_color    = Color("#C68642")
	var shirt_color   = Color("#2E4A6B")
	var pants_color   = Color("#1A1A2E")
	var shoe_color    = Color("d89418ff")
	var harness_color = Color("#E8A020")

	var pump_flush = Color(0.85, 0.35, 0.3)
	var lh_pump    = c._get_limb_pump_factor(c.lh.pressure)
	var rh_pump    = c._get_limb_pump_factor(c.rh.pressure)
	var lf_pump    = c._get_limb_pump_factor(c.lf.pressure)
	var rf_pump    = c._get_limb_pump_factor(c.rf.pressure)
	var lh_skin    = skin_color.lerp(pump_flush, lh_pump)
	var rh_skin    = skin_color.lerp(pump_flush, rh_pump)
	var lf_shoe    = shoe_color.lerp(pump_flush, lf_pump)
	var rf_shoe    = shoe_color.lerp(pump_flush, rf_pump)
	var lf_pants   = pants_color.lerp(pump_flush, lf_pump)
	var rf_pants   = pants_color.lerp(pump_flush, rf_pump)

	var lh_scale = c._lh_draw_scale
	var rh_scale = c._rh_draw_scale
	var lf_scale = c._lf_draw_scale
	var rf_scale = c._rf_draw_scale

	# Wind visuals: free limbs trail downwind + flutter, and the torso leans
	# into the storm. Purely cosmetic — physics positions are untouched.
	var t_wind   = Time.get_ticks_msec() * 0.001
	var lh_drift = c._get_wind_limb_drift(c.lh, t_wind)
	var rh_drift = c._get_wind_limb_drift(c.rh, t_wind)
	var lf_drift = c._get_wind_limb_drift(c.lf, t_wind)
	var rf_drift = c._get_wind_limb_drift(c.rf, t_wind)
	var wind_lean = c._wind_influence * c.WIND_VISUAL_BODY_LEAN * signf(c._get_wind_force_world().x)

	var lhd = c.lh.node.position + c.lh.shake_offset + c.lh.visual_offset + c._lh_hover_jitter + lh_drift
	var rhd = c.rh.node.position + c.rh.shake_offset + c.rh.visual_offset + c._rh_hover_jitter + rh_drift
	var lfd = c.lf.node.position + c.lf.shake_offset + c.lf.visual_offset + c._lf_hover_jitter + lf_drift
	var rfd = c.rf.node.position + c.rf.shake_offset + c.rf.visual_offset + c._rf_hover_jitter + rf_drift

	# Knees follow a fraction of the drift so legs/arms trail like a ribbon
	# instead of pivoting rigidly.
	var lh_knee = c._lh_joint.position + lh_drift * c.WIND_VISUAL_KNEE_FOLLOW
	var rh_knee = c._rh_joint.position + rh_drift * c.WIND_VISUAL_KNEE_FOLLOW
	var lf_knee = c._lf_joint.position + lf_drift * c.WIND_VISUAL_KNEE_FOLLOW
	var rf_knee = c._rf_joint.position + rf_drift * c.WIND_VISUAL_KNEE_FOLLOW

	var head_pos  = Vector2(wind_lean, c.HEAD_OFFSET)
	var left_sh   = Vector2(-c.SHOULDER_OFFSET + wind_lean, 0)
	var right_sh  = Vector2( c.SHOULDER_OFFSET + wind_lean, 0)
	var left_hip  = Vector2(-c.HIP_OFFSET + wind_lean * 0.5, c.HIP_DOWN)
	var right_hip = Vector2( c.HIP_OFFSET + wind_lean * 0.5, c.HIP_DOWN)
	var hip_pos   = Vector2(wind_lean * 0.5, c.HIP_DOWN)
	var left_sl   = left_sh.lerp(lh_knee,  0.35)
	var right_sl  = right_sh.lerp(rh_knee, 0.35)

	var ow: float = c.figure_outline_width

	# ── OUTLINE PASS ─────────────────────────────────────────────────────────
	if c.figure_outline_enabled:
		var oc_pants   = outline_color(c, pants_color)
		var oc_shoe    = outline_color(c, shoe_color)
		var oc_shirt   = outline_color(c, shirt_color)
		var oc_harness = outline_color(c, harness_color)
		var oc_skin    = outline_color(c, skin_color)
		var oc_lf_pants = outline_color(c, lf_pants)
		var oc_rf_pants = outline_color(c, rf_pants)
		var oc_lf_shoe  = outline_color(c, lf_shoe)
		var oc_rf_shoe  = outline_color(c, rf_shoe)
		var oc_lh_skin  = outline_color(c, lh_skin)
		var oc_rh_skin  = outline_color(c, rh_skin)

		c.draw_line(left_hip,  lf_knee, oc_lf_pants, (12.0 + ow) * lf_scale)
		c.draw_circle(lf_knee, (5.0 + ow * 0.5) * lf_scale, oc_lf_pants)
		c.draw_line(lf_knee, lfd, oc_lf_pants, (11.0 + ow) * lf_scale)
		c.draw_circle(lfd, (9.0 + ow * 0.5) * lf_scale, oc_lf_shoe)
		c.draw_line(right_hip, rf_knee, oc_rf_pants, (12.0 + ow) * rf_scale)
		c.draw_circle(rf_knee, (5.0 + ow * 0.5) * rf_scale, oc_rf_pants)
		c.draw_line(rf_knee, rfd, oc_rf_pants, (11.0 + ow) * rf_scale)
		c.draw_circle(rfd, (9.0 + ow * 0.5) * rf_scale, oc_rf_shoe)
		c.draw_line(left_hip,  right_hip,        oc_pants,    17.0 + ow)
		c.draw_line(left_hip,  right_hip,        oc_harness,   4.0 + ow * 0.5)
		c.draw_line(hip_pos,   Vector2.ZERO,     oc_shirt,    19.0 + ow)
		c.draw_line(Vector2.ZERO, head_pos + Vector2(0, 16), oc_shirt, 17.0 + ow)
		for pt in [left_sh, right_sh, lh_knee, rh_knee]:
			c.draw_circle(pt, 5.0 + ow * 0.5, oc_shirt)
		c.draw_line(left_sh,   left_sl,            oc_shirt, (12.0 + ow) * lh_scale)
		c.draw_line(left_sl,   lh_knee, oc_lh_skin,  (12.0 + ow) * lh_scale)
		c.draw_circle(lh_knee, (5.0 + ow * 0.5) * lh_scale, oc_lh_skin)
		c.draw_line(lh_knee, lhd, oc_lh_skin, (10.0 + ow) * lh_scale)
		c.draw_circle(lhd, (8.0 + ow * 0.5) * lh_scale, outline_color(c, lh_skin))
		c.draw_line(right_sh,  right_sl,           oc_shirt, (12.0 + ow) * rh_scale)
		c.draw_line(right_sl,  rh_knee, oc_rh_skin,  (12.0 + ow) * rh_scale)
		c.draw_circle(rh_knee, (5.0 + ow * 0.5) * rh_scale, oc_rh_skin)
		c.draw_line(rh_knee, rhd, oc_rh_skin, (10.0 + ow) * rh_scale)
		c.draw_circle(rhd, (8.0 + ow * 0.5) * rh_scale, outline_color(c, rh_skin))
		c.draw_line(head_pos + Vector2(0, 14), head_pos + Vector2(0, 4), oc_skin, 10.0 + ow)
		c.draw_circle(head_pos, 16.0 + ow * 0.5, oc_skin)

	# ── FILL PASS ─────────────────────────────────────────────────────────────
	c.draw_line(left_hip,  lf_knee, lf_pants, 12.0 * lf_scale)
	c.draw_circle(lf_knee, 5 * lf_scale, lf_pants)
	c.draw_line(lf_knee, lfd, lf_pants, 11.0 * lf_scale)
	c.draw_circle(lfd, 9 * lf_scale, lf_shoe)
	c.draw_line(right_hip, rf_knee, rf_pants, 12.0 * rf_scale)
	c.draw_circle(rf_knee, 5 * rf_scale, rf_pants)
	c.draw_line(rf_knee, rfd, rf_pants, 11.0 * rf_scale)
	c.draw_circle(rfd, 9 * rf_scale, rf_shoe)
	c.draw_line(left_hip,  right_hip,        pants_color,   17.0)
	c.draw_line(left_hip,  right_hip,        harness_color,  4.0)
	c.draw_line(hip_pos,   Vector2.ZERO,     shirt_color,   19.0)
	c.draw_line(Vector2.ZERO, head_pos + Vector2(0, 16), shirt_color, 17.0)
	c.draw_circle(left_sh,  5, shirt_color)
	c.draw_line(left_sh,   left_sl,            shirt_color, 12.0 * lh_scale)
	c.draw_line(left_sl,   lh_knee, lh_skin,  12.0 * lh_scale)
	c.draw_circle(lh_knee, 5 * lh_scale, lh_skin)
	c.draw_line(lh_knee, lhd, lh_skin, 10.0 * lh_scale)
	c.draw_circle(lhd, 8 * lh_scale, lh_skin)
	c.draw_circle(right_sh, 5, shirt_color)
	c.draw_line(right_sh,  right_sl,           shirt_color, 12.0 * rh_scale)
	c.draw_line(right_sl,  rh_knee, rh_skin,  12.0 * rh_scale)
	c.draw_circle(rh_knee, 5 * rh_scale, rh_skin)
	c.draw_line(rh_knee, rhd, rh_skin, 10.0 * rh_scale)
	c.draw_circle(rhd, 8 * rh_scale, rh_skin)
	c.draw_line(head_pos + Vector2(0, 14), head_pos + Vector2(0, 4), skin_color, 10.0)
	c.draw_circle(head_pos, 16, skin_color)
