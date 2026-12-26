extends Control

## 词库选择、教学进度定位、规则配置与外部词库导入全屏面板。
## 全部代码构建，不依赖额外场景文件。

signal overlay_closed
signal start_curriculum_requested
signal unit_challenge_requested(book_id: String, unit_id: String)
signal unit_sentence_requested(book_id: String, unit_id: String)

const COLOR_BG := Color(0.04, 0.05, 0.08, 0.98)
const COLOR_CARD := Color(0.09, 0.11, 0.15, 1.0)
const COLOR_ACTIVE := Color(0.16, 0.28, 0.22, 1.0)
const COLOR_BORDER := Color(0.24, 0.28, 0.36, 1.0)
const COLOR_BORDER_ACTIVE := Color(0.36, 0.92, 0.62, 1.0)

var _built := false
var _active_tab: String = "curriculum"  # "curriculum" | "settings" | "import"
var _stage_view: String = "all"
var _selected_book_id: String = ""
var _selected_unit_id: String = ""
var _reset_confirm := false
var _sentence_units: Dictionary = {}
var _sentence_loaded := false

var _summary_label: Label
var _tab_buttons: Dictionary = {}
var _tab_panels: Dictionary = {}

# Tab 1: 教材与单元选择
var _source_option: OptionButton
var _stage_buttons: Dictionary = {}
var _books_list: VBoxContainer
var _units_list: VBoxContainer
var _words_list: VBoxContainer
var _unit_detail_title: Label
var _unit_detail_meta: Label
var _btn_set_and_start: Button
var _btn_set_only: Button
var _btn_unit_challenge: Button
var _btn_unit_sentence: Button
var _sentence_status: Label

# Tab 2: 规则配置
var _cfg_summary: Label
var _mode_buttons: Dictionary = {}
var _cfg_stage_buttons: Dictionary = {}
var _size_buttons: Dictionary = {}
var _streak_buttons: Dictionary = {}
var _review_buttons: Dictionary = {}
var _repeat_buttons: Dictionary = {}
var _reset_btn: Button

# Tab 3: 导入自定义词库
var _import_name_edit: LineEdit
var _import_text_edit: TextEdit
var _import_status_label: Label
var _custom_list: VBoxContainer
var _file_dialog: FileDialog


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 65
	visible = false
	_build()


func open(initial_tab: String = "") -> void:
	if not _built:
		_build()
	if initial_tab != "":
		_active_tab = initial_tab
	_reset_confirm = false
	_sync_selection_from_current()
	_refresh_all()
	visible = true
	move_to_front()


func close() -> void:
	if not visible:
		return
	visible = false
	if _sentence_status != null:
		_sentence_status.visible = false
	overlay_closed.emit()


func show_sentence_hint(msg: String) -> void:
	if _sentence_status != null:
		_sentence_status.text = msg
		_sentence_status.visible = msg != ""


func is_open() -> bool:
	return visible


func switch_tab(tab_key: String) -> void:
	_active_tab = tab_key
	_reset_confirm = false
	for k in _tab_panels.keys():
		(_tab_panels[k] as Control).visible = (k == tab_key)
	for k in _tab_buttons.keys():
		var btn: Button = _tab_buttons[k]
		btn.add_theme_stylebox_override("normal", _pill_style(k == tab_key))
	if tab_key == "curriculum":
		_refresh_curriculum_tab()
	elif tab_key == "settings":
		_refresh_settings_tab()
	elif tab_key == "import":
		_refresh_import_tab()


func _sync_selection_from_current() -> void:
	var p := WordBank.lesson_progress()
	if String(p.get("book_id", "")) != "":
		_selected_book_id = String(p.book_id)
		_selected_unit_id = String(p.unit_id)
	elif not WordBank.books.is_empty():
		var first_b: Dictionary = WordBank.books[0]
		_selected_book_id = String(first_b.id)
		var units: Array = first_b.get("units", [])
		_selected_unit_id = String(units[0].id) if not units.is_empty() else ""
	else:
		_selected_book_id = ""
		_selected_unit_id = ""


func _refresh_all() -> void:
	if not _built:
		return
	if _summary_label != null:
		_summary_label.text = WordBank.config_summary()
	switch_tab(_active_tab)


