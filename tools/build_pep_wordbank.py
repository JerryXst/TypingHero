#!/usr/bin/env python3
"""构建中国大陆 K-12 人教版英语全套教材词库（小学 + 初中 + 高中 2019）并写入 data/wordbank.json (v5)。

用法：
  python3 tools/build_pep_wordbank.py --check
  python3 tools/build_pep_wordbank.py --write --raw-dir /path/to/pep_raw/public/data/textbooks
"""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_PATH = ROOT / "data" / "wordbank.json"

# 复用现有手工校对的核心词（含例句、emoji、主题）
sys.path.insert(0, str(ROOT / "tools"))
import fix_wordbank  # noqa: E402
import tag_themes  # noqa: E402

MIN_LEN = 2
MAX_LEN = 16

STAGE_CN = {
    "primary": "小学",
    "junior": "初中",
    "senior": "高中",
}

BOOK_META = {
    "pep-primary-g3-s1": {"name": "三年级上册", "short": "三上", "grade": 3, "term": 1},
    "pep-primary-g3-s2": {"name": "三年级下册", "short": "三下", "grade": 3, "term": 2},
    "pep-primary-g4-s1": {"name": "四年级上册", "short": "四上", "grade": 4, "term": 1},
    "pep-primary-g4-s2": {"name": "四年级下册", "short": "四下", "grade": 4, "term": 2},
    "pep-primary-g5-s1": {"name": "五年级上册", "short": "五上", "grade": 5, "term": 1},
    "pep-primary-g5-s2": {"name": "五年级下册", "short": "五下", "grade": 5, "term": 2},
    "pep-primary-g6-s1": {"name": "六年级上册", "short": "六上", "grade": 6, "term": 1},
    "pep-primary-g6-s2": {"name": "六年级下册", "short": "六下", "grade": 6, "term": 2},
    "pep-junior-g7-s1": {"name": "七年级上册", "short": "七上", "grade": 7, "term": 1},
    "pep-junior-g7-s2": {"name": "七年级下册", "short": "七下", "grade": 7, "term": 2},
    "pep-junior-g8-s1": {"name": "八年级上册", "short": "八上", "grade": 8, "term": 1},
    "pep-junior-g8-s2": {"name": "八年级下册", "short": "八下", "grade": 8, "term": 2},
    "pep-junior-g9": {"name": "九年级全册", "short": "九全", "grade": 9, "term": 0},
    "pep2019-compulsory-1": {"name": "高中必修第一册", "short": "必1", "grade": 10, "term": 1},
    "pep2019-compulsory-2": {"name": "高中必修第二册", "short": "必2", "grade": 10, "term": 2},
    "pep2019-compulsory-3": {"name": "高中必修第三册", "short": "必3", "grade": 11, "term": 1},
    "pep2019-optional-1": {"name": "选修性必修第一册", "short": "选1", "grade": 11, "term": 2},
    "pep2019-optional-2": {"name": "选修性必修第二册", "short": "选2", "grade": 12, "term": 1},
    "pep2019-optional-3": {"name": "选修性必修第三册", "short": "选3", "grade": 12, "term": 2},
    "pep2019-optional-4": {"name": "选修性必修第四册", "short": "选4", "grade": 12, "term": 3},
}

