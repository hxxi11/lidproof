#!/bin/bash
# Rebuilds out/lidproof-promo.mp4 (1080x1920). Needs Node, Playwright's Chromium, Python with numpy, onnxruntime, tokenizers, soundfile and faster-whisper, and ffmpeg.
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p out
[ -d node_modules ] || npm install
npx esbuild scene.js --bundle --outfile=out/bundle.js --log-level=warning
[ -d out/takes ] || { python3 voice.py takes 1 11 12 22; python3 score.py; }
python3 voice.py assemble
node render.mjs out/timeline.json video
python3 audio.py out/timeline.json out/cues.json out/voice.wav out/mix.wav
ffmpeg -loglevel error -y -framerate 30 -i out/frames/%04d.jpg -i out/mix.wav -af "loudnorm=I=-14:TP=-1.5:LRA=11,aresample=48000" -ac 2 \
  -vf "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p" -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
  -c:v libx264 -preset slow -crf 17 -profile:v high -c:a aac -b:a 192k -movflags +faststart -shortest out/lidproof-promo.mp4
