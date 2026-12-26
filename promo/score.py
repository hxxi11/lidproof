"""Transcribes every take, then prints accuracy, pace and pitch movement (semitones) so the liveliest correct one can be chosen."""
import glob, json, os, re, difflib
import numpy as np, soundfile as sf
from faster_whisper import WhisperModel
from voice import LINES
os.environ.setdefault("HF_HUB_DISABLE_XET", "1")
norm = lambda s: re.sub(r"[^a-z0-9 ]", "", s.lower().replace("40", "forty").replace("lid proof", "lidproof")).split()
model = WhisperModel("small.en", compute_type="int8"); path = "out/takes/scores.json"
done = json.load(open(path)) if os.path.exists(path) else {}
def pitch(x, sr):
    out = []
    for i in range(0, len(x) - 1200, 480):
        f = x[i:i + 1200] * np.hanning(1200)
        if np.sqrt(np.mean(f ** 2)) < .02: continue
        a = np.fft.irfft(np.abs(np.fft.rfft(f, 4096)) ** 2); k = np.argmax(a[60:340]) + 60
        if a[k] > .45 * a[0]: out.append(12 * np.log2(sr / k))
    return round(float(np.percentile(out, 90) - np.percentile(out, 10)), 1) if out else 0
for f in sorted(glob.glob("out/takes/*-*.wav")):
    name = os.path.basename(f)[:-4]
    if name in done: continue
    x, sr = sf.read(f, dtype="float32"); y = np.interp(np.arange(int(len(x) * 2 / 3)) * 1.5, np.arange(len(x)), x).astype(np.float32)
    s = list(model.transcribe(y, word_timestamps=True)[0]); words = [(w.word.strip(), round(float(w.start), 2), round(float(w.end), 2)) for q in s for w in q.words]
    want, got = norm(LINES[name.split("-")[0]]), norm(" ".join(w[0] for w in words))
    done[name] = {"match": round(difflib.SequenceMatcher(None, want, got).ratio(), 3), "len": round(len(x) / sr, 2), "pitch": pitch(x, sr), "text": " ".join(w[0] for w in words), "words": words}
json.dump(done, open(path, "w"))
for id in LINES:
    for n, d in sorted(((n, d) for n, d in done.items() if n.startswith(id + "-")), key=lambda q: (-q[1]["match"], -q[1]["pitch"])): print(f"{n:9} {d['match']:<6}{d['len']:<6}{d['pitch']:<6}{d['text']}")