# 人工覆写原始词表里少数偏门/机器词典释义（确保对中小学生准确、简洁、健康）
CN_OVERRIDES = {
    "AM": "是",
    "ARE": "是",
    "IS": "是",
    "GOOD": "好的；好",
    "HELLO": "你好；喂",
    "HI": "嗨；你好",
    "THANKS": "谢谢",
    "THANK": "感谢",
    "MORNING": "早晨；上午",
    "AFTERNOON": "下午",
    "EVENING": "晚上；傍晚",
    "BLUE": "蓝色；蓝色的",
    "BAG": "书包；袋子",
    "RULER": "尺子",
    "NO": "不；没有",
    "OK": "好；可以",
    "FINE": "好的；晴朗的",
    "SEX": "性别",
    "HB": "铅笔硬黑度",
    "CD": "光盘",
    "BBC": "英国广播公司",
    "PE": "体育课",
    "TV": "电视",
    "ID": "身份证；编号",
    "UFO": "不明飞行物",
    "TSHIRT": "T恤衫",
    "OCLOCK": "点钟",
    "EMAIL": "电子邮件",
    "ICECREAM": "冰淇淋",
    "PINGPONG": "乒乓球",
    "XRAY": "X光",
    "HARDWORKING": "勤奋的",
    "SELFIMPROVEMENT": "自我提升",
    "MUM": "妈妈",
    "MOM": "妈妈",
    "DAD": "爸爸",
    "ERASER": "橡皮",
    "CRAYON": "蜡笔",
    "PENCIL": "铅笔",
    "RED": "红色；红色的",
    "GREEN": "绿色；绿色的",
    "YELLOW": "黄色；黄色的",
    "BLACK": "黑色；黑色的",
    "WHITE": "白色；白色的",
    "BROWN": "棕色；棕色的",
    "ORANGE": "橙色；橘子",
    "PINK": "粉色；粉色的",
    "PURPLE": "紫色；紫色的",
}