# ---------------------------------------------------------------- build UI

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
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)

	root.add_child(_build_header())
	root.add_child(_build_tab_bar())

	var body := Control.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	var t1 := _build_curriculum_tab()
	var t2 := _build_settings_tab()
	var t3 := _build_import_tab()
	_tab_panels = {"curriculum": t1, "settings": t2, "import": t3}
	for p in [t1, t2, t3]:
		p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		body.add_child(p)

	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.filters = PackedStringArray(["*.json,*.csv ; 词库文件 (JSON/CSV)", "*.json ; JSON 词库", "*.csv ; CSV 词库"])
	_file_dialog.file_selected.connect(_on_file_selected)
	add_child(_file_dialog)


func _build_header() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)

	var title := _label("📖 词库选择与教学配置", 24, Color(1.0, 0.92, 0.62))
	row.add_child(title)

	_summary_label = _label("", 15, Color(0.68, 0.88, 1.0))
	_summary_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_summary_label.clip_text = true
	row.add_child(_summary_label)

	var close_btn := Button.new()
	close_btn.text = "关闭 (Esc)"
	close_btn.add_theme_font_size_override("font_size", 15)
	close_btn.pressed.connect(close)
	row.add_child(close_btn)
	return row


func _build_tab_bar() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var defs := [
		["curriculum", "📚 教材与单元选择"],
		["settings", "⚙️ 规则配置"],
		["import", "📥 导入自定义词库"],
	]
	for d in defs:
		var btn := Button.new()
		btn.text = d[1]
		btn.add_theme_font_size_override("font_size", 15)
		btn.custom_minimum_size = Vector2(180, 36)
		btn.pressed.connect(switch_tab.bind(d[0]))
		row.add_child(btn)
		_tab_buttons[d[0]] = btn
	return row


# ---------------------------------------------------------------- Tab 1: Curriculum

func _build_curriculum_tab() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.add_child(_label("词库源：", 15, Color(0.82, 0.88, 0.96)))

	_source_option = OptionButton.new()
	_source_option.custom_minimum_size = Vector2(280, 34)
	_source_option.item_selected.connect(_on_source_option_selected)
	top.add_child(_source_option)

	top.add_child(_label("  学段：", 15, Color(0.82, 0.88, 0.96)))
	for st in [["all", "全部"], ["primary", "小学"], ["junior", "初中"], ["senior", "高中"]]:
		var btn := Button.new()
		btn.text = st[1]
		btn.custom_minimum_size = Vector2(72, 32)
		btn.pressed.connect(_on_stage_view_selected.bind(st[0]))
		top.add_child(btn)
		_stage_buttons[st[0]] = btn

	box.add_child(top)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	box.add_child(cols)

	# 左栏：分册
	var col_books := _make_panel_col("教材分册", 250)
	_books_list = col_books["list"]
	cols.add_child(col_books["root"])

	# 中栏：Unit
	var col_units := _make_panel_col("单元 (Unit)", 250)
	_units_list = col_units["list"]
	cols.add_child(col_units["root"])

	# 右栏：Unit 单词列表 + 操作按钮
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", _box_style())
	cols.add_child(right_panel)

	var right_vbox := VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 8)
	right_panel.add_child(right_vbox)

	_unit_detail_title = _label("请选择左侧教材与单元", 18, Color(1.0, 0.92, 0.62))
	right_vbox.add_child(_unit_detail_title)

	_unit_detail_meta = _label("", 13, Color(0.70, 0.80, 0.92))
	right_vbox.add_child(_unit_detail_meta)

	var words_scroll := ScrollContainer.new()
	words_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	words_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_vbox.add_child(words_scroll)

	_words_list = VBoxContainer.new()
	_words_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_words_list.add_theme_constant_override("separation", 4)
	words_scroll.add_child(_words_list)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 10)
	right_vbox.add_child(action_row)

	_btn_set_and_start = Button.new()
	_btn_set_and_start.text = "▶ 设为主线进度并开局"
	_btn_set_and_start.custom_minimum_size = Vector2(190, 38)
	_btn_set_and_start.pressed.connect(_on_set_and_start_pressed)
	action_row.add_child(_btn_set_and_start)

	_btn_set_only = Button.new()
	_btn_set_only.text = "定位到该单元"
	_btn_set_only.custom_minimum_size = Vector2(130, 38)
	_btn_set_only.pressed.connect(_on_set_only_pressed)
	action_row.add_child(_btn_set_only)

	_btn_unit_challenge = Button.new()
	_btn_unit_challenge.text = "🎯 只练本单元（自由挑战）"
	_btn_unit_challenge.custom_minimum_size = Vector2(200, 38)
	_btn_unit_challenge.pressed.connect(_on_unit_challenge_pressed)
	action_row.add_child(_btn_unit_challenge)

	var sentence_row := HBoxContainer.new()
	sentence_row.add_theme_constant_override("separation", 10)
	right_vbox.add_child(sentence_row)

	_btn_unit_sentence = Button.new()
	_btn_unit_sentence.text = "🧩 本单元句子关卡"
	_btn_unit_sentence.custom_minimum_size = Vector2(230, 38)
	_btn_unit_sentence.pressed.connect(_on_unit_sentence_pressed)
	sentence_row.add_child(_btn_unit_sentence)

	_sentence_status = _label("", 13, Color(1.0, 0.78, 0.45))
	_sentence_status.visible = false
	sentence_row.add_child(_sentence_status)

	return box


