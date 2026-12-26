extends Area2D

const ExplosionScene = preload("res://scenes/Explosion.tscn")

var hp: int = 20
var max_hp: int = 20
var speed: float = 30.0
var damage_to_base: int = 5
var dodge_chance: float = 0.0
var score_value: int = 10
var type: String = "STANDARD"
var base_modulate: Color = Color.WHITE
var is_frozen: bool = false
var is_dying: bool = false
var freeze_timer: Timer
var knockback_velocity: Vector2 = Vector2.ZERO
var incoming_damage: int = 0
var word: String = ""
var word_cn: String = ""
var word_example: String = ""
var word_tier: int = 1
var word_emoji: String = ""
# 敌人本体的 emoji 标签（用单词的图当身体，每只怪长得都不一样）
var emoji_body: Label
var body_scale: float = 1.0
var avatar: Node2D
var word_recorded: bool = false
var _typed_prefix: String = ""
## 填空挑战：按原单词确定性挖空；fill_answer 保存被挖空的缺失字母（用于校验/展示）。
## 可见的保留字母只是提示，玩家仍须按顺序输入完整单词。
var fill_answer: String = ""
var fill_hidden: Array[int] = []
var boss_words: Array = []
var boss_word_index: int = 0
## 全屏 BOSS 战里的大 BOSS（每 5 波一次）：体型更大、词更多、有倒计时
var mega_boss: bool = false
var is_locked: bool = false
var _wobble_time: float = 0.0
## 炮火限流用：上一次被炮弹命中的时刻（毫秒）
var _last_artillery_ms: int = 0
## 出生后过了多久（「寒冰力场」强化只压前几秒）
var _age: float = 0.0
## 被电弧咬到的时刻（毫秒）：同一只敌人在 ZAP_CHAIN_GUARD_MS 内只被电一次
var _last_zap_ms: int = 0

## 寒冰力场：刚刷出来的敌人慢这么久
const ICE_SLOW_SECONDS := 2.5

## 逐字母点射的击退：每敲对一个字母把敌人往上顶多少设计像素。
## 以前直接给速度、并且随「点射」强化和「力量」技能翻倍，POWER 叠满时
## 每个字母能顶回去 300+ 设计像素 —— 5 个字母的词敲到第三个就飞出屏幕顶部了。
const TYPING_KNOCKBACK_BASE := 8.0
## 单次击退的硬上限（设计像素）：不管叠了多少强化，一个字母最多顶回这么远
const KNOCKBACK_MAX_PX := 26.0
## 击退的地板线（画布像素）：顶部 HUD 条高 58，再给 HP 数字留出位置。
## 击退再猛也不会把敌人顶过这条线 —— 单词和 HP 一旦飞出去，孩子就找不到该敲谁了。
const FIELD_TOP_Y := 118.0
## 电弧连锁去抖：同一只敌人这么短时间内只被电一次（防止一次爆炸到处连）
const ZAP_CHAIN_GUARD_MS := 300

# 互相推开的范围（横向 / 纵向），先把敌人分开，单词才看得清
const SEPARATION_RANGE_X := 96.0
const SEPARATION_RANGE_Y := 66.0
## 敌人中心距战场左右边的最小距离（单词标签宽度的一半）
const FIELD_MARGIN := 100.0

func _ready():
	add_to_group("enemies")
	_build_emoji_body()
	if type != "BOSS":
		var kind := type if type in ["SCOUT", "TANK", "FROST", "HEAL", "BOMB"] else "STANDARD"
		var drone := Sprite2D.new()
		drone.name = "DockyardChassis"
		drone.texture = load("res://assets/dock/%s.svg" % ("Medic" if kind == "HEAL" else kind))
		drone.position.y = -20
		drone.scale = Vector2.ONE * (0.38 if kind == "TANK" else 0.34)
		add_child(drone)
		$Sprite2D.hide()
		$Sprite2D.z_index = -1
		$WordLabel.offset_top = 23
		$HPLabel.position.y = -86
		$WordLabel.add_theme_constant_override("outline_size", 6)
		$WordLabel.add_theme_color_override("font_outline_color", Color("041329"))
	_tint_for_wave_modifier()
	$WordLabel.z_index = 16
	$HPLabel.z_index = 15
	emoji_body.z_index = 15
	if type == 'BOSS':
		$HPLabel.hide()
		$Sprite2D.hide()
		avatar = preload('res://scripts/StarDragon.gd').new()
		avatar.name = 'StarDragon'
		add_child(avatar)
	if not Global.fill_blank_changed.is_connected(_on_fill_blank_changed):
		Global.fill_blank_changed.connect(_on_fill_blank_changed)


## 波次主题得看得见：只改数值玩家感觉不到「这一波不一样」，
## 所以给身体和血量数字淡淡染上主题色（急速=橙、装甲=蓝、蜂群=绿、精英=粉）。
## 只染 22%：emoji 本身有颜色，染重了整只怪都发脏。
func _tint_for_wave_modifier() -> void:
	if type == "BOSS" or mega_boss:
		return
	var tint := Color(Global.modifier_color())
	if emoji_body != null:
		emoji_body.modulate = Color(1, 1, 1).lerp(tint, 0.22)
		emoji_body.add_theme_color_override("font_outline_color", tint.darkened(0.35))
	if has_node("HPLabel"):
		($HPLabel as Label).add_theme_color_override("font_color", tint.lightened(0.3))


