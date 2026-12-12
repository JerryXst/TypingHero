#!/usr/bin/env python3
"""程序合成背景音乐，输出到 assets/bgm/。

和音效（tools/gen_sfx.py）一样：不引入任何第三方素材，全部是正弦/噪声/方波
加包络算出来的，没有版权问题，体积也小，随时可以改参数重生成。

现在有两首循环：

  bgm_main.wav  平时一局的底噪，A 小调五声音阶，慢、轻、不抢注意力
  bgm_boss.wav  BOSS 战专用，D 小调、快一倍、鼓点更硬

两首都是**整数小节**长度，首尾各做 8ms 淡入淡出，循环时不会有咔哒声。

用法：python3 tools/gen_bgm.py
"""

import math
import os
import random
import struct
import wave

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "bgm")
random.seed(20240607)


def write_wav(name, samples, peak_target=0.55):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".wav")
    peak = max(1e-9, max(abs(s) for s in samples))
    norm = peak_target / peak
    # 首尾 8ms 淡入淡出：循环接缝处不咔哒
    fade = int(SR * 0.008)
    frames = []
    for i, s in enumerate(samples):
        gain = 1.0
        if i < fade:
            gain = i / fade
        elif i > len(samples) - fade:
            gain = max(0.0, (len(samples) - i) / fade)
        frames.append(int(max(-1.0, min(1.0, s * norm * gain)) * 32767))
    with wave.open(path, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", f) for f in frames))
    print("%-14s %6.2fs %7d bytes" % (name + ".wav", len(samples) / SR, os.path.getsize(path)))


def add(buf, start, samples, gain=1.0):
    """把一段采样叠加进缓冲区（超界的丢掉）"""
    i = int(start * SR)
    for k, s in enumerate(samples):
        j = i + k
        if 0 <= j < len(buf):
            buf[j] += s * gain


def env(n, attack=0.01, decay=1.0, curve=2.0):
    """简单包络：短促起音 + 指数衰减"""
    a = max(1, int(SR * attack))
    out = []
    for i in range(n):
        if i < a:
            out.append(i / a)
        else:
            x = (i - a) / max(1, n - a)
            out.append(max(0.0, (1.0 - x) ** curve) if decay else 1.0)
    return out


def tone(freq, dur, kind="sine", attack=0.01, curve=2.0, detune=0.0):
    n = int(SR * dur)
    e = env(n, attack, 1.0, curve)
    out = []
    ph2 = 0.0
    for i in range(n):
        t = i / SR
        w = math.sin(math.tau * freq * t)
        if detune:
            w += math.sin(math.tau * (freq * (1.0 + detune)) * t) * 0.6
        if kind == "triangle":
            w = 2.0 / math.pi * math.asin(max(-1.0, min(1.0, w)))
        elif kind == "square":
            w = 0.6 if w >= 0 else -0.6
        elif kind == "saw":
            ph2 = (ph2 + freq / SR) % 1.0
            w = (ph2 * 2.0 - 1.0) * 0.7
        out.append(w * e[i])
    return out


def noise(dur, attack=0.001, curve=3.0):
    n = int(SR * dur)
    e = env(n, attack, 1.0, curve)
    return [random.uniform(-1.0, 1.0) * e[i] for i in range(n)]


def mix(*layers):
    """把等长或不等长的若干层相加（长度取最长）"""
    n = max(len(l) for l in layers)
    out = [0.0] * n
    for l in layers:
        for i, s in enumerate(l):
            out[i] += s
    return out


def note(freq, dur, kind="sine", attack=0.008, gain=1.0, detune=0.0):
    return [s * gain for s in tone(freq, dur, kind, attack, 2.4, detune)]


# ---------------------------------------------------------------- 平时的背景音乐

def gen_main():
    bpm = 100.0
    beat = 60.0 / bpm
    bars = 4
    total = int(SR * beat * 4 * bars)
    buf = [0.0] * total

    # A 小调五声音阶（A C D E G），听起来温和、不刺耳
    scale = [220.00, 261.63, 293.66, 329.63, 392.00, 440.00]
    # 每小节一个低音，慢慢换：A - F - C - G
    bass_roots = [110.00, 87.31, 130.81, 98.00]
    # 每小节琶音的音级，八分音符
    arp_sets = [
        [0, 2, 4, 2, 5, 4, 2, 0],
        [0, 1, 3, 1, 4, 3, 1, 0],
        [0, 2, 3, 4, 5, 4, 3, 2],
        [0, 1, 3, 4, 3, 1, 0, 1],
    ]

    for b in range(bars):
        bar_start = b * 4 * beat
        # 低音：一直垫着，音量很小
        add(buf, bar_start, note(bass_roots[b], beat * 3.9, "triangle", 0.06, 0.30))
        add(buf, bar_start, note(bass_roots[b] * 2, beat * 3.9, "sine", 0.10, 0.10))
        # 琶音：八分音符，像八音盒
        for k, deg in enumerate(arp_sets[b]):
            f = scale[deg % len(scale)]
            add(buf, bar_start + k * beat * 0.5, note(f, beat * 0.9, "sine", 0.005, 0.22))
            add(buf, bar_start + k * beat * 0.5, note(f * 2, beat * 0.5, "sine", 0.005, 0.06))
        # 每两小节的第 3 拍加一个很轻的沙锤，给一点推进
        if b % 2 == 1:
            add(buf, bar_start + beat * 2, noise(0.08, 0.001, 4.0), gain=0.06)

    return buf


# ---------------------------------------------------------------- BOSS 战

def gen_boss():
    bpm = 150.0
    beat = 60.0 / bpm
    bars = 4
    total = int(SR * beat * 4 * bars)
    buf = [0.0] * total

    # D 小调：D F A C，硬一点
    low = 73.42
    pattern = [0, 0, 12, 0, 7, 0, 10, 7]   # 半音偏移，八分音符
    stab = [587.33, 587.33, 698.46, 523.25]  # D5 F5 C5，每小节一个

    for b in range(bars):
        bar_start = b * 4 * beat
        # 底鼓：1、3 拍
        for k in (0, 2):
            n = int(SR * 0.16)
            kick = []
            for i in range(n):
                t = i / SR
                f = 130.0 * math.exp(-t * 22.0) + 48.0
                e = max(0.0, 1.0 - i / n) ** 1.6
                kick.append(math.sin(math.tau * f * t) * e * 0.75)
            add(buf, bar_start + k * beat, kick)
        # 军鼓：2、4 拍（噪声 + 一点低频）
        for k in (1, 3):
            add(buf, bar_start + k * beat, noise(0.11, 0.001, 3.0), gain=0.22)
            add(buf, bar_start + k * beat, note(190.0, 0.08, "triangle", 0.002, 0.10))
        # 低音：八分音符锯齿，全程不断
        for k, semi in enumerate(pattern):
            f = low * (2 ** (semi / 12.0))
            add(buf, bar_start + k * beat * 0.5, note(f, beat * 0.45, "square", 0.004, 0.26))
        # 强音：每小节第 4 拍一个和弦刺
        add(buf, bar_start + beat * 3, note(stab[b], beat * 0.9, "saw", 0.004, 0.16))
        add(buf, bar_start + beat * 3, note(stab[b] * 1.5, beat * 0.7, "saw", 0.004, 0.08))
        # 每两小节一次的镲片
        if b % 2 == 0:
            add(buf, bar_start, noise(0.35, 0.001, 2.2), gain=0.10)

    return buf


if __name__ == "__main__":
    write_wav("bgm_main", gen_main())
    write_wav("bgm_boss", gen_boss())