func _make_panel_col(title_text: String, min_width: float) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(min_width, 0)
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _box_style())

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	vbox.add_child(_label(title_text, 15, Color(0.84, 0.92, 1.0)))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)

	return {"root": panel, "list": list}


func _refresh_curriculum_tab() -> void:
	if _summary_label != null:
		_summary_label.text = WordBank.config_summary()
	_refresh_source_dropdown()
	for k in _stage_buttons.keys():
		(_stage_buttons[k] as Button).add_theme_stylebox_override("normal", _pill_style(k == _stage_view))

	_clear_children(_books_list)
	var filtered := WordBank.books_for_stage(_stage_view)
	if filtered.is_empty():
		filtered = WordBank.books_for_stage("all")
	var book_ids: Array[String] = []
	for b in filtered:
		book_ids.append(String(b.id))
	if not book_ids.has(_selected_book_id) and not filtered.is_empty():
		_selected_book_id = String(filtered[0].id)
		_selected_unit_id = ""

	for b in filtered:
		var bid := String(b.id)
		var prog := WordBank.book_progress(bid)
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "%s [%s]\n已掌握 %d/%d" % [String(b.name), String(b.stage_cn), int(prog.mastered), int(prog.total)]
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_stylebox_override("normal", _pill_style(bid == _selected_book_id))
		btn.pressed.connect(_on_book_selected.bind(bid))
		_books_list.add_child(btn)

	_refresh_units_column()


func _refresh_source_dropdown() -> void:
	_source_option.clear()
	var active_src := String(WordBank.get_config().get("source", "builtin"))
	_source_option.add_item("内置：人教版全套 (小学/初中/高中)")
	_source_option.set_item_metadata(0, "builtin")
	var selected_idx := 0

	var customs := WordBank.list_custom_banks()
	for c in customs:
		var idx := _source_option.item_count
		_source_option.add_item("自定义：%s (%d词)" % [String(c.name), int(c.word_count)])
		_source_option.set_item_metadata(idx, String(c.source))
		if String(c.source) == active_src:
			selected_idx = idx
	_source_option.select(selected_idx)


func _refresh_units_column() -> void:
	_clear_children(_units_list)
	var book := WordBank.get_book(_selected_book_id)
	if book.is_empty():
		_refresh_unit_detail()
		return
	var units: Array = book.get("units", [])
	var unit_ids: Array[String] = []
	for u in units:
		unit_ids.append(String(u.id))
	if not unit_ids.has(_selected_unit_id) and not units.is_empty():
		_selected_unit_id = String(units[0].id)

	for u in units:
		var uid := String(u.id)
		var prog := WordBank.unit_progress(_selected_book_id, uid)
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = "%s\n%d 词 · 已掌握 %d/%d" % [String(u.name), int(prog.total), int(prog.mastered), int(prog.total)]
		btn.add_theme_font_size_override("font_size", 13)
		btn.add_theme_stylebox_override("normal", _pill_style(uid == _selected_unit_id))
		btn.pressed.connect(_on_unit_selected.bind(uid))
		_units_list.add_child(btn)

	_refresh_unit_detail()


