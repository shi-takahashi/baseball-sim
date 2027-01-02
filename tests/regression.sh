#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode=${1:-check-replay}
script=res://tests/run_play_tests.gd
case "$mode" in
  compare|check-legacy) mode=check-legacy; revision=unused ;;
  benchmark) revision=unused; script=res://tests/benchmark.gd ;;
  check-diff|check-replay|check-playback|check-input) revision=unused ;;
  check-play) revision=unused; script=res://tests/play_checks.gd ;;
  check-defense) revision=unused; script=res://tests/defense_checks.gd ;;
  check-running) revision=unused; script=res://tests/running_checks.gd ;;
  check-fielding) revision=unused; script=res://tests/fielding_checks.gd ;;
  capture)
    revision=$(git rev-parse HEAD)
    if [[ -n $(git status --porcelain -- '*.gd' '*.tscn' 'project.godot' 'assets/' ':!tests/') ]]; then
      echo "ゲーム本体に未コミットの変更があります。取得元を確認してください。" >&2
      exit 2
    fi
    ;;
  *) echo "usage: bash tests/regression.sh [check-legacy|benchmark|capture|check-replay|check-playback|check-diff|check-input|check-fielding|check-running|check-defense|check-play]" >&2; exit 2 ;;
esac

# Godotはスクリプトエラーでも終了コード0を返す場合がある。
fps=60
if [[ "$mode" == check-playback ]]; then fps=${2:-60}; fi
resolution=1152x648
output=$(godot --headless --path . --quit-after 300000 --fixed-fps "$fps" --resolution "$resolution" \
  --script "$script" -- "$mode" "$revision" "$fps" "$resolution" 2>&1) || {
  status=$?
  printf '%s\n' "$output" >&2
  exit "$status"
}
printf '%s\n' "$output"
if grep -q 'ERROR:' <<<"$output" || ! grep -q '^PASS ' <<<"$output"; then
  exit 1
fi
