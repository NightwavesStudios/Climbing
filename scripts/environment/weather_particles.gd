class_name WeatherParticles
extends RefCounted
## Particle factories and lightning-bolt generation for WeatherModifier.
## Pure helpers: all randomness comes from the passed RNG and bounds.

static func make_hailstone(rng: RandomNumberGenerator, b: Vector4, layers: int,
		min_radius: float, max_radius: float, speed: float, spread: bool) -> Dictionary:
	var layer := rng.randi() % layers
	var depth_t := float(layer) / float(max(layers - 1, 1))
	var x := rng.randf_range(b.x - 100.0, b.x + b.z + 100.0)
	var y := rng.randf_range(b.y, b.y + b.w) if spread else b.y - rng.randf() * 120.0
	return {
		"x": x, "y": y, "layer": layer,
		"radius": lerp(min_radius, max_radius, depth_t) * (0.7 + rng.randf() * 0.6),
		"speed": speed * lerp(0.65, 1.0, depth_t) * (0.80 + rng.randf() * 0.40),
		"alpha": (0.55 + rng.randf() * 0.35) * lerp(0.5, 1.0, depth_t),
	}


static func make_sand_particle(rng: RandomNumberGenerator, b: Vector4, layers: int,
		min_len: float, max_len: float, speed: float, spread: bool) -> Dictionary:
	var layer := rng.randi() % layers
	var depth_t := float(layer) / float(max(layers - 1, 1))
	var x := rng.randf_range(b.x, b.x + b.z) if spread else b.x - rng.randf() * 300.0
	var y := rng.randf_range(b.y, b.y + b.w)
	return {
		"x": x,
		"y": y,
		"layer": layer,
		"len": lerp(min_len, max_len, depth_t) * (0.4 + rng.randf() * 0.9),
		"speed": speed * lerp(0.5, 1.0, depth_t) * (0.65 + rng.randf() * 0.70),
		"vy": (rng.randf() - 0.5) * 18.0,
		"alpha": (0.25 + rng.randf() * 0.50) * lerp(0.35, 1.0, depth_t),
	}


static func make_wind_particle(rng: RandomNumberGenerator, b: Vector4, layers: int,
		min_len: float, max_len: float, speed: float, spread: bool) -> Dictionary:
	var layer := rng.randi() % layers
	var depth_t := float(layer) / float(max(layers - 1, 1))
	var x := rng.randf_range(b.x, b.x + b.z) if spread else b.x - rng.randf() * 300.0
	var y := rng.randf_range(b.y, b.y + b.w)
	return {
		"x": x,
		"y": y,
		"layer": layer,
		"len": lerp(min_len, max_len, depth_t) * (0.5 + rng.randf() * 0.8),
		"speed": speed * lerp(0.5, 1.0, depth_t) * (0.65 + rng.randf() * 0.70),
		"vy": (rng.randf() - 0.5) * 14.0,
		"alpha": (0.20 + rng.randf() * 0.45) * lerp(0.35, 1.0, depth_t),
	}


static func generate_bolt(rng: RandomNumberGenerator, start: Vector2, end: Vector2,
		segments: int, jitter: float) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	pts.append(start)
	var dir := (end - start).normalized()
	var perp := Vector2(-dir.y, dir.x)
	for i in range(1, segments):
		var t := float(i) / float(segments)
		var base := start.lerp(end, t)
		var offset := rng.randf_range(-jitter, jitter) * (1.0 - t * 0.5)
		pts.append(base + perp * offset)
	pts.append(end)
	return pts
