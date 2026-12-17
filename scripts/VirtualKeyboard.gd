extends Control

## 左栏底部的虚拟键盘 + 指法提示。
##
## 目标用户是「键盘还摸不熟」的小朋友：他不只知道要敲 A，还得知道 A 在键盘哪一格、
## 该用哪根手指。所以这张键盘做三件事：
##   1. **下一个要按的键会亮起来**（多个候选词首字母不同就一起亮，和场上的前缀匹配一致）
##   2. **每个键按手指上色**：左手暖色系（红→橙→黄→绿）、右手冷色系（蓝→靛→紫→粉），
##      同一根手指管的键颜色相同，孩子一眼看到「这几个键归同一根手指」
##   3. **home row（ASDFJKL）加粗下边**，F / J 带一个小圆点（就是真键盘上的凸起）
## 敲下去的瞬间键会闪一下：白 = 敲对，红 = 敲错，比只看输入框直观。

const ROWS := ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]
const HOME_ROW := "ASDFJKL"
const BUMP_KEYS := "FJ"

## 指法配色：左手 小指→食指 暖色（红橙黄绿），右手 食指→小指 冷色（蓝靛紫青）
const FINGER_COLORS := {
	"L1": Color(1.00, 0.50, 0.50),   # 左小指 红
	"L2": Color(1.00, 0.65, 0.28),   # 左无名 橙
	"L3": Color(1.00, 0.85, 0.30),   # 左中指 黄
	"L4": Color(0.64, 0.88, 0.30),   # 左食指 黄绿
	"R4": Color(0.30, 0.66, 0.98),   # 右食指 蓝
	"R3": Color(0.46, 0.54, 0.98),   # 右中指 靛
	"R2": Color(0.72, 0.56, 0.98),   # 右无名 紫
	"R1": Color(0.42, 0.84, 0.94),   # 右小指 青
}

const FINGER_OF := {
	"Q": "L1", "A": "L1", "Z": "L1",
	"W": "L2", "S": "L2", "X": "L2",
	"E": "L3", "D": "L3", "C": "L3",
	"R": "L4", "F": "L4", "V": "L4", "T": "L4", "G": "L4", "B": "L4",
	"Y": "R4", "H": "R4", "N": "R4", "U": "R4", "J": "R4", "M": "R4",
	"I": "R3", "K": "R3",
	"O": "R2", "L": "R2",
	"P": "R1",
}

const KEY_W := 40.0
const KEY_H := 40.0
const KEY_SEP := 4
const IDLE_ALPHA := 0.16
const IDLE_BORDER_ALPHA := 0.55
const LIT_ALPHA := 0.94

var _board: Panel
var _title: Label
var _keys: Dictionary = {}     # "A" -> {panel, style, label, color, flash, home}
var _expected: Array = []
var _built := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_refresh()


func _build() -> void:
	if _built:
		return
	_built = true
	_board = Panel.new()
	_board.name = "Board"
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.set_anchors_preset(Control.PRESET_FULL_RECT)
	_board.offset_left = 0.0
	_board.offset_top = 0.0
	_board.offset_right = 0.0
	_board.offset_bottom = 0.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.065, 0.085, 0.88)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.30, 0.37, 0.47, 0.80)
	_board.add_theme_stylebox_override("panel", sb)
	add_child(_board)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = 8.0
	box.offset_top = 5.0
	box.offset_right = -8.0
	box.offset_bottom = -5.0
	box.add_theme_constant_override("separation", 3)
	_board.add_child(box)

	_title = Label.new()
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_size_override("font_size", 14)
	_title.add_theme_color_override("font_color", Color(0.74, 0.84, 0.94))
	box.add_child(_title)

	for row in ROWS:
		var row_box := HBoxContainer.new()
		row_box.alignment = BoxContainer.ALIGNMENT_CENTER
		row_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_box.add_theme_constant_override("separation", KEY_SEP)
		box.add_child(row_box)
		for ch in row:
			row_box.add_child(_make_key(ch))

	var legend := Label.new()
	legend.text = "同色＝同一根手指　左：红橙黄绿　右：蓝靛紫青"
	legend.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	legend.add_theme_font_size_override("font_size", 11)
	legend.add_theme_color_override("font_color", Color(0.56, 0.62, 0.72))
	box.add_child(legend)


