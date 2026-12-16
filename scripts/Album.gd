extends Control

## 单词图鉴墙。
##
## 按主题分节展示全库单词收集状态：
##   * 从没见过  -> ❓ · · ·（中文可以先猜）
##   * 练过没掌握 -> 图 + 词，边框琥珀色
##   * 已掌握    -> 图 + 词 + ★，边框金色
## 为适配 4000+ 词全学段词库，支持学段筛选（全部/小学/初中/高中）与单节分页，
## 避免一次渲染数千张卡片导致卡顿。

signal theme_challenge_requested(theme_key: String)
signal album_closed

const COLUMNS := 6
const MIN_COLUMNS := 6
const MAX_COLUMNS := 12
const TILE_SIZE := Vector2(118, 104)
const PAGE_SIZE := 72

const COLOR_BG := Color(0.04, 0.05, 0.07, 1.0)
const COLOR_TILE_LOCKED := Color(0.10, 0.11, 0.14, 1.0)
const COLOR_TILE_LEARNING := Color(0.13, 0.15, 0.19, 1.0)
const COLOR_TILE_MASTERED := Color(0.13, 0.20, 0.16, 1.0)
const COLOR_BORDER_LOCKED := Color(0.22, 0.24, 0.30, 1.0)
const COLOR_BORDER_LEARNING := Color(0.72, 0.56, 0.20, 1.0)
const COLOR_BORDER_MASTERED := Color(0.98, 0.82, 0.28, 1.0)

var _list: VBoxContainer
var _summary: Label
var _scroll: ScrollContainer
var _built := false
var _visible_sections: Array = []
var _stage_filter: String = "all"
var _expanded_theme: String = "animal"
var _theme_page: Dictionary = {}   # theme_key -> int (0-based)
var _stage_buttons: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 60
	visible = false
	_build()
	if not resized.is_connected(_on_resized):
		resized.connect(_on_resized)


func _on_resized() -> void:
	if visible:
		_update_columns()


# ---------------------------------------------------------------- public API

func open() -> void:
	if not _built:
		_build()
	refresh()
	visible = true
	move_to_front()
	if _scroll != null:
		_scroll.scroll_vertical = 0


func close() -> void:
	if not visible:
		return
	visible = false
	album_closed.emit()


func is_open() -> bool:
	return visible


func set_stage_filter(stage: String) -> void:
	_stage_filter = stage
	_theme_page.clear()
	refresh()


func expand_theme(theme_key: String) -> void:
	_expanded_theme = theme_key
	refresh()


func refresh() -> void:
	if not _built:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	for k in _stage_buttons.keys():
		(_stage_buttons[k] as Button).disabled = (String(k) == _stage_filter)

	_visible_sections = WordBank.album_sections(_stage_filter)
	var total := 0
	var mastered := 0
	for section in _visible_sections:
		total += int(section.total)
		mastered += int(section.mastered)
		_list.add_child(_build_section(section))
	if _summary != null:
		var percent := 0
		if total > 0:
			percent = int(round(100.0 * float(mastered) / float(total)))
		_summary.text = "已掌握 %d / %d（%d%%）" % [mastered, total, percent]
	_update_columns()


func _update_columns() -> void:
	if _list == null:
		return
	var cols := int((size.x - 78.0) / (TILE_SIZE.x + 8.0))
	cols = clampi(cols, MIN_COLUMNS, MAX_COLUMNS)
	for section in _list.get_children():
		for child in section.get_children():
			if child is GridContainer:
				child.columns = cols


func section_count() -> int:
	return _visible_sections.size()


# ---------------------------------------------------------------- build

func _build() -> void:
	if _built:
		return
	_built = true
	var bg := ColorRect.new()
	bg.color = COLOR_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 26)
	margin.add_theme_constant_override("margin_right", 26)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	root.add_child(_build_header())
	root.add_child(_build_filter_bar())

	var hint := _label("打对 %d 次就把这个词收进图鉴　·　❓ 没见过　·　黄框已练过　·　★ 已掌握　·　点主题行展开词卡，点「挑战」只练这个主题" % WordBank.mastery_streak_value(), 13, Color(0.62, 0.68, 0.76))
	root.add_child(hint)

	_scroll = ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(_scroll)

	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 14)
	_scroll.add_child(_list)


func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)

	var title := _label("📚 单词图鉴", 24, Color(1.0, 0.92, 0.62))
	row.add_child(title)

	_summary = _label("", 16, Color(0.78, 0.88, 1.0))
	_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_summary)

	var close_btn := Button.new()
	close_btn.text = "关闭 (Esc)"
	close_btn.add_theme_font_size_override("font_size", 15)
	close_btn.pressed.connect(close)
	row.add_child(close_btn)
	return row


func _build_filter_bar() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.add_child(_label("学段筛选：", 14, Color(0.78, 0.84, 0.94)))
	for st in [["all", "全部"], ["primary", "小学"], ["junior", "初中"], ["senior", "高中"]]:
		var btn := Button.new()
		btn.text = st[1]
		btn.add_theme_font_size_override("font_size", 13)
		btn.pressed.connect(set_stage_filter.bind(st[0]))
		row.add_child(btn)
		_stage_buttons[st[0]] = btn
	return row


