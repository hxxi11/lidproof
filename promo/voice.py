"""Narrates the script with Kokoro (Apache 2.0) and writes out/voice.wav and out/timeline.json with word timings."""
import json, os, sys, urllib.request, wave
import numpy as np
from kokoro_onnx import Kokoro
VOICE, SPEED, SR = os.environ.get("VOICE", "am_puck"), 1.12, 24000
OUT = os.environ.get("OUT", "out")
# id, pause before the line, sentences
SCRIPT = [
    ("hook", .22, ["You just killed your AI agent."]),
    ("pain", .45, ["Forty minutes into a refactor, the lid shuts.", "The Mac sleeps,", "and the work stops."]),
    ("pizza", .4, ["So we all walk around like this.", "Half open.", "Like a pizza."]),
    ("fix", .5, ["Lidproof fixes that.", "Shut the lid,", "and your agent keeps working."]),
    ("safe", .45, ["When it's done, your Mac goes to sleep.", "Low battery?", "Too hot?", "It sleeps then, too."]),
    ("cta", .45, ["Lidproof.", "Free, and open source on GitHub.", "Go on.", "Shut the lid."]),
]
# How to say words the model would otherwise misread.
SAY = {"Lidproof": "Lid-proof", "AI": "A.I."}
BASE = "https://huggingface.co/onnx-community/Kokoro-82M-v1.0-ONNX/resolve/main/"
os.makedirs("out/model", exist_ok=True); os.makedirs(OUT, exist_ok=True)
def fetch(name):
    path = "out/model/" + os.path.basename(name)
    if not os.path.exists(path): urllib.request.urlretrieve(BASE + name, path + ".part"); os.rename(path + ".part", path)
    return path
model, raw = fetch("onnx/model.onnx"), fetch(f"voices/{VOICE}.bin")
np.savez(f"out/model/{VOICE}.npz", **{VOICE: np.fromfile(raw, np.float32).reshape(-1, 1, 256)})
tts = Kokoro(model, f"out/model/{VOICE}.npz")
def speak(text):
    for a, b in SAY.items(): text = text.replace(a, b)
    x, _ = tts.create(text, voice=VOICE, speed=SPEED); x = np.asarray(x).ravel()
    loud = np.flatnonzero(np.abs(x) > .012); return x[max(0, loud[0] - 240): loud[-1] + 960]
audio, lines, t = [], [], 0.0
def push(x): global t; audio.append(x); t += len(x) / SR
for id, gap, sentences in SCRIPT:
    push(np.zeros(int(gap * SR))); words, start = [], t
    for i, sentence in enumerate(sentences):
        if i: push(np.zeros(int(.13 * SR)))
        x = speak(sentence); s, parts = t, sentence.split()
        weight = [len(tts.tokenizer.phonemize(p.strip(".,?"), "en-us")) + 1.2 for p in parts]
        span = len(x) / SR - .03
        for p, w in zip(parts, weight): e = s + span * w / sum(weight); words.append({"w": p, "s": round(s, 3), "e": round(e, 3)}); s = e
        push(x)
    lines.append({"id": id, "start": round(start, 3), "end": round(t, 3), "words": words})
push(np.zeros(int(.55 * SR)))
total = round(t * 30) / 30
x = np.concatenate(audio); w = wave.open(f"{OUT}/voice.wav", "wb"); w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
w.writeframes((x / np.abs(x).max() * .9 * 32767).astype(np.int16).tobytes())
json.dump({"fps": 30, "duration": total, "lines": lines}, open(f"{OUT}/timeline.json", "w"), indent=1)
print(VOICE, "duration", total, [(l["id"], l["start"]) for l in lines])