## 敌人本体直接用单词的 emoji（🐺 / 🍎 / 🚀）。
## 这是「图词关联」最直接的落地：孩子看到 🐺 去敲 WOLF，比看红色圆点 + 文字记得牢得多，
## 同时解决了场景里一堆一模一样的红色圆点、看不出区别的问题。
func _build_emoji_body() -> void:
	if emoji_body != null:
		return
	emoji_body = Label.new()
	emoji_body.name = "EmojiBody"
	emoji_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emoji_body.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	emoji_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emoji_body.z_index = 1
	add_child(emoji_body)
	_update_emoji_body()


## emoji 大小跟着敌人尺寸走（SCOUT 小、TANK / BOSS 大），没图的单词就只留图形身体
func _update_emoji_body() -> void:
	if emoji_body == null:
		return
	if word_emoji == "":
		emoji_body.text = ""
		return
	var font_size := 24
	var box: float = float(font_size) + 12.0
	emoji_body.add_theme_font_size_override("font_size", font_size)
	emoji_body.offset_left = -box * 0.5
	emoji_body.offset_top = -box * 0.5
	emoji_body.offset_right = box * 0.5
	emoji_body.offset_bottom = box * 0.5
	emoji_body.text = word_emoji


func set_word_data(item: Dictionary) -> void:
	word = String(item.get("w", ""))
	word_cn = String(item.get("cn", ""))
	word_example = String(item.get("s", ""))
	word_tier = int(item.get("tier", 1))
	word_emoji = String(item.get("e", ""))
	word_recorded = false
	_typed_prefix = ""
	_rebuild_fill_pattern()
	_refresh_word_label()
	_update_emoji_body()

func _on_fill_blank_changed(_enabled: bool) -> void:
	_typed_prefix = ""
	_refresh_word_label()

## 按 40% 比例均匀挖空，但最多挖掉 n-1 个：永远至少保留 1 个可见字母，
## 两字母词也保留首字母作为提示（不再整词全空）。
func _rebuild_fill_pattern() -> void:
	fill_answer = ""
	fill_hidden.clear()
	var n := word.length()
	if n < 2:
		return
	var hide_n: int = clampi(int(ceil(float(n) * 0.4)), 1, n - 1)
	for k in range(hide_n):
		fill_hidden.append(1 + int(floor((float(k) + 0.5) * float(n - 1) / float(hide_n))))
	for idx in fill_hidden:
		fill_answer += word.substr(idx, 1)

func is_fill_mode() -> bool:
	return Global.fill_blank_mode and word != "" and fill_answer != ""

## 当前这个敌人实际需要玩家输入的串：填空模式显示部分提示字母，
## 但玩家必须输入完整单词（保留的提示字母也要自己敲）。
func get_input_word() -> String:
	return word


func set_boss_words(words_list: Array) -> void:
	boss_words = words_list.duplicate()
	boss_word_index = 0
	_apply_current_boss_word()


## 全屏 BOSS 战的大 BOSS：体型、配色、速度都和普通波末 BOSS 不同，
## 它是这一场的主角，所以不能只靠一个 hp 数字区分。
func set_boss_challenge(words_list: Array) -> void:
	mega_boss = true
	set_boss_words(words_list)
	body_scale = maxf(body_scale, 1.9)
	# 走得很慢：倒计时才是压力来源，不能让它自己走进基地
	speed *= 0.35
	var spr := get_node_or_null("Sprite2D") as Sprite2D
	if spr:
		spr.scale *= 1.35
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col:
		col.scale *= 1.35
	base_modulate = Color(1.0, 0.32, 0.55)
	_apply_body_tint(base_modulate)
	_layout_labels()
	# 大 BOSS 的身体比普通怪大一圈，单词再往下让 20px，不被 emoji 压住
	if has_node("WordLabel"):
		var word_label := $WordLabel as RichTextLabel
		word_label.offset_top += 20.0
		word_label.offset_bottom += 20.0
	_update_emoji_body()
	_refresh_word_label()


## 限时到了：BOSS 退场（不算击杀，不给分）
func retreat() -> void:
	if is_dying:
		return
	is_dying = true
	show_floating_text("ESCAPED", Color(1.0, 0.55, 0.45))
	var tw := create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	tw.tween_callback(queue_free)


func _apply_current_boss_word() -> void:
	if boss_word_index >= 0 and boss_word_index < boss_words.size():
		set_word_data(boss_words[boss_word_index])


## 玩家当前输入的字母，前缀对得上就高亮，让小朋友看见自己打到哪了。
func set_locked(locked: bool) -> void:
	if is_locked == locked:
		return
	is_locked = locked
	_refresh_word_label()


func highlight(typed: String) -> void:
	if _typed_prefix == typed:
		return
	_typed_prefix = typed
	_refresh_word_label()


