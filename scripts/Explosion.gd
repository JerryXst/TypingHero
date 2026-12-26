extends Node2D

## One self-drawn node per blast keeps dense combat from spawning dozens of
## short-lived Polygon2D, Line2D, and Tween objects for every defeated enemy.
var color: Color = Color(1.0, 0.6, 0.3)
var size_scale: float = 1.0
var debris_count: int = 12

const LIFE := 0.92
const PI2 := TAU

var age := 0.0
var _shards: Array[Dictionary] = []
var _smoke: Array[Dictionary] = []
var _embers: Array[Dictionary] = []
var _quality := 2


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	size_scale *= GameFeel.effect_size_scale()
	_quality = GameFeel.effect_quality
	_build_particles()
	queue_redraw()


func _process(delta: float) -> void:
	# Keep the short hit stop from freezing the impact's visual response.
	age += delta / maxf(Engine.time_scale, 0.05)
	if age >= LIFE:
		queue_free()
		return
	queue_redraw()


func _build_particles() -> void:
	var particle_scale := GameFeel.effect_particle_scale()
	var count := clampi(roundi(float(debris_count) * particle_scale), 3, 42)
	if GameFeel.reduced_motion:
		count = mini(count, 5)
	for i in range(count):
		var angle := TAU * float(i) / float(count) + randf_range(-0.24, 0.24)
		_shards.append({
			"angle": angle,
			"speed": randf_range(92.0, 245.0) * size_scale,
			"size": randf_range(2.4, 5.2) * size_scale,
			"spin": randf_range(-8.0, 8.0),
			"phase": randf_range(0.03, 0.13),
			"tint": randf_range(0.58, 1.0),
		})
	if _quality >= 1 and not GameFeel.reduced_motion:
		var smoke_count := clampi(4 + int(debris_count / 5), 5, 9)
		for i in range(smoke_count):
			_smoke.append({
				"angle": TAU * float(i) / float(smoke_count) + randf_range(-0.3, 0.3),
				"speed": randf_range(40.0, 92.0) * size_scale,
				"radius": randf_range(10.0, 18.0) * size_scale,
				"phase": randf_range(0.09, 0.17),
			})
		var ember_count := clampi(6 + int(debris_count / 3), 8, 16)
		for i in range(ember_count):
			var angle := randf() * TAU
			_embers.append({
				"angle": angle,
				"speed": randf_range(115.0, 275.0) * size_scale,
				"phase": randf_range(0.1, 0.2),
				"length": randf_range(8.0, 16.0) * size_scale,
			})


func _draw() -> void:
	var p := clampf(age / LIFE, 0.0, 1.0)
	var hot := Color(1.0, 0.91, 0.63).lerp(color.lightened(0.35), 0.42)
	_draw_smoke(p)
	_draw_fireball(p)
	_draw_rays(p, hot)
	_draw_ring(p, hot)
	_draw_shards(p)
	_draw_embers(p, hot)
	_draw_core(p, hot)


func _draw_smoke(p: float) -> void:
	for puff in _smoke:
		var phase: float = puff.phase
		if age < phase or age > 0.72:
			continue
		var t := clampf((age - phase) / 0.55, 0.0, 1.0)
		var angle: float = puff.angle
		var travel := Vector2.from_angle(angle) * float(puff.speed) * t
		travel.y -= 10.0 * size_scale * t
		var alpha := 0.23 * (1.0 - t) * (0.65 + 0.35 * sin(t * PI))
		var radius: float = float(puff.radius) * lerpf(0.55, 1.45, t)
		draw_circle(travel, radius, Color(0.13, 0.20, 0.29, alpha))
	if p > 0.9:
		return


func _draw_fireball(p: float) -> void:
	if _quality < 1 or p > 0.39:
		return
	var t := p / 0.39
	var radius := size_scale * (8.0 + 34.0 * (1.0 - exp(-t * 8.0)))
	var alpha := (1.0 - t) * 0.48
	draw_circle(Vector2.ZERO, radius, Color(color, alpha))
	draw_circle(Vector2.ZERO, radius * 0.62, Color(1.0, 0.39, 0.12, alpha * 0.72))