# 扩展高频具象词 Emoji 映射（与原有 206 词互补，提升小学/初中词汇的图词关联）
EXTRA_EMOJIS = {
    "PENCIL": "✏️", "RULER": "📏", "ERASER": "🧽", "CRAYON": "🖍️", "PEN": "🖊️",
    "HELLO": "👋", "HI": "👋", "THANKS": "🙏", "THANK": "🙏",
    "RED": "🔴", "YELLOW": "🟡", "BLACK": "⚫", "WHITE": "⚪", "BROWN": "🟤",
    "ORANGE": "🍊", "PINK": "🩷", "PURPLE": "🟣",
    "ELEPHANT": "🐘", "TIGER": "🐯", "LION": "🦁", "PANDA": "🐼", "RABBIT": "🐰",
    "DUCK": "🦆", "BEAR": "🐻", "FROG": "🐸", "TURTLE": "🐢", "RABBITS": "🐰",
    "BUTTERFLY": "🦋", "PENGUIN": "🐧", "GIRAFFE": "🦒", "KOALA": "🐨", "ZEBRA": "🦓",
    "KANGAROO": "🦘", "DOLPHIN": "🐬", "SHARK": "🦈", "OCTOPUS": "🐙", "CRAB": "🦀",
    "SHRIMP": "🦐", "OWL": "🦉", "EAGLE": "🦅", "PARROT": "🦜", "CAMEL": "🐪",
    "COW": "🐄", "HEN": "🐔", "CHICK": "🐤", "GOAT": "🐐", "RABBIT": "🐰",
    "BANANA": "🍌", "PEAR": "🍐", "PEACH": "🍑", "WATERMELON": "🍉", "STRAWBERRY": "🍓",
    "GRAPE": "🍇", "LEMON": "🍋", "CHERRY": "🍒", "PINEAPPLE": "🍍", "TOMATO": "🍅",
    "POTATO": "🥔", "CARROT": "🥕", "ONION": "🧅", "CORN": "🌽", "BREAD": "🍞",
    "MILK": "🥛", "JUICE": "🧃", "TEA": "🍵", "COFFEE": "☕", "RICE": "🍚",
    "NOODLES": "🍜", "SOUP": "🍲", "PIZZA": "🍕", "HAMBURGER": "🍔", "SANDWICH": "🥪",
    "CANDY": "🍬", "CHOCOLATE": "🍫", "ICECREAM": "🍨", "COOKIE": "🍪", "HONEY": "🍯",
    "CHEESE": "🧀", "MEAT": "🥩", "BEEF": "🥩", "PORK": "🥓", "CHICKEN": "🍗",
    "SCHOOL": "🏫", "CLASSROOM": "🏫", "LIBRARY": "🏛️", "HOSPITAL": "🏥", "PARK": "🏞️",
    "ZOO": "🦁", "CINEMA": "🎬", "MUSEUM": "🏛️", "AIRPORT": "🛫", "STATION": "🚉",
    "BUS": "🚌", "TRAIN": "🚆", "SUBWAY": "🚇", "TAXI": "🚕", "TRUCK": "🚚",
    "BOAT": "⛵", "SHIP": "🚢", "ROCKET": "🚀", "SPACESHIP": "🛸",
    "COMPUTER": "💻", "PHONE": "📱", "TELEPHONE": "☎️", "CAMERA": "📷", "TV": "📺",
    "RADIO": "📻", "CLOCK": "🕐", "WATCH": "⌚", "KEY": "🔑", "LOCK": "🔒",
    "LIGHT": "💡", "LAMP": "🛋️", "MAP": "🗺️", "GIFT": "🎁", "PRESENT": "🎁",
    "BALLOON": "🎈", "KITE": "🪁", "TOY": "🧸", "DOLL": "🪆", "ROBOT": "🤖",
    "GUITAR": "🎸", "PIANO": "🎹", "VIOLIN": "🎻", "FOOTBALL": "⚽", "BASKETBALL": "🏀",
    "TENNIS": "🎾", "VOLLEYBALL": "🏐", "BASEBALL": "⚾", "SWIM": "🏊", "RUN": "🏃",
    "JUMP": "🦘", "SING": "🎤", "READ": "📖", "WRITE": "✍️", "DRAW": "🎨",
    "SLEEP": "😴", "SMILE": "😊", "LAUGH": "😄", "HAPPY": "😊", "SAD": "😢",
    "ANGRY": "😠", "TIRED": "😫", "HOT": "🥵", "WARM": "🌤️", "COOL": "😎",
    "WIND": "💨", "WINDY": "🌬️", "SUNNY": "☀️", "RAINY": "🌧️", "CLOUDY": "☁️",
    "SNOWY": "❄️", "RAINBOW": "🌈", "FLOWER": "🌸", "LEAF": "🍃", "MOUNTAIN": "⛰️",
    "HILL": "⛰️", "RIVER": "🏞️", "LAKE": "🏞️", "OCEAN": "🌊", "BEACH": "🏖️",
    "ISLAND": "🏝️", "EARTH": "🌍", "WORLD": "🌎", "SPACE": "🌌", "PLANET": "🪐",
    "DOCTOR": "👩‍⚕️", "NURSE": "🧑‍⚕️", "FARMER": "🧑‍🌾", "DRIVER": "🧑‍✈️", "PILOT": "🧑‍✈️",
    "POLICE": "👮", "COOK": "👨‍🍳", "SINGER": "🎤", "DANCER": "💃", "KING": "👑",
    "QUEEN": "👸", "FRIEND": "🤝", "FAMILY": "👨‍👩‍👧", "MOTHER": "👩", "FATHER": "👨",
    "MUM": "👩", "MOM": "👩", "DAD": "👨", "BROTHER": "👦", "SISTER": "👧",
    "GRANDMA": "👵", "GRANDPA": "👴", "UNCLE": "👨", "AUNT": "👩", "GIRL": "👧",
    "MAN": "👨", "WOMAN": "👩", "CHILD": "🧒", "CHILDREN": "🧒", "STUDENT": "🧑‍🎓",
    "NOSE": "👃", "EAR": "👂", "LEG": "🦵", "ARM": "💪", "BODY": "🧍",
    "HEART": "❤️", "SHIRT": "👔", "TSHIRT": "👕", "DRESS": "👗", "SKIRT": "👗",
    "COAT": "🧥", "JACKET": "🧥", "SWEATER": "🧶", "SHOES": "👟", "SHOE": "👟",
    "SOCK": "🧦", "SOCKS": "🧦", "HAT": "👒", "CAP": "🧢", "GLASSES": "👓",
    "UMBRELLA": "☂️", "MONEY": "💰", "COIN": "🪙", "EMAIL": "📧", "FLAG": "🚩",
    "FIRE": "🔥", "CROWN": "👑", "BELL": "🔔", "TROPHY": "🏆", "MEDAL": "🏅",
}