func _refresh_word_label() -> void:
	if not has_node("WordLabel"):
		return
	var lbl: RichTextLabel = $WordLabel
	if word == "":
		lbl.text = ""
		return
	if is_fill_mode():
		_refresh_fill_label(lbl)
		return
	# 逐字高亮：所有「以当前输入为前缀」的敌人一起变绿，孩子能看见自己这一串字母还能打到谁。
	# 以前只会给「锁定的那一只」上色，而锁定又是自动选的，看起来就像游戏在替他选目标。
	# 不匹配的几只不再涂红：自由选目标以后，场上大部分词都是「不匹配」的红，只会满屏噪音。
	var head: String = word
	if _typed_prefix != "" and word.begins_with(_typed_prefix):
		head = "[color=#5cff9d]%s[/color][u][color=#ffda61]%s[/color][/u]%s" % [_typed_prefix, word.substr(_typed_prefix.length(),1),word.substr(_typed_prefix.length()+1)]
	var lock_mark := "[color=#ffd95c]▶[/color] " if is_locked else ""
	# 战场上的标签必须短：emoji + 单词一行、中文一行。
	# 例句以前也贴在这里，四行文字一多就互相压成一团，改到打对后的底部提示里显示。
	var word_size: int = 28
	if word.length() >= 12:
		word_size = 14
	elif word.length() >= 9:
		word_size = 16
	elif word.length() >= 7:
		word_size = 18
	var lines := PackedStringArray()
	if type == "BOSS" and boss_words.size() > 1:
		var crown := '天穹龙王' if mega_boss else '巡航翼龙'
		crown += ' · 露核' if boss_word_index+1 == boss_words.size() else ' · 破甲'
		word_size = 38 if word.length() <= 12 else 27
		var crown_color := "#ffac80" if mega_boss else "#ffd95c"
		lines.append("[center][color=%s][font_size=22]%s %d/%d[/font_size][/color][/center]" % [crown_color, crown, boss_word_index + 1, boss_words.size()])
	var special_mark := ""
	if type == "BOMB":
		special_mark = "💣 "
	elif type == "FROST":
		special_mark = "❄️ "
	elif type == "HEAL":
		special_mark = "💚 "
	# 单词图已经贴在敌人身体上了，标签里不再重复，免得一行两个 emoji 看着笭
	lines.append("[center][font_size=%d]%s%s%s[/font_size][/center]" % [word_size, lock_mark, special_mark, head])
	if word_cn != "":
		lines.append("[center][color=#b4e6ff][font_size=21]%s[/font_size][/color][/center]" % word_cn)
	lbl.text = "\n".join(lines)


func _refresh_fill_label(lbl: RichTextLabel) -> void:
	var lines := PackedStringArray()
	if type == "BOSS" and boss_words.size() > 1:
		var crown := "天穹龙王" if mega_boss else "巡航翼龙"
		crown += " · 露核" if boss_word_index + 1 == boss_words.size() else " · 破甲"
		var crown_color := "#ffac80" if mega_boss else "#ffd95c"
		lines.append("[center][font_size=21][color=%s]%s %d/%d[/color][/font_size][/center]" % [crown_color, crown, boss_word_index + 1, boss_words.size()])
	if word_cn != "":
		lines.append("[center][font_size=24][color=#ffe08a]%s[/color][/font_size][/center]" % word_cn)
	var n := word.length()
	var typed := _typed_prefix if word.begins_with(_typed_prefix) else ""
	var typed_len := typed.length()
	var slots := PackedStringArray()
	for i in range(n):
		var ch := word.substr(i, 1)
		if i < typed_len:
			# 已敲过的位置（含原本可见的提示字母）一起变绿
			slots.append("[color=#5cff9d]%s[/color]" % ch)
		elif i == typed_len:
			# 下一个该敲的位置：空格显示下划线，可见提示字母也标黄加下划线
			if fill_hidden.has(i):
				slots.append("[u][color=#ffda61]_[/color][/u]")
			else:
				slots.append("[u][color=#ffda61]%s[/color][/u]" % ch)
		elif fill_hidden.has(i):
			slots.append("[color=#a9c7e8]_[/color]")
		else:
			slots.append("[color=#f2fbff]%s[/color]" % ch)
	var slot_pattern := " ".join(slots)
	var pattern_size := 30 if n <= 6 else (26 if n <= 9 else (22 if n <= 12 else 18))
	var lock_mark := "[color=#ffd95c]▶[/color] " if is_locked else ""
	lines.append("[center][font_size=%d]%s%s[/font_size][/center]" % [pattern_size, lock_mark, slot_pattern])
	lbl.text = "\n".join(lines)
	# 填空模式里模式串带空格，给长词更宽的居中标签，避免被裁掉。
	lbl.offset_left = minf(lbl.offset_left, -185.0)
	lbl.offset_right = maxf(lbl.offset_right, 185.0)


