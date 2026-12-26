extends Control

const VirtualKeyboard = preload("res://scripts/VirtualKeyboard.gd")
const ThemeBackdrop = preload("res://scripts/ThemeBackdrop.gd")
const ThemeStage = preload("res://scripts/ThemeStage.gd")

## 悬浮键盘拖到哪了：存这里，下次打开还在原处。
## 测试（无头 / --script）走 /tmp 的副本，不碰真实设置。
const UI_LAYOUT_PATH := "user://ui_layout.cfg"
const TEST_UI_LAYOUT_PATH := "/tmp/typinghero_test/ui_layout_test.cfg"

@onready var hp_label = $HBoxContainer/MiddlePanel/HPLabel
@onready var game_over_panel = $GameOverPanel
@onready var weapon_timer_bar = $HBoxContainer/MiddlePanel/WeaponTimerBar
@onready var middle_panel = $HBoxContainer/MiddlePanel
@onready var left_panel = $HBoxContainer/LeftPanel
@onready var right_panel = $HBoxContainer/RightPanel

var score_label: Label
var input_label: Label
var _input_text := ""
var _input_hint_expires_ms := 0
var weapon_label: Label
var skill_label: Label
var time_label: Label
var combo_label: Label
var hint_label: Label
var tier_label: Label
var wave_label: Label
var wave_banner: RichTextLabel
## 横幅底色：不加底板时大字直接压在敌人的 emoji 身体上，根本读不清
var wave_banner_bg: Panel
var wave_banner_tween: Tween
var learn_toast: RichTextLabel
var learn_toast_tween: Tween
var upgrade_label: Label
var upgrade_overlay: Panel
var upgrade_cards: Array = []
var upgrade_hint: Label
var upgrade_title: Label
var pause_button: Button
var speed_down_button: Button
var speed_up_button: Button
var speed_value_label: Label
var fill_mode_button: Button
var pause_fill_button: Button
var sentence_mode_button: Button
var sentence_mode_controller: Node = null
var menu_overlay: Panel
var pause_overlay: Panel
var album: Control
var vocab_overlay: Control
## 悬浮的虚拟键盘（指法提示）→ 键盘本体，和它所在的铺满全屏的悬浮层
var keyboard = null
var keyboard_layer: Control = null
var theme_backdrop = null
var battlefield_port: Node2D = null
var menu_vocab_label: Label
# BOSS 战顶部条：只剩几个词 + 倒计时
var boss_panel: Panel
var boss_title: Label
var boss_words_label: Label
var boss_time_label: Label
var boss_bar: ProgressBar
## BOSS 战刚结束时不要把「BOS 击破」横幅被「第 N 波清空」盖掉
var _skip_next_wave_banner := false
## 上一波清空时的战绩，和「下一波主题」合成一条横幅一起显示（不互相覆盖）
var _wave_report := ""

const HINT_MAIN := "敲敌人头上的单词秒掉它\n错键不清空进度，可退格\n武器：解锁/切换，攒熟练升级\nEsc 暂停可调速度 / 切难度"
const HINT_THEME := "敲敌人头上的单词秒掉它\n错键不清空进度，Backspace 可退格\n连打对即可学会一个词\n挑战局只出这个主题的词"
const HINT_UNIT := "敲敌人头上的单词秒掉它\n错键不清空进度，Backspace 可退格\n连打对即可学会一个词\n自由练习：只出本单元的词"
const HINT_FILL := "填空挑战：看中文，敲出整个单词\n保留的提示字母也要自己敲（最多只挖掉部分字母）\n错键不清空进度，可退格\nEsc 暂停可切回普通模式"
const HINT_SENTENCE := "句子机甲：肩甲上是一整句英文\n按顺序输入整句（含空格与 , . ? ! ' 标点）\n同一时间场上只有一台机甲\n整句打完才消除整台机甲，Esc 暂停"

func _ready():
	# 暂停必须真的停住整个战场。以前这里写的是 PROCESS_MODE_ALWAYS，
	# 而敌人、侧栏道具词都是它的子节点 → 一起继承了 ALWAYS，
	# 结果就是「PAUSED」面板挂着，怪物和道具照样往下掉。
	# 现在根部跟随暂停，只有暂停时还得能用的节点（暂停面板 / 菜单 / 按钮 / 输入）单独设 ALWAYS。
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_build_theme_backdrop()
	_build_hud()
	_build_boss_panel()
	_build_upgrade_overlay()
	_build_menu_overlay()
	_build_pause_overlay()
	_build_album()
	_build_vocab_overlay()
	_build_keyboard()
	_connect_global_signals()
	_configure_game_over_panel()
	_dock_ui()
	_build_sentence_mode()
	# 震动只晃战场，不晃 HUD（否则单词跟着拘看不清）
	GameFeel.set_shake_target(middle_panel)
	_show_main_menu()

func _process(_delta):
	_update_weapon_timer_bar()
	_update_time_label()
	_update_skill_label()
	if _input_hint_expires_ms > 0 and Time.get_ticks_msec() >= _input_hint_expires_ms:
		_input_hint_expires_ms = 0
		_render_input_label()

func _connect_global_signals():
	if not Global.hp_changed.is_connected(_on_hp_updated):
		Global.hp_changed.connect(_on_hp_updated)
	if not Global.score_updated.is_connected(_on_score_updated):
		Global.score_updated.connect(_on_score_updated)
	if not Global.game_over.is_connected(_on_game_over):
		Global.game_over.connect(_on_game_over)
	if not Global.skill_activated.is_connected(_on_skill_changed):
		Global.skill_activated.connect(_on_skill_changed)
	if not Global.skill_deactivated.is_connected(_on_skill_changed):
		Global.skill_deactivated.connect(_on_skill_changed)
	if not Global.weapon_changed.is_connected(_on_weapon_changed):
		Global.weapon_changed.connect(_on_weapon_changed)
	if not Global.weapon_upgraded.is_connected(_on_weapon_upgraded):
		Global.weapon_upgraded.connect(_on_weapon_upgraded)
	if not Global.weapon_mastery_changed.is_connected(_on_weapon_mastery_changed):
		Global.weapon_mastery_changed.connect(_on_weapon_mastery_changed)
	if not Global.input_updated.is_connected(_on_input_updated):
		Global.input_updated.connect(_on_input_updated)
	if not Global.typing_hint_updated.is_connected(_on_typing_hint_updated):
		Global.typing_hint_updated.connect(_on_typing_hint_updated)
	if not Global.pause_changed.is_connected(_on_pause_changed):
		Global.pause_changed.connect(_on_pause_changed)
	if not Global.game_started.is_connected(_on_game_started):
		Global.game_started.connect(_on_game_started)
	if not Global.combo_changed.is_connected(_on_combo_changed):
		Global.combo_changed.connect(_on_combo_changed)
	if not WordBank.progress_changed.is_connected(_refresh_tier_label):
		WordBank.progress_changed.connect(_refresh_tier_label)
	if not Global.wave_changed.is_connected(_on_wave_changed):
		Global.wave_changed.connect(_on_wave_changed)
	if not Global.wave_cleared.is_connected(_on_wave_cleared):
		Global.wave_cleared.connect(_on_wave_cleared)
	if not Global.wave_modifier_changed.is_connected(_on_wave_modifier_changed):
		Global.wave_modifier_changed.connect(_on_wave_modifier_changed)
	if not Global.boss_spawned.is_connected(_on_boss_spawned):
		Global.boss_spawned.connect(_on_boss_spawned)
	if not Global.boss_battle_started.is_connected(_on_boss_battle_started):
		Global.boss_battle_started.connect(_on_boss_battle_started)
	if not Global.boss_battle_timer_changed.is_connected(_on_boss_timer_changed):
		Global.boss_battle_timer_changed.connect(_on_boss_timer_changed)
	if not Global.boss_battle_word_broken.is_connected(_on_boss_word_broken):
		Global.boss_battle_word_broken.connect(_on_boss_word_broken)
	if not Global.boss_battle_ended.is_connected(_on_boss_battle_ended):
		Global.boss_battle_ended.connect(_on_boss_battle_ended)
	if not Global.enemy_speed_changed.is_connected(_on_enemy_speed_changed):
		Global.enemy_speed_changed.connect(_on_enemy_speed_changed)
	if not Global.fill_blank_changed.is_connected(_on_fill_blank_changed):
		Global.fill_blank_changed.connect(_on_fill_blank_changed)
	if not WordBank.lesson_cleared.is_connected(_on_lesson_cleared):
		WordBank.lesson_cleared.connect(_on_lesson_cleared)
	if not Global.key_hints_changed.is_connected(_on_key_hints_changed):
		Global.key_hints_changed.connect(_on_key_hints_changed)
	if not UpgradeSystem.offer_started.is_connected(_on_upgrade_offer):
		UpgradeSystem.offer_started.connect(_on_upgrade_offer)
	if not UpgradeSystem.offer_ended.is_connected(_on_upgrade_ended):
		UpgradeSystem.offer_ended.connect(_on_upgrade_ended)
	if not UpgradeSystem.upgrade_picked.is_connected(_on_upgrade_picked):
		UpgradeSystem.upgrade_picked.connect(_on_upgrade_picked)
	if not Global.upgrade_chosen.is_connected(_on_upgrade_chosen):
		Global.upgrade_chosen.connect(_on_upgrade_chosen)

