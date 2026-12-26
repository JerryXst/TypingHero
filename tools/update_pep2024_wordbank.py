#!/usr/bin/env python3
"""把 data/pep2024_books.json 统一并入 data/wordbank.json（替换旧版义务教育册次）。

用法：python3 tools/update_pep2024_wordbank.py [--write]
- 保留高中 2019 词库和旧有词条的释义 / emoji / 例句；
- 以现有 book id 原位替换小学 3上-6上、初中 7上-9上，新增 `pep-junior-g9-s2`（九下）；
- 旧版「九年级全一册」不再作为独立册次保留（拆为新九上、九下）；
- 新六下（2027 春启用）暂无完整公开词表，旧六下保留并明确标注过渡。
"""
from __future__ import annotations
import argparse, json, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BANK = ROOT / "data" / "wordbank.json"
NEW = ROOT / "data" / "pep2024_books.json"
sys.path.insert(0, str(ROOT / "tools"))
import tag_themes  # noqa: E402

THEME_GROUPS = {
    "animal": "ANIMAL BEAR BEE BIRD CAT CHEETAH CHICKEN COW DEER DOG DUCK EAGLE ELEPHANT FISH FOX FROG GIRAFFE GOAT GOOSE HORSE LION MONKEY MOUSE PANDA PENGUIN PIG RABBIT SHEEP SNAKE TIGER WHALE WOLF BUTTERFLY ANT BAMBOO LOTUS MOSS PEONY REDWOOD GINKGO MUSHROOM PEA",
    "food": "APPLE BANANA BEEF BISCUIT BREAD BUTTER CAKE CANDY CARROT CHEESE CHICKEN COFFEE COOKIE CORN DUMPLING EGG FISH FOOD FRUIT HAMBURGER HONEY HOT POT ICE CREAM JUICE MILK NOODLE ONION ORANGE PANCAKE PEAR PEPPER PIZZA PORK POTATO RICE SALAD SALT SANDWICH SAUSAGE SOUP SPAGHETTI SUGAR SUSHI TEA TOMATO WATER WATERMELON YOGURT CANDY MEAL BREAKFAST LUNCH DINNER DESSERT SNACK BAKE BOIL BUTTER FLOUR OVEN BOWL PLATE SPOON FORK KNIFE CUP GLASS BOTTLE PAN POT",
    "nature": "AIR AUTUMN BEACH BREEZE CLOUD COAST COUNTRY COUNTRYSIDE DESERT EARTH FIELD FIRE FLOWER FOREST GARDEN GRASS HILL ISLAND LAKE LEAF LIGHT LIGHTNING MOON MOUNTAIN NATURE OCEAN PARK PLANET POND RAIN RAINBOW RAINFOREST RIVER ROCK SEA SEASON SKY SNOW SOIL STAR STORM SUN SUNSHINE TREE WATER WAVE WEATHER WIND WORLD WILDFIRE TYPHOON EARTHQUAKE POLLUTION CLIMATE TEMPERATURE",
    "home": "APARTMENT BATHROOM BED BEDROOM BOOKSHELF CHAIR CLASSROOM CLOCK COMPUTER DESK DOOR FLOOR HOME HOUSE KITCHEN LAMP PHONE RADIO ROOM SCHOOL SOFA TABLE TELEVISION TOILET WINDOW TOWN CITY STREET STATION HOTEL LIBRARY HOSPITAL BANK RESTAURANT ZOO SUPERMARKET MUSEUM SHOP STORE BUILDING BRIDGE ROAD",
    "people": "AUNT BABY BOY BROTHER CHILD CHILDREN COUSIN DAD DAUGHTER DOCTOR DRIVER FAMILY FARMER FATHER FRIEND GIRL GRANDPA GRANDMA GRANDFATHER GRANDMOTHER MAN MOTHER NURSE PEOPLE PERSON POLICE POLICEMAN PRINCESS STUDENT TEACHER UNCLE WOMAN WORKER WRITER SINGER DOCTOR NURSE PILOT ENGINEER ARTIST ACTOR ACTRESS SCIENTIST HERO LEADER",
}

def infer_theme(token: str) -> str:
    upper = token.upper()
    for theme, blob in THEME_GROUPS.items():
        if upper in blob.split():
            return theme
    return "life"

def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--write", action="store_true")
    args = ap.parse_args()
    bank = json.loads(BANK.read_text(encoding="utf-8"))
    new = json.loads(NEW.read_text(encoding="utf-8"))
    new_books = {b["id"]: b for b in new["books"]}
    defs = new["word_defs"]

    # 1) 新词条（缺中文才报错；已存在词条不覆盖旧释义/例句/emoji）
    words = bank["words"]
    existing = {w["w"]: w for w in words}
    added = 0
    for b in new["books"]:
        for u in b["units"]:
            for tok in u["words"]:
                if tok in existing:
                    continue
                cn = defs.get(tok, "").strip()
                if not cn:
                    raise SystemExit(f"缺中文释义: {tok}")
                item = {"w": tok, "cn": cn, "t": infer_theme(tok), "stage": b["stage"],
                        "book": b["id"], "unit": u["id"]}
                words.append(item)
                existing[tok] = item
                added += 1

    # 2) 以 book id 原位替换，其余保留（高中 2019、旧六下过渡）
    replaced = set()
    out_books = []
    for b in bank["books"]:
        bid = b["id"]
        if bid == "pep2024-junior-g8-s1":
            continue  # 并入统一的 pep-junior-g8-s1
        if bid in new_books:
            out_books.append(new_books[bid])
            replaced.add(bid)
        elif bid == "pep-primary-g6-s2":
            b = dict(b)
            b["name"] = "六年级下册（旧版过渡·新版2027春启用）"
            b["short"] = "六下旧"
            out_books.append(b)
        else:
            out_books.append(b)
    # 新九下插在九上之后
    if "pep-junior-g9-s2" not in replaced:
        idx = next(i for i, b in enumerate(out_books) if b["id"] == "pep-junior-g9")
        out_books.insert(idx + 1, new_books["pep-junior-g9-s2"])
    missing = set(new_books) - replaced - {"pep-junior-g9-s2"}
    if missing:
        raise SystemExit(f"未替换的新册次: {sorted(missing)}")
    bank["books"] = out_books
    # 只保留新教材引用词与无册次核心扩展词，清理旧版退役词。
    referenced = {tok for b in out_books for u in b["units"] for tok in u["words"]}
    bank["words"] = [w for w in words if w["w"] in referenced or w.get("book", "") == ""]
    bank["editions"] = [
        {"id": "pep", "name": "人教版（2019 高中）"},
        {"id": "pep2024", "name": "人教版（2024 义务教育新教材）"},
    ]
    bank["note"] = "义务教育阶段（小学3上-6上、初中7上-9下）已更新为人教版2024新教材；六下新版2027春启用，旧版暂标注过渡；高中为2019版。"

    print(f"books={len(out_books)} words={len(bank['words'])} added_words={added} "
          f"replaced={len(replaced)} new_units={sum(len(b['units']) for b in new['books'])}")
    if not args.write:
        return 0
    BANK.write_text(json.dumps(bank, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return 0

if __name__ == "__main__":
    raise SystemExit(main())