func _refresh_unit_detail() -> void:
	_clear_children(_words_list)
	var book := WordBank.get_book(_selected_book_id)
	var unit := WordBank.get_unit(_selected_book_id, _selected_unit_id)
	var has_target := not book.is_empty() and not unit.is_empty()
	_btn_set_and_start.disabled = not has_target
	_btn_set_only.disabled = not has_target
	_btn_unit_challenge.disabled = not has_target
	var sentence_count := _sentence_item_count(_selected_book_id, _selected_unit_id)
	_btn_unit_sentence.disabled = not has_target or sentence_count <= 0
	if sentence_count > 0:
		_btn_unit_sentence.text = "🧩 本单元句子关卡（%d 句）" % sentence_count
	else:
		_btn_unit_sentence.text = "🧩 本单元暂无句子关卡"

	if not has_target:
		_unit_detail_title.text = "当前词库没有可展示的教材单元"
		_unit_detail_meta.text = "总词数：%d" % WordBank.words.size()
		return

	var prog := WordBank.unit_progress(_selected_book_id, _selected_unit_id)
	_unit_detail_title.text = "%s · %s" % [String(book.name), String(unit.name)]
	var meta := "本单元 %d 词 · 已掌握 %d / %d" % [int(prog.total), int(prog.mastered), int(prog.total)]
	if int(prog.best) > 0:
		meta += " · 自由挑战最高 %d 分" % int(prog.best)
	_unit_detail_meta.text = meta

	var items := WordBank.unit_word_items(_selected_book_id, _selected_unit_id)
	for it in items:
		var w := String(it.w)
		var mastered := WordBank.is_mastered(w)
		var rec: Dictionary = WordBank.mastery.get(w, {})
		var mark := "★ 已掌握" if mastered else ("• 练过 %d 次" % int(rec.get("ok", 0)) if not rec.is_empty() else "· 未学")
		var color := Color(1.0, 0.90, 0.45) if mastered else (Color(0.68, 0.88, 1.0) if not rec.is_empty() else Color(0.76, 0.80, 0.86))
		var em := String(it.get("e", ""))
		var prefix := (em + " ") if em != "" else ""
		var row := _label("%s%-16s  %s   [%s]" % [prefix, w, String(it.cn), mark], 14, color)
		_words_list.add_child(row)


# ---------------------------------------------------------------- Tab 2: Settings

func _build_settings_tab() -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED

	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.add_theme_constant_override("separation", 14)
	scroll.add_child(root)

	_cfg_summary = _label("", 15, Color(0.62, 0.95, 0.72))
	root.add_child(_cfg_summary)

	root.add_child(_make_option_row("教学组织模式：", [
		["curriculum", "教材单元同步（按册/Unit 顺序）"],
		["length_tier", "词长阶梯模式（3→4→5→6+ 字母）"],
	], _mode_buttons, _on_mode_picked))

	root.add_child(_make_option_row("教材学段范围：", [
		["all", "全部学段（小学→高中）"],
		["primary", "仅小学"],
		["junior", "仅初中"],
		["senior", "仅高中"],
	], _cfg_stage_buttons, _on_cfg_stage_picked))

	root.add_child(_make_option_row("每小关单词数：", [
		["4", "4 词（超快节奏）"],
		["6", "6 词（推荐）"],
		["8", "8 词"],
		["10", "10 词"],
		["12", "12 词"],
	], _size_buttons, _on_size_picked))

	root.add_child(_make_option_row("掌握所需连对次数：", [
		["1", "1 次"],
		["2", "2 次"],
		["3", "3 次（推荐）"],
		["4", "4 次"],
		["5", "5 次（严格）"],
	], _streak_buttons, _on_streak_picked))

	root.add_child(_make_option_row("上一关复习词占比：", [
		["0.0", "关闭 (0%)"],
		["0.25", "轻度 (25%)"],
		["0.45", "标准 (45%)"],
		["0.75", "强化 (75%)"],
	], _review_buttons, _on_review_picked))

	root.add_child(_make_option_row("跨单元复现词处理：", [
		["true", "已掌握自动跳过（专注生词）"],
		["false", "随新单元重新巩固"],
	], _repeat_buttons, _on_repeat_picked))

	var danger_row := HBoxContainer.new()
	danger_row.add_theme_constant_override("separation", 14)
	danger_row.add_child(_label("进度管理：", 15, Color(0.86, 0.90, 0.96)))
	_reset_btn = Button.new()
	_reset_btn.text = "重置学习进度（保留配置）"
	_reset_btn.custom_minimum_size = Vector2(230, 36)
	_reset_btn.pressed.connect(_on_reset_progress_pressed)
	danger_row.add_child(_reset_btn)
	root.add_child(danger_row)

	return scroll


