#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-compare}
case "$mode" in
  compare|check-diff|check-input) revision=unused ;;
  capture)
    revision=$(git rev-parse HEAD)
    if [[ -n $(git status --porcelain -- '*.gd' '*.tscn' 'project.godot' 'assets/' ':!tests/') ]]; then
      echo "ゲーム本体に未コミットの変更があります。取得元を確認してください。" >&2
      exit 2
    fi
    ;;
  *) echo "usage: bash tests/regression.sh [compare|capture|check-diff|check-input]" >&2; exit 2 ;;
esac

# Godotはスクリプトエラーでも終了コード0を返す場合がある。
fps=60
resolution=1152x648
output=$(godot --headless --path . --quit-after 110000 --fixed-fps "$fps" --resolution "$resolution" \
  --script res://tests/run_play_tests.gd -- "$mode" "$revision" "$fps" "$resolution" 2>&1) || {
  status=$?
  printf '%s\n' "$output" >&2
  exit "$status"
}
printf '%s\n' "$output"
if grep -q 'ERROR:' <<<"$output" || ! grep -q '^PASS ' <<<"$output"; then
  exit 1
fi