func _draw_rays(p: float, hot: Color) -> void:
	if _quality < 2 or GameFeel.reduced_motion or p > 0.35:
		return
	var t := p / 0.35
	var count := 12 + int(debris_count / 2)
	for i in range(count):
		var angle := TAU * float(i) / float(count) + 0.06 * sin(float(i) * 4.17)
		var start := Vector2.from_angle(angle) * (8.0 + 16.0 * t) * size_scale
		var finish := Vector2.from_angle(angle) * (35.0 + 64.0 * t) * size_scale
		var side := Vector2.from_angle(angle + PI * 0.5) * (1.1 + 2.0 * (1.0 - t)) * size_scale
		var alpha := 0.72 * (1.0 - t)
		draw_colored_polygon(PackedVector2Array([start - side, finish, start + side]), Color(hot, alpha))


func _draw_ring(p: float, hot: Color) -> void:
	if _quality < 1 or GameFeel.reduced_motion or p > 0.46:
		return
	var t := p / 0.46
	var radius := (13.0 + 114.0 * (1.0 - pow(1.0 - t, 2.5))) * size_scale
	var alpha := 0.9 * (1.0 - t)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(hot, alpha), maxf(1.0, (5.0 - t * 4.0) * size_scale), true)
	if _quality >= 2 and t < 0.58:
		var inner := radius * 0.72
		draw_arc(Vector2.ZERO, inner, 0.0, TAU, 40, Color(color.lightened(0.3), alpha * 0.38), maxf(1.0, 2.0 * size_scale), true)


func _draw_shards(p: float) -> void:
	for shard in _shards:
		var phase: float = shard.phase
		if age < phase or age > 0.68:
			continue
		var t := clampf((age - phase) / 0.55, 0.0, 1.0)
		var angle: float = shard.angle
		var direction := Vector2.from_angle(angle)
		var distance := float(shard.speed) * (t - t * t * 0.30)
		var center := direction * distance + Vector2(0.0, 48.0 * size_scale * t * t)
		var radius: float = float(shard.size) * lerpf(1.0, 0.48, t)
		var spin: float = shard.spin
		var tangent := direction.rotated(PI * 0.5) * radius * 0.56
		var tip := direction.rotated(spin * t) * radius * 1.6
		var alpha := 1.0 - t * 0.84
		var shard_color := color.lightened(0.15 + float(shard.tint) * 0.45)
		draw_colored_polygon(PackedVector2Array([center - tangent, center + tip, center + tangent, center - tip * 0.55]), Color(shard_color, alpha))


func _draw_embers(p: float, hot: Color) -> void:
	for ember in _embers:
		var phase: float = ember.phase
		if age < phase or age > 0.69:
			continue
		var t := clampf((age - phase) / 0.52, 0.0, 1.0)
		var angle: float = ember.angle
		var direction := Vector2.from_angle(angle)
		var start := direction * float(ember.speed) * t
		start.y += 30.0 * size_scale * t * t
		var finish := start - direction * float(ember.length) * (1.0 - t * 0.68)
		draw_line(finish, start, Color(hot, 1.0 - t), maxf(1.0, 2.2 * size_scale * (1.0 - t * 0.6)), true)


func _draw_core(p: float, hot: Color) -> void:
	var in_time := 0.16 if not GameFeel.reduced_motion else 0.11
	if age > in_time:
		return
	var t := age / in_time
	var radius := size_scale * lerpf(3.0, 31.0 if not GameFeel.reduced_motion else 20.0, 1.0 - pow(1.0 - t, 2.0))
	var alpha := 0.98 * (1.0 - t * 0.92)
	draw_circle(Vector2.ZERO, radius * 1.5, Color(color.lightened(0.4), alpha * 0.22))
	draw_circle(Vector2.ZERO, radius, Color(hot, alpha))
	draw_circle(Vector2.ZERO, radius * 0.42, Color(1.0, 0.99, 0.84, alpha))
