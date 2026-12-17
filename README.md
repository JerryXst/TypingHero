# TypingHero

一个用打字打怪的英语单词游戏（Godot 4.5）。给小朋友练**英语单词 + 键盘输入**用。

屏幕分三栏：

- 左栏：敲技能词，触发临时增益（火焰 / 冰冻 / 治疗 / 护盾 / 加速 / 力量）。
- 中栏：敌人带着单词从顶部往下走，**敲对它头上的英文单词就能秒掉它**；漏到底部基地掉血。
- 右栏：敲武器词，换 10 秒武器（手枪 / 步枪 / 冲锋枪 / 霰弹 / 狙击 / 激光 / 火箭 / 手雷）。

核心设计：**炮台自己打不死敌人**，只有打对单词才能消灭它。孩子想活下去就必须读词。

## 一局的节奏

一局 4~6 分钟，波次推进：

| 元素 | 设计 |
|---|---|
| 单波长度 | 20~35 秒（5~7 只小怪 + 波末 BOSS） |
| 波次主题 | 每波换一种「性格」，数值和敌人颜色都会变 |
| 波间强化 | 清完一波弹 3 张卡，**直接把卡上的单词敲出来**就选中（不用鼠标） |
| BOSS 战 | 每 4 波一场全屏 BOSS 战：限时打掉 5 个词，超时逃走扣血 |

**波次主题**（`Global.WAVE_MODIFIERS`）：

| 主题 | 效果 |
|---|---|
| 常规波 | 基准节奏 |
| 急速波 | 速度 ×1.45、血量 ×0.7，刷得更快 |
| 装甲波 | 血量 ×1.7、速度 ×0.72 |
| 蜂群波 | 目标 +3 只、刷怪 ×0.55、血量 ×0.65、词更短 |
| 精英波 | 目标 −2 只、全换成血厚的 TANK |

清屏后会自动补刷（`EnemySpawner._process`），不让孩子干等定时器；
漏到底部的怪也算「这一只处理完了」，波次照常推进——否则会陷进越漏越多、越多越漏的死亡螺旋。

## 学单词的部分

- 词库 `data/wordbank.json`：206 个词，每个带中文释义、例句、emoji（157 个有）。
- `WordBank`（autoload）按词长分 4 层（3 / 4 / 5 / 6+ 字母），**按掌握程度解锁下一层**（打对 3 次且没错过才算掌握），进度存本地。
- 敌人本体就是那个词的 emoji：图 + 英文 + 中文三重关联。
- 打错不罚（只断连击），漏怪才记错——对小朋友不能越错越罚。
- 结算页有「本局单词本」和图鉴，可以看到累计掌握了多少。

## 主题关卡（换场景 + 换敌人造型）

图鉴里的 6 个主题（动物 / 食物 / 自然 / 家居 / 人物 / 常用词）各有一个舞台，
菜单最下面还有一排主题关卡按钮，点一下直接进：

- **战场背景**（`scripts/ThemeStage.gd` + `scripts/ThemeBackdrop.gd`）：每个主题一套渐变底色 + 底线 + 这一关的装饰 emoji 慢慢往下飘。
- **敌人造型**（`assets/theme_bodies/<主题>_<scout|standard|tank>.svg`）：毛绒 / 盘子波浪 / 叶片 / 四瓣抱枕 / 三角瓣 / 星芒，
  主题局里敌人身体换成这一套轮廓和配色（三种体型各有自己的造型）。
- 主线关卡（`run_theme == ""`）走灰底 + 原版 `enemy_body_*.svg`，和以前一样。

```bash
python3 tools/gen_theme_bodies.py   # 重新生成 18 张主题敌人造型
```

## 指法键盘（左栏底部）

`scripts/VirtualKeyboard.gd`，给还不熟键盘的小朋友用：

- **下一个要按的键会亮**：没输入时 = 场上候选词的首字母，有输入时 = 能接上的下一字母（和错键提示同一套算法）。
- **按手指上色**：左手暖色（红橙黄绿）、右手冷色（蓝靛紫青），同色的键 = 同一根手指。
- **home row ASDFJKL 加粗下边**，F / J 带一个小圆点（真键盘上的凸起）。
- 敲下去的那一下会闪：白 = 敲对，红 = 敲错。
- 只是提示，不接管输入（输入还是真实键盘）。

## 美术与音频

- 美术全部是程序化 / emoji / 手写 SVG，没有第三方素材。
- 音效和 BGM 都是脚本算出来的，没有版权问题：

```bash
python3 tools/gen_sfx.py   # assets/sfx/*.wav
python3 tools/gen_bgm.py   # assets/bgm/*.wav
```

改完参数重新跑，再用 Godot 编辑器开一次让新 wav 被导入（`Godot --headless --editor --quit`）。

## 开发

真正的工程目录是 `typehero/`（外层 `TypingHero/` 只是 gitlink 壳，别在那里打开 Godot）：

```bash
/Users/jerryxst/code/TypingHero/typehero
```

无头跑测试（每个测试自己断言，输出 `TEST: PASS`）：

```bash
for t in tests/*_test.gd; do
  /Applications/Godot.app/Contents/MacOS/Godot --headless --path . --script "res://$t"
done
```

## 导出

`export_presets.cfg` 里有 Web 预设，输出到 `../build/web/index.html`：

```bash
godot --headless --path . --export-release Web ../build/web/index.html
```

没有 CLI 就用编辑器：Project > Export > Web > Export Project。

## 发布前清单

- 开一局，确认小怪、波末 BOSS、每 4 波的全屏 BOSS 战都正常。
- 确认六个技能、八把武器都能用。
- 确认暂停 / 继续 / 死亡结算 / 重开 / 回菜单。
- 确认波次横幅、强化三选一、单词本能正常显示。
- 导出 Web 版并在浏览器里试玩。
