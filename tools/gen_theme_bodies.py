#!/usr/bin/env python3
"""主题关卡的敌人身体造型（6 主题 × 3 体型 = 18 张 SVG）。

沿用 enemy_body_*.svg 的规范：64x64 viewBox、中心 (32,32)、外圈描边 + 14% 白色高光，
这样主题怪和原版骨架怪是同一套画风，只是轮廓和配色换了。

形状用极坐标算出来：**基础体型**（圆 / 五边形 / 圆角方形）× **主题轮廓**
（毛绒、叶片、星芒……），所以：
  - 同一个主题里的怪一眼认出是这一关（轮廓 + 配色统一）；
  - 同一主题里 SCOUT / STANDARD / TANK 依然分得开（底下的体型不同）。
输出：assets/theme_bodies/<theme>_<kind>.svg
"""
import math
import os

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "theme_bodies")
STEPS = 160
MAX_RADIUS = 30.0  # 64 宽里留 1.5 描边，超过就裁

THEMES = {
    # 毛茸茸：8 个小圆瓣
    "animal": {"fill": "#3fae68", "stroke": "#12351f",
               "motif": lambda t: 1.0 + 0.085 * abs(math.sin(4.0 * t))},
    # 盘子一样的浅波浪
    "food":   {"fill": "#e0823c", "stroke": "#3a1c08",
               "motif": lambda t: 1.0 + 0.050 * math.cos(6.0 * t)},
    # 叶子：上下尖、左右宽
    "nature": {"fill": "#2f9e8f", "stroke": "#0d3231",
               "motif": lambda t: 1.0 + 0.170 * math.cos(2.0 * t)},
    # 抱枕一样的四瓣
    "home":   {"fill": "#c9a227", "stroke": "#3b2d06",
               "motif": lambda t: 1.0 + 0.130 * math.cos(4.0 * t)},
    # 柔和的三角瓣
    "people": {"fill": "#3f6fd8", "stroke": "#101e3d",
               "motif": lambda t: 1.0 + 0.070 * math.cos(3.0 * t)},
    # 星芒
    "life":   {"fill": "#8a5cd6", "stroke": "#241037",
               "motif": lambda t: 1.0 + 0.200 * math.cos(8.0 * t)},
}

KINDS = {"standard": 28.0, "scout": 27.0, "tank": 29.0}


def base_factor(kind, t):
    """体型：1 = 圆，五边形（SCOUT），超椭圆圆角方形（TANK，要它的胖墩感）。"""
    if kind == "scout":
        seg = 2.0 * math.pi / 5.0
        a = (t % seg) - seg / 2.0
        return math.cos(math.pi / 5.0) / math.cos(a)
    if kind == "tank":
        p = 4.5
        return (abs(math.cos(t)) ** p + abs(math.sin(t)) ** p) ** (-1.0 / p)
    return 1.0


def shape_points(kind, motif, scale=1.0):
    pts = []
    for i in range(STEPS):
        t = 2.0 * math.pi * i / STEPS
        pts.append((t, scale * base_factor(kind, t) * motif(t)))
    peak = max(r for _, r in pts)
    factor = MAX_RADIUS / peak
    return [(32.0 + r * factor * math.cos(t), 32.0 + r * factor * math.sin(t)) for t, r in pts]


def points_attr(pts):
    return " ".join("%.2f,%.2f" % (x, y) for x, y in pts)


def build_svg(theme_key, kind):
    theme = THEMES[theme_key]
    outer = points_attr(shape_points(kind, theme["motif"], 1.0))
    inner = points_attr(shape_points(kind, theme["motif"], 0.62))
    return (
        '<svg width="64" height="64" viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg">\n'
        '  <polygon points="%s" fill="%s" stroke="%s" stroke-width="3" stroke-linejoin="round"/>\n'
        '  <polygon points="%s" fill="#ffffff" fill-opacity="0.14"/>\n'
        '</svg>\n' % (outer, theme["fill"], theme["stroke"], inner)
    )


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    count = 0
    for theme_key in THEMES:
        for kind in KINDS:
            path = os.path.join(OUT_DIR, "%s_%s.svg" % (theme_key, kind))
            with open(path, "w", encoding="utf-8") as f:
                f.write(build_svg(theme_key, kind))
            count += 1
    print("wrote %d theme bodies -> %s" % (count, os.path.normpath(OUT_DIR)))


if __name__ == "__main__":
    main()