UNSAFE_TERMS = ("色情", "性交", "性行为", "下流的", "猥亵", "鸡奸", "自慰", "嫖", "娼")

POS_PREFIX_RE = re.compile(
    r"^(?:n\.|vt\.|vi\.|v\.|adj\.|adv\.|pron\.|prep\.|conj\.|int\.|num\.|art\.|aux\.|abbr\.|na\.|symb\.)\s*",
    re.IGNORECASE,
)


def clean_zh(raw_zh: str, word: str) -> str:
    if word in CN_OVERRIDES:
        return CN_OVERRIDES[word]
    text = raw_zh.strip()
    if not text:
        return ""
    # 去掉 [测] [计] [复数] 等领域标记与长括号说明
    text = re.sub(r"\[[^\]]*\]", "", text)
    text = re.sub(r"（[^）]{3,}）", "", text)
    text = re.sub(r"\([^)]{3,}\)", "", text)
    parts = [p.strip() for p in re.split(r"[；;]+", text) if p.strip()]
    cleaned_parts: list[str] = []
    for part in parts:
        if any(bad in part for bad in UNSAFE_TERMS):
            continue
        if part.startswith("（俚）") or part.startswith("(俚)"):
            continue
        stripped = POS_PREFIX_RE.sub("", part).strip()
        # 去掉前缀后可能剩的斜杠/逗号开头
        stripped = stripped.strip("，,、 ")
        if not stripped:
            continue
        # 逗号拆分，保留单个分句里的精简释义
        sub_clauses = [c.strip() for c in re.split(r"[，,]+", stripped) if c.strip()]
        if sub_clauses:
            candidate = "，".join(sub_clauses[:2])
            if candidate not in cleaned_parts:
                cleaned_parts.append(candidate)
        if len(cleaned_parts) >= 2:
            break
    if not cleaned_parts:
        # 兜底：保留原始去掉词性后的前 12 字
        fallback = POS_PREFIX_RE.sub("", text).strip()
        return fallback[:14]
    out = "；".join(cleaned_parts)
    if len(out) > 18:
        out = cleaned_parts[0][:18]
    return out


def infer_theme(word: str, cn: str, curated_themes: dict[str, str]) -> str:
    if word in curated_themes:
        return curated_themes[word]
    text = cn
    if any(k in text for k in ("人", "男", "女", "孩", "师", "生", "爸", "妈", "父", "母", "兄", "弟", "姐", "妹", "爷", "奶", "友", "医", "警", "农", "王", "头", "眼", "耳", "鼻", "口", "嘴", "手", "脚", "腿", "身", "心", "脸")):
        return "people"
    if any(k in text for k in ("动物", "猫", "狗", "鸟", "鱼", "虎", "狮", "象", "熊", "猴", "猪", "羊", "牛", "马", "鸭", "鸡", "兔", "蛇", "虫", "蜂", "蛙", "熊猫", "鲸", "狐", "鹿", "蝴蝶", "宠物")):
        return "animal"
    if any(k in text for k in ("吃", "喝", "食物", "果", "菜", "肉", "饭", "面", "包", "蛋", "奶", "茶", "咖啡", "酒", "糖", "蛋糕", "汤", "饼", "苹果", "香蕉", "梨", "桃", "瓜", "柠檬", "碗", "盘", "勺", "筷")):
        return "food"
    if any(k in text for k in ("天", "地", "山", "水", "河", "湖", "海", "风", "雨", "雪", "云", "太阳", "月", "星", "花", "树", "草", "林", "春", "夏", "秋", "冬", "年", "周", "日", "时", "早", "晚", "夜", "自然", "环境", "气候", "地球", "宇宙")):
        return "nature"
    if any(k in text for k in ("家", "房", "室", "门", "窗", "桌", "椅", "床", "灯", "书", "笔", "纸", "包", "车", "船", "飞机", "路", "桥", "校", "园", "店", "馆", "衣", "鞋", "帽", "电脑", "手机", "钟", "表", "音乐", "球")):
        return "home"
    if any(k in text for k in ("人", "男", "女", "孩", "师", "生", "爸", "妈", "父", "母", "兄", "弟", "姐", "妹", "爷", "奶", "友", "医", "警", "农", "王", "头", "眼", "耳", "鼻", "口", "嘴", "手", "脚", "腿", "身", "心", "脸")):
        return "people"
    return "life"


