# 冒烟测试

用 Godot 无头模式跑，不需要开窗口：

```bash
# 打中敌人单词 -> 敌人消灭 + 记为打对 + 加分
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/loop_test.gd

# 漏怪 -> 结算 -> 本局单词本生成
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/gameover_test.gd

# 敌人头顶单词标签真的解析了 BBCode + LASER 光束对准目标
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/label_check.gd

# 平衡：炮火打不死、打对单词才秒杀、连击累加
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/balance_test.gd

# 关卡推进：每关 6 词、连对 3 次算掌握、6 个学会就进下一关
# 漏过的词还能救回来；词长阶梯模式按「每层 4 关」排：
# 第 1-4 关 2-3 字母 → 第 5-8 关 4 字母 → 第 9-12 关 5 字母 → 第 13-16 关 6+ 字母，
# 走完阶梯再回头补各层剩下的词（PEP 大词库里第 1 层有 282 词，不排阶梯要 47 关才见到 4 字母）
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/lesson_test.gd

# 方案 B 强化：清波弹 3 张卡、敲词选卡、敲错不算、六种强化真的有效
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/upgrade_test.gd

# 词库质量：释义/例句/emoji 覆盖率/重复词
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/wordbank_test.gd

# 打击感：顿帧会恢复、爆炸会生成、音效都加载、震动归零
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/feel_test.gd

# 战场整洁度：标签只有两行、敌人不出场、不挤成一团、敌人数量有上限
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/layout_test.gd

# 敌人本体 = 单词 emoji：居中、不缺图、不被类型染色、身体贴图无表情
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/body_test.gd

# 强化叠层（构筑深度）：8 张卡各 3 层、满级不再出现也不卡暂停、
# 8 种强化的数值都真的按层数递增（减伤/加分/斩杀阈值/回血/电击/点射/减速/冰冻）
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/upgrade_levels_test.gd

# 自由选目标 + 道具真的生效：场上有 STUDENT 和 SHE 时敲 SHE 只能打掉 SHE；
# 同前缀的左侧道具词能敲完（以前永远被敌人抢输入）；PEN/PENCIL 这种前缀冲突按空格确认；
# 电弧只削血、点射击退、HUD 上写出生效中的效果；弹强化卡会清掉手上的半截输入
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/free_typing_test.gd

# 波次节奏：波目标 6~7 只、每波换一个主题（急速/装甲/蜂群/精英）、
# 主题真的改敌人血量速度、BOSS 波不叠主题、波内战绩统计对得上
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/pacing_test.gd

# 敌人推进速度预算：最坏情况（后期难度 + 急速波 + 最短词）下每种敌人
# 从出生到压到底线还有多少秒、每字母分到几秒；长词必须比短词慢；
# 开局前 60 秒必须比后期慢（新手减速）。改难度先跑这个。
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/speed_test.gd

# 量节奏用的探针（不是断言，是数据）：模拟一个「小朋友水平」的玩家（~28 WPM）
# 自动玩一局，打印每波用时、平均波时长、几波后掉血、拿到哪些强化。
# 改完数值先跑这个，看单波是不是真的变短了。
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/autoplay_probe.gd

# 每 5 波的全屏 BOSS 战：大 BOSS 要打 5 个词 + 倒计时 + 专属 BGM + 全屏冲击波
# 也包括「限时到 → BOSS 逃走、基地掉血、波次照常推进」和「普通波次不受影响」
# 注意：里面的等待按「模拟帧数」算毫秒，不能用 Time.get_ticks_msec()——无头 --fixed-fps 下
# 帧跑得比墙钟快几百倍，用墙钟量 450ms 会模拟掉近两分钟，大 BOSS 直接走到底部漏掉
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/boss_battle_test.gd

# 截图排查用：跑一段真实游戏、射一发激光、存 tests/shot.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/capture.gd

# 视觉自检（要开窗口，真渲染）：大窗口 / 缩回默认 / 打对一个词 / 暂停中
# 分别存 tests/vis_big.png、vis_small.png、vis_toast.png、vis_paused.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_check.gd

# 暂停真的停住战场（敌人 + 侧栏道具）/ 逐字母击退有上限、不出画面 /
# 电弧只削血、绝不秒杀（1 血怪与 BOSS 都电不死）
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/pause_knockback_zap_test.gd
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

# 全屏 BOSS 战三帧：出场 / 破一个词 / 击破（全屏冲击波）
# 存 tests/vis_boss_start.png、vis_boss_break.png、vis_boss_win.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_boss.gd

# 自由选目标的画面验证（真渲染）：多候选前缀高亮 / 只死该死的 / 道具生效提示 + HUD 倒计时 / 电弧
# 存 tests/vis_free_prefix.png、vis_free_kill.png、vis_skill_hud.png、vis_skill_hud_small.png、vis_zap.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --fixed-fps 60 --script res://tests/visual_free_typing.gd

# 波次切换横幅（清空战绩 + 下一波主题）和 HUD 上的波次主题
# 存 tests/vis_wave_banner.png、vis_wave_hud.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --script res://tests/visual_wave.gd
```

