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


def pitch_variant(samples, ratio, gain, noise_amount=0.0):
    """以轻微变调与电平差生成同一动作的自然变体。"""
    count = max(1, int(len(samples) / ratio))
    result = []
    for i in range(count):
        position = i * ratio
        left = min(int(position), len(samples) - 1)
        right = min(left + 1, len(samples) - 1)
        fraction = position - left
        value = samples[left] * (1.0 - fraction) + samples[right] * fraction
        value += random.uniform(-noise_amount, noise_amount)
        result.append(value * gain)
    return result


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


def gen_backspace():
    """柔和的机械回弹音，用短促下行共振区别于正常敲键。"""
    n = int(SR * 0.052)
    out = []
    phase_a = 0.0
    phase_b = 0.0
    for i in range(n):
        t = i / SR
        f_a = 1180.0 - 390.0 * min(1.0, t / 0.032)
        f_b = 1740.0 - 560.0 * min(1.0, t / 0.026)
        phase_a += 2 * math.pi * f_a / SR
        phase_b += 2 * math.pi * f_b / SR
        envelope = min(1.0, t / 0.0015) * math.exp(-t * 62.0)
        click = (random.random() * 2.0 - 1.0) * math.exp(-t * 210.0)
        out.append((math.sin(phase_a) * 0.56 + math.sin(phase_b) * 0.22 + click * 0.18) * envelope)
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


def gen_wpn_pistol():
    """手枪：清脆短促的击发声。"""
    n = int(SR * 0.08)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        noise = random.random() * 2 - 1
        lp += (noise - lp) * 0.35
        punch = math.sin(2 * math.pi * (420 * math.exp(-t * 28)) * t)
        e = math.exp(-t * 42) * (1 - math.exp(-t * 1200))
        out.append((punch * 0.65 + lp * 0.45) * e)
    return out


def gen_wpn_rifle():
    """步枪：干脆有力的连发枪声。"""
    n = int(SR * 0.095)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        noise = random.random() * 2 - 1
        lp += (noise - lp) * 0.45
        crack = math.sin(2 * math.pi * (560 * math.exp(-t * 24)) * t)
        e = math.exp(-t * 36) * (1 - math.exp(-t * 1500))
        out.append((crack * 0.5 + lp * 0.6) * e)
    return out


def gen_wpn_smg():
    """冲锋枪：极短促轻快的高射速点射。"""
    n = int(SR * 0.055)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        noise = random.random() * 2 - 1
        lp += (noise - lp) * 0.5
        pop = math.sin(2 * math.pi * (680 * math.exp(-t * 40)) * t)
        e = math.exp(-t * 60) * (1 - math.exp(-t * 1600))
        out.append((pop * 0.55 + lp * 0.45) * e)
    return out


def gen_wpn_shotgun():
    """霰弹枪：厚重宽广的散射爆响。"""
    n = int(SR * 0.16)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        noise = random.random() * 2 - 1
        lp += (noise - lp) * 0.28
        thump = math.sin(2 * math.pi * (180 * math.exp(-t * 14)) * t)
        e = math.exp(-t * 20) * (1 - math.exp(-t * 1200))
        out.append((thump * 0.6 + lp * 0.75) * e)
    return out


def gen_wpn_sniper():
    """狙击枪：高能锐利破空声 + 回响尾音。"""
    n = int(SR * 0.22)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        noise = random.random() * 2 - 1
        lp += (noise - lp) * 0.55
        crack = math.sin(2 * math.pi * (950 * math.exp(-t * 18)) * t)
        body = math.sin(2 * math.pi * (160 * math.exp(-t * 8)) * t)
        e_fast = math.exp(-t * 24) * (1 - math.exp(-t * 2000))
        e_tail = math.exp(-t * 11)
        out.append(crack * 0.55 * e_fast + lp * 0.45 * e_tail + body * 0.4 * e_tail)
    return out


def gen_wpn_laser():
    """激光：科幻感高频扫频脉冲。"""
    n = int(SR * 0.11)
    out = []
    phase = 0.0
    for i in range(n):
        t = i / SR
        f = 1650.0 * math.exp(-t * 14.0) + 280.0
        phase += 2 * math.pi * f / SR
        s = math.sin(phase) * 0.65 + math.sin(phase * 2.0) * 0.2
        e = math.exp(-t * 26) * (1 - math.exp(-t * 1400))
        out.append(s * e)
    return out


def gen_wpn_rocket():
    """火箭筒：推进喷射呼啸 + 低频点火。"""
    n = int(SR * 0.20)
    out = []
    lp = 0.0
    for i in range(n):
        t = i / SR
        noise = random.random() * 2 - 1
        lp += (noise - lp) * 0.22
        whoosh = math.sin(2 * math.pi * (120 + 180 * math.exp(-t * 10)) * t)
        e = math.exp(-t * 12) * (1 - math.exp(-t * 180))
        out.append((lp * 0.75 + whoosh * 0.4) * e)
    return out


