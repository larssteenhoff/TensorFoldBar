#!/bin/bash
# Keep the toolbar's selected model, API alias, and context separate from the user's oMLX service.
set -euo pipefail
target=${1:?expected model repository}
context=${2:?expected context size}
repo=${target%@*}
name=${repo##*/}
source="$HOME/.omlx/models/$name"
if [[ ! -f "$source/config.json" ]]; then
 hub=${HF_HUB_CACHE:-${HF_HOME:-$HOME/.cache/huggingface}/hub}
 cache="$hub/models--${repo//\//--}"
 rev=main
 [[ "$target" == *@* ]] && rev=${target#*@}
 [[ -f "$cache/refs/$rev" ]] && rev=$(cat "$cache/refs/$rev")
 source="$cache/snapshots/$rev"
fi
[[ -f "$source/config.json" ]] || { echo "Missing local checkpoint: $repo" >&2; exit 1; }
cli="$HOME/Applications/oMLX.app/Contents/MacOS/omlx-cli"
[[ -x "$cli" ]] || cli=/Applications/oMLX.app/Contents/MacOS/omlx-cli
[[ -x "$cli" ]] || cli=$(command -v omlx || true)
[[ -x "$cli" ]] || { echo "Install oMLX to use this engine." >&2; exit 1; }
base="$HOME/Library/Application Support/AI Toolbar/oMLX/${repo//\//--}"
mkdir -p "$base/models"
ln -sfn "$source" "$base/models/$name"
settings="$HOME/.omlx/model_settings.json"
[[ -f "$settings" ]] || settings=/dev/null
qwen_mtp=false
if [[ "$repo" == dsif2012/Qwen4-35B-A3B-Uncensored-oQ4e-mtp ]]; then
 # This tokenizer uses Python. Trust only the four files checked against Qwen's release.
 while read -r hash file; do
  [[ "$(git hash-object "$source/$file")" == "$hash" ]] || { echo "Unexpected tokenizer file: $file" >&2; exit 1; }
 done <<'HASHES'
ab094b2bfaa3c499007664ae8722eeaac3740ed6 encoding_qwen4.py
19d817396734e30033ec18022359490cedc1b7bb processing_qwen4.py
d8513248d12ac2913c5acd0a9f47e6dd1de9b3fe qwen4_detector.py
b2dbd06411f0e0de33f78b4f2e3bd649dc60f638 tokenization_qwen4.py
HASHES
 qwen_mtp=true
fi
tmp=$(mktemp "$base/model_settings.XXXXXX")
trap 'rm -f "$tmp"' EXIT
/usr/bin/jq -sn --slurpfile saved "$settings" --arg name "$name" --argjson ctx "$context" --argjson qwen "$qwen_mtp" '
 {version:3,models:{($name): (($saved[0].models[$name] // {}) +
 (if $qwen then {trust_remote_code:true,mtp_enabled:true} else {} end) +
 {model_alias:"local-model",max_context_window:$ctx,is_pinned:true})}}' > "$tmp"
mv "$tmp" "$base/model_settings.json"
exec "$cli" serve --base-path "$base" --model-dir "$base/models" --no-hf-cache --host 127.0.0.1 --port 8080 --max-concurrent-requests 1
