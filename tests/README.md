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

# 难度曲线：层级靠掌握推进（不靠熬时间）、选词不越层、已掌握的词退场
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/tier_test.gd

# 词库质量：释义/例句/emoji 覆盖率/重复词
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/wordbank_test.gd

# 打击感：顿帧会恢复、爆炸会生成、音效都加载、震动归零
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/feel_test.gd

# 战场整洁度：标签只有两行、敌人不出场、不挤成一团、敌人数量有上限
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script res://tests/layout_test.gd

# 截图排查用：跑一段真实游戏、射一发激光、存 tests/shot.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/capture.gd

# 视觉自检（要开窗口，真渲染）：大窗口 / 缩回默认 / 打对一个词
# 分别存 tests/vis_big.png、vis_small.png、vis_toast.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_check.gd
```

两边最后打印 `TEST: PASS` 就算通过。

注意：`gameover_test` 会走一遍真实结算，因此会往 `user://typing_progress.json`
写入测试用的掌握记录。跑完想清干净可以删掉这个文件：

```bash
rm -f "$HOME/Library/Application Support/Godot/app_userdata/TypingHero/typing_progress.json"
```
