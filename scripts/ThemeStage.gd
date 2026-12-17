extends RefCounted

## 主题关卡（新场景 + 敌人造型）的配色 / 装饰表。
##
## 主题挑战局以前只换词库，画面还是那个灰战场 —— 玩起来像「同一关换了词单」。
## 这里给每个主题一套「这个舞台长什么样」：
##   bg_top / bg_bottom  战场渐变背景（上 → 下）
##   ground              底部地平线的颜色
##   accent              这一关的强调色（UI 高亮 / 边界光）
##   decor               背景里慢慢飘落的小装饰 emoji
## 敌人造型本身在 assets/theme_bodies/（tools/gen_theme_bodies.py 生成）。

const BASE := {
	"key": "",
	"label": "主线关卡",
	"icon": "⚔️",
	"bg_top": Color(0.172, 0.176, 0.190),
	"bg_bottom": Color(0.118, 0.121, 0.135),
	"ground": Color(0.115, 0.120, 0.140),
	"accent": Color(0.45, 0.55, 0.72),
	"decor": [],
	"tip": "主线关卡：按你掌握的单词自动升级难度",
}

const STYLES := {
	"animal": {
		"key": "animal",
		"label": "动物乐园",
		"icon": "🐾",
		"bg_top": Color(0.105, 0.205, 0.140),
		"bg_bottom": Color(0.045, 0.100, 0.075),
		"ground": Color(0.150, 0.270, 0.180),
		"accent": Color(0.420, 0.880, 0.560),
		"decor": ["🐾", "🌿", "🍃", "🌾", "🐾", "🌿"],
		"tip": "毛茸茸的动物怪：轮廓 8 个小圆瓣",
	},
	"food": {
		"key": "food",
		"label": "美食厨房",
		"icon": "🍎",
		"bg_top": Color(0.235, 0.150, 0.095),
		"bg_bottom": Color(0.110, 0.070, 0.050),
		"ground": Color(0.280, 0.180, 0.105),
		"accent": Color(1.000, 0.700, 0.360),
		"decor": ["🍳", "🥕", "🍅", "🍞", "🥦", "🍳"],
		"tip": "盘子边一样的浅波浪怪",
	},
	"nature": {
		"key": "nature",
		"label": "自然与时间",
		"icon": "🌳",
		"bg_top": Color(0.085, 0.175, 0.215),
		"bg_bottom": Color(0.040, 0.085, 0.105),
		"ground": Color(0.110, 0.230, 0.260),
		"accent": Color(0.400, 0.860, 0.920),
		"decor": ["🌳", "☁️", "🍃", "🌤", "💧", "🌲"],
		"tip": "叶片轮廓的怪：上下尖、左右宽",
	},
	"home": {
		"key": "home",
		"label": "家居与交通",
		"icon": "🏠",
		"bg_top": Color(0.190, 0.165, 0.115),
		"bg_bottom": Color(0.095, 0.085, 0.060),
		"ground": Color(0.235, 0.200, 0.125),
		"accent": Color(0.960, 0.840, 0.450),
		"decor": ["🏠", "🪑", "🚗", "🛋", "🚌", "🏠"],
		"tip": "抱枕一样的四瓣怪",
	},
	"people": {
		"key": "people",
		"label": "人物与身体",
		"icon": "🧍",
		"bg_top": Color(0.110, 0.155, 0.235),
		"bg_bottom": Color(0.055, 0.080, 0.125),
		"ground": Color(0.135, 0.190, 0.290),
		"accent": Color(0.520, 0.740, 1.000),
		"decor": ["👋", "🧍", "👧", "👦", "👀", "🤝"],
		"tip": "柔和的三角瓣怪",
	},
	"life": {
		"key": "life",
		"label": "动作与常用词",
		"icon": "⚡",
		"bg_top": Color(0.175, 0.125, 0.235),
		"bg_bottom": Color(0.085, 0.060, 0.120),
		"ground": Color(0.220, 0.155, 0.285),
		"accent": Color(0.780, 0.620, 1.000),
		"decor": ["⚡", "✨", "💫", "🌈", "⚡", "✨"],
		"tip": "星芒轮廓的怪",
	},
}


## 拿到某个主题的舞台样式；空 / 未知主题回落主线关卡的灰底（画面和以前一模一样）
static func style_for(theme_key: String) -> Dictionary:
	if STYLES.has(theme_key):
		return STYLES[theme_key]
	return BASE


static func has_stage(theme_key: String) -> bool:
	return STYLES.has(theme_key)

