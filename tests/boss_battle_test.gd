extends SceneTree

# 回归测试：每 5 波一次的全屏 BOSS 战
#
# 断言的东西（都是玩家真能感觉到的）：
#   1) 第 5 波波末刷出来的不是普通 BOSS，而是「大 BOSS」：要打 5 个词、走得很慢；
#   2) BOSS 战期间顶部条出现、倒计时在走、BGM 换成专属那首；
#   3) 打掉最后一个词 → 给奖励分、波次推进、音乐切回去、有全屏冲击波；
#   4) 限时到 → BOSS 逃走、基地掉血、波次照常推进（不能卡在同一波）；
#   5) 第 1 波这种非 BOSS 战波次，波末 BOSS 还是老样子（不能被顺手改坏）。

var game = null
var G = null
var GF = null
var spawner = null
var ticks := 0
var phase := "init"
var phase_start := 0
var failures: Array[String] = []

var boss = null
var score_before := 0
var timer_before := 0.0


func _process(_delta: float) -> bool:
	ticks += 1
	if game == null:
		G = root.get_node_or_null("/root/Global")
		GF = root.get_node_or_null("/root/GameFeel")
		if G == null or GF == null:
			return false
		if root.size.x < 100 or root.size.y < 100:
			root.size = Vector2i(1152, 648)
		game = load("res://scenes/MainGame.tscn").instantiate()
		root.add_child(game)
		G.start_game()
		# 不测强化卡：关掉，免得清空波次时把整个测试暂停住
		var _us = root.get_node_or_null("/root/UpgradeSystem")
		if _us != null:
			_us.enabled = false
		spawner = game.get_node_or_null("EnemySpawner")
		return false

	match phase:
		"init":
			if ticks < 6:
				return false
			_clear_enemies()
			_start_boss_battle(G.BOSS_BATTLE_EVERY)
			_set_phase("check_start")
		"check_start":
			if ticks < 3:
				return false
			_check_start()
			timer_before = G.boss_time_left
			_set_phase("check_timer")
		"check_timer":
			if _elapsed_ms() < 450:
				return false
			_check_timer()
			_break_all_words()
			_set_phase("check_victory")
		"check_victory":
			if ticks < 3:
				return false
			_check_victory()
			_clear_enemies()
			G.current_hp = 100
			_start_boss_battle(G.BOSS_BATTLE_EVERY * 2)
			G.boss_time_left = 0.05
			_set_phase("check_timeout")
		"check_timeout":
			if G.boss_battle_active and _elapsed_ms() < 3000:
				return false
			_check_timeout()
			_clear_enemies()
			_start_normal_boss(1)
			_set_phase("check_normal_boss")
		"check_normal_boss":
			if ticks < 2:
				return false
			_check_normal_boss()
			_set_phase("done")
		"done":
			if failures.is_empty():
				print("TEST: PASS")
			else:
				for f in failures:
					print("TEST: FAIL - ", f)
			quit(0 if failures.is_empty() else 1)
			return true
	return false


# ---------------------------------------------------------------- helpers

func _set_phase(next: String) -> void:
	phase = next
	ticks = 0
	phase_start = Time.get_ticks_msec()


## 这里必须用「模拟时间」而不是墙钟：无头模式（--fixed-fps 60）里帧跑得比墙钟快几百倍，
## 用 Time.get_ticks_msec() 量 450ms 实际会模拟掉近两分钟，大 BOSS 直接走到底部漏掉/基地 GameOver。
## 所以按帧数换算成毫秒（1 帧 = 1000/60 ms）。
func _elapsed_ms() -> int:
	return int(round(ticks * 1000.0 / 60.0))


func _clear_enemies() -> void:
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e):
			e.remove_from_group("enemies")
			e.queue_free()
	G.wave_boss_active = false


## 直接把波次推到「小怪清完、该出波末 BOSS」的状态，然后手动催一次刷怪
func _start_boss_battle(wave: int) -> void:
	G.current_wave = wave
	G.wave_kills = G.wave_target
	G.wave_boss_active = false
	spawner._on_spawn_timer_timeout()
	boss = _find_boss()


func _start_normal_boss(wave: int) -> void:
	_start_boss_battle(wave)


func _find_boss():
	for e in get_nodes_in_group("enemies"):
		if is_instance_valid(e) and String(e.get("type")) == "BOSS":
			return e
	return null


func _boss_panel():
	return game.get_node_or_null("HBoxContainer/MiddlePanel/BossBattlePanel")