func _make_option_row(title_text: String, items: Array, store: Dictionary, handler: Callable) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box_style())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)

	var lbl := _label(title_text, 15, Color(0.88, 0.92, 0.98))
	lbl.custom_minimum_size = Vector2(180, 0)
	row.add_child(lbl)

	var wrap := HFlowContainer.new()
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrap.add_theme_constant_override("h_separation", 8)
	wrap.add_theme_constant_override("v_separation", 6)
	row.add_child(wrap)

	for item in items:
		var val := String(item[0])
		var btn := Button.new()
		btn.text = String(item[1])
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(handler.bind(val))
		wrap.add_child(btn)
		store[val] = btn

	return panel


func _refresh_settings_tab() -> void:
	var cfg := WordBank.get_config()
	if _cfg_summary != null:
		_cfg_summary.text = "当前生效：%s　·　总词数 %d · 共 %d 关" % [
			WordBank.config_summary(), WordBank.words.size(), WordBank.lesson_count()
		]

	_highlight_option_group(_mode_buttons, String(cfg.get("mode", "curriculum")))
	_highlight_option_group(_cfg_stage_buttons, String(cfg.get("stage_filter", "all")))
	_highlight_option_group(_size_buttons, str(int(cfg.get("lesson_size", 6))))
	_highlight_option_group(_streak_buttons, str(int(cfg.get("mastery_streak", 3))))

	var rev := float(cfg.get("review_weight", 0.45))
	var rev_key := "0.45"
	var best_diff := 99.0
	for k in _review_buttons.keys():
		var diff := absf(float(k) - rev)
		if diff < best_diff:
			best_diff = diff
			rev_key = k
	_highlight_option_group(_review_buttons, rev_key)
	_highlight_option_group(_repeat_buttons, "true" if bool(cfg.get("skip_mastered_repeats", true)) else "false")

	if _reset_btn != null:
		_reset_btn.text = "⚠️ 确认清空全部掌握进度？（再点一次）" if _reset_confirm else "重置学习进度（保留配置）"


func _highlight_option_group(group: Dictionary, active_key: String) -> void:
	for k in group.keys():
		(group[k] as Button).add_theme_stylebox_override("normal", _pill_style(String(k) == active_key))


# ---------------------------------------------------------------- Tab 3: Import