def normalize_token(raw_en: str) -> str:
    en = raw_en.strip()
    if not en or " " in en:
        return ""
    if "." in en:
        return ""
    if "'" in en and en.lower() != "o'clock":
        return ""
    cleaned = re.sub(r"[^A-Za-z]", "", en).upper()
    if len(cleaned) < MIN_LEN or len(cleaned) > MAX_LEN:
        return ""
    if not cleaned.isalpha():
        return ""
    return cleaned


def load_curated() -> tuple[dict[str, dict], dict[str, str]]:
    curated_words: dict[str, dict] = {}
    for w, cn, s, emoji in fix_wordbank.WORDS:
        curated_words[w] = {"w": w, "cn": cn, "s": s, "e": emoji}
    curated_themes = tag_themes.parse_groups()
    return curated_words, curated_themes


def build_from_raw(raw_dir: Path) -> dict:
    index_file = raw_dir / "index.json"
    if not index_file.exists():
        raise SystemExit(f"找不到 {index_file}")
    index_data = json.loads(index_file.read_text(encoding="utf-8"))
    curated_words, curated_themes = load_curated()

    books_out: list[dict] = []
    word_dict: dict[str, dict] = {}
    stats = {"raw_total": 0, "skipped_phrase_or_invalid": 0, "books": 0, "units": 0}

    for book_meta in index_data.get("books", []):
        bid = book_meta["id"]
        stage = book_meta["stage"]
        raw_book = json.loads((raw_dir / f"{bid}.json").read_text(encoding="utf-8"))
        meta = BOOK_META.get(bid, {})
        book_name = meta.get("name", book_meta["title"])
        book_short = meta.get("short", book_name[:3])

        units_out: list[dict] = []
        for u in raw_book.get("units", []):
            unit_words: list[str] = []
            seen_in_unit: set[str] = set()
            for entry in u.get("words", []):
                stats["raw_total"] += 1
                token = normalize_token(entry.get("en", ""))
                if not token:
                    stats["skipped_phrase_or_invalid"] += 1
                    continue

                if token not in word_dict:
                    if token in curated_words:
                        cw = curated_words[token]
                        cn = cw["cn"]
                        s = cw["s"]
                        emoji = cw["e"]
                    else:
                        cn = clean_zh(entry.get("zh", ""), token)
                        if not cn:
                            stats["skipped_phrase_or_invalid"] += 1
                            continue
                        s = ""
                        emoji = EXTRA_EMOJIS.get(token, "")
                    theme = infer_theme(token, cn, curated_themes)
                    item = {
                        "w": token,
                        "cn": cn,
                        "t": theme,
                        "stage": stage,
                        "book": bid,
                        "unit": u["id"],
                    }
                    if s:
                        item["s"] = s
                    if emoji:
                        item["e"] = emoji
                    word_dict[token] = item

                if token not in seen_in_unit:
                    seen_in_unit.add(token)
                    unit_words.append(token)

            if not unit_words:
                continue
            units_out.append({
                "id": u["id"],
                "name": u["title"],
                "words": unit_words,
            })
            stats["units"] += 1

        books_out.append({
            "id": bid,
            "edition": "pep",
            "stage": stage,
            "stage_cn": STAGE_CN.get(stage, stage),
            "grade": int(meta.get("grade", 0)),
            "term": int(meta.get("term", 0)),
            "name": book_name,
            "short": book_short,
            "units": units_out,
        })
        stats["books"] += 1

    # 把原 206 词里未出现在 PEP 课本中的 16 个补充词汇也保留在总词典（供经典长度模式和主题图鉴全收集）
    for token, cw in curated_words.items():
        if token not in word_dict:
            item = {
                "w": token,
                "cn": cw["cn"],
                "t": infer_theme(token, cw["cn"], curated_themes),
                "stage": "extra",
                "book": "",
                "unit": "",
            }
            if cw["s"]:
                item["s"] = cw["s"]
            if cw["e"]:
                item["e"] = cw["e"]
            word_dict[token] = item

    # 排序：按首现顺序或字母序稳定输出（主词典按长度+字母序方便查找，教材顺序完全由 books/units 决定）
    words_out = sorted(word_dict.values(), key=lambda x: (len(x["w"]), x["w"]))

    payload = {
        "version": 5,
        "note": "K-12 人教版教材全套词库（小学3-6年级 / 初中7-9年级 / 高中2019）+ 核心扩展词。",
        "editions": [
            {"id": "pep", "name": "人教版 (PEP 小学 / 初中 / 高中 2019)"},
        ],
        "books": books_out,
        "words": words_out,
    }
    print(f"[build] books={stats['books']}, units={stats['units']}, unique_words={len(words_out)}, skipped={stats['skipped_phrase_or_invalid']}")
    return payload


