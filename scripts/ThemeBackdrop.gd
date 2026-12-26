extends Control

## 战场背景：主题关卡换个「舞台」。
##
## 只在战场（MiddlePanel）里画，不碰左右两栏的 UI：
##   1. 上下渐变的背景色（每个主题一套配色）
##   2. 底部一条「地平线」：敌人走到这里就漏了，孩子看得见底线在哪
##   3. 主题相关的小装饰 emoji 慢慢往下飘（低透明度，只是氛围，不抢单词）
## 主线关卡（run_theme 为空）走 BASE 样式：灰底 + 没有装饰，和改版前看起来一样。

const ThemeStage = preload("res://scripts/ThemeStage.gd")

const DECOR_ALPHA := 0.16
const DECOR_SIZES := [30.0, 44.0, 36.0, 52.0, 28.0, 40.0, 48.0, 34.0]
const DECOR_SPEEDS := [22.0, 34.0, 26.0, 46.0, 20.0, 30.0, 40.0, 24.0]
const GROUND_H := 16.0

var theme_key: String = ""

var _grad: TextureRect
var _ground: ColorRect
var _ground_line: ColorRect
var _decor_layer: Control
var _decor: Array = []
var _style: Dictionary = {}
var _nebula_material: ShaderMaterial
var _nebula_clock := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = 0.0
	offset_top = 0.0
	offset_right = 0.0
	offset_bottom = 0.0
	_build()
	_apply_style()
	resized.connect(_layout)


func _build() -> void:
	if _grad != null:
		return
	_grad = TextureRect.new()
	_grad.name = "Gradient"
	_grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_grad.offset_left = 0.0
	_grad.offset_top = 0.0
	_grad.offset_right = 0.0
	_grad.offset_bottom = 0.0
	_grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_grad.stretch_mode = TextureRect.STRETCH_SCALE
	_nebula_material = ShaderMaterial.new()
	_nebula_material.shader = preload("res://assets/shaders/nebula.gdshader")
	_grad.material = _nebula_material
	add_child(_grad)

	_decor_layer = Control.new()
	_decor_layer.name = "Decor"
	_decor_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_decor_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_decor_layer.offset_left = 0.0
	_decor_layer.offset_top = 0.0
	_decor_layer.offset_right = 0.0
	_decor_layer.offset_bottom = 0.0
	add_child(_decor_layer)

	# 底线先画在装饰之上：装饰飘到底部也不会盖住「走到哪就漏了」这条线
	_ground = ColorRect.new()
	_ground.name = "Ground"
	_ground.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.anchor_left = 0.0
	_ground.anchor_right = 1.0
	_ground.anchor_top = 1.0
	_ground.anchor_bottom = 1.0
	_ground.offset_top = -GROUND_H
	_ground.offset_bottom = 0.0
	add_child(_ground)

	_ground_line = ColorRect.new()
	_ground_line.name = "GroundLine"
	_ground_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground_line.anchor_left = 0.0
	_ground_line.anchor_right = 1.0
	_ground_line.anchor_top = 1.0
	_ground_line.anchor_bottom = 1.0
	_ground_line.offset_top = -GROUND_H - 2.0
	_ground_line.offset_bottom = -GROUND_H
	add_child(_ground_line)


## 换舞台（"" = 主线关卡）。每次开局调一次，立刻生效。
## 注意：不能叫 set_theme —— Control 自己有个 set_theme(Theme) 会被覆盖。
func set_stage(key: String) -> void:
	theme_key = String(key).strip_edges()
	_build()
	_apply_style()


func _apply_style() -> void:
	_build()
	_style = ThemeStage.style_for(theme_key)
	_apply_gradient()
	_ground.color = _style.ground
	_ground_line.color = Color(_style.accent, 0.55)
	_rebuild_decor()


func _apply_gradient() -> void:
	if _nebula_material != null:
		_nebula_material.set_shader_parameter("nebula_tint", _style.accent)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([_style.bg_top, _style.bg_bottom])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 128
	tex.fill_from = Vector2(0.0, 0.0)
	tex.fill_to = Vector2(0.0, 1.0)
	_grad.texture = tex


func _rebuild_decor() -> void:
	for child in _decor_layer.get_children():
		child.queue_free()
	_decor.clear()
	var icons: Array = _style.decor
	if icons.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(theme_key) + 20240613
	for i in icons.size():
		var label := Label.new()
		label.text = String(icons[i])
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.modulate = Color(1.0, 1.0, 1.0, DECOR_ALPHA)
		var font_size: int = int(DECOR_SIZES[i % DECOR_SIZES.size()])
		label.add_theme_font_size_override("font_size", font_size)
		_decor_layer.add_child(label)
		_decor.append({
			"label": label,
			"x_frac": rng.randf_range(0.04, 0.94),
			"y": rng.randf_range(-200.0, 900.0),
			"speed": float(DECOR_SPEEDS[i % DECOR_SPEEDS.size()]),
		})
	_layout()


func _layout() -> void:
	if _decor.is_empty():
		return
	var w: float = maxf(size.x, 1.0)
	for item in _decor:
		var label: Label = item.label
		label.position = Vector2(w * float(item.x_frac), float(item.y))


func _process(delta: float) -> void:
	_nebula_clock += delta
	if _nebula_material != null:
		_nebula_material.set_shader_parameter("clock", _nebula_clock)
	if _decor.is_empty() or not Global.is_game_active:
		return
	var h: float = maxf(size.y, 1.0)
	for item in _decor:
		var label: Label = item.label
		item.y = float(item.y) + float(item.speed) * delta
		if float(item.y) > h + 60.0:
			item.y = -80.0
		label.position = Vector2(maxf(size.x, 1.0) * float(item.x_frac), float(item.y))


## 测试用：当前在飘的装饰数量
func decor_count() -> int:
	return _decor.size()


## 测试用：背景是否已经换成这个主题的样式
func current_style() -> Dictionary:
	return _style