func _build_import_tab() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)

	var file_row := HBoxContainer.new()
	file_row.add_theme_constant_override("separation", 12)
	var file_btn := Button.new()
	file_btn.text = "📂 从本地选择 JSON / CSV 文件导入"
	file_btn.custom_minimum_size = Vector2(260, 38)
	file_btn.pressed.connect(func(): _file_dialog.popup_centered_ratio(0.65))
	file_row.add_child(file_btn)
	file_row.add_child(_label("支持 unit,en,zh 表头 CSV，或含 w/cn 的 JSON 数组", 13, Color(0.68, 0.78, 0.90)))
	root.add_child(file_row)

	var paste_panel := PanelContainer.new()
	paste_panel.add_theme_stylebox_override("panel", _box_style())
	root.add_child(paste_panel)

	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 8)
	paste_panel.add_child(pv)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	name_row.add_child(_label("词库名称：", 14, Color(0.86, 0.92, 0.98)))
	_import_name_edit = LineEdit.new()
	_import_name_edit.placeholder_text = "例如：四年级重点扩展"
	_import_name_edit.custom_minimum_size = Vector2(280, 32)
	name_row.add_child(_import_name_edit)

	var paste_btn := Button.new()
	paste_btn.text = "📥 解析下方文本并导入"
	paste_btn.custom_minimum_size = Vector2(200, 34)
	paste_btn.pressed.connect(_on_import_text_pressed)
	name_row.add_child(paste_btn)
	pv.add_child(name_row)

	_import_text_edit = TextEdit.new()
	_import_text_edit.custom_minimum_size = Vector2(0, 170)
	_import_text_edit.placeholder_text = "unit,en,zh\nUnit 1,apple,苹果\nUnit 1,banana,香蕉\nUnit 2,library,图书馆"
	pv.add_child(_import_text_edit)

	_import_status_label = _label("", 14, Color(0.62, 0.95, 0.72))
	pv.add_child(_import_status_label)

	root.add_child(_label("已导入的自定义词库：", 15, Color(1.0, 0.92, 0.62)))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_custom_list = VBoxContainer.new()
	_custom_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_custom_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_custom_list)

	return root


func _refresh_import_tab() -> void:
	_clear_children(_custom_list)
	var customs := WordBank.list_custom_banks()
	var active_src := String(WordBank.get_config().get("source", "builtin"))

	var builtin_row := HBoxContainer.new()
	builtin_row.add_theme_constant_override("separation", 10)
	builtin_row.add_child(_label("内置默认：人教版全套（小学/初中/高中）", 14, Color(0.82, 0.92, 1.0)))
	if active_src != "builtin":
		var use_builtin := Button.new()
		use_builtin.text = "切回内置词库"
		use_builtin.pressed.connect(_on_activate_source.bind("builtin"))
		builtin_row.add_child(use_builtin)
	else:
		builtin_row.add_child(_label("✅ 当前正在使用", 14, Color(0.45, 1.0, 0.65)))
	_custom_list.add_child(builtin_row)

	if customs.is_empty():
		_custom_list.add_child(_label("暂无自定义词库，可在上方选择文件或粘贴文本导入。", 13, Color(0.60, 0.66, 0.75)))
		return

	for c in customs:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _box_style())
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		panel.add_child(row)

		var src := String(c.source)
		var info := _label("%s · %d 词 · %d 册" % [String(c.name), int(c.word_count), int(c.book_count)], 14, Color.WHITE)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)

		if active_src == src:
			row.add_child(_label("✅ 使用中", 14, Color(0.45, 1.0, 0.65)))
		else:
			var use_btn := Button.new()
			use_btn.text = "启用"
			use_btn.pressed.connect(_on_activate_source.bind(src))
			row.add_child(use_btn)

		var del_btn := Button.new()
		del_btn.text = "删除"
		del_btn.pressed.connect(_on_delete_custom.bind(String(c.id)))
		row.add_child(del_btn)
		_custom_list.add_child(panel)


# ---------------------------------------------------------------- handlers

func _on_source_option_selected(idx: int) -> void:
	var src := String(_source_option.get_item_metadata(idx))
	WordBank.apply_config({"source": src})
	_sync_selection_from_current()
	_refresh_curriculum_tab()


func _on_stage_view_selected(stage: String) -> void:
	_stage_view = stage
	_refresh_curriculum_tab()


func _on_book_selected(book_id: String) -> void:
	_selected_book_id = book_id
	_selected_unit_id = ""
	_refresh_curriculum_tab()


func _on_unit_selected(unit_id: String) -> void:
	_selected_unit_id = unit_id
	_refresh_units_column()


func _on_set_and_start_pressed() -> void:
	if _selected_book_id == "":
		return
	WordBank.select_curriculum_target(_selected_book_id, _selected_unit_id)
	close()
	start_curriculum_requested.emit()


func _on_set_only_pressed() -> void:
	if _selected_book_id == "":
		return
	WordBank.select_curriculum_target(_selected_book_id, _selected_unit_id)
	_refresh_curriculum_tab()


func _on_unit_challenge_pressed() -> void:
	if _selected_book_id == "" or _selected_unit_id == "":
		return
	close()
	unit_challenge_requested.emit(_selected_book_id, _selected_unit_id)