## 玩家把这个敌人身上的单词完整打对：记正确、给反馈、消灭。
## 这是「主要输出」：不管敌人剩多少血，打对整词直接消灭，并累积连击。
func typed_kill() -> void:
	if is_dying:
		return
	record_word(true)
	var combo_bonus := Global.register_word_hit()
	var combo := Global.word_combo
	# 打击感：顿帧 + 震动 + 音高随连击升高的「叮」
	GameFeel.on_word_hit(combo, 1.15 if type == "TANK" else 1.0)
	if word_cn != "":
		show_floating_text(word_cn, Color(0.45, 1.0, 0.6))
	else:
		show_floating_text("+" + str(score_value), Color(0.45, 1.0, 0.6))
	if combo >= 2:
		show_floating_text("连击 x%d" % combo, Color(1.0, 0.86, 0.3), -30.0)
	# 例句不上战场，但也不想丢：打对后到底部小提示里复一遍
	Global.notify_word_learned(word, word_cn, word_example)
	# 当前装备的武器靠击破敌人攒熟练度；长词（8 字母以上）额外 +1。
	# 放在学习提示之后触发：若本次刚好升级，武器升级提示不会被“学会单词”盖掉。
	Global.add_weapon_mastery(1 + (1 if word.length() >= 8 else 0))
	if Global.quick_kill_ready(word.length()):
		_finish_wounded_enemy()
	if type == "BOSS" and boss_word_index + 1 < boss_words.size():
		boss_word_index += 1
		if avatar: avatar.sync(self)
		hp = maxi(1, int(ceil(float(max_hp) * float(boss_words.size() - boss_word_index) / float(boss_words.size()))))
		_update_hp_label()
		apply_knockback(Vector2(0.0, -140.0 * Global.CANVAS_SCALE))
		_flash_damage()
		_apply_current_boss_word()
		show_floating_text("BREAK! %d/%d" % [boss_word_index, boss_words.size()], Color(1.0, 0.86, 0.3), -20.0)
		Global.add_score(combo_bonus + 15)
		if Global.boss_battle_active:
			# BOSS 战里每破一个词都推一圈冲击波：孩子在数「还剩几个」
			Global.notify_boss_word_broken(boss_words.size() - boss_word_index, boss_words.size())
			_spawn_shockwave(420.0, 0.5)
			GameFeel.do_shake(7.0)
		return
	die()
	Global.add_score(combo_bonus)


# 只从完整拼写触发一次。辅助目标只走战斗死亡，不记词、不加连击。
func _finish_wounded_enemy() -> void:
	var victim = null
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or other.is_queued_for_deletion() or other.is_dying:
			continue
		if other.type == "BOSS" or other.hp * 2 > other.max_hp or other.position.y < 0:
			continue
		if victim == null or other.global_position.y > victim.global_position.y:
			victim = other
	if victim != null:
		victim.show_floating_text("连击助攻", Color("5cff9d"))
		victim.die()


func record_word(correct: bool) -> void:
	if word_recorded or word == "":
		return
	word_recorded = true
	WordBank.record_result(word, correct)

func register_incoming_damage(amount: int):
	incoming_damage = max(incoming_damage + amount, 0)

## 实际下落位移（像素/秒）：类型基础值 × 难度 × 波次主题 × 长词折扣。
## speed 本身不含长词折扣，折扣在每帧算——这样 BOSS 换词（set_word_data
## 会被反复调用）不会让速度越乘越慢。
func fall_step() -> float:
	return speed * Global.CANVAS_SCALE * Global.word_speed_factor(word.length()) * Global.enemy_speed_scale


func setup(p_type: String):
	type = p_type
	var data = Global.GameConfig.ENEMY_TYPES.get(type, Global.GameConfig.ENEMY_TYPES["STANDARD"])
	hp = data.hp
	max_hp = hp
	speed = data.speed * Global.enemy_speed_factor()
	damage_to_base = data.damage
	dodge_chance = data.get("dodge_chance", 0.0)
	score_value = data.score
	body_scale = float(data.get("scale", 1.0))
	if data.has("texture"):
		$Sprite2D.texture = _load_body_texture(String(data.texture))
		$Sprite2D.scale = Vector2(data.scale, data.scale)
	$CollisionShape2D.scale = Vector2(data.scale, data.scale)
	if type == "BOSS":
		base_modulate = Color(1.0, 0.45, 0.25)
		_apply_body_tint(base_modulate)
	elif type == "BOMB":
		base_modulate = Color(1.0, 0.58, 0.22)
		_apply_body_tint(base_modulate)
	elif type == "FROST":
		base_modulate = Color(0.45, 0.88, 1.0)
		_apply_body_tint(base_modulate)
	elif type == "HEAL":
		base_modulate = Color(0.42, 1.0, 0.62)
		_apply_body_tint(base_modulate)
	_update_hp_label()
	_layout_labels()


## 主题关卡的敌人造型：assets/theme_bodies/<theme>_<体型>.svg（tools/gen_theme_bodies.py 生成）。
## 主题局里身体换成这一关的配色与轮廓（并去掉场景里那层红色染色，颜色才是本来的）；
## 主线关卡 / 找不到文件时照旧用原来的敌人身体图。
func _load_body_texture(default_file: String) -> Texture2D:
	var theme_key := String(Global.run_theme)
	if theme_key == "":
		return load("res://assets/" + default_file)
	var kind := default_file.get_file().get_basename().trim_prefix("enemy_body_")
	var themed_path := "res://assets/theme_bodies/%s_%s.svg" % [theme_key, kind]
	if not ResourceLoader.exists(themed_path):
		return load("res://assets/" + default_file)
	var spr := get_node_or_null("Sprite2D") as Sprite2D
	if spr != null:
		spr.modulate = Color.WHITE
	return load(themed_path)