func _build_hud():
	# HUD 半透明底板：战场上的敌人和单词会飘过左上角，
	# 没底板的话文字会被盖住看不清。先加，保证画在最底层。
	var hud_back = ColorRect.new()
	hud_back.color = Color(0.025, 0.075, 0.14, 0.91)
	hud_back.position = Vector2(0, 0)
	hud_back.anchor_left = 0.0
	hud_back.anchor_right = 1.0
	hud_back.offset_left = 0.0
	hud_back.offset_right = 0.0
	hud_back.offset_top = 0.0
	hud_back.offset_bottom = 58.0
	hud_back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_back.z_index = 19
	middle_panel.add_child(hud_back)

	# 顶部标题占位已被 HUD 横条接管，隐藏避免和横条打架
	var title_label = middle_panel.get_node_or_null("Label")
	if title_label:
		title_label.visible = false
	if hp_label:
		# HP 挤到横条右侧，不再单独占一行压在战场上方
		hp_label.anchor_left = 1.0
		hp_label.anchor_right = 1.0
		hp_label.offset_left = -180.0
		hp_label.offset_right = -12.0
		hp_label.offset_top = 4.0
		hp_label.offset_bottom = 28.0
		hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		hp_label.z_index = 20

	score_label = _make_label("SCORE: 0", 17)
	score_label.position = Vector2(12, 6)
	middle_panel.add_child(score_label)
	time_label = _make_label("TIME: 00:00", 17)
	time_label.position = Vector2(168, 6)
	middle_panel.add_child(time_label)
	weapon_label = _make_label("WEAPON: PISTOL Lv1", 17)
	weapon_label.position = Vector2(300, 6)
	middle_panel.add_child(weapon_label)

	# 第二行：连击 + 词汇层级进度 + 波次（都是学习反馈）
	# 用 HBox 自动排布，不再手写坐标：主题挑战局的文案更长，写死的 x 坐标会和波次叠在一起。
	var hud_row = HBoxContainer.new()
	hud_row.name = "HudRow"
	hud_row.anchor_left = 0.0
	hud_row.anchor_right = 1.0
	hud_row.offset_left = 12.0
	hud_row.offset_right = -190.0   # 右边留给 BASE HP
	hud_row.offset_top = 31.0
	hud_row.offset_bottom = 54.0
	hud_row.add_theme_constant_override("separation", 18)
	hud_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_row.z_index = 20
	middle_panel.add_child(hud_row)

	combo_label = _make_label("", 16)
	combo_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.3))
	combo_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hud_row.add_child(combo_label)

	tier_label = _make_label("", 15)
	tier_label.add_theme_color_override("font_color", Color(0.62, 0.92, 0.68))
	tier_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tier_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tier_label.clip_text = true
	hud_row.add_child(tier_label)

	wave_label = _make_label("WAVE 1 (0/6)", 15)
	wave_label.add_theme_color_override("font_color", Color(1.0, 0.78, 0.42))
	wave_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hud_row.add_child(wave_label)

	wave_banner = RichTextLabel.new()
	wave_banner.bbcode_enabled = true
	wave_banner.fit_content = true
	wave_banner.scroll_active = false
	wave_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave_banner.z_index = 26
	wave_banner.modulate.a = 0.0
	wave_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	wave_banner.anchor_left = 0.5
	wave_banner.anchor_right = 0.5
	wave_banner.offset_left = -340.0
	wave_banner.offset_right = 340.0
	wave_banner.offset_top = 64.0
	wave_banner.offset_bottom = 104.0
	wave_banner.add_theme_constant_override("outline_size", 5)
	wave_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))

	wave_banner_bg = Panel.new()
	wave_banner_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wave_banner_bg.z_index = 25
	wave_banner_bg.modulate.a = 0.0
	wave_banner_bg.anchor_left = 0.5
	wave_banner_bg.anchor_right = 0.5
	wave_banner_bg.offset_left = -360.0
	wave_banner_bg.offset_right = 360.0
	wave_banner_bg.offset_top = 176.0
	wave_banner_bg.offset_bottom = 264.0
	var banner_sb := StyleBoxFlat.new()
	banner_sb.bg_color = Color(0.025, 0.09, 0.17, 0.91)
	banner_sb.set_corner_radius_all(12)
	banner_sb.border_width_left = 2
	banner_sb.border_width_right = 2
	banner_sb.border_width_top = 2
	banner_sb.border_width_bottom = 2
	banner_sb.border_color = Color(1, 1, 1, 0.14)
	wave_banner_bg.add_theme_stylebox_override("panel", banner_sb)
	middle_panel.add_child(wave_banner_bg)
	middle_panel.add_child(wave_banner)

	skill_label = _make_label("生效中：无", 14)
	skill_label.position = Vector2(12, 32)
	skill_label.size = Vector2(216, 44)
	skill_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_panel.add_child(skill_label)

	# 本局拿到的强化（方案 B）
	upgrade_label = _make_label("", 13)
	upgrade_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.45))
	upgrade_label.position = Vector2(12, 80)
	upgrade_label.size = Vector2(232, 108)
	upgrade_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_panel.add_child(upgrade_label)

	# 暂停挤到横条最右，不再占战场空间
	pause_button = Button.new()
	pause_button.text = "PAUSE"
	pause_button.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_button.custom_minimum_size = Vector2(84, 26)
	pause_button.z_index = 20
	pause_button.anchor_left = 1.0
	pause_button.anchor_right = 1.0
	pause_button.offset_left = -100.0
	pause_button.offset_right = -12.0
	pause_button.offset_top = 28.0
	pause_button.offset_bottom = 54.0
	pause_button.add_theme_font_size_override("font_size", 14)
	pause_button.pressed.connect(_on_pause_pressed)
	middle_panel.add_child(pause_button)

	# 输入回显：放到底部中央，不挡战场
	input_label = _make_label("TYPE: ", 22)
	input_label.anchor_left = 0.5
	input_label.anchor_right = 0.5
	input_label.anchor_top = 1.0
	input_label.anchor_bottom = 1.0
	input_label.offset_left = -260.0
	input_label.offset_right = 260.0
	input_label.offset_top = -118.0
	input_label.offset_bottom = -86.0
	input_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	middle_panel.add_child(input_label)

	# 底部玩法提示：放到左侧面板底下，不挡炮台和战场
	hint_label = _make_label(HINT_MAIN, 12)
	hint_label.add_theme_color_override("font_color", Color(0.72, 0.85, 1.0, 0.85))
	hint_label.anchor_left = 0.0
	hint_label.anchor_right = 1.0
	hint_label.anchor_top = 1.0
	hint_label.anchor_bottom = 1.0
	hint_label.offset_top = -94.0
	hint_label.offset_bottom = -6.0
	hint_label.offset_left = 10.0
	hint_label.offset_right = -10.0
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left_panel.add_child(hint_label)

	# 打对一个词之后的「学到了」提示：单词 = 中文 · 例句。
	# 例句原本贴在敌人头上，四行字把战场压成一团，现在只在这里出现。
	learn_toast = RichTextLabel.new()
	learn_toast.bbcode_enabled = true
	learn_toast.fit_content = true
	learn_toast.scroll_active = false
	learn_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	learn_toast.z_index = 25
	learn_toast.modulate.a = 0.0
	learn_toast.anchor_left = 0.5
	learn_toast.anchor_right = 0.5
	learn_toast.anchor_top = 1.0
	learn_toast.anchor_bottom = 1.0
	learn_toast.offset_left = -300.0
	learn_toast.offset_right = 300.0
	learn_toast.offset_top = -186.0
	learn_toast.offset_bottom = -120.0
	learn_toast.add_theme_font_size_override("normal_font_size", 15)
	learn_toast.add_theme_constant_override("outline_size", 5)
	learn_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	middle_panel.add_child(learn_toast)
	if not Global.word_learned.is_connected(_on_word_learned):
		Global.word_learned.connect(_on_word_learned)


## 道具生效时底部的小提示（复用「学到了」那条），不遮战场也不打断敲字
func _show_skill_toast(effect_label: String) -> void:
	if learn_toast == null:
		return
	learn_toast.text = "[center][color=#5cff9d][font_size=20]道具生效：%s[/font_size][/color][/center]" % effect_label
	learn_toast.modulate.a = 1.0
	if learn_toast_tween != null and learn_toast_tween.is_valid():
		learn_toast_tween.kill()
	learn_toast_tween = create_tween()
	learn_toast_tween.tween_interval(1.6)
	learn_toast_tween.tween_property(learn_toast, "modulate:a", 0.0, 0.4)


## 打对单词后底部的小提示：「APPLE = 苹果 · I eat one apple.」
func _on_word_learned(word: String, word_cn: String, word_example: String) -> void:
	if learn_toast == null:
		return
	var parts := "[center][color=#5cff9d][font_size=22]%s[/font_size][/color]" % word
	if word_cn != "":
		parts += "  [color=#9fd8ff][font_size=19]%s[/font_size][/color]" % word_cn
	if word_example != "":
		parts += "\n[color=#a8a8a8][font_size=14]%s[/font_size][/color]" % word_example
	parts += "[/center]"
	learn_toast.text = parts
	learn_toast.modulate.a = 1.0
	if learn_toast_tween != null and learn_toast_tween.is_valid():
		learn_toast_tween.kill()
	learn_toast_tween = create_tween()
	learn_toast_tween.tween_interval(1.8)
	learn_toast_tween.tween_property(learn_toast, "modulate:a", 0.0, 0.5)

func _make_label(text: String, font_size: int) -> Label:
	var label = Label.new()
	label.text = text
	# HUD 始终画在敌人之上，敌人飘过时文字不会被盖
	label.z_index = 20
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	return label

