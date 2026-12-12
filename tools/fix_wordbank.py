#!/usr/bin/env python3
"""重建词库：修正错误释义、补简单例句、补 emoji 配图。

为什么要有这个脚本：
  原词库有大量错义（BEE=年、HATE=爱、PEN=地；用、PRINCESS=仙女）。
  对学英语的孩子来说，教错词比不教更糟，所以整体重写。
  emoji 用来做「图词关联」——孩子同时看到图、英文、中文，记得更牢。

用法：python3 tools/fix_wordbank.py
"""

import json
import os

DATA = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "data", "wordbank.json")

# (单词, 正确中文, 例句, emoji)  —— emoji 留空表示抽象词，没有合适图形
WORDS = [
    # ---------- 3 个字母 ----------
    ("AGE", "年龄", "My age is seven.", "🎂"),
    ("ANT", "蚂蚁", "The ant is small.", "🐜"),
    ("BAG", "包", "Put it in the bag.", "🎒"),
    ("BAT", "蝙蝠", "The bat can fly.", "🦇"),
    ("BED", "床", "Go to bed now.", "🛏️"),
    ("BEE", "蜜蜂", "A bee makes honey.", "🐝"),
    ("BEG", "乞求", "Do not beg me.", "🙏"),
    ("BOX", "箱子", "Put it in the box.", "📦"),
    ("BOY", "男孩", "The boy runs fast.", "👦"),
    ("BUT", "但是", "I am small but strong.", ""),
    ("BUY", "买", "Buy one apple.", "🛒"),
    ("BYE", "再见", "Bye, see you.", "👋"),
    ("CAR", "汽车", "The car is red.", "🚗"),
    ("CAT", "猫", "The cat naps.", "🐱"),
    ("CRY", "哭", "Do not cry now.", "😢"),
    ("CUT", "切", "Cut the cake.", "✂️"),
    ("DAY", "白天", "It is a sunny day.", "☀️"),
    ("DOG", "狗", "The dog can run.", "🐶"),
    ("EGG", "鸡蛋", "I eat one egg.", "🥚"),
    ("EYE", "眼睛", "Close your eye.", "👁️"),
    ("FAN", "扇子", "The fan is cool.", "🪭"),
    ("FAT", "胖", "The cat is fat.", ""),
    ("FOX", "狐狸", "The fox is quick.", "🦊"),
    ("GOD", "神", "They pray to God.", ""),
    ("HIT", "打", "Hit the ball.", "👊"),
    ("ICE", "冰", "The ice is cold.", "🧊"),
    ("PEN", "钢笔", "This pen is blue.", "🖊️"),
    ("PER", "每", "Two per box.", ""),
    ("PIG", "猪", "The pig is pink.", "🐷"),
    ("PIN", "别针", "Use a pin.", "📌"),
    ("SEA", "大海", "We ran to the sea.", "🌊"),
    ("SHE", "她", "She is my sis.", "👩"),
    ("SIT", "坐", "Sit on the mat.", "🪑"),
    ("SKY", "天空", "The sky looks gray.", "🌤️"),
    ("SUN", "太阳", "The sun is hot.", "☀️"),
    ("YOU", "你", "You can do it.", "🫵"),

    # ---------- 4 个字母 ----------
    ("BABY", "婴儿", "The baby sleeps.", "👶"),
    ("BALL", "球", "Kick the ball.", "⚽"),
    ("BANK", "银行", "The bank is shut.", ""),
    ("BATH", "洗澡", "I take a bath.", "🛁"),
    ("BEAT", "敲打", "Beat the drum.", "🥁"),
    ("BELL", "铃", "The bell rings.", "🔔"),
    ("BIKE", "自行车", "Ride my bike.", "🚲"),
    ("BIRD", "鸟", "A bird can sing.", "🐦"),
    ("BLUE", "蓝色", "The sky is blue.", "🔵"),
    ("BOIL", "煮", "Boil the eggs.", "🍲"),
    ("BOOK", "书", "Read this book.", "📖"),
    ("BOSS", "老板", "The boss is kind.", ""),
    ("BOTH", "两者都", "Both are mine.", ""),
    ("BOWL", "碗", "Fill the bowl.", "🥣"),
    ("BUSH", "灌木", "Hide in the bush.", "🌿"),
    ("BUSY", "忙", "Dad is busy.", ""),
    ("CAKE", "蛋糕", "Cut the cake.", "🍰"),
    ("COLD", "冷", "My hands are cold.", "🥶"),
    ("COME", "来", "Come and play.", ""),
    ("COOK", "做饭", "Mom will cook.", "🍳"),
    ("DARK", "黑暗", "The room is dark.", "🌑"),
    ("DAWN", "黎明", "We wake at dawn.", "🌅"),
    ("DEAD", "死的", "The plant is dead.", ""),
    ("DECK", "甲板", "Stand on the deck.", ""),
    ("DEER", "鹿", "The deer can run.", "🦌"),
    ("DESK", "书桌", "My book is on the desk.", ""),
    ("DOOR", "门", "Open the door.", "🚪"),
    ("DRUM", "鼓", "Play the drum.", "🥁"),
    ("EACH", "每个", "Each cat is soft.", ""),
    ("EDGE", "边缘", "Stand at the edge.", ""),
    ("EGGS", "蛋（复数）", "Two eggs, please.", "🥚"),
    ("ELSE", "别的", "Ask someone else.", ""),
    ("EVEN", "甚至", "Even he can swim.", ""),
    ("FACE", "脸", "Wash your face.", "😀"),
    ("FAIR", "公平的", "That is not fair.", ""),
    ("FALL", "落下", "Leaves fall down.", "🍂"),
    ("FARM", "农场", "We live on a farm.", "🚜"),
    ("FAST", "快", "He is very fast.", "🏃"),
    ("FILE", "文件", "Open the file.", "📁"),
    ("FIRE", "火", "The fire is hot.", "🔥"),
    ("FISH", "鱼", "The fish swims.", "🐟"),
    ("FOOT", "脚", "My foot hurts.", "🦶"),
    ("FORK", "叉子", "Use a fork.", "🍴"),
    ("HAIR", "头发", "Her hair is long.", "💇"),
    ("HALF", "一半", "Give me half.", ""),
    ("HAND", "手", "Her hand is warm.", "✋"),
    ("HARD", "难；硬", "This is hard.", ""),
    ("HATE", "讨厌", "I hate the cold.", "😠"),
    ("HAVE", "有", "I have one cat.", ""),
    ("HEAD", "头", "Touch your head.", "🙂"),
    ("HERE", "这里", "Come here now.", "📍"),
    ("HERO", "英雄", "You are my hero.", "🦸"),
    ("HIDE", "躲藏", "Go and hide.", "🙈"),
    ("HIGH", "高", "The wall is high.", ""),
    ("HOUR", "小时", "Wait one hour.", "⏰"),
    ("HURT", "受伤", "My leg hurts.", "🤕"),
    ("LINE", "线", "Draw a line.", "➖"),
    ("MEAN", "意思是", "What does it mean?", ""),
    ("MOON", "月亮", "The moon is out.", "🌙"),
    ("NOON", "中午", "We eat at noon.", "🕛"),
    ("PAGE", "页", "Turn the page.", "📄"),
    ("POND", "池塘", "Ducks live in the pond.", ""),
    ("RAIN", "雨", "The rain is cold.", "🌧️"),
    ("ROCK", "石头", "The rock is hard.", "🪨"),
    ("ROOF", "屋顶", "The roof is red.", "🏠"),
    ("SEED", "种子", "Plant the seed.", "🌱"),
    ("SIDE", "边", "Sit by my side.", ""),
    ("SNOW", "雪", "The snow is white.", "❄️"),
    ("SONG", "歌曲", "Sing a song.", "🎵"),
    ("STAR", "星星", "One star is bright.", "⭐"),
    ("SUCH", "这样的", "Such a big dog.", ""),
    ("TANK", "坦克", "The tank is full.", ""),
    ("THAN", "比", "Bigger than me.", ""),
    ("THEY", "他们", "They can swim.", "👥"),
    ("THIN", "瘦；薄", "The ice is thin.", ""),
    ("THUS", "因此", "It rained, thus we stayed.", ""),
    ("TREE", "树", "The tree is tall.", "🌳"),
    ("WALL", "墙", "The wall is white.", "🧱"),
    ("WEEK", "星期", "See you next week.", "📅"),
    ("WHEN", "什么时候", "When do we eat?", ""),
    ("WOLF", "狼", "The wolf is gray.", "🐺"),
    ("WOOD", "木头", "This box is wood.", "🪵"),
    ("WORD", "单词", "Learn one word.", "🔤"),
    ("YEAR", "年", "A year has twelve months.", "📅"),

    # ---------- 5 个字母 ----------
    ("AMONG", "在…之中", "Sit among friends.", ""),
    ("APPLE", "苹果", "A red apple.", "🍎"),
    ("BRAIN", "大脑", "Use your brain.", "🧠"),
    ("BRICK", "砖", "One red brick.", "🧱"),
    ("BRING", "带来", "Bring your book.", "🎁"),
    ("CHAIR", "椅子", "Sit on the chair.", "🪑"),
    ("CLOUD", "云", "One white cloud.", "☁️"),
    ("DANCE", "跳舞", "Let us dance.", "💃"),
    ("DRINK", "喝", "Drink some water.", "🥤"),
    ("EVERY", "每个", "Every dog can bark.", ""),
    ("FENCE", "栅栏", "The fence is low.", ""),
    ("FIELD", "田野", "Run in the field.", "🌾"),
    ("FLAME", "火焰", "The flame is small.", "🔥"),
    ("FLOOR", "地板", "Sit on the floor.", ""),
    ("FRUIT", "水果", "Eat some fruit.", "🍇"),
    ("GHOST", "鬼", "The ghost says boo.", "👻"),
    ("GLASS", "玻璃杯", "A glass of milk.", "🥛"),
    ("GOOSE", "鹅", "The goose is loud.", "🦢"),
    ("GRASS", "草", "The grass is green.", "🌿"),
    ("GREEN", "绿色", "The leaf is green.", "🟢"),
    ("HORSE", "马", "The horse can run.", "🐴"),
    ("HOUSE", "房子", "My house is small.", "🏠"),
    ("KNIFE", "刀", "This knife is sharp.", "🔪"),
    ("MONTH", "月", "One month is long.", "📆"),
    ("MOOSE", "驼鹿", "A moose is big.", "🫎"),
    ("MOUSE", "老鼠", "The mouse is small.", "🐭"),
    ("MOUTH", "嘴", "Open your mouth.", "👄"),
    ("MUSIC", "音乐", "I like this music.", "🎶"),
    ("NIGHT", "夜晚", "Good night, mom.", "🌙"),
    ("PAPER", "纸", "One sheet of paper.", "📄"),
    ("PLANE", "飞机", "The plane flies.", "✈️"),
    ("PLATE", "盘子", "Put it on the plate.", "🍽️"),
    ("SHEEP", "绵羊", "The sheep is white.", "🐑"),
    ("SNAKE", "蛇", "The snake is long.", "🐍"),
    ("SPOON", "勺子", "Use a spoon.", "🥄"),
    ("STORM", "暴风雨", "A big storm comes.", "⛈️"),
    ("STORY", "故事", "Tell me a story.", "📚"),
    ("TABLE", "桌子", "Put it on the table.", ""),
    ("TEETH", "牙齿（复数）", "Brush your teeth.", "🦷"),
    ("THESE", "这些", "These are mine.", ""),
    ("THOSE", "那些", "Those are far.", ""),
    ("TOOTH", "牙齿", "One tooth is loose.", "🦷"),
    ("WATER", "水", "Drink water now.", "💧"),
    ("WHALE", "鲸鱼", "The whale is huge.", "🐳"),
    ("WHOLE", "整个", "Eat the whole cake.", ""),

    # ---------- 6 个字母以上 ----------
    ("ACTUAL", "实际的", "The actual size.", ""),
    ("AROUND", "周围", "Look around you.", ""),
    ("AUTUMN", "秋天", "Leaves fall in autumn.", "🍁"),
    ("BEFORE", "之前", "Wash your hands before you eat.", ""),
    ("BOTTLE", "瓶子", "Fill the bottle.", "🍾"),
    ("BUTTON", "纽扣", "Press the button.", "🔘"),
    ("CIRCLE", "圆形", "Draw a circle.", "⭕"),
    ("CORNER", "角落", "The cat is in the corner.", ""),
    ("DRAGON", "龙", "The dragon can fly.", "🐉"),
    ("EITHER", "任一", "Take either one.", ""),
    ("FIGURE", "数字；图形", "What a nice figure.", ""),
    ("FINGER", "手指", "One finger, one thumb.", "👆"),
    ("FOREST", "森林", "Walk in the forest.", "🌲"),
    ("FREEZE", "冻结", "Water will freeze.", "🧊"),
    ("HAMMER", "锤子", "Use the hammer.", "🔨"),
    ("LETTER", "信；字母", "Read the letter.", "✉️"),
    ("MIDDLE", "中间", "Stand in the middle.", ""),
    ("MONKEY", "猴子", "The monkey climbs.", "🐵"),
    ("NEPHEW", "侄子", "My nephew is six.", "👦"),
    ("NUMBER", "数字", "Pick a number.", "🔢"),
    ("PEOPLE", "人们", "Many people come.", "👥"),
    ("POCKET", "口袋", "Put it in your pocket.", "👖"),
    ("SLEIGH", "雪橇", "A sleigh is fast.", "🛷"),
    ("SPRING", "春天", "Flowers in spring.", "🌸"),
    ("SUMMER", "夏天", "Summer is hot.", "☀️"),
    ("THOUGH", "虽然", "Small though it is, it bites.", ""),
    ("WINDOW", "窗户", "Open the window.", "🪟"),
    ("WINTER", "冬天", "Winter is cold.", "⛄"),
    ("BETWEEN", "在…之间", "Sit between two rocks.", ""),
    ("CHICKEN", "鸡", "The chicken is loud.", "🐔"),
    ("FEATHER", "羽毛", "One soft feather.", "🪶"),
    ("HUSBAND", "丈夫", "My husband can cook.", "🤵"),
    ("MORNING", "早晨", "Good morning, dad.", "🌅"),
    ("TEACHER", "老师", "The teacher is kind.", "👩‍🏫"),
    ("THROUGH", "穿过", "Go through the door.", ""),
    ("WEEKEND", "周末", "See you this weekend.", "🎉"),
    ("BIRTHDAY", "生日", "My birthday is today.", "🎂"),
    ("DAUGHTER", "女儿", "My daughter is five.", "👧"),
    ("PRINCESS", "公主", "The princess smiles.", "👸"),
    ("WHEREVER", "无论哪里", "Wherever you go, call me.", ""),
    ("BOYFRIEND", "男朋友", "My boyfriend is kind.", "👦"),
]


def main() -> None:
    words = []
    for w, cn, s, emoji in WORDS:
        assert w.isalpha() and w.isupper(), w
        item = {"w": w, "cn": cn, "s": s}
        if emoji:
            item["e"] = emoji
        words.append(item)

    # 长度排序，方便人工核对分层
    words.sort(key=lambda x: (len(x["w"]), x["w"]))

    bank = {
        "version": 3,
        "note": "w=单词 cn=中文 e=emoji 配图 s=简单例句。释义已逐条校对；勿插入未校对词条。",
        "words": words,
    }
    with open(DATA, "w", encoding="utf-8") as f:
        json.dump(bank, f, ensure_ascii=False, indent=1)
        f.write("\n")

    with_emoji = sum(1 for x in words if x.get("e"))
    print("写入 %d 个单词，其中 %d 个带 emoji 配图" % (len(words), with_emoji))
    for n in sorted({len(x["w"]) for x in words}):
        print("  %d 个字母: %d 个词" % (n, sum(1 for x in words if len(x["w"]) == n)))


if __name__ == "__main__":
    main()
