"""Synthesises the music and effects, mixes them under the voice. python3 audio.py timeline.json cues.json voice.wav out.wav"""
import json, sys, wave
import numpy as np
SR = 48000
tl, cue = json.load(open(sys.argv[1])), json.load(open(sys.argv[2]))
N = int(tl["duration"] * SR); rng = np.random.default_rng(7)
music, fx, L = np.zeros(N), np.zeros(N), {l["id"]: l for l in tl["lines"]}
T = lambda d: np.arange(int(d * SR)) / SR
def add(bus, s, at, g=1.0):
    i = int(at * SR)
    if i < 0: s, i = s[-i:], 0
    s = s[: max(0, N - i)]; bus[i : i + len(s)] += g * s
def noise(d, lo, hi):
    n = int(d * SR); f = np.fft.rfft(rng.standard_normal(n)); q = np.fft.rfftfreq(n, 1 / SR)
    f *= (1 / (1 + (lo / np.maximum(q, 1)) ** 4)) * (1 / (1 + (q / hi) ** 4)); x = np.fft.irfft(f, n); return x / (np.abs(x).max() + 1e-9)
def sweep(d, a, b): t = T(d); return np.sin(2 * np.pi * np.cumsum(a * (b / a) ** (t / d)) / SR)
def kick(): t = T(.32); return np.sin(2 * np.pi * (48 * t + 5.2 * (1 - np.exp(-t * 32)))) * np.exp(-t * 11)
def clap(): t = T(.2); return noise(.2, 900, 6000) * (np.exp(-t * 26) + .6 * np.exp(-np.abs(t - .012) * 300))
def hat(): t = T(.06); return noise(.06, 7000, 15000) * np.exp(-t * 75)
def bass(f, d): t = T(d); x = sum(np.sin(2 * np.pi * f * k * t) / k ** 1.5 for k in range(1, 7)); return np.tanh(1.3 * x) * np.minimum(1, t * 200) * np.exp(-t * 3.2) * np.minimum(1, (d - t) * 100)
def pluck(f, d=.5, b=2.0): t = T(d); return (np.sin(2 * np.pi * f * t + b * np.exp(-t * 14) * np.sin(4 * np.pi * f * t))) * np.exp(-t * 8) * np.minimum(1, t * 400)
def slam(): t = T(.7); return np.tanh(2.4 * (np.sin(2 * np.pi * (52 * t + 4 * (1 - np.exp(-t * 26)))) * np.exp(-t * 7) + .7 * noise(.7, 150, 3500) * np.exp(-t * 32)))
def whoosh(d=.4, up=True): t = T(d); e = np.sin(np.pi * (t / d)) ** 2; return noise(d, 400, 4500) * e * (t / d if up else 1 - t / d) * 1.6
def key(): d = .035; t = T(d); return noise(d, 1500, 7000) * np.exp(-t * 160)
def ding(f=1318): t = T(1.1); return (np.sin(2 * np.pi * f * t) + .5 * np.sin(2 * np.pi * f * 1.5 * t) + .25 * np.sin(2 * np.pi * f * 2.76 * t)) * np.exp(-t * 5) / 1.6
def popfx(f=420): t = T(.13); return np.sin(2 * np.pi * np.cumsum(f * (1 + 1.4 * t / .13)) / SR) * np.exp(-t * 22)
def typing(a, b, g=.2):
    t = a
    while t < b: add(fx, key(), t, g * rng.uniform(.5, 1)); t += rng.uniform(.05, .12)

