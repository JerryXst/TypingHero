extends SceneTree

# 临时截图脚本：等某只敌人刚出生（靠近顶部），截图确认单词完整可见 + HUD 进度
var game = null
var ticks := 0
var G = null
var WB = null
var snapshot: Dictionary = {}


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		snapshot = WB.mastery.duplicate(true)
		WB.mastery = {}
		var words: Array = WB._by_tier.get(1, [])
		for i in range(mini(5, words.size())):
			WB.mastery[String(words[i].w).to_upper()] = {"ok": 3, "miss": 0, "seen": 3}
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		G.is_game_active = true
		var overlay = game.get_node_or_null("MenuOverlay")
		if overlay:
			overlay.hide()
		return false

	if ticks > 1800:
		print("SHOT timeout")
		WB.mastery = snapshot
		WB._save_dirty = false
		quit()
		return true

	# 抓「刚出生」的那一只，确认顶部不会被裁
	var fresh = null
	for e in get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or bool(e.get("is_dying")):
			continue
		var y: float = e.global_position.y
		if y > 100.0 and y < 140.0:
			fresh = e
			break
	if fresh == null:
		return false
	var lbl = fresh.get_node_or_null("WordLabel")
	print("SHOT enemy y=", fresh.global_position.y, " word=", String(fresh.get("word")))
	if lbl != null:
		print("SHOT label 全局顶部=", lbl.global_position.y, " 高=", lbl.size.y, " 面板顶部=0")
		if lbl.global_position.y < 0.0:
			print("SHOT WARNING 单词被顶部裁掉 ", -lbl.global_position.y, " px")
	var img: Image = root.get_texture().get_image()
	if img != null:
		img.save_png("res://tests/shot.png")
		print("SHOT saved tier=", WB.tier_summary())
	WB.mastery = snapshot
	WB._save_dirty = false
	quit()
	return true
