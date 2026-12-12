extends Node2D

## 全屏冲击波：BOSS 被击破（或被打掉一个词）时从它身上扩散出去的圆环。
##
## 为什么单独做一个节点：现有的 Explosion 是「一只小怪炸开」的量级（几十像素），
## BOSS 战需要的是「整个屏幕被推一下」——半径要盖过屏幕对角线，
## 而且要画在 HUD 之上，不能被战场裁掉。
##
## 全部用 draw_arc 现画，不需要任何贴图。

var color: Color = Color(1.0, 0.9, 0.5)
var radius: float = 1400.0
var duration: float = 0.75
## 同时扩散的环数（错开起跑，看起来像一圈圈往外推）
var ring_count: int = 3
var line_width: float = 10.0

var _time: float = 0.0


func _ready() -> void:
	add_to_group("shockwave")
	z_index = 60
	# 顿帧期间也照常播：不然「砰」的那一下被拖慢，等于没有
	process_mode = Node.PROCESS_MODE_ALWAYS


## 由 Enemy / UI 调用。先 add_child 再 setup，_ready 已经跑过。
func setup(center: Vector2, ring_color: Color, max_radius: float, life: float = 0.75, rings: int = 3) -> void:
	global_position = center
	color = ring_color
	radius = max_radius
	duration = maxf(life, 0.05)
	ring_count = maxi(rings, 1)
	queue_redraw()


func _process(delta: float) -> void:
	# 用真实时间推进：Engine.time_scale 被顿帧压低时，冲击波不能跟着变慢
	_time += delta / maxf(Engine.time_scale, 0.01)
	queue_redraw()
	if _time >= duration:
		queue_free()


func _draw() -> void:
	var progress: float = clampf(_time / duration, 0.0, 1.0)
	for i in range(ring_count):
		# 每个环晚一点出发、稍小一点，形成层次
		var offset: float = float(i) * 0.14
		var t: float = clampf((progress - offset) / maxf(1.0 - offset, 0.01), 0.0, 1.0)
		if t <= 0.0:
			continue
		var r: float = radius * pow(t, 0.55)
		var fade: float = (1.0 - t) * (1.0 - t)
		var width: float = line_width * (1.0 - t) + 1.0
		var c := color
		c.a = fade * (0.9 - float(i) * 0.22)
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 72, c, maxf(width, 1.0), true)