## 身体变大（TANK / BOSS）时，HP 和单词标签要跟着往外让，否则会被 emoji 压住
func _layout_labels() -> void:
	var s: float = maxf(body_scale, 1.0)
	var grow: float = (s - 1.0) * 40.0
	if has_node("HPLabel"):
		var hp_label := $HPLabel as Label
		hp_label.offset_top = -45.0 - grow
		hp_label.offset_bottom = -22.0 - grow
	if has_node("WordLabel"):
		var word_label := $WordLabel as RichTextLabel
		word_label.offset_top = 26.0 + grow
		word_label.offset_bottom = word_label.offset_top + 70.0

func apply_difficulty(multiplier: float):
	hp = int(ceil(hp * multiplier))
	max_hp = hp
	speed *= min(1.45, 0.85 + multiplier * 0.15)
	damage_to_base = int(ceil(damage_to_base * min(1.5, multiplier)))
	score_value = int(ceil(score_value * multiplier))
	# 波次主题：急速波更脆更快、装甲波更硬更慢……BOSS 不吃这套（它自己就是硬骨头）
	if type != "BOSS":
		hp = maxi(1, int(round(float(hp) * Global.modifier_value("hp", 1.0))))
		max_hp = hp
		speed *= Global.modifier_value("speed", 1.0)
	_update_hp_label()

func _process(delta):
	if is_dying or not Global.is_game_active:
		return
	if is_frozen and knockback_velocity.length() <= 5.0:
		return
	if knockback_velocity.length() > 0:
		position += knockback_velocity * delta
		knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 500 * Global.CANVAS_SCALE * delta)
		# 击退不能把敌人顶出战场顶部：单词和 HP 数字一旦飞出去，孩子就找不到该敲谁了
		var top_limit: float = knockback_top_limit()
		if position.y < top_limit:
			position.y = top_limit
			if knockback_velocity.y < 0.0:
				knockback_velocity.y = 0.0
	# 局内强化：缓速力场全场减速，寒冰力场只管刚出生的一小段（两者都随层数加强）
	_age += delta
	var step := fall_step()
	step *= 1.0 - Global.upgrade_value("TIME", [0.15, 0.22, 0.30])
	if Global.has_upgrade("ICE") and _age < Global.upgrade_value("ICE", [ICE_SLOW_SECONDS, 3.5, 5.0]):
		step *= 0.5
	position.y += step * delta
	# 摆动只给精灵，别把整只敌人（含头顶单词）一起转：孩子要正着看单词
	var spr := get_node_or_null("Sprite2D") as Sprite2D
	rotation = 0.0
	var rig := get_node_or_null("DockyardChassis") as Sprite2D
	if rig:
		rig.position.y = -20 + sin(_wobble_time * 3.0) * 2.5
		rig.rotation = sin(_wobble_time * 4.0) * (0.15 if type == "SCOUT" else 0.04)
	if type != "TANK" and type != "BOSS":
		_wobble_time += delta
		if spr:
			spr.rotation = sin(_wobble_time * 2.6) * 0.14
	elif spr:
		spr.rotation = 0.0
	_separate(delta)
	var panel := get_parent() as Control
	var panel_bottom: float = panel.size.y if panel else get_viewport_rect().size.y - 50
	# 面板还没布局（高度为 0）时不能当漏怪：无头运行或首帧会出现这种情况
	if panel_bottom <= 0.0:
		return
	if position.y > panel_bottom - 18.0:
		record_word(false)
		if type == "BOSS" and Global.boss_battle_active:
			# BOSS 战失败：结束这场 BOSS 战并推进波次，不让孩子卡在同一波
			Global.end_boss_battle(false)
			Global.break_combo()
			Global.take_base_damage(damage_to_base)
			GameFeel.on_leak()
			if Global.is_game_active:
				Global.advance_wave()
			queue_free()
			return
		if type == "BOSS":
			Global.wave_boss_active = false
			Global.wave_kills = maxi(0, Global.wave_target - 2)
			Global.wave_changed.emit(Global.current_wave, Global.wave_kills, Global.wave_target)
		# 漏怪也要推进这一波的进度：只扣血不推进，跟不上节奏的孩子会陷进
		# 「越漏越多、越多越漏」的死亡螺旋，再也追不回来
		Global.register_leak()
		Global.take_base_damage(damage_to_base)
		Global.break_combo()
		GameFeel.on_leak()
		queue_free()

## 敌人中心距战场左右边的最小距离（单词标签宽度的一半），随战场宽度自适应
func _field_margin(panel: Control) -> float:
	return clampf(panel.size.x * 0.14, 60.0 * Global.CANVAS_SCALE, 100.0 * Global.CANVAS_SCALE)


