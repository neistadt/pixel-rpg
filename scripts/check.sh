#!/usr/bin/env bash
# Runs the same engine checks as CI: import (parses every script), unit tests, smoke run.
# Takes about 15 seconds. Run before every push. Needs scripts/setup_godot.sh first.
# Override the binary with GODOT=/path/to/godot.
set -uo pipefail

GODOT="${GODOT:-$HOME/godot/godot}"
cd "$(dirname "$0")/.."
logs="${CHECK_LOG_DIR:-$(mktemp -d)}"
mkdir -p "$logs"
errors="SCRIPT ERROR|Parse Error|Failed to load script"

if [ ! -x "$GODOT" ]; then
  echo "Godot not found at $GODOT. Run scripts/setup_godot.sh first." >&2
  exit 2
fi

fail() { echo "FAILED: $1 (log: $2)" >&2; exit 1; }

echo "== Import"
"$GODOT" --headless --path . --import > "$logs/import.log" 2>&1
grep -E "$errors" "$logs/import.log" && fail "import" "$logs/import.log"

echo "== Unit tests"
"$GODOT" --headless --path . -s res://test/run_tests.gd 2>&1 | tee "$logs/tests.log" | grep -E "FAIL|tests,"
[ "${PIPESTATUS[0]}" -eq 0 ] || fail "unit tests" "$logs/tests.log"
grep -E "$errors" "$logs/tests.log" && fail "unit tests" "$logs/tests.log"

echo "== Smoke runs (old dungeon, and a new game on the beach)"
"$GODOT" --headless --path . --quit-after 900 -- --smoke > "$logs/smoke.log" 2>&1 &
# It ends by itself once it is through. Making the land takes frames too, far more of them on a slow or
# busy machine, so the limit is only there to stop one that hangs.
"$GODOT" --headless --path . --quit-after 30000 -- --smoke --beach > "$logs/smoke_beach.log" 2>&1
wait
for log in "$logs/smoke.log" "$logs/smoke_beach.log"; do
  grep "SMOKE OK" "$log" || fail "smoke run (no SMOKE OK)" "$log"
  grep -E "$errors" "$log" && fail "smoke run" "$log"
done

echo "All checks passed."