func _build_menu_overlay():
	menu_overlay = Panel.new()
	menu_overlay.name = "MenuOverlay"
	menu_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	menu_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(menu_overlay)
	var box = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -300
	box.offset_top = -60
	box.offset_right = 300
	box.offset_bottom = 510
	box.pivot_offset = Vector2(300,285)
	box.scale = Vector2.ONE*1.23
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	menu_overlay.add_child(box)
	var title = _make_label("TYPING HERO", 70)
	title.add_theme_color_override("font_color", Color("ffcf59"))
	title.add_theme_constant_override("outline_size",10)
	title.add_theme_color_override("font_outline_color",Color("052141"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var version = _make_label(Global.VERSION, 14)
	version.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(version)
	var how_to = RichTextLabel.new()
	how_to.bbcode_enabled = true
	how_to.fit_content = true
	how_to.scroll_active = false
	how_to.text = "[center][font_size=24][color=#71efff]星 际 机 甲   /   星 港 保 卫 战[/color][/font_size][/center]"
	how_to.custom_minimum_size.y = 35
	box.add_child(how_to)
	menu_vocab_label = _make_label("", 14)
	menu_vocab_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_vocab_label.add_theme_color_override("font_color", Color(0.68, 0.90, 1.0))
	box.add_child(menu_vocab_label)
	var start_button = _make_button("START RUN")
	start_button.pressed.connect(_on_start_pressed)
	box.add_child(start_button)
	var vocab_button = _make_button("📖 词库选择与教学配置")
	vocab_button.pressed.connect(_on_vocab_pressed)
	box.add_child(vocab_button)
	var album_button = _make_button("📚 单词图鉴 / 主题挑战")
	album_button.pressed.connect(_on_album_pressed)
	box.add_child(album_button)
	var audio_row := HBoxContainer.new()
	audio_row.alignment = BoxContainer.ALIGNMENT_CENTER
	audio_row.add_theme_constant_override("separation", 24)
	for setting in [{"label": "音乐音量", "value": GameFeel.music_volume, "method": GameFeel.set_music_volume}, {"label": "音效音量", "value": GameFeel.sfx_volume, "method": GameFeel.set_sfx_volume}]:
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 230
		var setting_label := _make_label(setting.label, 13)
		setting_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		setting_label.add_theme_color_override("font_color", Color("91c9e8"))
		column.add_child(setting_label)
		var slider := HSlider.new()
		slider.min_value = 0.0
		slider.max_value = 1.0
		slider.step = 0.01
		slider.value = setting.value
		slider.custom_minimum_size = Vector2(220, 24)
		slider.value_changed.connect(setting.method)
		column.add_child(slider)
		audio_row.add_child(column)
	box.add_child(audio_row)
	var visual_row := HBoxContainer.new()
	visual_row.alignment = BoxContainer.ALIGNMENT_CENTER
	visual_row.add_theme_constant_override("separation", 18)
	var quality_label := _make_label("画质", 14)
	quality_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	quality_label.add_theme_color_override("font_color", Color("91c9e8"))
	visual_row.add_child(quality_label)
	var quality_picker := OptionButton.new()
	quality_picker.name = "EffectQualityPicker"
	quality_picker.custom_minimum_size = Vector2(150, 34)
	quality_picker.add_item("低特效 · 更流畅", 0)
	quality_picker.add_item("标准特效", 1)
	quality_picker.add_item("高特效 · 完整演出", 2)
	quality_picker.select(GameFeel.effect_quality)
	quality_picker.item_selected.connect(GameFeel.set_effect_quality)
	visual_row.add_child(quality_picker)
	var reduced_motion_check := CheckButton.new()
	reduced_motion_check.name = "ReducedMotionToggle"
	reduced_motion_check.text = "减少动态效果"
	reduced_motion_check.button_pressed = GameFeel.reduced_motion
	reduced_motion_check.add_theme_color_override("font_color", Color("b8d8ed"))
	reduced_motion_check.toggled.connect(GameFeel.set_reduced_motion)
	visual_row.add_child(reduced_motion_check)
	box.add_child(visual_row)
	var mode_row = HBoxContainer.new()
	mode_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_row.add_theme_constant_override("separation", 8)
	box.add_child(mode_row)
	fill_mode_button = _make_button("")
	fill_mode_button.name = "FillModeButton"
	fill_mode_button.custom_minimum_size = Vector2(280, 34)
	fill_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fill_mode_button.add_theme_font_size_override("font_size", 14)
	fill_mode_button.pressed.connect(func(): Global.set_fill_blank_mode(not Global.fill_blank_mode))
	mode_row.add_child(fill_mode_button)
	sentence_mode_button = _make_button("句子机甲关卡")
	sentence_mode_button.name = "SentenceDragonButton"
	sentence_mode_button.custom_minimum_size = Vector2(220, 34)
	sentence_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sentence_mode_button.add_theme_font_size_override("font_size", 15)
	sentence_mode_button.pressed.connect(_on_sentence_mode_pressed)
	mode_row.add_child(sentence_mode_button)
	box.add_child(_build_theme_stage_row())
	var quit_button = _make_button("QUIT")
	quit_button.pressed.connect(_on_quit_pressed)
	box.add_child(quit_button)

func _build_pause_overlay():
	pause_overlay = Panel.new()
	pause_overlay.name = "PauseOverlay"
	pause_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_overlay.hide()
	add_child(pause_overlay)
	var box = VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -190
	box.offset_top = -160
	box.offset_right = 190
	box.offset_bottom = 160
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	pause_overlay.add_child(box)
	var title = _make_label("PAUSED", 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var speed_row = HBoxContainer.new()
	speed_row.alignment = BoxContainer.ALIGNMENT_CENTER
	speed_row.add_theme_constant_override("separation", 8)
	box.add_child(speed_row)
	speed_down_button = _make_button("− 慢")
	speed_down_button.name = "SpeedDownButton"
	speed_down_button.custom_minimum_size = Vector2(78, 40)
	speed_down_button.add_theme_font_size_override("font_size", 16)
	speed_down_button.pressed.connect(func(): Global.step_enemy_speed(-1))
	speed_row.add_child(speed_down_button)
	speed_value_label = _make_label("", 18)
	speed_value_label.name = "SpeedValueLabel"
	speed_value_label.custom_minimum_size = Vector2(196, 40)
	speed_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	speed_row.add_child(speed_value_label)
	speed_up_button = _make_button("快 +")
	speed_up_button.name = "SpeedUpButton"
	speed_up_button.custom_minimum_size = Vector2(78, 40)
	speed_up_button.add_theme_font_size_override("font_size", 16)
	speed_up_button.pressed.connect(func(): Global.step_enemy_speed(1))
	speed_row.add_child(speed_up_button)
	var speed_hint = _make_label("只影响怪物前进速度 · 不写入存档", 13)
	speed_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	speed_hint.add_theme_color_override("font_color", Color(0.64, 0.8, 0.94))
	box.add_child(speed_hint)
	_refresh_enemy_speed_ui()
	pause_fill_button = _make_button("")
	pause_fill_button.name = "PauseFillModeButton"
	pause_fill_button.custom_minimum_size = Vector2(220, 36)
	pause_fill_button.add_theme_font_size_override("font_size", 15)
	pause_fill_button.pressed.connect(func(): Global.set_fill_blank_mode(not Global.fill_blank_mode))
	box.add_child(pause_fill_button)
	_refresh_fill_mode_ui()
	var resume_button = _make_button("RESUME")
	resume_button.pressed.connect(_on_resume_pressed)
	box.add_child(resume_button)
	var restart_button = _make_button("RESTART")
	restart_button.pressed.connect(_on_restart_pressed)
	box.add_child(restart_button)
	var menu_button = _make_button("BACK TO MENU")
	menu_button.pressed.connect(_on_back_to_menu_pressed)
	box.add_child(menu_button)

func _make_button(text: String) -> Button:
	var button = Button.new()
	button.text = text
	button.process_mode = Node.PROCESS_MODE_ALWAYS
	button.custom_minimum_size = Vector2(220, 42)
	_skin_button(button)
	return button

func _skin_button(button: Button):
	var launch := button.text in ["START RUN", "RESUME"]
	for state in ["normal","hover","pressed","focus","disabled"]:
		var bg := Color("ffc34b") if launch else Color("12355c")
		if state == "hover": bg = bg.lightened(0.22)
		if state == "pressed": bg = bg.darkened(0.2)
		if state == "focus": bg = Color.TRANSPARENT
		if state == "disabled": bg = Color("0b223c")
		var edge := Color.WHITE if state == "focus" else Color("498eb4")
		if state == "disabled": edge = Color("294560")
		var style := _shell(bg,edge)
		style.border_width_bottom = 2 if state == "pressed" else 5
		button.add_theme_stylebox_override(state,style)
	for suffix in ["", "_hover", "_pressed", "_focus", "_disabled"]:
		var col := Color("092043") if launch else Color.WHITE
		if suffix == "_disabled": col = Color(0.55, 0.66, 0.8)
		button.add_theme_color_override("font"+suffix+"_color", col)

func _on_enemy_speed_changed(_scale: float):
	_refresh_enemy_speed_ui()

func _on_fill_blank_changed(_enabled: bool):
	_refresh_fill_mode_ui()
	_refresh_hint()
	_render_input_label()

func _refresh_fill_mode_ui():
	if fill_mode_button != null:
		fill_mode_button.text = "难度：填空挑战（看中文拼整词）" if Global.fill_blank_mode else "难度：普通模式（点击切换填空挑战）"
	if pause_fill_button != null:
		pause_fill_button.text = "切回普通模式" if Global.fill_blank_mode else "切换为填空挑战"

func _refresh_enemy_speed_ui():
	if speed_value_label == null:
		return
	var scale: float = Global.enemy_speed_scale
	var percent := int(round(scale * 100.0))
	speed_value_label.text = "怪物速度  %d%%" % percent
	speed_value_label.add_theme_color_override("font_color", Color("ffcf59") if percent != 100 else Color.WHITE)
	speed_down_button.disabled = scale <= float(Global.ENEMY_SPEED_STEPS[0]) + 0.001
	speed_up_button.disabled = scale >= float(Global.ENEMY_SPEED_STEPS[-1]) - 0.001

func _shell(bg: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = edge
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	return style

func _dock_ui():
	var port := preload("res://scripts/StarPort.gd").new()
	battlefield_port = port
	theme_backdrop.add_child(port)
	theme_backdrop.move_child(port,1)
	var skyline := preload("res://scripts/StarPort.gd").new()
	skyline.menu = true
	menu_overlay.add_child(skyline)
	menu_overlay.move_child(skyline,0)
	var mascot := preload("res://scripts/StarDragon.gd").new()
	mascot.giant = true
	mascot.count = 5
	mascot.scale = Vector2.ONE*2.5
	mascot.position = Vector2(1152,285)
	menu_overlay.z_index = 32
	mascot.age = 1.0
	menu_overlay.add_child(mascot)
	for panel in [$HBoxContainer/LeftPanel,$HBoxContainer/RightPanel]:
		panel.add_theme_stylebox_override("panel",_shell(Color("07142a"),Color("20436c")))
		panel.get_node("Label").add_theme_font_size_override("font_size",23)
		panel.get_node("Label").add_theme_color_override("font_color",Color("6aebff"))
	right_panel.get_node("Label").text = "WEAPONS · 解锁/切换"
	right_panel.get_node("Label").add_theme_font_size_override("font_size",18)
	for panel in [pause_overlay,game_over_panel]:
		panel.z_index = 220 if panel == pause_overlay else 35
		panel.add_theme_stylebox_override("panel",_shell(Color("06172cf5"),Color("245477")))
	for node in game_over_panel.find_children("*","Button",true,false): _skin_button(node)
	_skin_button(pause_button)
	input_label.add_theme_stylebox_override("normal",_shell(Color("081a34ed"),Color("338abb")))
	input_label.add_theme_font_size_override("font_size",26)
	input_label.offset_top = -150
	input_label.offset_bottom = -105
	$HBoxContainer/MiddlePanel/Turret/HeroFrame.offset.y = -20
	input_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for tag in [score_label,time_label,weapon_label,combo_label,wave_label,tier_label]: tag.add_theme_font_size_override("font_size",19)
	weapon_label.add_theme_font_size_override("font_size", 16)
	weapon_label.position.x = 330
	for icon in ["PISTOL","SHIELD"]:
		var badge := TextureRect.new()
		badge.name = "Module"+icon
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.texture = load("res://assets/dock/%s.svg" % icon)
		badge.position = Vector2(530 if icon == "PISTOL" else 593,1)
		badge.size = Vector2(54,54)
		badge.z_index = 20
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		middle_panel.add_child(badge)
		if icon == "SHIELD": badge.hide()

func _configure_game_over_panel():
	game_over_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	game_over_panel.hide()
	var label = game_over_panel.get_node("Label")
	label.set_anchors_preset(Control.PRESET_CENTER)
	label.offset_left = -180
	label.offset_top = -110
	label.offset_right = 180
	label.offset_bottom = 80
	var btn = game_over_panel.get_node("Button")
	btn.process_mode = Node.PROCESS_MODE_ALWAYS
	if not btn.pressed.is_connected(_on_restart_pressed):
		btn.pressed.connect(_on_restart_pressed)
	var album_btn := Button.new()
	album_btn.name = "AlbumButton"
	album_btn.text = "📚 看单词图鉴"
	album_btn.process_mode = Node.PROCESS_MODE_ALWAYS
	album_btn.add_theme_font_size_override("font_size", 16)
	album_btn.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	album_btn.offset_left = -90.0
	album_btn.offset_top = -200.0
	album_btn.offset_right = 90.0
	album_btn.offset_bottom = -162.0
	album_btn.pressed.connect(_on_album_pressed)
	game_over_panel.add_child(album_btn)


## 图鉴墙：菜单里和结算页都能打开
func _build_album():
	album = preload("res://scripts/Album.gd").new()
	album.name = "Album"
	add_child(album)
	album.theme_challenge_requested.connect(_on_theme_challenge_requested)


func _build_vocab_overlay():
	vocab_overlay = preload("res://scripts/VocabOverlay.gd").new()
	vocab_overlay.name = "VocabOverlay"
	add_child(vocab_overlay)
	vocab_overlay.start_curriculum_requested.connect(_on_vocab_start_requested)
	vocab_overlay.unit_challenge_requested.connect(_on_unit_challenge_requested)
	vocab_overlay.unit_sentence_requested.connect(_on_unit_sentence_requested)


func _on_vocab_pressed():
	if vocab_overlay == null:
		return
	vocab_overlay.open()


func _on_vocab_start_requested():
	menu_overlay.hide()
	pause_overlay.hide()
	game_over_panel.hide()
	_set_battlefield_chrome_visible(true)
	GameFeel.reset()
	_update_upgrade_label()
	Global.start_game()


func _on_unit_challenge_requested(book_id: String, unit_id: String):
	if album != null:
		album.close()
	menu_overlay.hide()
	pause_overlay.hide()
	game_over_panel.hide()
	if upgrade_overlay != null:
		upgrade_overlay.hide()
	_set_battlefield_chrome_visible(true)
	GameFeel.reset()
	_update_upgrade_label()
	Global.start_game("", "%s::%s" % [book_id, unit_id])
	_refresh_tier_label()


func _on_album_pressed():
	if album == null:
		return
	album.open()


## 从图鉴里选一个主题开一局：只出这个主题的词，刷该主题最高分
func _on_theme_challenge_requested(theme_key: String):
	if album != null:
		album.close()
	menu_overlay.hide()
	pause_overlay.hide()
	game_over_panel.hide()
	if upgrade_overlay != null:
		upgrade_overlay.hide()
	_set_battlefield_chrome_visible(true)
	GameFeel.reset()
	Global.start_game(theme_key)
	_refresh_tier_label()

func _show_main_menu():
	Global.reset_game_state(false)
	get_tree().paused = true
	if boss_panel != null:
		boss_panel.hide()
	GameFeel.play_bgm("menu", 0.7)
	if album != null:
		album.close()
	if vocab_overlay != null:
		vocab_overlay.close()
	menu_overlay.show()
	pause_overlay.hide()
	game_over_panel.hide()
	if upgrade_overlay != null:
		upgrade_overlay.hide()
	# 回到菜单 = 回到主线关卡的灰底，不让上一局的主题舞台留在背后
	if theme_backdrop != null:
		theme_backdrop.set_stage("")
	_set_battlefield_chrome_visible(false)
	_update_upgrade_label()
	_on_hp_updated(Global.current_hp)
	_on_score_updated(Global.score)
	_on_weapon_changed(Global.current_weapon)
	_on_input_updated("", false)
	_on_combo_changed(Global.word_combo)
	_refresh_tier_label()
	_update_upgrade_label()
	_on_wave_changed(Global.current_wave, Global.wave_kills, Global.wave_target)

func _on_combo_changed(combo: int) -> void:
	GameFeel.set_combo_intensity(combo)
	_update_starport_state()
	if combo_label == null:
		return
	var tier := 4 if combo >= 20 else (3 if combo >= 10 else (2 if combo >= 5 else (1 if combo >= 3 else 0)))
	var tier_names := ["", "", "", "能量连锁", "火力全开", "极限突破"]
	var colors := [Color("7ee9ff"), Color("7ee9ff"), Color("7ee9ff"), Color("49f3ee"), Color("ffce62"), Color("ff73d2")]
	combo_label.text = ("连击 x%d" % combo + ("  ·  " + tier_names[tier] if tier >= 3 else "")) if combo >= 2 else ""
	combo_label.add_theme_color_override("font_color", colors[tier])
	if combo >= 2:
		combo_label.scale = Vector2.ONE * (1.38 if combo in [3, 5, 10, 20] else 1.22)
		var tw := create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_property(combo_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 层级/教材进度刷新
func _refresh_tier_label() -> void:
	if menu_vocab_label != null:
		menu_vocab_label.text = "当前词库：%s" % WordBank.config_summary()
	if tier_label == null:
		return
	_refresh_hint()
	if Global.sentence_mode:
		var tag := ""
		if sentence_mode_controller != null and sentence_mode_controller.get("unit_title") != null:
			tag = String(sentence_mode_controller.get("unit_title"))
		if tag != "":
			tier_label.text = "句子机甲 · %s · 已击破 %d/%d" % [tag, Global.sentence_cleared_count, Global.SENTENCE_DRAGONS_PER_RUN]
		else:
			tier_label.text = "句子机甲 · 已击破 %d/%d" % [Global.sentence_cleared_count, Global.SENTENCE_DRAGONS_PER_RUN]
		return
	if Global.run_theme != "":
		var progress: Dictionary = WordBank.theme_progress(Global.run_theme)
		tier_label.text = "%s · 图鉴 %d/%d · 最高 %d" % [
			WordBank.theme_label(Global.run_theme),
			int(progress.get("seen", 0)), int(progress.get("total", 0)),
			WordBank.theme_best_score(Global.run_theme),
		]
		return
	if Global.run_unit != "":
		tier_label.text = "📖 %s · 自由练习 · 最高 %d" % [
			WordBank.run_unit_label(),
			WordBank.unit_best_score(Global.run_unit),
		]
		return
	tier_label.text = WordBank.tier_summary()


## 侧栏底部提示：主题挑战 / 单元自由练习 / 主线关卡分别展示规则文案
func _refresh_hint() -> void:
	if hint_label == null:
		return
	if Global.sentence_mode:
		hint_label.text = HINT_SENTENCE
	elif Global.fill_blank_mode:
		hint_label.text = HINT_FILL
	elif Global.run_theme != "":
		hint_label.text = HINT_THEME
	elif Global.run_unit != "":
		hint_label.text = HINT_UNIT
	else:
		hint_label.text = HINT_MAIN

func _on_start_pressed():
	menu_overlay.hide()
	pause_overlay.hide()
	game_over_panel.hide()
	_set_battlefield_chrome_visible(true)
	GameFeel.reset()
	_update_upgrade_label()
	Global.start_game()

func _on_quit_pressed():
	get_tree().quit()

func _build_sentence_mode() -> void:
	sentence_mode_controller = preload("res://scripts/SentenceMode.gd").new()
	sentence_mode_controller.name = "SentenceMode"
	add_child(sentence_mode_controller)

## 当前教材主线进度对应的单元键；没有对应句库时明确进入选关，不偷偷换单元。
func _current_textbook_unit_key() -> String:
	var p: Dictionary = WordBank.lesson_progress()
	var bid := String(p.get("book_id", "")).strip_edges()
	var uid := String(p.get("unit_id", "")).strip_edges()
	if bid == "" or uid == "":
		return ""
	return "%s::%s" % [bid, uid]


func _on_sentence_mode_pressed():
	var key := _current_textbook_unit_key()
	var mode := sentence_mode_controller
	if key != "" and mode != null and mode.can_play_unit(key):
		_start_sentence_unit(key)
		return
	# 当前进度单元暂无对应句库（例如旧版高中单元 / 词长阶梯）：
	# 直接回退到第一个可玩的句子单元并开局，不再把「句子模式」按钮变成词库入口。
	if mode != null:
		var p: Dictionary = WordBank.lesson_progress()
		var fallback_key: String = mode.first_playable_unit(String(p.get("book_id", "")).strip_edges())
		if fallback_key != "":
			_start_sentence_unit(fallback_key)
			return
	# 句库完全缺失才明确提示，不偷偷开始别的模式。
	if vocab_overlay != null:
		vocab_overlay.open("curriculum")
		vocab_overlay.show_sentence_hint("句库为空：无法开始句子关卡")


func _on_unit_sentence_requested(book_id: String, unit_id: String):
	var key := "%s::%s" % [book_id, unit_id]
	var mode := sentence_mode_controller
	if mode != null and not mode.can_play_unit(key):
		if vocab_overlay != null:
			vocab_overlay.show_sentence_hint("该单元暂无句子关卡，请选择带 🧩 的单元")
		return
	if vocab_overlay != null:
		vocab_overlay.close()
	_start_sentence_unit(key)


func _start_sentence_unit(unit_key: String):
	menu_overlay.hide()
	pause_overlay.hide()
	game_over_panel.hide()
	if upgrade_overlay != null:
		upgrade_overlay.hide()
	_set_battlefield_chrome_visible(true)
	GameFeel.reset()
	_update_upgrade_label()
	Global.start_sentence_run(unit_key)
	_refresh_tier_label()

func _on_pause_pressed():
	Global.set_paused(true)

func _on_resume_pressed():
	Global.set_paused(false)

func _on_back_to_menu_pressed():
	get_tree().paused = false
	GameFeel.reset()
	Global.reset_game_state()
	get_tree().reload_current_scene()

func _on_restart_pressed():
	get_tree().paused = false
	GameFeel.reset()
	Global.reset_game_state()
	get_tree().reload_current_scene()

func _on_game_started():
	if boss_panel != null:
		boss_panel.hide()
	_apply_run_mode_ui()
	_apply_theme_stage()
	GameFeel.play_bgm("sentence" if Global.sentence_mode else "main", 0.9)
	_on_hp_updated(Global.current_hp)
	_on_score_updated(Global.score)
	_on_weapon_changed(Global.current_weapon)
	_on_input_updated("", false)
	_on_combo_changed(0)
	_refresh_tier_label()
	_update_upgrade_label()
	_on_wave_changed(Global.current_wave, Global.wave_kills, Global.wave_target)

func _on_pause_changed(is_paused: bool):
	pause_overlay.visible = is_paused

func _on_weapon_changed(new_weapon):
	var badge = middle_panel.get_node_or_null("ModulePISTOL")
	if badge: badge.texture = load("res://assets/dock/%s.svg" % new_weapon)
	weapon_label.text = "MODE: 句子机甲" if Global.sentence_mode else "WEAPON: %s Lv%d" % [new_weapon, Global.weapon_level(new_weapon)]
	weapon_timer_bar.hide()
	_update_upgrade_label()
	if Global.is_game_active and new_weapon != "PISTOL":
		_play_tone(660.0, 0.08, 0.18)

func _on_weapon_upgraded(weapon_name: String, level: int):
	if learn_toast == null:
		return
	var eff: Dictionary = Global.weapon_effective_stats(weapon_name)
	var dmg := int(round(float(eff.get("damage", 0))))
	var trait_text: String = Global.weapon_trait_text(weapon_name, level)
	var verb := "解锁永久武器" if level == 1 else "熟练度达标 · 永久武器升级"
	learn_toast.text = "[center][color=#ffd95c][font_size=21]%s：%s Lv%d[/font_size][/color]\n[color=#bce4ff][font_size=16]威力 %d · %s · 本局永久[/font_size][/color][/center]" % [verb, weapon_name, level, dmg, trait_text]
	learn_toast.modulate.a = 1.0
	if learn_toast_tween != null and learn_toast_tween.is_valid():
		learn_toast_tween.kill()
	learn_toast_tween = create_tween()
	learn_toast_tween.tween_interval(1.8)
	learn_toast_tween.tween_property(learn_toast, "modulate:a", 0.0, 0.45)

func _on_score_updated(new_score):
	score_label.text = "SCORE: %d" % new_score

func _on_hp_updated(new_hp):
	_update_starport_state()
	if not hp_label:
		return
	if Global.has_skill("SHIELD"):
		hp_label.text = "BASE HP: %d (SHIELDED)" % new_hp
		hp_label.modulate = Color.CYAN
	else:
		hp_label.text = "BASE HP: %d" % new_hp
		hp_label.modulate = Color.RED if new_hp < 30 else Color.WHITE

func _on_input_updated(input_text: String, is_error: bool):
	if Global.upgrade_pending and upgrade_overlay.visible:
		_update_upgrade_highlight(input_text, is_error)
		return
	_input_text = input_text
	_input_hint_expires_ms = 0
	_render_input_label()
	if is_error:
		_play_tone(180.0, 0.08, 0.16)
		input_label.modulate = Color.RED
		var tween = create_tween()
		tween.tween_property(input_label, "modulate", Color.WHITE, 0.2)
	else:
		input_label.modulate = Color.WHITE


## 输入框统一在这里渲染：正常显示已敲的字母；
## 如果这个词正好等于场上的短词、同时还有以它为前缀的长词（PEN / PENCIL），
## 就提示可以按空格确认是短词，否则孩子会以为「敲完了却没反应」。
func _render_input_label() -> void:
	if input_label == null:
		return
	if Global.sentence_mode:
		var shown := _input_text
		if shown.length() > 26:
			shown = "…" + shown.substr(shown.length() - 26)
		var next_text := "?"
		var dragons := get_tree().get_nodes_in_group("sentence_dragons")
		if not dragons.is_empty() and dragons[0] != null and dragons[0].has_method("get_next_display"):
			next_text = String(dragons[0].get_next_display())
		input_label.text = "TYPE: %s   下一字符: %s" % [shown, next_text]
		return
	var text := "TYPE: %s" % _input_text
	if Global.typing_pending_exact and _input_text != "":
		text += "   [空格]确认"
	input_label.text = text


func _on_typing_hint_updated(expected_letters: Array) -> void:
	if Global.upgrade_pending or Global.sentence_mode:
		return
	_input_hint_expires_ms = 0
	if input_label == null or expected_letters.is_empty():
		return
	var choices := PackedStringArray()
	for letter in expected_letters:
		choices.append(String(letter))
	input_label.text = "TYPE: %s   NEXT: %s" % [_input_text, " / ".join(choices)]
	_input_hint_expires_ms = Time.get_ticks_msec() + 1500

func _on_skill_changed(skill_name):
	var badge = middle_panel.get_node_or_null("ModuleSHIELD")
	var path := "res://assets/dock/%s.svg" % skill_name
	if badge and ResourceLoader.exists(path):
		badge.texture = load(path)
		badge.show()
		badge.modulate.a = 1
		create_tween().tween_property(badge,"modulate:a",0.0,0.45).set_delay(1.1)
	_update_skill_label()
	_on_hp_updated(Global.current_hp)
	if Global.is_game_active:
		_play_tone(880.0, 0.06, 0.12)
	# 技能生效时在屏幕下方报一下「到底拿到了什么」。
	# 不用中间的大横幅：那会盖住战场上的单词，而且技能是顺手拿的，不值得遮一大块。
	if skill_name is String and String(skill_name) != "":
		var label := String(Global.SKILL_LABELS.get(String(skill_name), String(skill_name)))
		if Global.has_skill(String(skill_name)):
			_show_skill_toast(label)

func _apply_run_mode_ui() -> void:
	if Global.sentence_mode:
		left_panel.get_node("Label").text = "句子提示"
		right_panel.get_node("Label").text = "整句挑战"
		right_panel.get_node("Label").add_theme_font_size_override("font_size", 21)
		hint_label.text = HINT_SENTENCE
		input_label.add_theme_font_size_override("font_size", 22)
		input_label.offset_left = -315.0
		input_label.offset_right = 315.0
		input_label.offset_top = -150.0
		input_label.offset_bottom = -105.0
		weapon_label.text = "MODE: 句子机甲"
		if wave_banner != null:
			wave_banner.modulate.a = 0.0
		if wave_banner_bg != null:
			wave_banner_bg.modulate.a = 0.0
		if skill_label != null:
			skill_label.visible = false
		if upgrade_label != null:
			upgrade_label.visible = false
		if pause_fill_button != null:
			pause_fill_button.visible = false
	else:
		if skill_label != null:
			skill_label.visible = true
		if upgrade_label != null:
			upgrade_label.visible = true
		left_panel.get_node("Label").text = "SKILLS"
		right_panel.get_node("Label").text = "WEAPONS · 解锁/切换"
		right_panel.get_node("Label").add_theme_font_size_override("font_size", 18)
		input_label.add_theme_font_size_override("font_size", 26)
		input_label.offset_left = -260.0
		input_label.offset_right = 260.0
		input_label.offset_top = -150.0
		input_label.offset_bottom = -105.0
		if pause_fill_button != null:
			pause_fill_button.visible = true
		_refresh_hint()

func _on_game_over():
	pause_overlay.hide()
	game_over_panel.show()
	_set_battlefield_chrome_visible(false)
	if boss_panel != null:
		boss_panel.hide()
	GameFeel.play_bgm("victory" if Global.sentence_mode and Global.sentence_victory else "retry", 0.8)
	_play_tone(110.0, 0.35, 0.18)
	get_tree().paused = true
	var label = game_over_panel.get_node("Label")
	if Global.sentence_mode:
		label.text = "%s\nScore: %d\nTime: %s\n句子机甲：%d / %d" % [
			"句子机甲关卡通关！" if Global.sentence_victory else "句子机甲关卡结束",
			Global.score, _format_time(Global.elapsed_time), Global.sentence_cleared_count, Global.SENTENCE_DRAGONS_PER_RUN]
		var wb_lbl: Label = game_over_panel.get_node_or_null("WordBookLabel")
		if wb_lbl != null:
			wb_lbl.text = ""
		return
	label.text = "GAME OVER\nScore: %d\nTime: %s" % [Global.score, _format_time(Global.elapsed_time)]
	if Global.best_combo >= 2:
		label.text += "\n最高连击: x%d" % Global.best_combo
	if Global.run_theme != "":
		label.text += "\n%s 挑战 · 最高分 %d" % [WordBank.theme_label(Global.run_theme), WordBank.theme_best_score(Global.run_theme)]
	elif Global.run_unit != "":
		label.text += "\n📖 %s · 最高分 %d" % [WordBank.run_unit_label(), WordBank.unit_best_score(Global.run_unit)]
	_show_word_book()
	WordBank.save_progress()

## 结算页的单词本：把本局碰到过的词列出来，标出“已掌握”和“还要练”。
func _show_word_book() -> void:
	var lbl: Label = game_over_panel.get_node_or_null("WordBookLabel")
	if lbl == null:
		lbl = Label.new()
		lbl.name = "WordBookLabel"
		game_over_panel.add_child(lbl)
		lbl.set_anchors_preset(Control.PRESET_CENTER)
		lbl.offset_left = -300
		lbl.offset_right = 300
		lbl.offset_top = 70
		lbl.offset_bottom = 320
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 18)
	lbl.show()
	var book: Array = WordBank.run_word_book(10)
	var lines := PackedStringArray()
	lines.append("本局练习 %d 个单词　累计已掌握 %d / %d" % [WordBank.run_mastery.size(), WordBank.mastered_count(), WordBank.words.size()])
	lines.append(WordBank.tier_summary())
	if book.is_empty():
		lines.append("这一局还没打中单词，再试一次吧")
	else:
		lines.append("")
		for item in book:
			var mark := ""
			if int(item.miss) > 0:
				mark = "打错 %d 次，再练" % int(item.miss)
			elif bool(item.mastered):
				mark = "★ 已掌握"
			else:
				mark = "打对 %d 次" % int(item.ok)
			lines.append("%s%s　%s　　%s" % [String(item.get("e", "")) + " " if String(item.get("e", "")) != "" else "", item.w, item.cn, mark])
	lbl.text = "\n".join(lines)

func _update_weapon_timer_bar():
	# 武器升级后永久保留，不再显示倒计时条。
	weapon_timer_bar.hide()

func _update_skill_label():
	if skill_label == null:
		return
	# 以前这里是 "ACTIVE: POWER" 这种内部变量名，没有倒计时，又没有提示——
	# 孩子敲完一个道具词，屏幕上什么都不变，当然会觉得「道具没有效果」。
	var lines := Global.get_active_effect_lines()
	skill_label.text = "生效中：%s" % ("无" if lines.is_empty() else "、".join(lines))

func _update_time_label():
	time_label.text = "TIME: %s" % _format_time(Global.elapsed_time)

func _format_time(seconds: float) -> String:
	var total = int(seconds)
	return "%02d:%02d" % [int(total / 60), total % 60]

func _play_tone(frequency: float, duration: float, amplitude: float):
	var player = AudioStreamPlayer.new()
	var stream = AudioStreamGenerator.new()
	stream.mix_rate = 22050.0
	stream.buffer_length = max(duration + 0.05, 0.1)
	player.stream = stream
	player.bus = "UI"
	player.volume_db = GameFeel.master_volume_db
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(player)
	player.play()
	var playback = player.get_stream_playback()
	var frame_count = int(stream.mix_rate * duration)
	for i in range(frame_count):
		var fade = 1.0 - float(i) / float(max(frame_count, 1))
		var sample = sin(TAU * frequency * float(i) / stream.mix_rate) * amplitude * fade
		playback.push_frame(Vector2(sample, sample))
	var cleanup = get_tree().create_timer(duration + 0.1, true, false, true)
	cleanup.timeout.connect(player.queue_free)

func _on_wave_changed(wave: int, kills: int, target: int) -> void:
	_update_starport_state(wave)
	if wave_label == null or Global.sentence_mode:
		return
	if Global.wave_boss_active:
		wave_label.text = "WAVE %d · BOSS" % wave
	else:
		wave_label.text = "WAVE %d · %s (%d/%d)" % [wave, Global.modifier_cn(), kills, target]


func _update_starport_state(wave: int = -1) -> void:
	if not is_instance_valid(battlefield_port):
		return
	var current_wave := Global.current_wave if wave < 1 else wave
	var hp_ratio := float(Global.current_hp) / float(maxi(Global.max_hp, 1))
	battlefield_port.set_combat_state(Global.word_combo, hp_ratio, current_wave)


func _on_boss_spawned(_boss) -> void:
	_on_wave_changed(Global.current_wave, Global.wave_kills, Global.wave_target)
	wave_label.text = '巡航翼龙  /  连打破甲'
	wave_banner.modulate.a = 0
	wave_banner_bg.modulate.a = 0
	if boss_panel != null:
		boss_panel.show()
		boss_panel.scale = Vector2(0.76, 0.76)
		boss_panel.pivot_offset = boss_panel.size * 0.5
		var entrance := create_tween()
		entrance.set_ignore_time_scale(true)
		entrance.tween_property(boss_panel, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		boss_title.text = "⚠ 目标接近 · 准备破甲"
		boss_title.add_theme_color_override("font_color", Color("ff6a9d"))
		GameFeel.play("boom", 0.72, -7.0)


# ---------------------------------------------------------------- 全屏 BOSS 战（每 5 波）

## 顶部 BOSS 条：BOSS 名字 + 还剩几个词 + 限时倒计时。
## 做成单独一条而不是塞进 HUD 横条：BOSS 战期间它的信息比分数重要。
func _build_boss_panel() -> void:
	boss_panel = Panel.new()
	boss_panel.name = "BossBattlePanel"
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_panel.z_index = 24
	boss_panel.anchor_left = 0.5
	boss_panel.anchor_right = 0.5
	boss_panel.offset_left = -184.0
	boss_panel.offset_right = 184.0
	boss_panel.offset_top = 62.0
	boss_panel.offset_bottom = 126.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.045, 0.12, 0.23, 0.96)
	style.border_color = Color(0.22, 0.91, 0.91, 0.95)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	boss_panel.add_theme_stylebox_override("panel", style)
	boss_panel.hide()
	middle_panel.add_child(boss_panel)

	boss_title = _make_label("👑 BOSS 战", 17)
	boss_title.add_theme_color_override("font_color", Color(1.0, 0.62, 0.72))
	boss_title.position = Vector2(14, 4)
	boss_panel.add_child(boss_title)

	boss_time_label = _make_label("1:00", 17)
	boss_time_label.name = "BossTimeLabel"
	boss_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	boss_time_label.anchor_left = 1.0
	boss_time_label.anchor_right = 1.0
	boss_time_label.offset_left = -110.0
	boss_time_label.offset_right = -14.0
	boss_time_label.offset_top = 4.0
	boss_time_label.offset_bottom = 28.0
	boss_panel.add_child(boss_time_label)

	boss_words_label = _make_label("还剩 5 个单词", 14)
	boss_words_label.name = "BossWordsLabel"
	boss_words_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.55))
	boss_words_label.position = Vector2(14, 26)
	boss_panel.add_child(boss_words_label)

	boss_bar = ProgressBar.new()
	boss_bar.name = "BossTimeBar"
	boss_bar.show_percentage = false
	boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boss_bar.min_value = 0.0
	boss_bar.max_value = 60.0
	boss_bar.value = 60.0
	boss_bar.anchor_left = 0.0
	boss_bar.anchor_right = 1.0
	boss_bar.offset_left = 14.0
	boss_bar.offset_right = -14.0
	boss_bar.offset_top = 48.0
	boss_bar.offset_bottom = 60.0
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	bg.set_corner_radius_all(4)
	boss_bar.add_theme_stylebox_override("background", bg)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.32, 0.45, 0.95)
	fill.set_corner_radius_all(4)
	boss_bar.add_theme_stylebox_override("fill", fill)
	boss_panel.add_child(boss_bar)


func _on_boss_battle_started(boss, seconds: float) -> void:
	if boss_panel == null:
		return
	boss_panel.show()
	boss_panel.scale = Vector2.ONE
	var total_words: int = 5
	if is_instance_valid(boss) and boss.get("boss_words") != null:
		total_words = maxi((boss.boss_words as Array).size(), 1)
	boss_words_label.text = "还剩 %d 个单词" % total_words
	_update_boss_timer(seconds, seconds)
	GameFeel.play_bgm("boss", 0.45)
	GameFeel.on_boss_battle_start()
	boss_title.text = 'BOSS  /  天穹龙王 · 连打破甲'
	boss_title.add_theme_color_override("font_color", Color(1.0, 0.62, 0.72))
	wave_banner.modulate.a = 0
	wave_banner_bg.modulate.a = 0


func _on_boss_timer_changed(time_left: float, time_limit: float) -> void:
	_update_boss_timer(time_left, time_limit)


func _update_boss_timer(time_left: float, time_limit: float) -> void:
	if boss_bar == null:
		return
	boss_bar.max_value = maxf(time_limit, 0.01)
	boss_bar.value = clampf(time_left, 0.0, time_limit)
	var secs := int(ceil(time_left))
	boss_time_label.text = "⏱ %d:%02d" % [secs / 60, secs % 60]
	# 最后 10 秒变红：不用额外提示，颜色就是压力
	boss_time_label.modulate = Color(1.0, 0.35, 0.35) if secs <= 10 else Color.WHITE


func _on_boss_word_broken(remaining: int, total: int) -> void:
	if boss_words_label == null:
		return
	boss_words_label.text = "还剩 %d / %d 个单词" % [remaining, total]


func _on_boss_battle_ended(victory: bool, bonus: int) -> void:
	if boss_panel != null:
		boss_panel.hide()
	GameFeel.play_bgm("main", 0.8)
	# 紧接着会推波次、弹「第 N 波清空」，孩子更需要看到的是 BOSS 结算
	_skip_next_wave_banner = true
	if victory:
		_show_wave_banner("[center][color=#ffd95c][font_size=26]👑 BOSS 击破！+%d 分[/font_size][/color][/center]" % bonus, 2.6)
	else:
		# 失败横幅不弹到 BOSS 条上（此时 BOSS 条刚隐藏，但横幅位置保持一致更好读）
		_show_wave_banner("[center][color=#ff9d5c][font_size=22]BOSS 跑了…基地 -%d HP[/font_size][/color][/center]" % Global.BOSS_TIMEOUT_DAMAGE, 2.4)


func _on_wave_cleared(wave: int) -> void:
	if _skip_next_wave_banner:
		# BOSS 战刚结束：保留「BOSS 击破 / 逃跑」那条，不被清空横幅盖掉
		_skip_next_wave_banner = false
		_wave_report = ""
	else:
		# 不立刻显示：等下一波的主题一起拼成一条横幅，否则两条会互相盖掉
		_wave_report = "🎉 第 %d 波清空 · 用时 %.0fs · +%d 分 · 最高连击 x%d" % [
			wave, Global.current_wave_seconds(), Global.current_wave_score(), Global.wave_best_combo]
	if Global.is_game_active:
		_play_tone(784.0, 0.14, 0.18)


## 新一波开始了：上面那行战绩 + 这一波的「性格」（急速 / 装甲 / 蜂群 / 精英）
func _on_wave_modifier_changed(id: String, cn: String, tip: String) -> void:
	if Global.sentence_mode:
		if wave_banner != null:
			wave_banner.modulate.a = 0.0
		if wave_banner_bg != null:
			wave_banner_bg.modulate.a = 0.0
		return
	_on_wave_changed(Global.current_wave, Global.wave_kills, Global.wave_target)
	if wave_banner == null:
		return
	var lines: Array = []
	if _wave_report != "":
		lines.append("[color=#5cff9d][font_size=16]%s[/font_size][/color]" % _wave_report)
	lines.append("[color=%s][font_size=21]第 %d 波 · %s[/font_size][/color]" % [Global.modifier_color(id), Global.current_wave, cn])
	if tip != "":
		lines.append("[color=#cfe3ff][font_size=14]%s[/font_size][/color]" % tip)
	_show_wave_banner("[center]" + "\n".join(lines) + "[/center]", 2.4)
	_wave_report = ""


func _show_wave_banner(bbcode: String, hold_sec: float = 2.0, top: float = 234.0) -> void:
	if wave_banner == null:
		return
	# 战场竖直中上方：盖不住顶部 HUD，也不压住刚刷出来的第一排敌人；
	# 带半透明底板，过场时不会被敌人的 emoji 身体吃掉
	wave_banner.offset_top = top
	wave_banner.offset_bottom = top + 104.0
	wave_banner.text = bbcode
	wave_banner.modulate.a = 1.0
	if wave_banner_bg != null:
		wave_banner_bg.offset_top = top - 6.0
		wave_banner_bg.offset_bottom = top + 110.0
		wave_banner_bg.modulate.a = 1.0
	if wave_banner_tween != null and wave_banner_tween.is_valid():
		wave_banner_tween.kill()
	wave_banner_tween = create_tween()
	wave_banner_tween.tween_interval(hold_sec)
	wave_banner_tween.tween_property(wave_banner, "modulate:a", 0.0, 0.5)
	if wave_banner_bg != null:
		wave_banner_tween.parallel().tween_property(wave_banner_bg, "modulate:a", 0.0, 0.5)


# ---------------------------------------------------------------- 方案 B：局内强化

## 波间弹三张卡：卡上是一个短英文词，敲出来就选中（不用鼠标）
func _build_upgrade_overlay() -> void:
	upgrade_overlay = Panel.new()
	upgrade_overlay.name = "UpgradeOverlay"
	upgrade_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	upgrade_overlay.z_index = 180
	upgrade_overlay.anchor_left = 0.5
	upgrade_overlay.anchor_right = 0.5
	upgrade_overlay.anchor_top = 0.5
	upgrade_overlay.anchor_bottom = 0.5
	upgrade_overlay.offset_left = -318.0
	upgrade_overlay.offset_right = 318.0
	upgrade_overlay.offset_top = -148.0
	upgrade_overlay.offset_bottom = 148.0
	upgrade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	upgrade_overlay.pivot_offset = Vector2(318, 148)
	upgrade_overlay.hide()

	var style := StyleBoxFlat.new()
	style.bg_color = Color("08192f")
	style.border_color = Color("42dada")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	upgrade_overlay.add_theme_stylebox_override("panel", style)
	middle_panel.add_child(upgrade_overlay)

	middle_panel.resized.connect(_fit_upgrade_overlay)
	upgrade_title = _make_label("", 19)
	upgrade_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upgrade_title.position = Vector2(0, 12)
	upgrade_title.size = Vector2(636, 28)
	upgrade_overlay.add_child(upgrade_title)
	upgrade_hint = _make_label("", 16)
	upgrade_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upgrade_hint.position = Vector2(0, 253)
	upgrade_hint.size = Vector2(636, 30)
	upgrade_overlay.add_child(upgrade_hint)

	upgrade_cards.clear()
	for i in range(3):
		var card := Panel.new()
		card.position = Vector2(14 + i * 206, 48)
		card.size = Vector2(196, 190)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(0.10, 0.12, 0.17, 0.98)
		cs.border_color = Color(1, 1, 1, 0.18)
		cs.set_border_width_all(2)
		cs.set_corner_radius_all(8)
		card.add_theme_stylebox_override("panel", cs)
		card.pivot_offset = card.size*0.5
		var stripe := ColorRect.new()
		stripe.color = Color("4aceec")
		stripe.position = Vector2(68,8)
		stripe.size = Vector2(60,4)
		card.add_child(stripe)
		upgrade_overlay.add_child(card)

		var word_label := _make_label("", 30)
		word_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		word_label.position = Vector2(0, 18)
		word_label.size = Vector2(196, 40)
		card.add_child(word_label)
		word_label.hide()
		var tiles: Array[Label] = []
		for j in range(6):
			var tile := _make_label("", 28)
			tile.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tile.size = Vector2(29, 42)
			card.add_child(tile)
			tiles.append(tile)

		var cn_label := _make_label("", 18)
		cn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cn_label.position = Vector2(0, 68)
		cn_label.size = Vector2(196, 26)
		card.add_child(cn_label)

		var desc_label := _make_label("", 15)
		desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_label.add_theme_color_override("font_color", Color(0.78, 0.84, 0.92, 0.95))
		desc_label.position = Vector2(12, 100)
		desc_label.size = Vector2(172, 82)
		card.add_child(desc_label)

		upgrade_cards.append({"panel": card, "word": word_label, "cn": cn_label, "desc": desc_label, "tiles": tiles})


func _fit_upgrade_overlay() -> void:
	var fit := minf(1.95, minf((middle_panel.size.x - 20.0) / 636.0, (middle_panel.size.y - 30.0) / 296.0))
	upgrade_overlay.scale = Vector2.ONE * maxf(0.1, fit)


func _on_upgrade_offer(offers: Array) -> void:
	if upgrade_overlay == null:
		return
	_fit_upgrade_overlay()
	upgrade_title.text = "第 %d 波胜利！  拼出一张卡上的英文，就能带走它" % Global.current_wave
	if wave_banner_tween != null and wave_banner_tween.is_valid():
		wave_banner_tween.kill()
	wave_banner.modulate.a = 0.0
	if wave_banner_bg != null:
		wave_banner_bg.modulate.a = 0.0
	upgrade_overlay.show()
	for i in range(upgrade_cards.size()):
		var card: Dictionary = upgrade_cards[i]
		if i < offers.size():
			var id := String(offers[i])
			var panel: Panel = card["panel"]
			panel.scale = Vector2.ONE*0.88
			create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).tween_property(panel,"scale",Vector2.ONE,0.24).set_delay(i*0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			panel.show()
			var word_label: Label = card["word"]
			word_label.text = id
			for j in range(card.tiles.size()):
				var tile: Label = card.tiles[j]
				tile.visible = j < id.length()
				if tile.visible:
					tile.text = id[j]
					tile.position = Vector2(98 - 14.5 * id.length() + 29 * j, 15)
			word_label.add_theme_color_override("font_color", Color.from_string(UpgradeSystem.color_for(id), Color.WHITE))
			var cn_label: Label = card["cn"]
			cn_label.text = UpgradeSystem.title_for(id)
			cn_label.add_theme_color_override("font_color", Color.from_string(UpgradeSystem.color_for(id), Color.WHITE))
			var desc_label: Label = card["desc"]
			desc_label.text = UpgradeSystem.desc_for(id)
		else:
			(card["panel"] as Panel).hide()
	_update_upgrade_highlight("")
	_play_tone(880.0, 0.1, 0.14)


func _on_upgrade_ended() -> void:
	if upgrade_overlay != null:
		upgrade_overlay.hide()


func _on_weapon_mastery_changed(_weapon_name: String, _charge: int, _needed: int):
	_update_upgrade_label()

func _on_upgrade_picked(id: String) -> void:
	var lv := Global.upgrade_level(id)
	var name_text: String = UpgradeSystem.label_for(id)
	if lv > 0:
		name_text += " Lv%d" % lv
	var effect: String = UpgradeSystem.desc_for(id, true).replace("\n", " · ")
	_show_wave_banner("[center][color=%s][font_size=20]获得：%s[/font_size][/color]\n[color=#dcdcdc][font_size=15]%s[/font_size][/color]\n第 %d 波 · %s[/center]" % [UpgradeSystem.color_for(id), name_text, effect, Global.current_wave, Global.modifier_cn()], 2.2)
	_play_tone(1046.0, 0.14, 0.18)


func _on_upgrade_chosen(_id: String) -> void:
	_update_upgrade_label()


func _update_upgrade_label() -> void:
	if upgrade_label == null:
		return
	upgrade_label.text = "强化：%s\n武器：%s" % [UpgradeSystem.owned_summary(), Global.weapon_status_text()]


## 已敲的前缀是哪张卡：匹配的那张亮起来，其余压暗，孩子知道自己在选哪个
func _update_upgrade_highlight(input_text: String, mistake := false) -> void:
	if upgrade_overlay == null or not upgrade_overlay.visible:
		return
	upgrade_hint.text = "战斗已暂停  ·  黄色是下一键  ·  按退格键可以换卡"
	upgrade_hint.modulate = Color("ffda83") if mistake else Color("bce4ff")
	if mistake:
		upgrade_hint.text = "没关系，进度还在！再试试黄色的字母"
	for card in upgrade_cards:
		var panel: Panel = card["panel"]
		if not panel.visible:
			continue
		var word_label: Label = card["word"]
		var word := word_label.text
		var matches := word.begins_with(input_text)
		var focused := matches and not input_text.is_empty()
		panel.modulate = Color.WHITE if matches else Color(0.59, 0.63, 0.72)
		var frame := panel.get_theme_stylebox("panel") as StyleBoxFlat
		frame.border_color = Color("55f5cb") if focused else Color("375473")
		frame.bg_color = Color("103c48") if focused else Color("102642")
		for j in range(word.length()):
			var tile: Label = card.tiles[j]
			tile.position.y = 15
			var ink := Color("e4eeff")
			if matches and j < input_text.length():
				ink = Color("58ffb4")
			elif matches and j == input_text.length():
				ink = Color("ffda60")
				tile.position.y = 11
			tile.add_theme_color_override("font_color", ink)
		if focused and input_text.length() < word.length():
			var lead := "没关系，接着按" if mistake else "下一键"
			upgrade_hint.text = "%s  %s    ·    已拼 %d / %d    ·    退格可以改" % [lead, word[input_text.length()], input_text.length(), word.length()]


## 通关一关：明确告诉孩子「进了哪一关 / 哪个教材单元」
func _on_lesson_cleared(cleared_index: int, next_index: int) -> void:
	_refresh_tier_label()
	var lesson := WordBank.get_lesson(next_index)
	if lesson.is_empty():
		_show_wave_banner("[center][color=#ffd95c][font_size=20]🏆 第 %d 关打完，全部关卡通关了！[/font_size][/color][/center]" % cleared_index, 2.6)
		return
	var next_hint := WordBank.next_lesson_hint()
	_show_wave_banner("[center][color=#5cff9d][font_size=19]✅ 第 %d 关通关！下一关：%s[/font_size][/color][/center]" % [cleared_index, next_hint], 2.6)
	_play_tone(988.0, 0.16, 0.2)

## 菜单 / 结算这类全屏面板打开时，把战场底部那几件（输入回显、炮台、武器充能条）
## 收起来。窗口按屏幕放大 2 倍以后，它们会和菜单按钮叠在一起。
# ---------------------------------------------------------------- 虚拟键盘 / 主题舞台

## 战场背景（主题关卡换舞台）：一定要插到 MiddlePanel 的最前面，否则会盖住敌人和 HUD
func _build_theme_backdrop() -> void:
	if theme_backdrop != null:
		return
	theme_backdrop = ThemeBackdrop.new()
	theme_backdrop.name = "ThemeBackdrop"
	middle_panel.add_child(theme_backdrop)
	middle_panel.move_child(theme_backdrop, 0)


## 开局套上这一局的舞台：主题挑战局换背景 + 敌人造型，主线关卡回到灰底
func _apply_theme_stage() -> void:
	if theme_backdrop != null:
		theme_backdrop.set_stage(Global.run_theme)
	if not ThemeStage.has_stage(Global.run_theme):
		return
	var style: Dictionary = ThemeStage.style_for(Global.run_theme)
	_show_wave_banner("[center][color=#%s][font_size=26]%s %s[/font_size][/color]\n[color=#c3d2e4][font_size=15]%s[/font_size][/color][/center]" % [style.accent.to_html(false), style.icon, style.label, style.tip], 2.4)


## 悬浮虚拟键盘：只做指法提示，不接管输入（输入还是真实键盘）。
## 以前钉在左栏底部，现在放在一层铺满全屏的悬浮层里：鼠标按住就能拖到屏幕任意位置，
## 位置会存盘，右键回默认位置。不能留在左栏里：MiddlePanel 开了 clip_contents，
## 拖到战场上方的键盘会被裁掉 / 盖住。
func _build_keyboard() -> void:
	if keyboard != null:
		return
	keyboard_layer = Control.new()
	keyboard_layer.name = "KeyboardLayer"
	keyboard_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	keyboard_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	keyboard_layer.offset_left = 0.0
	keyboard_layer.offset_top = 0.0
	keyboard_layer.offset_right = 0.0
	keyboard_layer.offset_bottom = 0.0
	add_child(keyboard_layer)
	# 压在战场之上、但要在结算 / 暂停 / 菜单这些弹窗之下
	var above := get_node_or_null("SkillVisuals")
	if above != null:
		move_child(keyboard_layer, above.get_index() + 1)

	keyboard = VirtualKeyboard.new()
	keyboard.name = "VirtualKeyboard"
	keyboard.size = VirtualKeyboard.PREFERRED_SIZE
	keyboard.position = Vector2.ZERO
	keyboard.visible = false
	# 暂停时也还能拖（这节点只处理鼠标，不会把战场从暂停里放出来）
	keyboard.process_mode = Node.PROCESS_MODE_ALWAYS
	keyboard.drag_finished.connect(_on_keyboard_drag_finished)
	keyboard_layer.add_child(keyboard)
	# 默认落点要等布局算完才准（否则拿到的是 0 尺寸）
	call_deferred("_place_keyboard_initial")
	var engine := get_node_or_null("TypingEngine")
	if engine != null and engine.has_signal("char_typed") and not engine.char_typed.is_connected(_on_char_typed):
		engine.char_typed.connect(_on_char_typed)


## 默认落点：左下角（以前钉在左栏底部的位置），底下给左栏玩法提示留一条
func _keyboard_default_pos() -> Vector2:
	var area := size
	if keyboard_layer != null and keyboard_layer.size.x > 100.0 and keyboard_layer.size.y > 100.0:
		area = keyboard_layer.size
	if area.x < 100.0 or area.y < 100.0:
		area = get_viewport_rect().size
	var kb: Vector2 = VirtualKeyboard.PREFERRED_SIZE
	return Vector2(16.0, maxf(16.0, area.y - kb.y - 96.0))


func _place_keyboard_initial() -> void:
	if keyboard == null:
		return
	var home := _keyboard_default_pos()
	keyboard.set_home_position(home)
	var saved := _load_keyboard_pos()
	keyboard.place_at(saved if (saved.x >= 0.0 and saved.y >= 0.0) else home)


func _on_keyboard_drag_finished(pos: Vector2) -> void:
	_save_keyboard_pos(pos)


func _ui_layout_path() -> String:
	if DisplayServer.get_name() == "headless" or OS.get_cmdline_args().has("--script"):
		return TEST_UI_LAYOUT_PATH
	return UI_LAYOUT_PATH


func _load_keyboard_pos() -> Vector2:
	var cfg := ConfigFile.new()
	if cfg.load(_ui_layout_path()) != OK:
		return Vector2(-1, -1)
	var saved = cfg.get_value("keyboard", "pos", Vector2(-1, -1))
	if typeof(saved) != TYPE_VECTOR2:
		return Vector2(-1, -1)
	return saved


func _save_keyboard_pos(pos: Vector2) -> void:
	var path := _ui_layout_path()
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("keyboard", "pos", pos)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	cfg.save(path)


func _on_key_hints_changed(letters: Array) -> void:
	if keyboard != null:
		keyboard.set_expected(letters)


## 每敲一个键，虚拟键盘上对应的那格闪一下（白 = 对，红 = 错）
func _on_char_typed(char_text, is_correct) -> void:
	if keyboard == null:
		return
	var text := String(char_text)
	if text == "":
		return
	var ch := text.substr(text.length() - 1, 1) if bool(is_correct) else text.substr(0, 1)
	keyboard.flash(ch, bool(is_correct))


## 菜单里的主题关卡入口：不用翻图鉴，一键直接进某个主题的舞台
func _build_theme_stage_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	for section in WordBank.album_sections("all"):
		var key := String(section.key)
		var style: Dictionary = ThemeStage.style_for(key)
		var button := Button.new()
		button.text = "%s %s" % [String(section.icon), String(section.cn)]
		button.process_mode = Node.PROCESS_MODE_ALWAYS
		button.custom_minimum_size = Vector2(92, 38)
		button.add_theme_font_size_override("font_size", 14)
		button.tooltip_text = "主题关卡：%s" % String(style.get("tip", ""))
		button.pressed.connect(func(): _on_theme_challenge_requested(key))
		row.add_child(button)
	return row


func _set_battlefield_chrome_visible(on: bool) -> void:
	if input_label != null:
		input_label.visible = on
	if keyboard != null:
		keyboard.visible = on
	var turret := middle_panel.get_node_or_null("Turret")
	if turret != null:
		turret.visible = on
	var bar := middle_panel.get_node_or_null("WeaponTimerBar")
	if bar != null:
		bar.hide()
