"""Render original stereo loops. python3 tools/gen_bgm.py (standard library)."""
from array import array
from functools import lru_cache
from math import exp, sin, tau, tanh
from multiprocessing import Pool
from pathlib import Path
from random import Random
import wave

OUT = Path(__file__).resolve().parents[1] / 'assets/bgm'
SR = 22050
# tempo, bars, chord roots (MIDI), lead contour in chord degrees
SCORES = {
    'menu': (96, 32, [41, 48, 45, 43, 41, 40, 38, 43], [2, 4, 3, 1, 2]),
    'main': (120, 40, [45, 41, 48, 43, 38, 45, 41, 43], [3, 2, 4, 5, 3]),
    'boss': (144, 40, [38, 38, 41, 36, 38, 34, 43, 45], [0, 3, 2, 1, 0]),
    'sentence': (108, 32, [48, 40, 41, 43, 45, 40, 38, 43], [1, 2, 3, 5, 4]),
    'victory': (128, 8, [48, 43, 45, 41, 38, 43, 48, 48], [0, 1, 2, 4, 6]),
    'retry': (84, 8, [45, 40, 41, 48, 38, 43, 48, 48], [4, 3, 2, 1, 2]),
}

@lru_cache(maxsize=256)
def voice(kind, midi, length):
    rng = Random(142)
    freq = 440 * 2 ** ((midi - 69) / 12)
    attack = {'pad': .29, 'lead': .024}.get(kind, .004)
    out = array('f')
    for i in range(length):
        t = i / SR
        x = i / length
        p = tau * freq * t
        if kind == 'kick':
            v = sin(tau * (50*t + 3.8*(1-exp(-36*t)))) * exp(-9*t)
        elif kind in ('hat', 'snare'):
            v = rng.uniform(-1, 1) + (.65*sin(1160*t) if kind == 'snare' else 0)
        elif kind == 'pad':
            v = .5*(sin(p) + sin(1.004*p)) + .14*sin(2*p)
        elif kind == 'bass':
            v = sin(p + .85*exp(-12*t)*sin(p)) + .27*sin(2*p)
        else:
            # FM bell opens on attack, then settles into a mellow sustained note
            v = sin(p + .75*exp(-10*t)*sin(2*p)) + .28*sin(p*1.003)
        out.append(v * min(1, t/attack) * (1-x)**(.78 if kind in ('pad','lead') else 2.3))
    return out

def render(track):
    bpm, bars, roots, motif = SCORES.get(track, SCORES['main'])
    beat = SR * 60 / bpm
    n = round(beat * 4 * bars)
    loop = bars > 8
    left, right = array('f', [0])*n, array('f', [0])*n
    def play(at, kind, pitch, beats, gain, pan=0):
        offset = round((4*bar + at)*beat)
        for j, sample in enumerate(voice(kind, pitch, round(beats*beat))):
            k = offset+j
            if k >= n:
                if not loop:
                    break
                k -= n
            left[k] += sample*gain*(1-pan)
            right[k] += sample*gain*(1+pan)
    for bar in range(bars):
        section = bar//8
        root = roots[(bar + [0,4,2,0,0][section])%8]
        minor = root in (38,40,45) or (track == 'boss' and root == 43)
        chord = [root + 12 + (0,3 if minor else 4,7)[i%3] + 12*(i//3) for i in range(7)]
        if track == 'drums':
            for i in range(16):
                play(i/4,'hat',0,.16,.12 if i%4==2 else .045,(-1)**i*.38)
            for k in (1.75,3.5,3.75) if bar%4==3 else (1.75,):
                play(k,'snare',0,.25,.15)
            continue
        if track == 'lead':
            for i, k in enumerate((0,.75,1.5,2.5,3)):
                deg = motif[i if section%2==0 else 4-i]
                if track == 'lift':
                    play(k+.25,'bell',chord[min(6,deg+1)],.65,.12,(-1)**i*.45)
                else:
                    play(k,'lead',chord[deg],.94,.19)
            continue
        if bar == bars-1 and not loop:
            continue
        for i in range(3):
            play(0,'pad',chord[i],5.7,.145,(i-1)*.42)
        active = track in ('boss','victory') or (track=='sentence' and section>0)
        if active and section != 2 or track=='boss':
            for k in ((0,1.5,2,3.5) if track=='boss' else (0,2,2.75)):
                play(k,'kick',0,.55,.68)
            for k in (1,3):
                play(k,'snare',0,.32,.225)
            for i in range(4):
                play(i+.5,'hat',0,.18,.073,.32)
        for k in ((0,.75,1.5,2,2.5,3.5) if active else (0,2)):
            play(k,'bass',root+(7 if k==2.5 else 0),.81 if active else 2.8,.38)
        if section != 2 or bar%2:
            for i, deg in enumerate(([0,2,3,1,4,2,3,2],[3,2,0,1,2,4,5,3])[section%2]):
                play(i*.5,'bell',chord[deg],.82,.095,(-1)**i*.32)
        if track != 'main' or section in (1,3) and bar%2:
            for i,k in enumerate((0,.75,1.5,2,3)):
                deg = motif[i if bar%2==0 else 4-i]
                play(k,'lead',chord[deg],1.32,.155)
    # Circular stereo early reflections and dotted eighth echo retain tails at the seam.
    pcm = array('h')
    d = round(.75*beat)
    for i in range(n):
        for a,b in ((left,right),(right,left)):
            s = a[i]
            for delay,g in ((701,.085),(1483,.065),(d,.18),(2*d,.075)):
                if loop or i>=delay:
                    s += b[i-delay]*g
            pcm.append(int(26300*tanh(s) * (1 if loop else min(1,(n-i)/SR))))
    with wave.open(str(OUT/f'bgm_{track}.wav'),'wb') as f:
        f.setparams((2,2,SR,n,'NONE',''))
        f.writeframes(pcm.tobytes())
    print(track,n/SR,flush=True)

if __name__ == '__main__':
    OUT.mkdir(exist_ok=True)
    with Pool(4) as pool:
        pool.map(render,[*SCORES,'drums','lead'])
