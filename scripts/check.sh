#!/usr/bin/env bash
# Runs the same engine checks as CI: import (parses every script), unit tests, smoke run.
# Takes about 3 minutes on 4 cores. Run before every push. Needs scripts/setup_godot.sh first.
# Usage: scripts/check.sh [--bots | --no-tests | test_a.gd ...]
#   (nothing)    everything a merge waits for
#   --bots       only the tests of how bots behave (test/test_bots.gd), a check of its own on GitHub
#   --no-tests   import and smoke run, for code whose tests have passed already
#   test_a.gd    import and just these files of test/
# Override the binary with GODOT=/path/to/godot, and the tests run at once with JOBS=2.
set -uo pipefail

export GODOT="${GODOT:-$HOME/godot/godot}"
cd "$(dirname "$0")/.."
logs="${CHECK_LOG_DIR:-$(mktemp -d)}"
mkdir -p "$logs"
errors="SCRIPT ERROR|Parse Error|Failed to load script"
bots="test_bots.gd"

if [ ! -x "$GODOT" ]; then
  echo "Godot not found at $GODOT. Run scripts/setup_godot.sh first." >&2
  exit 2
fi

fail() { echo "FAILED: $1 (log: $2)" >&2; exit 1; }

smoke=yes
tests=()
case "${1:-}" in
  "")
    # The long ones first, so that none of them is left running alone at the end.
    tests=(test_cove.gd test_bot_replays.gd test_mission.gd test_land.gd)
    for path in test/test_*.gd; do
      file="$(basename "$path")"
      case " ${tests[*]} test_case.gd $bots " in *" $file "*) ;; *) tests+=("$file") ;; esac
    done ;;
  --bots) tests=("$bots"); smoke=no ;;
  --no-tests) ;;
  -*) echo "Unknown option $1" >&2; exit 2 ;;
  *) tests=("$@"); smoke=no ;;
esac

echo "== Import"
"$GODOT" --headless --path . --import > "$logs/import.log" 2>&1
grep -E "$errors" "$logs/import.log" && fail "import" "$logs/import.log"

# One file of tests. Each has a user:// folder to itself, because tests store worlds there.
run_file() {
  local home status
  home="$(mktemp -d)"
  XDG_DATA_HOME="$home" "$GODOT" --headless --path . -s res://test/run_tests.gd -- "$1" > "$2/$1.log" 2>&1
  status=$?
  rm -rf "$home"
  # Also when it crashed and said nothing itself.
  [ "$status" -eq 0 ] || { echo "FAIL $1 (exit $status)"; tail -n 30 "$2/$1.log"; }
  return "$status"
}
export -f run_file

if [ "${#tests[@]}" -gt 0 ]; then
  echo "== Unit tests"
  rm -rf "$logs/tests" && mkdir -p "$logs/tests"
  printf '%s\n' "${tests[@]}" | xargs -P "${JOBS:-$(nproc)}" -I{} bash -c 'run_file "$@"' _ {} "$logs/tests"
  status=$?
  cat "$logs"/tests/*.log > "$logs/tests.log"
  grep -E "FAIL" "$logs/tests.log"
  awk '/^[0-9]+ tests, [0-9]+ failed$/ { total += $1; failed += $3 } END { printf "%d tests, %d failed\n", total, failed }' "$logs/tests.log"
  [ "$status" -eq 0 ] || fail "unit tests" "$logs/tests.log"
  grep -E "$errors" "$logs/tests.log" && fail "unit tests" "$logs/tests.log"
fi

if [ "$smoke" = yes ]; then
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
fi

echo "All checks passed."
