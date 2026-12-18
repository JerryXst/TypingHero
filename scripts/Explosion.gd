extends Node2D

## 击杀爆炸：三层叠加，全部程序生成，不需要任何贴图。
##   1) 中心闪光（现有星形贴图缩放淡出）
##   2) 冲击波环（Line2D 画圆环，向外扩散变淡）
##   3) 碎片（小圆点向外飞散、受重力、逐渐变小）
## 靠这三层，一个纯色小圆点也能炸得像回事。

var color: Color = Color(1.0, 0.6, 0.3)
var size_scale: float = 1.0
## 由 Enemy 调用：层级越高，碎片越多越亮
var debris_count: int = 12

const STAR_TEX := preload("res://assets/icon_explosion.svg")


func _ready() -> void:
	_burst_flash()
	_burst_ring()
	_burst_debris()
	# 所有子动画跑完自己清理。ignore_time_scale：顿帧期间爆炸照常播，
	# 否则世界暂停时爆炸也被拖慢，那一瞬的「砰」就没了
	var life := create_tween()
	life.set_ignore_time_scale(true)
	life.tween_interval(0.65)
	life.tween_callback(queue_free)


## 1) 中心闪光：星形贴图快速放大 + 淡出
func _burst_flash() -> void:
	var star := Sprite2D.new()
	star.texture = STAR_TEX
	star.modulate = color
	star.scale = Vector2(0.15, 0.15) * size_scale
	add_child(star)
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(star, "scale", Vector2(1.15, 1.15) * size_scale, 0.34) \
		.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(star, "modulate:a", 0.0, 0.34).set_delay(0.06)


## 2) 冲击波环：一圈线快速向外扩，同时变细变淡
func _burst_ring() -> void:
	var ring := Line2D.new()
	ring.width = 4.0 * size_scale
	ring.default_color = color
	ring.z_index = 1
	var segments := 28
	for i in range(segments + 1):
		var a := TAU * float(i) / float(segments)
		ring.add_point(Vector2(cos(a), sin(a)) * 12.0 * size_scale)
	add_child(ring)

	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	# 逐点放大圆环：用 scale 最简单，也够看
	tw.tween_property(ring, "scale", Vector2(5.0, 5.0) * size_scale, 0.34) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "width", 0.5, 0.32)
	tw.tween_property(ring, "modulate:a", 0.0, 0.32).set_delay(0.1)


## 3) 碎片：小圆点向四周飞散，带一点重力和阻力
func _burst_debris() -> void:
	for i in range(debris_count):
		var d := _make_dot(randf_range(2.0, 4.0) * size_scale, color.lightened(randf_range(0.0, 0.35)))
		add_child(d)
		var angle := randf() * TAU
		var dist := randf_range(34.0, 80.0) * size_scale
		var target := Vector2(cos(angle), sin(angle)) * dist
		# 加一点向下的重力感
		target.y += randf_range(6.0, 22.0)
		var dur := randf_range(0.26, 0.46)
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.set_parallel(true)
		tw.tween_property(d, "position", target, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(d, "scale", Vector2(0.15, 0.15), dur)
		tw.tween_property(d, "modulate:a", 0.0, dur).set_delay(dur * 0.35)


## 碎甲沿不同角度弹出。
func _make_dot(radius: float, c: Color) -> Polygon2D:
	var poly := Polygon2D.new()
	poly.polygon = PackedVector2Array([Vector2(-2,-1),Vector2(2,-0.6),Vector2(0.6,1.5)])
	poly.scale = Vector2.ONE * radius
	poly.rotation = randf() * TAU
	create_tween().tween_property(poly, "rotation", poly.rotation + PI, 0.32)
	poly.color = c
	return poly