## 程序合成的音频

音效和背景音乐都是脚本算出来的，没有第三方素材、没有版权问题：

```bash
python3 tools/gen_sfx.py   # assets/sfx/*.wav（键音/打对/打错/爆炸/漏怪/各武器）
python3 tools/gen_bgm.py   # assets/bgm/*.wav（菜单/战斗/Boss/句子/胜利/结算 + 战斗鼓组与主旋律分轨）
```

改完参数重新跑一遍，再用 Godot 编辑器开一次让新 wav 被导入（`Godot --headless --editor --quit`）。

```

## 画面缩放验收（元素在屏幕上的大小）

不手动设窗口尺寸，完全交给 `Global._fit_window_to_screen()` 决定，走真实的
`START RUN` 入口，抓两张真实渲染帧：

```bash
/Applications/Godot.app/Contents/MacOS/Godot --path . --fixed-fps 60 --script res://tests/visual_scale.gd
# -> tests/vis_scale_menu.png / tests/vis_scale_play.png
```

设计尺寸仍是 1152x648（布局都按它写），但**画布空间是它的 `Global.CANVAS_SCALE`（=2）倍**
（`project.godot` 的 viewport 2304x1296），真窗口按屏幕可用区放大，由
`window/stretch/mode="canvas_items"` 等比缩放。结果是元素在屏幕上只有设计值的 ~0.9 倍
（原来 1080P 上是 1.8 倍，相当于整体缩小一半），战场也多出一倍空地。
想再调大/调小，只改 `project.godot` 的 viewport，别动 `DESIGN_SIZE`（它只用来算窗口像素尺寸）。

⚠️ 世界位移（敌人下落、子弹飞行、溅射半径、侧栏滚动、出生边距）必须乘 `Global.CANVAS_SCALE`，
屏幕上看到的速度和覆盖范围才跟改画布前一致；漏掉就会整局慢一半。

# 虚拟键盘 + 指法提示：26 键、home row、8 根手指配色、高亮跟着「下一个该按的键」走、
# 敲对白闪 / 敲错红闪且不清空前缀、离开战场清空高亮
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/keyboard_hint_test.gd

# 悬浮键盘拖拽：按住键盘就能拖到屏幕任意处（位移跟手）、拖不出屏幕、
# 松手存盘（user://ui_layout.cfg）、只点不拖不乱跑、右键回默认位置
# 注：走 push_input 真跑了一遍命中测试，能拓到 mouse_filter 没配对的问题
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/keyboard_drag_test.gd

# 视觉自检（真渲染，要开窗口）：把键盘拖到战场正中——应该完整压在敌人之上，
# 不被 MiddlePanel 的 clip 裁掉；看 vis_kb_default.png / vis_kb_dragged.png / vis_kb_reset.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --fixed-fps 60 --script res://tests/visual_keyboard_drag.gd

# 主题关卡：6 个主题的舞台样式 / 18 张主题敌人造型都能加载、主题局换背景 + 换敌人身体、
# 主线关卡回落灰底 + 原版身体图、主题切换立刻生效
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/theme_stage_test.gd

# 视觉自检（真渲染，要开窗口）：主题舞台 + 指法键盘，看 vis_stage_*.png / vis_keyboard_lit.png
/Applications/Godot.app/Contents/MacOS/Godot --path . --fixed-fps 60 --script res://tests/visual_stage.gd

# 句子机甲·教材句子关卡库：93 个新版教材单元各 5 句、字符全部可输入
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/sentence_library_test.gd

# 句子机甲·选关接线：教材页按所选单元开局，无句库单元明确提示不偷换
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/sentence_unit_select_test.gd

# 句子机甲整局：单机甲、整句输入、破甲消除、5 台通关
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/sentence_dragon_test.gd

# 句子模式菜单入口：当前进度单元无句库（旧版高中 / 词长阶梯）时点句子入口直接开局，不跳词库页
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . --fixed-fps 60 --script res://tests/sentence_menu_entry_test.gd
