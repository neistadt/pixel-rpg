#!/usr/bin/env bash
# Balance runs (docs/bot-runs.md): bots play fights and whole journeys in the real rules, on all
# cores, and end in a one-page summary with all the data next to it. Needs
# scripts/setup_godot.sh first.
#   scripts/balance.sh [--duels=6] [--groups=12] [--bosses=12] [--journeys=2] [--minutes=20]
#                      [--seed=1] [--set=<tuning key>=<value>,...] [--only=<part of a run's name>]
#   scripts/balance.sh drops     the older drop frequency simulation (hearts, arrows, quiver)
# A quick look: scripts/balance.sh --duels=2 --groups=4 --bosses=4 --journeys=0  (under a minute)
set -euo pipefail
GODOT="${GODOT:-$HOME/godot/godot}"
OUT="${OUT:-build/bot-runs}"
JOBS="${JOBS:-$(nproc)}"
cd "$(dirname "$0")/.."
play() { "$GODOT" --headless --path . -s "$@" 2>&1 | { grep -vE "^Godot Engine|^$GODOT|^$" || true; }; }

if [ "${1:-}" = "drops" ]; then
  play res://tools/balance_drops.gd
  exit
fi

rm -rf "$OUT"
mkdir -p "$OUT"
# Godot would take the CSV files for translations.
touch "$OUT/.gdignore"
out="$(cd "$OUT" && pwd)"
pids=()
for ((i = 0; i < JOBS; i++)); do
  # Every process keeps its worlds in its own place.
  XDG_DATA_HOME="$out/tmp$i" play res://tools/bot_runs.gd -- "--out=$out" "--shard=$i/$JOBS" "$@" | tee "$out/log.$i" &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
if grep -hE "SCRIPT ERROR|Parse Error|^ERROR" "$out"/log.*; then
  echo "FAILED: errors while playing" >&2
  exit 1
fi
if [ "$(cat "$out"/log.* | grep -cE "^shard [0-9]+ done")" -ne "$JOBS" ]; then
  echo "FAILED: not everything was played (did Godot crash?)" >&2
  exit 1
fi
rm -rf "$out"/tmp* "$out"/log.*
play res://tools/bot_runs.gd -- "--out=$out" --report "--commit=${GITHUB_SHA:-}" "$@"
echo "Everything is in $OUT"