func _on_mode_picked(val: String) -> void:
	WordBank.apply_config({"mode": val})
	_refresh_all()


func _on_cfg_stage_picked(val: String) -> void:
	WordBank.apply_config({"stage_filter": val})
	_refresh_all()


func _on_size_picked(val: String) -> void:
	WordBank.apply_config({"lesson_size": int(val)})
	_refresh_all()


func _on_streak_picked(val: String) -> void:
	WordBank.apply_config({"mastery_streak": int(val)})
	_refresh_all()


func _on_review_picked(val: String) -> void:
	WordBank.apply_config({"review_weight": float(val)})
	_refresh_all()


func _on_repeat_picked(val: String) -> void:
	WordBank.apply_config({"skip_mastered_repeats": val == "true"})
	_refresh_all()


func _on_reset_progress_pressed() -> void:
	if not _reset_confirm:
		_reset_confirm = true
		_refresh_settings_tab()
		return
	_reset_confirm = false
	WordBank.reset_progress(true)
	_refresh_all()


func _on_file_selected(path: String) -> void:
	var cname := _import_name_edit.text.strip_edges()
	var res := WordBank.import_custom_bank_from_file(path, cname)
	_handle_import_result(res)


func _on_import_text_pressed() -> void:
	var cname := _import_name_edit.text.strip_edges()
	var res := WordBank.import_custom_bank_from_text(_import_text_edit.text, "", cname)
	_handle_import_result(res)


func _handle_import_result(res: Dictionary) -> void:
	if bool(res.get("ok", false)):
		_import_status_label.add_theme_color_override("font_color", Color(0.45, 1.0, 0.65))
		_import_status_label.text = "✅ 成功导入「%s」：%d 个词（已自动激活）" % [String(res.name), int(res.word_count)]
		WordBank.apply_config({"source": String(res.source), "mode": "curriculum"})
		_sync_selection_from_current()
		_refresh_all()
	else:
		_import_status_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.45))
		_import_status_label.text = "❌ 导入失败：%s" % String(res.get("error", "未知错误"))


func _on_activate_source(src: String) -> void:
	WordBank.apply_config({"source": src})
	_sync_selection_from_current()
	_refresh_all()


func _on_delete_custom(cid: String) -> void:
	WordBank.delete_custom_bank(cid)
	_sync_selection_from_current()
	_refresh_all()


# ---------------------------------------------------------------- helpers

func _clear_children(node: Node) -> void:
	if node == null:
		return
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()


func _label(text: String, font_size: int, color: Color) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	return lbl


func _box_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_CARD
	sb.border_color = COLOR_BORDER
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


func _pill_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = COLOR_ACTIVE if active else Color(0.11, 0.13, 0.18, 1.0)
	sb.border_color = COLOR_BORDER_ACTIVE if active else COLOR_BORDER
	sb.set_border_width_all(2 if active else 1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 句子关卡数据

func _load_sentence_units() -> void:
	if _sentence_loaded:
		return
	_sentence_loaded = true
	var path := "res://data/sentence_dragons.json"
	if not FileAccess.file_exists(path):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary and parsed.get("units") is Dictionary:
		_sentence_units = parsed.units


func _sentence_items(book_id: String, unit_id: String) -> Array:
	_load_sentence_units()
	var key := "%s::%s" % [book_id, unit_id]
	if not _sentence_units.has(key):
		return []
	var u = _sentence_units[key]
	if not (u is Dictionary):
		return []
	var items = u.get("items", [])
	return items if items is Array else []


func _sentence_item_count(book_id: String, unit_id: String) -> int:
	var items := _sentence_items(book_id, unit_id)
	var n := 0
	for it in items:
		if it is Dictionary and String(it.get("en", "")).strip_edges() != "":
			n += 1
	return n


func _on_unit_sentence_pressed() -> void:
	if _selected_book_id == "" or _selected_unit_id == "":
		return
	if _sentence_item_count(_selected_book_id, _selected_unit_id) <= 0:
		show_sentence_hint("该单元暂无句子关卡，请选择带 🧩 的单元")
		return
	unit_sentence_requested.emit(_selected_book_id, _selected_unit_id)