B = 60 / 116; note = lambda n: 440 * 2 ** ((n - 69) / 12)
ROOTS = [33, 33, 36, 31]; CHORD = {33: [57, 60, 64, 67], 36: [60, 64, 67, 71], 31: [55, 59, 62, 66]}
def groove(a, b, drums=1.0, lead=True):
    n = 0
    while a + n * B / 4 < b - .01:
        t, step = a + n * B / 4, n % 16; root = ROOTS[(n // 16) % 4]
        if drums:
            if step in (0, 6, 8, 14): add(music, kick(), t, .85 * drums)
            if step in (4, 12): add(music, clap(), t, .34 * drums)
            if step % 2 == 0: add(music, hat(), t, (.14 if step % 4 else .07) * drums)
        if step in (0, 3, 6, 10, 13): add(music, bass(note(root + (12 if step == 13 else 0)), B * .7), t, .3)
        if lead and step in (0, 3, 6, 8, 11, 14): add(music, pluck(note(CHORD[root][[0, 2, 1, 3, 2, 1][(0, 3, 6, 8, 11, 14).index(step)]] + 12)), t, .13)
        n += 1
# 1 hook
typing(0, cue["slam"] - .08, .3); add(fx, whoosh(.34), cue["slam"] - .34, .5); add(fx, slam(), cue["slam"], 1.0)
t = T(1.5); add(fx, np.sin(2 * np.pi * np.cumsum(620 + 330 * t / 1.5 + 22 * np.sin(2 * np.pi * 6 * t)) / SR) * np.sin(np.pi * t / 1.5) ** 1.2, cue["slam"] + .25, .13)
# 2 tension, then power-down
add(fx, whoosh(), cue["pain"] - .25, .35); typing(cue["pain"], cue["sleep"], .16)
k = cue["pain"]; i = 0
while k < cue["sleep"] - .1: add(music, bass(note(33), B * .45), k, .24); add(music, hat(), k + B / 4, .1); k += B / 2
t = T(1.0); add(fx, np.tanh(2 * sweep(1.0, 420, 38)) * np.exp(-t * 2), cue["sleep"], .34); add(fx, slam(), cue["sleep"], .55)
# 3 silly walk
add(fx, whoosh(), cue["pizza"] - .22, .4); k = cue["pizza"]; i = 0
while k < cue["pz"] - .15:
    add(music, bass(note([45, 40][i % 2]), .3), k, .34); add(music, pluck(note([69, 72][i % 2]), .2, 1), k + B / 2, .16); add(fx, noise(.05, 200, 1500) * np.exp(-T(.05) * 80), k, .22); k += B; i += 1
for j, n in enumerate((69, 73, 76, 81)): add(music, pluck(note(n), .5, 3), cue["pz"] + .02 + j * .07, .22)
add(fx, popfx(300), cue["pz"], .5)
# 4 the fix: riser into the slam, then the beat drops
add(fx, whoosh(), cue["fix"] - .22, .4); add(fx, popfx(520), cue["fix"] + .02, .4)
d = cue["shut"] - cue["fix"] - .3; add(fx, noise(d, 800, 6000) * (T(d) / d) ** 3, cue["fix"] + .25, .16)
add(fx, slam(), cue["shut"], 1.0); groove(cue["shut"], cue["nap"] - .05); typing(cue["shut"] + .6, cue["safe"] + .2, .1)
# 5 done, lullaby
add(fx, ding(1318), cue["done"], .2); add(fx, ding(1760), cue["done"] + .12, .2); add(fx, sweep(.5, 700, 260) * np.sin(np.pi * T(.5) / .5), cue["nap"], .15)
k, i = cue["nap"] + .25, 0
while k < cue["cta"] - .25: add(music, pluck(note([81, 76, 72, 76, 79, 74, 71, 74][i % 8]), .9, .8), k, .15); (i % 4 == 0) and add(music, bass(note([45, 43][i // 4 % 2]), 1.0), k, .2); k += B / 2; i += 1
for c in ("low", "hot"): add(fx, popfx(260), cue[c] - .13, .4)
# 6 call to action; stops dead so the loop restarts on typing
add(fx, whoosh(.45), cue["cta"] - .4, .5); groove(cue["cta"], cue["final"] - .12, drums=.4, lead=False); add(fx, popfx(600), cue["cta"] + .1, .4); add(fx, ding(1568), cue["cta"] + .12, .07); typing(cue["final"] - .1, tl["duration"], .3)

w = wave.open(sys.argv[3]); assert w.getsampwidth() == 2 and w.getnchannels() == 1
v = np.frombuffer(w.readframes(w.getnframes()), np.int16) / 32768; v = np.interp(np.arange(int(len(v) * SR / w.getframerate())) * w.getframerate() / SR, np.arange(len(v)), v)
voice = np.zeros(N); voice[: min(N, len(v))] = v[:N]; voice *= .22 / (np.sqrt(np.mean(voice[np.abs(voice) > .02] ** 2)) + 1e-9)
n = int(.12 * SR); env = np.convolve(np.abs(voice), np.ones(n) / n, "same"); duck = 1 - .7 * np.clip(env / .07, 0, 1)
echo = np.zeros(N); [echo.__iadd__(np.concatenate([np.zeros(int(d * SR)), music[: N - int(d * SR)]]) * g) for d, g in ((.031, .18), (.067, .12), (B * .75, .16))]
mix = np.tanh(1.05 * (voice * 1.25 + (music + echo) * .5 * duck + fx * .7 * (1 - .75 * (1 - duck))))
f = int(.004 * SR); mix[:f] *= np.linspace(0, 1, f); mix[-f:] *= np.linspace(1, 0, f)
o = wave.open(sys.argv[4], "wb"); o.setnchannels(1); o.setsampwidth(2); o.setframerate(SR); o.writeframes((mix / np.abs(mix).max() * .93 * 32767).astype(np.int16).tobytes())
