extends SceneTree

# 主题关卡（新场景 + 敌人造型）回归测试：
#  - 6 个主题都有自己的舞台样式（背景渐变 / 底线 / 强调色 / 装饰），主线关卡回落灰底
#  - 6 个主题 × 3 种体型的敌人造型 SVG 都在，而且能真的加载成纹理
#  - 主题局：战场背景换成这一关的舞台、开局横幅报出关卡名、敌人身体换成该主题的轮廓
#  - 主线关卡：背景回到灰底、没有装饰，敌人还是原来的身体图
#  - 主题切换（animal -> food）能立刻换舞台

const ThemeStage = preload("res://scripts/ThemeStage.gd")
const KINDS := ["scout", "standard", "tank"]

var game = null
var G = null
var WB = null
var backdrop = null
var spawner = null
var ticks := 0
var phase := "boot"
var failures: Array[String] = []
var _stage_ticks := 0


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay != null:
			overlay.hide()
		backdrop = game.get_node_or_null("HBoxContainer/MiddlePanel/ThemeBackdrop")
		spawner = game.get_node_or_null("EnemySpawner")
		return false

	match phase:
		"boot":
			if ticks < 5:
				return false
			_check_static_tables()
			_check_textures()
			_start_run("animal", "theme_animal")
		"theme_animal":
			_stage_ticks += 1
			if _stage_ticks < 12:
				return false
			_check_stage("animal", "动物乐园")
			_spawn(3)
			_stage_ticks = 0
			phase = "theme_enemies"
		"theme_enemies":
			_stage_ticks += 1
			if _stage_ticks < 6:
				return false
			if get_nodes_in_group("enemies").is_empty():
				if _stage_ticks > 200:
					failures.append("主题局里没刷出敌人")
					phase = "report"
				return false
			_check_enemy_bodies("animal")
			_clear_enemies()
			_start_run("", "base_run")
		"base_run":
			_stage_ticks += 1
			if _stage_ticks < 12:
				return false
			_check_stage("", "")
			_spawn(3)
			_stage_ticks = 0
			phase = "base_enemies"
		"base_enemies":
			_stage_ticks += 1
			if _stage_ticks < 6:
				return false
			if get_nodes_in_group("enemies").is_empty():
				if _stage_ticks > 200:
					failures.append("主线关卡里没刷出敌人")
					phase = "report"
				return false
			_check_base_enemy_bodies()
			_clear_enemies()
			_start_run("food", "theme_food")
		"theme_food":
			_stage_ticks += 1
			if _stage_ticks < 12:
				return false
			_check_stage("food", "美食厨房")
			_spawn(2)
			_stage_ticks = 0
			phase = "theme_food_enemies"
		"theme_food_enemies":
			_stage_ticks += 1
			if _stage_ticks < 6:
				return false
			if get_nodes_in_group("enemies").is_empty():
				if _stage_ticks > 200:
					failures.append("美食主题局里没刷出敌人")
					phase = "report"
				return false
			_check_enemy_bodies("food")
			phase = "report"
		"report":
			_report()
			quit()
	return false


func _start_run(theme: String, next_phase: String) -> void:
	G.start_game(theme)
	phase = next_phase
	_stage_ticks = 0


func _spawn(n: int) -> void:
	if spawner == null:
		return
	for i in range(n):
		spawner._on_spawn_timer_timeout()


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.free()


func _check_static_tables() -> void:
	var sections: Array = WB.album_sections("all")
	if sections.size() != 6:
		failures.append("图鉴里应该有 6 个主题，实际 %d" % sections.size())
	var accents := {}
	for section in sections:
		var key := String(section.key)
		if not ThemeStage.has_stage(key):
			failures.append("主题 %s 没有舞台样式" % key)
			continue
		var style: Dictionary = ThemeStage.style_for(key)
		for field in ["bg_top", "bg_bottom", "ground", "accent"]:
			if not style.has(field) or not (style[field] is Color):
				failures.append("主题 %s 的舞台样式缺 %s" % [key, field])
		if style.bg_top == style.bg_bottom:
			failures.append("主题 %s 的背景渐变两端同色，等于没渐变" % key)
		if Color(style.accent).to_html(false) in accents:
			failures.append("主题 %s 的强调色和别的主题撞了" % key)
		accents[Color(style.accent).to_html(false)] = true
		if (style.decor as Array).size() < 4:
			failures.append("主题 %s 的装饰 emoji 太少（%d）" % [key, (style.decor as Array).size()])
		if String(style.get("label", "")) == "" or String(style.get("tip", "")) == "":
			failures.append("主题 %s 缺关卡名或说明文案" % key)
	var base: Dictionary = ThemeStage.style_for("")
	if String(base.get("key", "x")) != "":
		failures.append("主线关卡样式应该有空的 key")
	if not (base.decor as Array).is_empty():
		failures.append("主线关卡不该有装饰 emoji（会挡住敌人）")
	if String(ThemeStage.style_for("no_such_theme").get("key", "x")) != "":
		failures.append("未知主题应该回落到主线关卡样式")
	print("CHECK 舞台样式表: %d 个主题 / %d 种强调色" % [sections.size(), accents.size()])


