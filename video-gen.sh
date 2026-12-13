#!/bin/bash
# Generate a Wan2.2 clip with mlx-video, pausing the toolbar's server first.
# Measured on the M5 Ultra: 42 s/step denoising alone vs 184 s/step while the
# server holds Metal's wired budget, so the two do not run at once.
# Usage: video-gen.sh --image IMG --prompt TEXT [options]
#   --frames N     frames, 4n+1 (default 33, about 2 s at 16 fps)
#   --steps N      diffusion steps (default 10; the unipc scheduler is fine there)
#   --width W      default 1280
#   --height H     default 704
#   --seed N       default 42
#   --output PATH  default wan-output.mp4 in the current directory
#   --model-dir D  MLX model directory (default: the cached Wan2.2-I2V-A14B q8)
#   --keep-stopped leave the toolbar server stopped after generating
set -euo pipefail

venv="$HOME/.local/share/mlxvideo-venv"
[[ -x "$venv/bin/python" ]] || { echo "Missing venv: $venv" >&2; exit 1; }

hub=${HF_HUB_CACHE:-${HF_HOME:-$HOME/.cache/huggingface}/hub}
default_model="$hub/models--Anes1032--Wan2.2-I2V-A14B-mlx-q8/snapshots"

image="" prompt="" model_dir="" frames=33 steps=10 width=1280 height=704 seed=42
output="wan-output.mp4" keep_stopped=false
while [[ $# -gt 0 ]]; do
  case "$1" in
    --image) image=$2; shift 2 ;;
    --prompt) prompt=$2; shift 2 ;;
    --model-dir) model_dir=$2; shift 2 ;;
    --frames) frames=$2; shift 2 ;;
    --steps) steps=$2; shift 2 ;;
    --width) width=$2; shift 2 ;;
    --height) height=$2; shift 2 ;;
    --seed) seed=$2; shift 2 ;;
    --output) output=$2; shift 2 ;;
    --keep-stopped) keep_stopped=true; shift ;;
    *) echo "Unknown option: $1" >&2; exit 1 ;;
  esac
done
[[ -n "$image" && -f "$image" ]] || { echo "Pass --image with an existing file" >&2; exit 1; }
[[ -n "$prompt" ]] || { echo "Pass --prompt" >&2; exit 1; }
if [[ -z "$model_dir" ]]; then
  model_dir=$(ls -d "$default_model"/* 2>/dev/null | head -1 || true)
  [[ -n "$model_dir" ]] || { echo "No cached Wan2.2-I2V-A14B q8; run: hf download Anes1032/Wan2.2-I2V-A14B-mlx-q8" >&2; exit 1; }
fi

# Stop the toolbar and its server; the app auto-starts the server on relaunch.
app="$HOME/Applications/AI Toolbar.app"
[[ -d "$app" ]] || app="/Applications/AI Toolbar.app"
pkill -f "AI Toolbar.app/Contents/MacOS/applet" 2>/dev/null || true
listener=$(lsof -ti :8080 2>/dev/null || true)
[[ -n "$listener" ]] && kill $listener 2>/dev/null || true
for _ in $(seq 30); do lsof -ti :8080 >/dev/null 2>&1 || break; sleep 1; done

"$venv/bin/python" -m mlx_video.models.wan_2.generate \
  --model-dir "$model_dir" --image "$image" --prompt "$prompt" \
  --width "$width" --height "$height" --num-frames "$frames" --steps "$steps" \
  --seed "$seed" --output-path "$output"

if $keep_stopped; then
  echo "Server left stopped; relaunch AI Toolbar to serve again."
  exit 0
fi
open "$app"
for _ in $(seq 90); do
  curl -s --max-time 2 http://127.0.0.1:8080/v1/models >/dev/null 2>&1 && break
  sleep 1
done
curl -s --max-time 2 http://127.0.0.1:8080/v1/models >/dev/null 2>&1 \
  && echo "Toolbar server is back on :8080." \
  || echo "Warning: :8080 did not answer; check the toolbar menu."