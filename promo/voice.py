"""Narrates the script with Chatterbox Turbo (MIT) and its default voice.
python3 voice.py takes <seed>...  records takes of every line into out/takes (ONLY=hook limits it to one line)
python3 score.py                  transcribes and rates them; put the best in PICKS
python3 voice.py assemble         writes out/voice.wav and out/timeline.json
"""
import json, os, sys, urllib.request
import numpy as np, onnxruntime as ort, soundfile as sf
from tokenizers import Tokenizer
SR, START, STOP, SILENCE = 24000, 6561, 6562, 4299
LINES = {
    "hook": "Never shut your MacBook while AI is coding!",
    "pain": "Forty minutes into a refactor, you shut the lid. Your Mac goes to sleep, and everything just... stops.",
    "pizza": "So now we all walk around like this. Half open. Like it's a pizza.",
    "fix": "Lidproof fixes that. Shut the lid, and your agent just keeps working.",
    "safe": "When it's done, your Mac goes to sleep. And if the battery's low, or it's running hot, it sleeps then too.",
    "cta": "It's called Lidproof. It's free, it's open source, and it's on GitHub. So go on. Shut the lid!",
}
PICKS = {"hook": 22, "pain": 1, "pizza": 11, "fix": 12, "safe": 11, "cta": 11}
GAPS = {"hook": .12, "pain": .3, "pizza": .3, "fix": .35, "safe": .3, "cta": .3}
DIR = "out/model/cb/turbo/"
TURBO = "https://huggingface.co/ResembleAI/chatterbox-turbo-ONNX/resolve/main/"
REFERENCE = "https://huggingface.co/onnx-community/chatterbox-ONNX/resolve/main/default_voice.wav"
def fetch(url, path):
    if not os.path.exists(path): os.makedirs(os.path.dirname(path), exist_ok=True); urllib.request.urlretrieve(url, path + ".part"); os.rename(path + ".part", path)
    return path
def load(name):
    fetch(TURBO + f"onnx/{name}.onnx_data", DIR + name + ".onnx_data"); o = ort.SessionOptions(); o.intra_op_num_threads = int(os.environ.get("THREADS", 4))
    return ort.InferenceSession(fetch(TURBO + f"onnx/{name}.onnx", DIR + name + ".onnx"), o, providers=["CPUExecutionProvider"])
def main(seeds):
    ref, rate = sf.read(fetch(REFERENCE, "out/model/cb/orig/default_voice.wav"), dtype="float32"); ref = ref if ref.ndim == 1 else ref.mean(1)
    if rate != SR: ref = np.interp(np.arange(int(len(ref) * SR / rate)) * rate / SR, np.arange(len(ref)), ref).astype(np.float32)
    enc, emb, lm, dec = map(load, ("speech_encoder", "embed_tokens", "language_model", "conditional_decoder"))
    tok = Tokenizer.from_file(fetch(TURBO + "tokenizer.json", DIR + "tokenizer.json")); cond, prompt, spk, feats = enc.run(None, {"audio_values": ref[None]})
    past_inputs = [i.name for i in lm.get_inputs() if "past_key_values" in i.name]
    def pick(logits, seen, rng, temperature=.8, top_p=.95, penalty=1.2):
        x = logits.astype(np.float64); s = list(set(seen)); x[s] = np.where(x[s] < 0, x[s] * penalty, x[s] / penalty); x /= temperature
        order = np.argsort(-x)[:1000]; p = np.exp(x[order] - x[order[0]]); p /= p.sum(); keep = np.searchsorted(np.cumsum(p), top_p) + 1
        return int(rng.choice(order[:keep], p=p[:keep] / p[:keep].sum()))
    def speak(text, seed):
        rng = np.random.default_rng(seed); ids = np.array([tok.encode(text).ids], np.int64); seen = [START]
        x = np.concatenate((cond, emb.run(None, {"input_ids": ids})[0]), 1); n = x.shape[1]; past = {k: np.zeros((1, 16, 0, 64), np.float32) for k in past_inputs}; pos = np.arange(n, dtype=np.int64)[None]
        for _ in range(400):
            logits, *kv = lm.run(None, {"inputs_embeds": x, "attention_mask": np.ones((1, n), np.int64), "position_ids": pos, **past})
            t = pick(logits[0, -1], seen, rng); seen.append(t)
            if t == STOP: break
            past = dict(zip(past_inputs, kv)); n += 1; pos = pos[:, -1:] + 1; x = emb.run(None, {"input_ids": np.array([[t]], np.int64)})[0]
        speech = np.concatenate([prompt, np.array([[t for t in seen[1:] if t < START] + [SILENCE] * 3], np.int64)], 1)
        return dec.run(None, {"speech_tokens": speech, "speaker_embeddings": spk, "speaker_features": feats})[0].squeeze()
    os.makedirs("out/takes", exist_ok=True)
    for seed in seeds:
        for id, text in LINES.items():
            if id not in os.environ.get("ONLY", id).split(","): continue
            x = speak(text, seed); sf.write(f"out/takes/{id}-{seed}.wav", x, SR); print(id, seed, round(len(x) / SR, 2), flush=True)
def assemble():
    scores, audio, lines, t = json.load(open("out/takes/scores.json")), [], [], 0.0
    for id, seed in PICKS.items():
        x, _ = sf.read(f"out/takes/{id}-{seed}.wav", dtype="float32"); loud = np.flatnonzero(np.abs(x) > .015); a, b = max(0, loud[0] - 360), min(len(x), loud[-1] + 1800)
        y = x[a:b].copy(); y *= .12 / np.sqrt(np.mean(y[np.abs(y) > .015] ** 2)); y[-600:] *= np.linspace(1, 0, 600)
        audio.append(np.zeros(int(GAPS[id] * SR), np.float32)); t += len(audio[-1]) / SR
        heard, script = scores[f"{id}-{seed}"]["words"], LINES[id].split(); assert len(heard) == len(script), (id, heard)
        at = lambda s: round(t + min(max(s - a / SR, 0), len(y) / SR), 3)
        words = [{"w": w.replace("...", "").replace("!", "."), "s": at(h[1]), "e": at(h[2])} for w, h in zip(script, heard)]
        lines.append({"id": id, "start": round(t, 3), "end": round(t + len(y) / SR, 3), "words": words}); audio.append(y); t += len(y) / SR
    audio.append(np.zeros(int(.45 * SR), np.float32)); t += .45; x = np.concatenate(audio)
    sf.write("out/voice.wav", x / np.abs(x).max() * .9, SR, subtype="PCM_16"); json.dump({"fps": 30, "duration": round(t * 30) / 30, "lines": lines}, open("out/timeline.json", "w"), indent=1)
    print("duration", round(t, 2)); [print(l["id"], l["start"], [(w["w"], w["s"]) for w in l["words"]]) for l in lines]
if __name__ == "__main__":
    if sys.argv[1:2] == ["takes"]: main([int(a) for a in sys.argv[2:]])
    elif sys.argv[1:2] == ["assemble"]: assemble()