func _check_textures() -> void:
	var missing: Array = []
	for section in WB.album_sections("all"):
		var key := String(section.key)
		for kind in KINDS:
			var path := "res://assets/theme_bodies/%s_%s.svg" % [key, kind]
			if not ResourceLoader.exists(path):
				missing.append(path)
				continue
			var tex = load(path)
			if tex == null or not (tex is Texture2D) or (tex as Texture2D).get_width() <= 0:
				missing.append(path + "(加载失败)")
	if not missing.is_empty():
		failures.append("主题敌人造型缺文件或加载失败：%s" % str(missing))
	print("CHECK 主题敌人造型: 应有 %d 张，缺失 %d" % [6 * KINDS.size(), missing.size()])


func _check_stage(theme_key: String, label: String) -> void:
	if backdrop == null:
		failures.append("战场里没有 ThemeBackdrop 节点")
		return
	# 背景必须画在最前面（第一个子节点），否则会盖住敌人和 HUD
	var mid: Control = game.get_node("HBoxContainer/MiddlePanel")
	if mid.get_child(0) != backdrop:
		failures.append("ThemeBackdrop 不是 MiddlePanel 的第一个子节点，会盖住敌人")
	var style: Dictionary = backdrop.current_style()
	if String(style.get("key", "?")) != theme_key:
		failures.append("战场背景应该切到「%s」，实际「%s」" % [theme_key, String(style.get("key", "?"))])
	if theme_key == "":
		if backdrop.decor_count() != 0:
			failures.append("主线关卡的战场不该有装饰 emoji（现在 %d 个）" % backdrop.decor_count())
		return
	if backdrop.decor_count() < 4:
		failures.append("主题 %s 的战场装饰只有 %d 个" % [theme_key, backdrop.decor_count()])
	var banner = game.get("wave_banner")
	if banner == null:
		failures.append("没有 wave_banner，主题开局报不出关卡名")
	elif not String(banner.text).contains(label):
		failures.append("主题开局横幅没报出关卡名「%s」，实际「%s」" % [label, String(banner.text)])
	print("CHECK 舞台[%s]: style=%s 装饰=%d 横幅=%s" % [theme_key, String(style.get("key", "?")), backdrop.decor_count(), banner != null and String(banner.text).contains(label)])


func _body_path_of(enemy) -> String:
	if enemy == null:
		return ""
	var spr := enemy.get_node_or_null("Sprite2D") as Sprite2D
	if spr == null or spr.texture == null:
		return ""
	return String(spr.texture.resource_path)


func _check_enemy_bodies(theme_key: String) -> void:
	var checked := 0
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var path := _body_path_of(e)
		if path == "":
			continue
		checked += 1
		if not path.contains("theme_bodies/%s_" % theme_key):
			failures.append("主题 %s 的敌人 %s 还在用旧身体图：%s" % [theme_key, String(e.get("type")), path])
		# 体型要分得开：主题局里三种体型都有各自的造型文件
		var kind := String(e.get("type")).to_lower()
		if KINDS.has(kind) and not path.ends_with("%s_%s.svg" % [theme_key, kind]):
			failures.append("主题 %s 的 %s 敌人用错了造型：%s" % [theme_key, String(e.get("type")), path])
	if checked == 0:
		failures.append("主题 %s 局里没找到任何敌人的身体纹理" % theme_key)
	print("CHECK 主题敌人造型[%s]: 检查了 %d 只" % [theme_key, checked])


func _check_base_enemy_bodies() -> void:
	var checked := 0
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e):
			continue
		var path := _body_path_of(e)
		if path == "":
			continue
		checked += 1
		if path.contains("theme_bodies/"):
			failures.append("主线关卡的敌人不该换主题造型：%s" % path)
		if not path.contains("enemy_body_"):
			failures.append("主线关卡的敌人应沿用原版身体图：%s" % path)
	if checked == 0:
		failures.append("主线关卡里没找到任何敌人的身体纹理")
	print("CHECK 主线关卡敌人造型: 检查了 %d 只" % checked)


func _report() -> void:
	if failures.is_empty():
		print("THEME_STAGE_TEST: PASS")
		return
	print("THEME_STAGE_TEST: FAIL")
	for f in failures:
		print("  FAIL: ", f)
