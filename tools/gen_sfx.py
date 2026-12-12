#!/usr/bin/env python3
"""程序合成游戏音效，输出到 assets/sfx/。

不引入任何第三方素材：全部是正弦/噪声 + 包络算出来的，
没有版权问题，体积也就几十 KB，随时可以改参数重生成。

用法：python3 tools/gen_sfx.py
"""

import math
import os
import random
import struct
import wave

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sfx")


def write_wav(name, samples):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    peak = max(1e-9, max(abs(s) for s in samples))
    norm = 0.85 / peak
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        frames = b"".join(
            struct.pack("<h", int(max(-1.0, min(1.0, s * norm)) * 32767)) for s in samples
        )
        w.writeframes(frames)
    print("%-10s %5.0fms %6d bytes" % (name + ".wav", len(samples) / SR * 1000, os.path.getsize(path)))


def gen_key():
    """键音：短促干净，只是一声「咔」，音量在代码里压很低。"""
    n = int(SR * 0.035)
    out = []
    for i in range(n):
        t = i / SR
        f = 1500.0
        s = math.sin(2 * math.pi * f * t) * 0.5 + math.sin(2 * math.pi * f * 1.5 * t) * 0.2
        s += (random.random() * 2 - 1) * 0.06
        e = min(1.0, t / 0.001) * (1 - i / n) ** 2
        out.append(s * e * 0.5)
    return out


def gen_hit():
    """打对：明亮的三次谐波，音高由代码按连击数再升。"""
    n = int(SR * 0.18)
    out = []
    for i in range(n):
        t = i / SR
        s = (
            math.sin(2 * math.pi * 880 * t) * 0.5
            + math.sin(2 * math.pi * 1320 * t) * 0.25
            + math.sin(2 * math.pi * 1760 * t) * 0.12
        )
        e = math.exp(-t * 16) * (1 - math.exp(-t * 400))
        out.append(s * e)
    return out


def gen_miss():
    """打错：低沉温和，绝不能像惩罚（目标用户是小朋友）。"""
    n = int(SR * 0.14)
    out = []
    for i in range(n):
        t = i / SR
        f = 200.0 * math.exp(-t * 3)  # 轻微下滑
        s = math.sin(2 * math.pi * f * t) * 0.55 + math.sin(2 * math.pi * f * 2 * t) * 0.1
        e = math.exp(-t * 18) * (1 - math.exp(-t * 300))
        out.append(s * e)
    return out


def gen_boom():
    """爆炸：滤波噪声 + 低频冲击。"""
    n = int(SR * 0.42)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        noise = random.random() * 2 - 1
        lp += (noise - lp) * 0.14  # 简单一阶低通
        body = math.sin(2 * math.pi * (90 * math.exp(-t * 4)) * t) * math.exp(-t * 7)
        out.append(lp * 0.85 * math.exp(-t * 9) + body * 0.55)
    return out


def gen_combo_up():
    """连击升级：上行三音琶音。"""
    n = int(SR * 0.26)
    out = [0.0] * n
    for idx, f in enumerate([1046.5, 1318.5, 1568.0]):
        start = int(SR * 0.055 * idx)
        for i in range(start, n):
            t = (i - start) / SR
            e = math.exp(-t * 14) * (1 - math.exp(-t * 500))
            out[i] += math.sin(2 * math.pi * f * t) * e * 0.34
    return out


def gen_leak():
    """漏怪：两声下行警报。"""
    n = int(SR * 0.34)
    out = []
    for i in range(n):
        t = i / SR
        seg = 0 if t < 0.17 else 1
        f = 330.0 if seg == 0 else 247.0
        tt = t - (0.0 if seg == 0 else 0.17)
        e = math.exp(-tt * 11) * (1 - math.exp(-tt * 250))
        s = math.sin(2 * math.pi * f * tt) * 0.5 + math.sin(2 * math.pi * f * 1.5 * tt) * 0.2
        out.append(s * e)
    return out


if __name__ == "__main__":
    random.seed(7)  # 固定种子，重跑结果一致
    print("生成音效 ->", OUT)
    for name, fn in [
        ("key", gen_key),
        ("hit", gen_hit),
        ("miss", gen_miss),
        ("boom", gen_boom),
        ("combo_up", gen_combo_up),
        ("leak", gen_leak),
    ]:
        write_wav(name, fn())
    print("完成")