func _build_section(section: Dictionary) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	var key := String(section.key)
	var is_expanded := (key == _expanded_theme)

	var toggle_btn := Button.new()
	toggle_btn.text = "%s %s %s" % ["▼" if is_expanded else "▶", String(section.icon), String(section.cn)]
	toggle_btn.add_theme_font_size_override("font_size", 17)
	toggle_btn.pressed.connect(_on_toggle_section.bind(key))
	head.add_child(toggle_btn)

	var best := int(section.best)
	var detail_text := "已收集 %d / %d　已掌握 %d" % [int(section.seen), int(section.total), int(section.mastered)]
	if best > 0:
		detail_text += "　最高分 %d" % best
	var detail := _label(detail_text, 14, Color(0.66, 0.76, 0.9))
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(detail)

	var challenge := Button.new()
	challenge.text = "挑战 %s" % String(section.cn)
	challenge.add_theme_font_size_override("font_size", 14)
	challenge.pressed.connect(_on_challenge_pressed.bind(key))
	head.add_child(challenge)
	box.add_child(head)

	if is_expanded:
		var all_words: Array = section.words
		var total_pages := maxi(1, int(ceil(float(all_words.size()) / float(PAGE_SIZE))))
		var page := clampi(int(_theme_page.get(key, 0)), 0, total_pages - 1)
		_theme_page[key] = page

		var start_idx := page * PAGE_SIZE
		var end_idx := mini(start_idx + PAGE_SIZE, all_words.size())

		if total_pages > 1:
			var pager := HBoxContainer.new()
			pager.add_theme_constant_override("separation", 10)
			var prev_btn := Button.new()
			prev_btn.text = "◀ 上一页"
			prev_btn.disabled = (page <= 0)
			prev_btn.pressed.connect(_on_change_page.bind(key, page - 1))
			pager.add_child(prev_btn)

			pager.add_child(_label("第 %d / %d 页（显示 %d-%d / %d 词）" % [
				page + 1, total_pages, start_idx + 1, end_idx, all_words.size()
			], 13, Color(0.75, 0.84, 0.95)))

			var next_btn := Button.new()
			next_btn.text = "下一页 ▶"
			next_btn.disabled = (page >= total_pages - 1)
			next_btn.pressed.connect(_on_change_page.bind(key, page + 1))
			pager.add_child(next_btn)
			box.add_child(pager)

		var grid := GridContainer.new()
		grid.columns = COLUMNS
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 8)
		for i in range(start_idx, end_idx):
			grid.add_child(_build_tile(all_words[i]))
		box.add_child(grid)

	return box


func _build_tile(tile: Dictionary) -> Control:
	var state := String(tile.state)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = TILE_SIZE
	panel.add_theme_stylebox_override("panel", _tile_style(state))
	panel.mouse_filter = Control.MOUSE_FILTER_PASS

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(box)

	var word := String(tile.w)
	var cn := String(tile.cn)
	var emoji := String(tile.get("e", ""))

	var top := _label("", 24, Color.WHITE)
	top.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var mid := _label("", 15 if word.length() >= 9 else 17, Color.WHITE)
	mid.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var bottom := _label("", 12, Color(0.72, 0.84, 0.98))
	bottom.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bottom.clip_text = true

	if state == "locked":
		top.text = "❓"
		top.modulate.a = 0.5
		mid.text = "· · ·"
		mid.add_theme_color_override("font_color", Color(0.52, 0.55, 0.62))
		bottom.text = cn
		bottom.modulate.a = 0.5
	elif state == "mastered":
		top.text = emoji if emoji != "" else "★"
		mid.text = word
		mid.add_theme_color_override("font_color", Color(1.0, 0.92, 0.55))
		bottom.text = "%s ★" % cn
		bottom.add_theme_color_override("font_color", Color(0.96, 0.86, 0.45))
	else:
		top.text = emoji if emoji != "" else "·"
		mid.text = word
		bottom.text = cn

	box.add_child(top)
	box.add_child(mid)
	box.add_child(bottom)
	panel.tooltip_text = "%s  %s" % [word, cn]
	return panel


func _tile_style(state: String) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(8)
	style.content_margin_left = 6
	style.content_margin_right = 6
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	if state == "mastered":
		style.bg_color = COLOR_TILE_MASTERED
		style.border_color = COLOR_BORDER_MASTERED
		style.set_border_width_all(2)
	elif state == "learning":
		style.bg_color = COLOR_TILE_LEARNING
		style.border_color = COLOR_BORDER_LEARNING
		style.set_border_width_all(1)
	else:
		style.bg_color = COLOR_TILE_LOCKED
		style.border_color = COLOR_BORDER_LOCKED
		style.set_border_width_all(1)
	return style


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	return label


# ---------------------------------------------------------------- input

func _on_toggle_section(theme_key: String) -> void:
	_expanded_theme = "" if _expanded_theme == theme_key else theme_key
	refresh()


func _on_change_page(theme_key: String, page: int) -> void:
	_theme_page[theme_key] = page
	refresh()


func _on_challenge_pressed(theme_key: String) -> void:
	theme_challenge_requested.emit(theme_key)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
