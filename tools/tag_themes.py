#!/usr/bin/env python3
"""给词库里的每个词打上主题标签（图鉴墙按主题分节用）。

用法：
    python3 tools/tag_themes.py            # 只检查，不写盘
    python3 tools/tag_themes.py --write    # 把 t 字段写进 data/wordbank.json
    python3 tools/tag_themes.py --write --order   # 同时按主题重排词条顺序

主题（theme）是给小朋友看的分类，不是语言学分类：
    animal 动物 / food 食物 / nature 自然与时间 / home 家居与交通 / people 人物与身体 / life 动作与常用词
"""

import json
import sys
from pathlib import Path

BANK = Path(__file__).resolve().parent.parent / "data" / "wordbank.json"

THEMES = [
    ("animal", "动物"),
    ("food", "食物"),
    ("nature", "自然与时间"),
    ("home", "家居与交通"),
    ("people", "人物与身体"),
    ("life", "动作与常用词"),
]

GROUPS = {
    "animal": """
        ANT BAT BEE BIRD CAT CHICKEN DEER DOG DRAGON FISH FOX FEATHER GOOSE HORSE
        MONKEY MOOSE MOUSE PIG SHEEP SNAKE WHALE WOLF
    """,
    "food": """
        EGG EGGS APPLE CAKE FRUIT BOIL COOK DRINK BOWL PLATE SPOON FORK KNIFE GLASS BOTTLE
    """,
    "nature": """
        AUTUMN BUSH CLOUD COLD DARK DAWN DAY FIELD FIRE FLAME FOREST GRASS ICE MOON NIGHT
        NOON POND RAIN ROCK SEA SEED SKY SNOW SPRING STAR STORM SUMMER SUN TREE WATER WINTER
        WOOD BLUE GREEN MORNING HOUR WEEK MONTH YEAR AGE WEEKEND BIRTHDAY FARM
    """,
    "home": """
        BAG BALL BANK BED BELL BIKE BOOK BRICK BUTTON CAR CHAIR DECK DESK DOOR DRUM
        FAN FENCE FILE FLOOR HAMMER HOUSE LETTER PAGE PAPER PEN PIN PLANE POCKET ROOF SLEIGH
        TABLE TANK WALL WINDOW BOX MUSIC SONG
    """,
    "people": """
        BABY BOY BOSS BRAIN DAUGHTER EYE FACE FINGER FOOT GHOST HAIR HAND HEAD HUSBAND MOUTH
        NEPHEW PEOPLE PRINCESS TEACHER TEETH TOOTH BOYFRIEND GOD
    """,
    "life": """
        ACTUAL AMONG AROUND BATH BEAT BEG BEFORE BETWEEN BOTH BRING BUSY BUT BUY BYE CIRCLE
        COME CORNER CRY CUT DEAD DANCE EACH EDGE EITHER ELSE EVEN EVERY FAIR FALL FAST FAT
        FIGURE FREEZE HALF HARD HATE HAVE HERE HERO HIGH HIDE HIT HURT LINE MEAN MIDDLE NUMBER
        PER SHE SIDE SIT STORY SUCH THAN THEY THESE THIN THOSE THOUGH THROUGH THUS WHEN
        WHEREVER WHOLE WORD YOU
    """,
}


def parse_groups():
    mapping = {}
    for theme, blob in GROUPS.items():
        for word in blob.split():
            key = word.strip().upper()
            if not key:
                continue
            if key in mapping and mapping[key] != theme:
                raise SystemExit(f"词 {key} 同时被分到 {mapping[key]} 和 {theme}")
            mapping[key] = theme
    return mapping


def main() -> int:
    write = "--write" in sys.argv
    order = "--order" in sys.argv
    mapping = parse_groups()
    data = json.loads(BANK.read_text(encoding="utf-8"))
    words = data["words"]

    unknown = sorted({w["w"] for w in words} - set(mapping))
    missing = sorted(set(mapping) - {w["w"] for w in words})
    if missing:
        print(f"[warn] 这些词在映射表里但词库中没有：{', '.join(missing)}")
    if unknown:
        print(f"[error] 这些词还没有主题：{', '.join(unknown)}")
        return 1

    counts = {}
    for item in words:
        theme = mapping[item["w"]]
        item["t"] = theme
        counts[theme] = counts.get(theme, 0) + 1

    print("主题分布：")
    for key, cn in THEMES:
        print(f"  {key:7s} {cn:6s} {counts.get(key, 0):3d}")
    print(f"  合计          {sum(counts.values()):3d}")

    too_small = [k for k, _ in THEMES if counts.get(k, 0) < 8]
    if too_small:
        print(f"[warn] 主题太小（图鉴里撑不满一屏）：{', '.join(too_small)}")

    if order:
        rank = {key: i for i, (key, _) in enumerate(THEMES)}
        # 主题内部仍按长度排，图鉴里每节都从短词开始
        words.sort(key=lambda w: (rank[mapping[w["w"]]], len(w["w"]), w["w"]))

    if write:
        data["note"] = "w=单词 cn=中文 e=emoji 配图 s=简单例句 t=主题。释义已逐条校对；勿插入未校对词条。"
        data["version"] = 4
        BANK.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print(f"[ok] 已写入 {BANK}")
    else:
        print("[dry-run] 加 --write 才会写盘")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
