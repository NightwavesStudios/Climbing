class_name WallGeometry
extends RefCounted
## Pure 2D helpers for DynamicWall: gradient quads, polygon validation, segment
## tests and the deterministic hash. No scene state lives here.

static func draw_grad_quad(canvas: CanvasItem, x: float, y0: float, w: float, y1: float,
		c_top: Color, c_bot: Color) -> void:
	if w < 0.5 or absf(y1 - y0) < 0.5:
		return
	var tl := Vector2(x, y0)
	var tr := Vector2(x + w, y0)
	var br := Vector2(x + w, y1)
	var bl := Vector2(x, y1)
	canvas.draw_polygon(PackedVector2Array([tl, tr, br]), PackedColorArray([c_top, c_top, c_bot]))
	canvas.draw_polygon(PackedVector2Array([tl, br, bl]), PackedColorArray([c_top, c_bot, c_bot]))


static func draw_grad_quad_h(canvas: CanvasItem, x0: float, y0: float, x1: float, y1: float,
		c_left: Color, c_right: Color) -> void:
	if absf(x1 - x0) < 0.5 or absf(y1 - y0) < 0.5:
		return
	var tl := Vector2(x0, y0)
	var tr := Vector2(x1, y0)
	var br := Vector2(x1, y1)
	var bl := Vector2(x0, y1)
	canvas.draw_polygon(PackedVector2Array([tl, tr, br]), PackedColorArray([c_left, c_right, c_right]))
	canvas.draw_polygon(PackedVector2Array([tl, br, bl]), PackedColorArray([c_left, c_right, c_left]))


static func point_to_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var ap := p - a
	var t: float = clampf(ap.dot(ab) / max(ab.length_squared(), 1e-10), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func segments_intersect(a1: Vector2, b1: Vector2, a2: Vector2, b2: Vector2) -> bool:
	var d1 := b1 - a1
	var d2 := b2 - a2
	var rxs := d1.cross(d2)
	if abs(rxs) < 1e-8:
		return false
	var t := (a2 - a1).cross(d2) / rxs
	var u := (a2 - a1).cross(d1) / rxs
	return t >= 1e-6 and t <= 1.0 - 1e-6 and u >= 1e-6 and u <= 1.0 - 1e-6


static func polygon_valid(pts: PackedVector2Array) -> bool:
	if pts.size() < 3:
		return false
	var cleaned := PackedVector2Array()
	cleaned.append(pts[0])
	for i in range(1, pts.size()):
		if pts[i].distance_squared_to(pts[i - 1]) > 0.01:
			cleaned.append(pts[i])
	if cleaned.size() < 3:
		return false

	var found_area := false
	for i in cleaned.size():
		if abs((cleaned[(i + 1) % cleaned.size()] - cleaned[i]).cross(
			   cleaned[(i + 2) % cleaned.size()] - cleaned[i])) > 0.01:
			found_area = true
			break
	if not found_area:
		return false

	var min_x := INF
	var max_x := -INF
	var min_y := INF
	var max_y := -INF
	for p in cleaned:
		if p.x < min_x: min_x = p.x
		if p.x > max_x: max_x = p.x
		if p.y < min_y: min_y = p.y
		if p.y > max_y: max_y = p.y
	var span_x := max_x - min_x
	var span_y := max_y - min_y
	if min(span_x, span_y) < 0.5:
		return false
	if max(span_x, span_y) / max(min(span_x, span_y), 0.5) > 50.0:
		return false

	if cleaned.size() >= 10:
		for i in cleaned.size():
			var a1 := cleaned[i]
			var b1 := cleaned[(i + 1) % cleaned.size()]
			for j in range(i + 2, cleaned.size()):
				if j == 0 or (j + 1) % cleaned.size() == i:
					continue
				var a2 := cleaned[j]
				var b2 := cleaned[(j + 1) % cleaned.size()]
				if segments_intersect(a1, b1, a2, b2):
					return false
	return true


static func safe_draw_polygon(canvas: CanvasItem, pts: PackedVector2Array, color: Color) -> void:
	if not polygon_valid(pts):
		return
	canvas.draw_colored_polygon(pts, color)


static func safe_draw_vertex_polygon(canvas: CanvasItem, pts: PackedVector2Array, cols: PackedColorArray) -> void:
	if not polygon_valid(pts):
		return
	canvas.draw_polygon(pts, cols)


static func hash_float(v: int) -> float:
	return float(hash(v) % 10000) / 10000.0