## 相邻敌人横向轻推：叠在一起时小朋友根本看不清该敲哪个词。
## 顺手把 x 夹回战场内：窗口改大改小后老敌人也不会被留在场外。
func _separate(_delta: float) -> void:
	var panel := get_parent() as Control
	if panel == null or panel.size.x <= 0.0:
		return
	var range_x: float = clampf(panel.size.x / 6.0, 72.0 * Global.CANVAS_SCALE, SEPARATION_RANGE_X * Global.CANVAS_SCALE)
	var push := 0.0
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or not is_instance_valid(other):
			continue
		if bool(other.get("is_dying")):
			continue
		var d: Vector2 = (other as Node2D).position - position
		if absf(d.y) > SEPARATION_RANGE_Y * Global.CANVAS_SCALE:
			continue
		var dist := absf(d.x)
		if dist >= range_x:
			continue
		var dir := 1.0 if d.x >= 0.0 else -1.0
		# 用开方让「快贴在一起」的那一对分得更急，中远距离不那么猛
		push -= dir * pow((range_x - dist) / range_x, 0.6)
	var margin := _field_margin(panel)
	var left: float = minf(margin, panel.size.x * 0.5)
	var right: float = maxf(panel.size.x - margin, left)
	if push != 0.0:
		# 按帧收敛（每帧最多修正 5px）：不和帧率挂钩，窗口缩小后几帧就能排开
		var fix: float = clampf(push * SEPARATION_RANGE_X * Global.CANVAS_SCALE * 0.22, -5.0 * Global.CANVAS_SCALE, 5.0 * Global.CANVAS_SCALE)
		position.x = clampf(position.x + fix, left, right)
	else:
		position.x = clampf(position.x, left, right)


func freeze(duration: float):
	is_frozen = true
	_apply_body_tint(Color(0.5, 0.8, 1.0))
	if freeze_timer and is_instance_valid(freeze_timer):
		freeze_timer.queue_free()
	freeze_timer = Timer.new()
	freeze_timer.one_shot = true
	freeze_timer.wait_time = duration
	freeze_timer.timeout.connect(_on_freeze_timeout)
	add_child(freeze_timer)
	freeze_timer.start()

func _on_freeze_timeout():
	is_frozen = false
	_apply_body_tint(base_modulate)


## 只给「身体图形」上色，emoji 保持原色。
## 图是孩子认词的锚点（🐺 = WOLF），染成蓝色/绿色反而会削弱图词关联。
func _apply_body_tint(color: Color) -> void:
	var spr := get_node_or_null("Sprite2D") as Sprite2D
	if spr:
		spr.modulate = color
	modulate = Color.WHITE

func apply_knockback(force: Vector2):
	knockback_velocity = force

## 爆炸武器的受控击退：只做有上限的向上小弹起，不施加横向推力。
## 避免火箭/手雷反复爆炸把怪物推到左右上角并堆成一团；接近顶部时不再上顶。
const EXPLOSION_KNOCKBACK_MAX_PX := 24.0
const EXPLOSION_TOP_MARGIN_PX := 56.0
func apply_explosion_knockback(_center_pos: Vector2, strength: float = 1.0) -> void:
	if is_dying or type == "BOSS" or is_frozen:
		return
	var safe_top: float = knockback_top_limit() + EXPLOSION_TOP_MARGIN_PX * Global.CANVAS_SCALE
	var room: float = position.y - safe_top
	var want: float = minf(room, EXPLOSION_KNOCKBACK_MAX_PX * Global.CANVAS_SCALE * clampf(strength, 0.35, 1.0))
	if want <= 1.0:
		return
	var vy: float = -sqrt(2.0 * 500.0 * Global.CANVAS_SCALE * want)
	# 清掉横向速度；只保留更强的向上击退（不覆盖用户打字造成的上顶）。
	knockback_velocity = Vector2(0.0, minf(knockback_velocity.y, vy))

## 敌人最多能被顶到哪儿（画布像素）：顶部 HUD 之下，单词和 HP 数字始终看得见
func knockback_top_limit() -> float:
	return FIELD_TOP_Y

## 击退（按位移版）：说「想顶回多少设计像素」就行，不用直接给速度。
## 减速度和 _process 里的衰减一致（500 画布像素/秒²），所以 v = √(2·a·d)。
## 好处：叠了多少强化都有一个硬上限（KNOCKBACK_MAX_PX），而且到头就不再推。
func knock_back_by(design_px: float) -> void:
	var want: float = clampf(design_px, 0.0, KNOCKBACK_MAX_PX) * Global.CANVAS_SCALE
	var room: float = maxf(position.y - knockback_top_limit(), 0.0)
	want = minf(want, room)
	if want <= 1.0:
		return
	apply_knockback(Vector2(0.0, -sqrt(2.0 * 500.0 * Global.CANVAS_SCALE * want)))

## 逐字母点射命中：轻微向上击退 + 受击闪白 + 扣 1 点血（不抢走整词击杀）
func on_typing_hit() -> void:
	if is_dying:
		return
	if not is_frozen:
		# 「点射」强化：每敲一个字母把目标往上顶一小段，层数越高顶得越远。
		# 这里是「位移」不是「速度」，所以不会因为叠强化就把敌人顶出屏幕。
		var push := TYPING_KNOCKBACK_BASE + Global.upgrade_value("POWER", [5.0, 9.0, 14.0])
		# 「力量」技能：击退也翻倍（伤害翻倍在这个游戏里看不出来，被顶回去看得见）
		push *= Global.get_knockback_multiplier()
		knock_back_by(push)
	# 局内强化「双倍点射」：每敲一个字母的伤害随层数递增（1 → 2 / 3 / 4）
	var chip := 1 + Global.upgrade_level("POWER")
	if hp > chip:
		hp -= chip
		_update_hp_label()
	_flash_damage()

