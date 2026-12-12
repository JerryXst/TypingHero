extends SceneTree

# 临时自动化测试：强制漏怪触发结算，检查单词本有没有正常生成
var game = null
var G = null
var WB = null
var ticks := 0
var phase := "boot"
var failures: Array[String] = []


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		WB = root.get_node_or_null("/root/WordBank")
		if G == null or WB == null:
			return false
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		# 这个测试不测强化卡：关掉，免得清空波次时把整个测试暂停住
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		G.is_game_active = true
		# 预先写几条掌握记录，模拟“已经打过几个词”
		var sample: Array = WB.words.slice(0, 3)
		for i in range(sample.size()):
			WB.record_result(String(sample[i].w), i < 2)
		G.current_hp = 1
		return false
	match phase:
		"boot":
			if ticks > 30:
				phase = "wait_over"
				ticks = 0
		"wait_over":
			if ticks > 2400:
				failures.append("2400 帧内没触发结算")
				phase = "report"
				return false
			var panel = game.get_node_or_null("GameOverPanel")
			if panel != null and panel.visible:
				var lbl = panel.get_node_or_null("WordBookLabel")
				if lbl == null:
					failures.append("结算页没有 WordBookLabel")
				elif String(lbl.text) == "":
					failures.append("单词本内容为空")
				else:
					print("TEST: wordbook >>>", String(lbl.text).replace("\n", " | "))
					if not String(lbl.text).contains("已掌握"):
						failures.append("单词本缺掌握统计")
				phase = "report"
		"report":
			if failures.is_empty():
				print("TEST: PASS")
			else:
				for f in failures:
					print("TEST: FAIL - ", f)
			quit(0 if failures.is_empty() else 1)
			return true
	return false
