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
var word_recorded: bool = false
var _typed_prefix: String = ""
var _wobble_time: float = 0.0
## 炮火限流用：上一次被炮弹命中的时刻（毫秒）
var _last_artillery_ms: int = 0

func _ready():
	add_to_group("enemies")


func set_word_data(item: Dictionary) -> void:
	word = String(item.get("w", ""))
	word_cn = String(item.get("cn", ""))
	word_example = String(item.get("s", ""))
	word_tier = int(item.get("tier", 1))
	word_emoji = String(item.get("e", ""))
	word_recorded = false
	_typed_prefix = ""
	_refresh_word_label()


## 玩家当前输入的字母，前缀对得上就高亮，让小朋友看见自己打到哪了。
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
	# 逐字高亮：已打对的部分变绿（读词时眼睛能跟上光标）
	var head: String = word
	if _typed_prefix != "" and word.begins_with(_typed_prefix):
		head = "[color=#5cff9d]%s[/color]%s" % [_typed_prefix, word.substr(_typed_prefix.length())]
	elif _typed_prefix != "":
		head = "[color=#ff7b7b]%s[/color]" % word
	# 图词关联：emoji 和英文同时出现，孩子记得更牢
	var lines := PackedStringArray()
	if word_emoji != "":
		lines.append("[center][font_size=26]%s[/font_size][/center]" % word_emoji)
	lines.append("[center][font_size=22]%s[/font_size][/center]" % head)
	if word_cn != "":
		lines.append("[center][color=#9fd8ff][font_size=17]%s[/font_size][/color][/center]" % word_cn)
	if word_example != "":
		lines.append("[center][color=#9a9a9a][font_size=12]%s[/font_size][/color][/center]" % word_example)
	lbl.text = "\n".join(lines)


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
	die()
	Global.add_score(combo_bonus)


func record_word(correct: bool) -> void:
	if word_recorded or word == "":
		return
	word_recorded = true
	WordBank.record_result(word, correct)

func register_incoming_damage(amount: int):
	incoming_damage = max(incoming_damage + amount, 0)

func setup(p_type: String):
	type = p_type
	var data = Global.GameConfig.ENEMY_TYPES.get(type, Global.GameConfig.ENEMY_TYPES["STANDARD"])
	hp = data.hp
	max_hp = hp
	speed = data.speed
	damage_to_base = data.damage
	dodge_chance = data.get("dodge_chance", 0.0)
	score_value = data.score
	if data.has("texture"):
		$Sprite2D.texture = load("res://assets/" + data.texture)
		$Sprite2D.scale = Vector2(data.scale, data.scale)
	$CollisionShape2D.scale = Vector2(data.scale, data.scale)
	_update_hp_label()

func apply_difficulty(multiplier: float):
	hp = int(ceil(hp * multiplier))
	max_hp = hp
	speed *= min(1.45, 0.85 + multiplier * 0.15)
	damage_to_base = int(ceil(damage_to_base * min(1.5, multiplier)))
	score_value = int(ceil(score_value * multiplier))
	_update_hp_label()

func _process(delta):
	if is_dying or not Global.is_game_active:
		return
	if is_frozen and knockback_velocity.length() <= 5.0:
		return
	if knockback_velocity.length() > 0:
		position += knockback_velocity * delta
		knockback_velocity = knockback_velocity.move_toward(Vector2.ZERO, 500 * delta)
	position.y += speed * delta
	if type != "TANK":
		# 小幅摆动而不是持续自转，否则头顶的单词会跟着转过来看不清
		_wobble_time += delta
		rotation = sin(_wobble_time * 2.6) * 0.14
	else:
		rotation = 0.0
	var panel := get_parent() as Control
	var panel_bottom: float = panel.size.y if panel else get_viewport_rect().size.y - 50
	# 面板还没布局（高度为 0）时不能当漏怪：无头运行或首帧会出现这种情况
	if panel_bottom <= 0.0:
		return
	if position.y > panel_bottom + 40:
		record_word(false)
		Global.take_base_damage(damage_to_base)
		Global.break_combo()
		GameFeel.on_leak()
		queue_free()

func freeze(duration: float):
	is_frozen = true
	modulate = Color(0.5, 0.8, 1.0)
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
	modulate = base_modulate

func apply_knockback(force: Vector2):
	knockback_velocity = force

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
	hp -= applied
	_update_hp_label()
	_flash_damage()
	if hp <= 0:
		die()

func die():
	if is_dying:
		return
	is_dying = true
	Global.add_score(score_value)
	# 爆炸：按单词层级换色、按敌人类型缩放（TANK 炸得大）
	_spawn_explosion()
	if Global.has_flame_active():
		apply_splash_damage()
	queue_free()


## 击杀爆炸。颜色跟单词层级挂钩：孩子能看出「我打掉的是新学的难词」。
func _spawn_explosion() -> void:
	var tier := clampi(word_tier, 1, 4)
	var color: Color = [Color(1.0, 0.55, 0.25), Color(0.35, 0.85, 1.0), Color(0.75, 0.5, 1.0), Color(1.0, 0.86, 0.3)][tier - 1]
	var big := type == "TANK"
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
	GameFeel.on_explosion(tier, big)

func apply_splash_damage():
	var splash_radius = 100.0
	var splash_damage = 10
	for enemy in get_tree().get_nodes_in_group("enemies"):
		if enemy == self or not is_instance_valid(enemy):
			continue
		if global_position.distance_to(enemy.global_position) <= splash_radius and enemy.has_method("take_damage"):
			enemy.take_damage(splash_damage)

func _update_hp_label():
	if has_node("HPLabel"):
		$HPLabel.text = str(max(hp, 0))

func _flash_damage():
	var return_color = Color(0.5, 0.8, 1.0) if is_frozen else base_modulate
	var tween = create_tween()
	tween.tween_property(self, "modulate", Color(10, 10, 10), 0.05)
	tween.tween_property(self, "modulate", return_color, 0.05)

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