def check_data(data: dict) -> int:
    errors: list[str] = []
    if int(data.get("version", 0)) < 5:
        errors.append("version < 5")
    books = data.get("books", [])
    words = data.get("words", [])
    if len(books) < 20:
        errors.append(f"教材册数不足 20: {len(books)}")

    word_map = {}
    for item in words:
        w = str(item.get("w", ""))
        cn = str(item.get("cn", "")).strip()
        if not (MIN_LEN <= len(w) <= MAX_LEN and w.isalpha() and w.isupper()):
            errors.append(f"非法单词格式: {w}")
        if not cn:
            errors.append(f"缺中文释义: {w}")
        if w in word_map:
            errors.append(f"重复单词: {w}")
        word_map[w] = item

    stages_seen = set()
    unit_count = 0
    for b in books:
        stages_seen.add(b.get("stage"))
        for u in b.get("units", []):
            unit_count += 1
            uwords = u.get("words", [])
            if not uwords:
                errors.append(f"空单元: {b.get('id')} {u.get('id')}")
            for uw in uwords:
                if uw not in word_map:
                    errors.append(f"单元引用不存在词条: {b.get('id')} {u.get('id')} -> {uw}")

    for req in ("primary", "junior", "senior"):
        if req not in stages_seen:
            errors.append(f"缺少学段: {req}")

    if errors:
        for e in errors[:20]:
            print("[ERROR]", e)
        print(f"校验失败，共 {len(errors)} 个问题")
        return 1
    print(f"[OK] version={data.get('version')} books={len(books)} units={unit_count} words={len(words)}")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--write", action="store_true", help="生成并写入 data/wordbank.json")
    parser.add_argument("--check", action="store_true", help="校验 data/wordbank.json")
    parser.add_argument("--raw-dir", type=Path, help="pep_raw/public/data/textbooks 目录")
    args = parser.parse_args()

    if args.write:
        if not args.raw_dir:
            raise SystemExit("使用 --write 时必须指定 --raw-dir")
        payload = build_from_raw(args.raw_dir)
        rc = check_data(payload)
        if rc != 0:
            return rc
        DATA_PATH.write_text(json.dumps(payload, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
        size_kb = DATA_PATH.stat().st_size / 1024.0
        print(f"[OK] 已写入 {DATA_PATH} ({size_kb:.1f} KB)")
        return 0

    if args.check:
        data = json.loads(DATA_PATH.read_text(encoding="utf-8"))
        return check_data(data)

    parser.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