def gen_wpn_grenade():
    """榴弹炮：低沉空洞的发射筒闷响。"""
    n = int(SR * 0.13)
    out = []
    for i in range(n):
        t = i / SR
        f = 240.0 * math.exp(-t * 12.0) + 65.0
        thump = math.sin(2 * math.pi * f * t) * 0.8 + math.sin(2 * math.pi * f * 1.5 * t) * 0.2
        e = math.exp(-t * 22) * (1 - math.exp(-t * 600))
        out.append(thump * e)
    return out


def gen_skill(skill_name):
    """Short, clearly separated activation chime for each battlefield skill."""
    profiles = {
        "shield": (520.0, 1.48, 0.22), "heal": (660.0, 1.25, 0.30),
        "speed": (740.0, 1.72, 0.17), "power": (290.0, 1.92, 0.24),
        "ice": (880.0, 0.82, 0.32), "flame": (390.0, 1.38, 0.26),
    }
    base, ratio, duration = profiles[skill_name]
    count = int(SR * duration)
    out = []
    for i in range(count):
        t = i / SR
        envelope = min(1.0, t / 0.008) * math.exp(-t * 5.8)
        sweep = math.exp(-t * 7.0) * base * 0.30
        fundamental = math.sin(2 * math.pi * (base + sweep) * t)
        overtone = math.sin(2 * math.pi * (base * ratio + sweep * 1.4) * t)
        shimmer = math.sin(2 * math.pi * (base * 2.01) * t) * math.exp(-t * 12.0)
        out.append((fundamental * 0.52 + overtone * 0.34 + shimmer * 0.14) * envelope)
    return out


def gen_enemy(enemy_name):
    """Distinct short destruction signature keyed to the enemy chassis size."""
    profiles = {
        "scout": (1180.0, 0.11, 0.018), "standard": (760.0, 0.17, 0.035),
        "tank": (190.0, 0.31, 0.12), "boss": (82.0, 0.68, 0.20),
    }
    base, duration, noise_level = profiles[enemy_name]
    count = int(SR * duration)
    out = []
    lowpass = 0.0
    for i in range(count):
        t = i / SR
        envelope = min(1.0, t / 0.003) * math.exp(-t * (14.0 if enemy_name != "boss" else 5.2))
        sweep = base * math.exp(-t * 8.0)
        tone = math.sin(2 * math.pi * (base + sweep) * t)
        overtone = math.sin(2 * math.pi * (base * 2.13 + sweep) * t) * math.exp(-t * 18.0)
        noise = random.random() * 2.0 - 1.0
        lowpass += (noise - lowpass) * (0.42 if enemy_name in ("tank", "boss") else 0.78)
        out.append((tone * 0.48 + overtone * 0.22 + lowpass * noise_level) * envelope)
    return out


if __name__ == "__main__":
    random.seed(7)  # 固定种子，重跑结果一致
    print("生成音效 ->", OUT)
    definitions = [
        ("key", gen_key),
        ("backspace", gen_backspace),
        ("hit", gen_hit),
        ("miss", gen_miss),
        ("boom", gen_boom),
        ("combo_up", gen_combo_up),
        ("leak", gen_leak),
        ("wpn_pistol", gen_wpn_pistol),
        ("wpn_rifle", gen_wpn_rifle),
        ("wpn_smg", gen_wpn_smg),
        ("wpn_shotgun", gen_wpn_shotgun),
        ("wpn_sniper", gen_wpn_sniper),
        ("wpn_laser", gen_wpn_laser),
        ("wpn_rocket", gen_wpn_rocket),
        ("wpn_grenade", gen_wpn_grenade),
        ("skill_shield", lambda: gen_skill("shield")),
        ("skill_heal", lambda: gen_skill("heal")),
        ("skill_speed", lambda: gen_skill("speed")),
        ("skill_power", lambda: gen_skill("power")),
        ("skill_ice", lambda: gen_skill("ice")),
        ("skill_flame", lambda: gen_skill("flame")),
        ("enemy_scout", lambda: gen_enemy("scout")),
        ("enemy_standard", lambda: gen_enemy("standard")),
        ("enemy_tank", lambda: gen_enemy("tank")),
        ("enemy_boss", lambda: gen_enemy("boss")),
    ]
    for name, fn in definitions:
        base = fn()
        write_wav(name, base)
        for variant in range(1, 5):
            ratio = (0.94, 0.975, 1.025, 1.06)[variant - 1]
            gain = (0.92, 1.04, 0.97, 1.08)[variant - 1]
            write_wav(f"{name}_v{variant}", pitch_variant(base, ratio, gain, 0.006 if name.startswith("wpn_") else 0.002))
    print("完成")