func _make_key(ch: String) -> Panel:
	var color: Color = FINGER_COLORS.get(String(FINGER_OF.get(ch, "L1")), Color(0.7, 0.7, 0.7))
	var panel := Panel.new()
	panel.name = "Key_" + ch
	panel.custom_minimum_size = Vector2(KEY_W, KEY_H)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)

	# 敲下时的闪光层：画在字母下面，闪的时候字母还看得见
	var flash := ColorRect.new()
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.offset_left = 0.0
	flash.offset_top = 0.0
	flash.offset_right = 0.0
	flash.offset_bottom = 0.0
	flash.color = Color(1.0, 1.0, 1.0, 0.0)
	panel.add_child(flash)

	var label := Label.new()
	label.text = ch
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 0.0
	label.offset_top = 0.0
	label.offset_right = 0.0
	label.offset_bottom = 0.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	panel.add_child(label)

	if BUMP_KEYS.contains(ch):
		# 真键盘上 F / J 有凸起，靠摸也能找到 home row
		var bump := Label.new()
		bump.text = "•"
		bump.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bump.anchor_left = 0.0
		bump.anchor_right = 1.0
		bump.anchor_top = 1.0
		bump.anchor_bottom = 1.0
		bump.offset_top = -15.0
		bump.offset_bottom = -3.0
		bump.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		bump.add_theme_font_size_override("font_size", 10)
		panel.add_child(bump)

	_keys[ch] = {
		"panel": panel,
		"style": style,
		"label": label,
		"flash": flash,
		"color": color,
		"home": HOME_ROW.contains(ch),
	}
	return panel


## 接下来该按哪些键（大写字母数组）。空数组 = 现在没有可敲的键，键盘回到待机外观。
func set_expected(letters: Array) -> void:
	_build()
	var wanted: Array = []
	for letter in letters:
		var ch := String(letter).to_upper()
		if _keys.has(ch) and not wanted.has(ch):
			wanted.append(ch)
	if wanted == _expected:
		return
	var previous: Array = _expected
	_expected = wanted
	_refresh()
	for ch in wanted:
		if not previous.has(ch):
			_bounce(ch)


func _refresh() -> void:
	for ch in _keys.keys():
		_style_key(ch, _expected.has(ch))
	_refresh_title()


func _style_key(ch: String, lit: bool) -> void:
	var entry: Dictionary = _keys[ch]
	var style: StyleBoxFlat = entry.style
	var label: Label = entry.label
	var color: Color = entry.color
	var home: bool = entry.home
	style.set_border_width_all(2 if lit else 1)
	if home:
		style.border_width_bottom = 5 if lit else 4
	if lit:
		style.bg_color = Color(color.r, color.g, color.b, LIT_ALPHA)
		style.border_color = Color(1.0, 1.0, 1.0, 0.95)
		label.add_theme_color_override("font_color", Color(0.05, 0.06, 0.09))
	else:
		style.bg_color = Color(color.r, color.g, color.b, IDLE_ALPHA)
		style.border_color = Color(color.r, color.g, color.b, IDLE_BORDER_ALPHA)
		label.add_theme_color_override("font_color", color.lightened(0.35))


func _refresh_title() -> void:
	if _title == null:
		return
	if _expected.is_empty():
		_title.text = "指法键盘 · 等词出现"
		return
	var parts := PackedStringArray()
	for ch in _expected:
		parts.append(String(ch))
	_title.text = "下一个要按：%s" % " / ".join(parts)


func _bounce(ch: String) -> void:
	if not _keys.has(ch):
		return
	var panel: Panel = _keys[ch].panel
	panel.pivot_offset = Vector2(KEY_W, KEY_H) * 0.5
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	panel.scale = Vector2(1.14, 1.14)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.16)


## 敲下去的那一下闪一下键：对了白闪，错了红闪。
## （只给反馈，不改高亮状态 —— 高亮永远由 set_expected 说了算）
func flash(letter: String, correct: bool) -> void:
	var ch := String(letter).to_upper()
	if not _keys.has(ch):
		return
	var rect: ColorRect = _keys[ch].flash
	rect.color = Color(1.0, 1.0, 1.0) if correct else Color(1.0, 0.25, 0.25)
	rect.modulate.a = 0.55
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(rect, "modulate:a", 0.0, 0.18)


## --- 下面几个是给测试用的只读查询 ---

func key_count() -> int:
	return _keys.size()


## 每个键该用哪根手指（跟着色表对得上）
func fingerprint() -> Dictionary:
	var out := {}
	for ch in _keys.keys():
		out[ch] = String(FINGER_OF.get(ch, ""))
	return out


func key_color(ch: String) -> Color:
	if not _keys.has(ch):
		return Color(0, 0, 0, 0)
	return _keys[ch].color


func is_lit(ch: String) -> bool:
	return _expected.has(String(ch).to_upper())


func highlighted() -> Array:
	return _expected.duplicate()


func home_row_keys() -> Array:
	var out: Array = []
	for ch in _keys.keys():
		if bool(_keys[ch].home):
			out.append(ch)
	out.sort()
	return out


func title_text() -> String:
	return "" if _title == null else _title.text


## 测试用：这一格闪光层当前的透明度 / 颜色（敲键反馈有没有真的打出去）
func flash_alpha(ch: String) -> float:
	var key := String(ch).to_upper()
	if not _keys.has(key):
		return 0.0
	return (_keys[key].flash as ColorRect).modulate.a


func flash_color(ch: String) -> Color:
	var key := String(ch).to_upper()
	if not _keys.has(key):
		return Color(0, 0, 0, 0)
	return (_keys[key].flash as ColorRect).color