func take_damage(amount: int, artillery: bool = true):
	if is_dying:
		return
	if dodge_chance > 0.0 and randf() < dodge_chance:
		show_floating_text("MISS", Color.YELLOW)
		return
	var applied := amount
	if artillery:
		# 炮火只能把敌人打残：限流（高射速武器不能多点叠加）+ 大面积折扣
		var now := Time.get_ticks_msec()
		if now - _last_artillery_ms < int(Global.GameConfig.ARTILLERY_MIN_INTERVAL * 1000.0):
			return
		_last_artillery_ms = now
		applied = maxi(1, int(round(float(amount) * Global.GameConfig.ARTILLERY_DAMAGE_SCALE)))
		# 炮火永远只能把怪物打残：任何怪物都不能被炮弹/光束打死，必须打对整词。
		applied = mini(applied, maxi(0, hp - 1))
	if type == "BOSS" or Global.locked_enemy == self:
		applied = mini(applied, maxi(0, hp - 1))
	if applied <= 0:
		return
	hp -= applied
	_update_hp_label()
	_flash_damage()
	if hp <= 0:
		die()

## 电弧伤害：只扣血、绝不秒杀。
## 以前这里是 execute() 直接消灭 —— 一条电弧能把满屏敌人（连 BOSS）都一发电死，
## 拿了这个强化整局就结束了。现在电弧只负责把敌人削薄，人头必须靠自己把词敲完。
const ZAP_RATIO := [0.25, 0.35, 0.45]
## BOSS 血比别人厚得多，同样比例就成了「一条电弧破一个词」，所以再打个折
const ZAP_BOSS_SCALE := 0.4

func take_zap_damage(level: int) -> void:
	if is_dying or hp <= 0:
		return
	var ratio: float = float(ZAP_RATIO[clampi(level, 1, 3) - 1])
	if type == "BOSS":
		ratio *= ZAP_BOSS_SCALE
	var dmg: int = int(round(float(max_hp) * ratio))
	# 永远留 1 点血：电弧只能替你把敌人削薄，打不死（否则和「打字才是输出」的设计相反）
	dmg = mini(dmg, hp - 1)
	if dmg <= 0:
		return
	hp -= dmg
	_update_hp_label()
	_flash_damage()
	show_floating_text("-%d" % dmg, Color(1.0, 0.93, 0.35))


func die():
	if is_dying:
		return
	is_dying = true
	if type == 'BOSS' and avatar: avatar.finish()
	Global.add_score(score_value)
	Global.register_enemy_killed(type == "BOSS")
	# 爆炸：按单词层级换色、按敌人类型缩放（TANK 炸得大）
	_spawn_explosion()
	_trigger_special_effect()
	if Global.has_upgrade("ZAP"):
		_zap_nearest()
	if Global.has_flame_active():
		apply_splash_damage()
	queue_free()


## 击杀爆炸。颜色跟单词层级挂钩：孩子能看出「我打掉的是新学的难词」。
func _spawn_explosion() -> void:
	var tier := clampi(word_tier, 1, 4)
	var color: Color = [Color(1.0, 0.55, 0.25), Color(0.35, 0.85, 1.0), Color(0.75, 0.5, 1.0), Color(1.0, 0.86, 0.3)][tier - 1]
	var big := type == "TANK" or type == "BOSS"
	var host := get_tree().current_scene
	if host == null:
		# 测试/无头场景下 current_scene 可能为空，退回用父面板，别再退而求其次丢特效
		host = get_parent()
	if host == null:
		return
	var boom := ExplosionScene.instantiate()
	host.add_child(boom)
	boom.global_position = global_position
	# 层级越高、体型越大，炸得越大、碎片越多
	boom.color = color
	boom.size_scale = (1.15 if big else 0.85) + float(tier - 1) * 0.25
	boom.debris_count = 8 + tier * 4 + (6 if big else 0)
	GameFeel.on_explosion(tier, big, type)
	if mega_boss:
		# BOSS 被击破：整屏推一圈冲击波
		_spawn_shockwave(_screen_radius(), 0.85)
		GameFeel.on_boss_defeated()


## 全屏 / 局部冲击波：挂在根节点下，不会被战场裁掉
func _spawn_shockwave(max_radius: float, life: float = 0.75) -> void:
	var host := get_tree().current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return
	var sw = load("res://scripts/Shockwave.gd").new()
	host.add_child(sw)
	sw.setup(global_position, base_modulate.lightened(0.25), max_radius, life)


## 盖过整个屏幕需要的半径（对角线）
func _screen_radius() -> float:
	var rect := get_viewport_rect().size
	return rect.length() * 0.75