## 音乐真的在放了才算数：BGM 文件存在、循环打开、播放器在跑
func _check_bgm() -> void:
	var players = GF.get("_bgm_players")
	if players == null or (players as Dictionary).size() != 2:
		failures.append("背景音乐播放器没建起来（应该是 main + boss 两首）")
		return
	var p = (players as Dictionary).get("boss")
	if p == null:
		failures.append("没有 boss 那首 BGM")
		return
	if not (p as AudioStreamPlayer).playing:
		failures.append("BOSS 战 BGM 没在播放")
	var stream = (p as AudioStreamPlayer).stream
	if not (stream is AudioStreamWAV):
		failures.append("BGM 不是 wav 流")
	elif (stream as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_FORWARD:
		failures.append("BGM 没开循环，放完一遍就会静音")
	elif (stream as AudioStreamWAV).loop_end <= 0:
		failures.append("BGM 循环终点设错了（loop_end=%d）" % (stream as AudioStreamWAV).loop_end)


func _check_start() -> void:
	if boss == null:
		failures.append("第 5 波波末没有刷出 BOSS")
		return
	if not bool(boss.get("mega_boss")):
		failures.append("第 5 波的 BOSS 不是大 BOSS（mega_boss=false）")
	if (boss.boss_words as Array).size() != 5:
		failures.append("大 BOSS 应该要打 5 个词，实际=%d" % (boss.boss_words as Array).size())
	if not G.boss_battle_active:
		failures.append("Global.boss_battle_active 没被置起来")
	if G.boss_time_left <= 0.0:
		failures.append("BOSS 战没有限时（boss_time_left=%f）" % G.boss_time_left)
	if GF.current_bgm != "boss":
		failures.append("BOSS 战没有切到专属 BGM，当前=%s" % GF.current_bgm)
	_check_bgm()
	var panel = _boss_panel()
	if panel == null:
		failures.append("顶部 BOSS 条节点不存在")
	elif not panel.visible:
		failures.append("BOSS 战开始了但顶部 BOSS 条没显示")
	# 走得太快就会自己撞进基地，倒计时就没意义了
	# 普通 BOSS 是 18px/s；大 BOSS 要慢得多（否则自己撞进基地，倒计时就没意义了）
	if float(boss.speed) >= 18.0:
		failures.append("大 BOSS 应该比普通 BOSS 慢，实际=%f" % float(boss.speed))


func _check_timer() -> void:
	if G.boss_time_left >= timer_before:
		failures.append("倒计时没在走（%f -> %f）" % [timer_before, G.boss_time_left])
	var panel = _boss_panel()
	if panel == null:
		return
	var time_label = panel.get_node_or_null("BossTimeLabel")
	if time_label == null:
		failures.append("顶部 BOSS 条里没有 BossTimeLabel")
	elif not (":" in String(time_label.text)):
		failures.append("倒计时文字格式不对：%s" % time_label.text)


## 把大 BOSS 身上的 5 个词一个一个敲掉
func _break_all_words() -> void:
	if boss == null:
		failures.append("破词阶段找不到 BOSS")
		return
	score_before = G.score
	var total: int = (boss.boss_words as Array).size()
	for i in range(total):
		if not is_instance_valid(boss) or bool(boss.get("is_dying")):
			failures.append("第 %d 个词时 BOSS 已经没了（应该要打满 %d 个）" % [i + 1, total])
			return
		if i == 1:
			var panel = _boss_panel()
			var left_label = panel.get_node_or_null("BossWordsLabel") if panel != null else null
			if left_label == null:
				failures.append("顶部 BOSS 条里没有 BossWordsLabel")
			elif not ("%d" % (total - i)) in String(left_label.text):
				failures.append("破词后「还剩几个」没更新：%s" % left_label.text)
		boss.typed_kill()


func _check_victory() -> void:
	if G.boss_battle_active:
		failures.append("打掉大 BOSS 后 boss_battle_active 还是 true")
	if G.current_wave != G.BOSS_BATTLE_EVERY + 1:
		failures.append("打掉第 %d 波的 BOSS 后应该进入第 %d 波，实际=%d" % [G.BOSS_BATTLE_EVERY, G.BOSS_BATTLE_EVERY + 1, G.current_wave])
	if G.score - score_before < G.BOSS_DEFEAT_BONUS:
		failures.append("击破奖励分少于 %d，实际=%d" % [G.BOSS_DEFEAT_BONUS, G.score - score_before])
	if GF.current_bgm != "main":
		failures.append("BOSS 打完后音乐没切回平时那首，当前=%s" % GF.current_bgm)
	var panel = _boss_panel()
	if panel != null and panel.visible:
		failures.append("BOSS 打完了顶部 BOSS 条还挂着")
	if get_nodes_in_group("shockwave").is_empty():
		failures.append("击破 BOSS 没有生成全屏冲击波")


func _check_timeout() -> void:
	if G.boss_battle_active:
		failures.append("限时到了 BOSS 战还没结束")
	var expected_wave: int = G.BOSS_BATTLE_EVERY * 2 + 1
	if G.current_wave != expected_wave:
		failures.append("BOSS 逃走后应该推进到第 %d 波（不能卡住），实际=%d" % [expected_wave, G.current_wave])
	if G.current_hp != 100 - G.BOSS_TIMEOUT_DAMAGE:
		failures.append("BOSS 逃走应该扣 %d 血，实际血量=%d" % [G.BOSS_TIMEOUT_DAMAGE, G.current_hp])
	var panel = _boss_panel()
	if panel != null and panel.visible:
		failures.append("BOSS 逃走后顶部 BOSS 条还挂着")


func _check_normal_boss() -> void:
	if boss == null:
		failures.append("第 1 波波末没有刷出 BOSS")
		return
	if bool(boss.get("mega_boss")):
		failures.append("第 1 波的普通 BOSS 被错当成大 BOSS")
	if G.boss_battle_active:
		failures.append("第 1 波不该触发全屏 BOSS 战")
	if (boss.boss_words as Array).size() < 2:
		failures.append("普通 BOSS 词数应 >= 2，实际=%d" % (boss.boss_words as Array).size())
