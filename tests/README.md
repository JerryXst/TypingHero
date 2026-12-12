# 冒烟测试

用 Godot 无头模式跑，不需要开窗口：

```bash
# 打中敌人单词 -> 敌人消灭 + 记为打对 + 加分
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/loop_test.gd

# 漏怪 -> 结算 -> 本局单词本生成
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/gameover_test.gd

# 敌人头顶单词标签真的解析了 BBCode + LASER 光束对准目标
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/label_check.gd

# 平衡：炮火打不死、打对单词才秒杀、连击累加
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/balance_test.gd

# 关卡推进：每关 6 词、连对 3 次算掌握、6 个学会就进下一关
# 漏过的词还能救回来；3 字母关打完进 4 字母，再打完进 5 字母
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/lesson_test.gd

# 方案 B 强化：清波弹 3 张卡、敲词选卡、敲错不算、六种强化真的有效
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/upgrade_test.gd

# 词库质量：释义/例句/emoji 覆盖率/重复词
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/wordbank_test.gd

# 打击感：顿帧会恢复、爆炸会生成、音效都加载、震动归零
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/feel_test.gd

# 战场整洁度：标签只有两行、敌人不出场、不挤成一团、敌人数量有上限
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/layout_test.gd

# 敌人本体 = 单词 emoji：居中、不缺图、不被类型染色、身体贴图无表情
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/body_test.gd

# 截图排查用：跑一段真实游戏、射一发激光、存 tests/shot.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/capture.gd

# 视觉自检（要开窗口，真渲染）：大窗口 / 缩回默认 / 打对一个词
# 分别存 tests/vis_big.png、vis_small.png、vis_toast.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_check.gd
```

两边最后打印 `TEST: PASS` 就算通过。

## 测试不会碰真实存档

无头运行、或者用 `--script` 跑测试时，`WordBank` 会自动改用
`user://typing_progress_test.json`，所以小朋友的真实进度不会被测试数据冲掉。
真实存档是 `user://typing_progress.json`；想清干净可以删掉它：

```bash
rm -f "$HOME/Library/Application Support/Godot/app_userdata/TypingHero/typing_progress.json"
```

## 视觉自检（要开窗口，真渲染）

```bash
# 强化三选一卡片 / 选中横幅 / 通关横幅
# 存 tests/vis_play.png、vis_cards.png、vis_picked.png、vis_lesson.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_upgrade.gd

# 单词图鉴墙 + 主题挑战局 HUD
# 存 tests/vis_album.png、vis_theme_run.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_album.gd

# 敌人长什么样（身体 = 单词 emoji）
# 存 tests/vis_bodies.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_bodies.gd
```