## 局内强化「连锁电弧」：打掉这只时，给最近的另一只来一下
func _zap_nearest() -> void:
	# 电弧：打掉这只时，最近的 1 / 2 / 3 只（看层数）各被电一下。
	# 只扣血、不秒杀（见 take_zap_damage）：电弧是辅助输出，不能替玩家把词打完。
	var level := Global.upgrade_level("ZAP")
	if level <= 0:
		return
	var count := int(Global.upgrade_value("ZAP", [1, 2, 3]))
	if count <= 0:
		return
	var now := Time.get_ticks_msec()
	var others: Array = []
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or not is_instance_valid(other):
			continue
		if other.is_queued_for_deletion() or bool(other.get("is_dying")):
			continue
		# 刚被电过的跳过：一次爆炸连锁死好几只时别在同一个目标上来回电
		if now - int(other.get("_last_zap_ms")) < ZAP_CHAIN_GUARD_MS:
			continue
		if not other.has_method("take_zap_damage"):
			continue
		others.append(other)
	others.sort_custom(func(a, b): return global_position.distance_to(a.global_position) < global_position.distance_to(b.global_position))
	for i in range(mini(count, others.size())):
		var victim = others[i]
		_draw_zap(victim)
		victim.set("_last_zap_ms", now)
		victim.take_zap_damage(level)


## 电弧本身也得看得见：从这只敌人到那只敌人拉一条抖动的闪电，0.25 秒后淡出。
func _draw_zap(victim: Node2D) -> void:
	if not is_instance_valid(victim):
		return
	var host = get_tree().current_scene
	if host == null:
		host = get_parent()
	if host == null:
		return
	var line := Line2D.new()
	line.width = 3.0 * Global.CANVAS_SCALE
	line.default_color = Color(1.0, 0.93, 0.35)
	line.z_index = 12
	var start: Vector2 = global_position
	var finish: Vector2 = victim.global_position
	var points := PackedVector2Array()
	var segments := 6
	for i in range(segments + 1):
		var t := float(i) / float(segments)
		var p: Vector2 = start.lerp(finish, t)
		if i > 0 and i < segments:
			p += Vector2(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0)) * Global.CANVAS_SCALE
		points.append(p)
	line.points = points
	host.add_child(line)
	var tw := line.create_tween()
	tw.tween_property(line, "modulate:a", 0.0, 0.25)
	tw.tween_callback(line.queue_free)


func _trigger_special_effect() -> void:
	if type == "BOMB":
		_trigger_bomb_blast()
	elif type == "FROST":
		_trigger_frost_nova()
	elif type == "HEAL":
		_trigger_heal_pulse()


func _trigger_bomb_blast() -> void:
	var blast_radius := 190.0 * Global.CANVAS_SCALE
	var blast_damage := 60
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy == self or not is_instance_valid(enemy) or bool(enemy.get("is_dying")):
			continue
		var dist: float = global_position.distance_to(enemy.global_position)
		if dist <= blast_radius:
			if enemy.has_method("apply_explosion_knockback"):
				enemy.apply_explosion_knockback(global_position, 0.8)
			elif enemy.has_method("apply_knockback"):
				enemy.apply_knockback(Vector2(0.0, -180.0 * Global.CANVAS_SCALE))
			if enemy.has_method("take_damage"):
				enemy.take_damage(blast_damage, false)
	GameFeel.on_explosion(3, true)


func _trigger_frost_nova() -> void:
	Global.freeze_all_enemies(3.5)


func _trigger_heal_pulse() -> void:
	Global.heal_base(10)

func apply_splash_damage():
	# 火焰：打对单词时把爆炸范围翻倍，并且把周围的敌人往上顶开。
	# 原来只扣 10 点血——这个游戏里血条掉多少完全看不出来，强化拿了像没拿。
	var splash_radius = 150.0 * Global.CANVAS_SCALE
	var splash_damage = 28
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy == self or not is_instance_valid(enemy):
			continue
		if bool(enemy.get("is_dying")):
			continue
		if global_position.distance_to(enemy.global_position) > splash_radius:
			continue
		if enemy.has_method("apply_knockback"):
			enemy.apply_knockback(Vector2(0.0, -260.0 * Global.CANVAS_SCALE))
		if enemy.has_method("take_damage"):
			enemy.take_damage(splash_damage, false)

func _update_hp_label():
	if has_node("HPLabel"):
		$HPLabel.text = str(max(hp, 0))

func _flash_damage():
	# 打中时整只敌人（含 emoji）闪白，然后回到原样；染色只给身体图形
	var tween = create_tween()
	tween.tween_property(self, "modulate", Color(10, 10, 10), 0.05)
	tween.tween_property(self, "modulate", Color.WHITE, 0.05)
	if avatar: avatar.kick = 1.0

func show_floating_text(text: String, color: Color = Color.WHITE, offset_y: float = 0.0):
	var label = Label.new()
	label.text = text
	label.add_theme_color_override("font_color", color)
	label.add_theme_font_size_override("font_size", 16)
	label.position = Vector2(-20, -60 + offset_y)
	add_child(label)
	var tween = create_tween()
	tween.tween_property(label, "position:y", label.position.y - 30, 0.5)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.5)
	tween.tween_callback(label.queue_free)
