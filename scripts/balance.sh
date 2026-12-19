#!/usr/bin/env bash
# Balance run (issue #22). For now: the drop frequency simulation (hearts, arrows, quiver).
# Needs scripts/setup_godot.sh first. Takes a few seconds.
set -euo pipefail
GODOT="${GODOT:-$HOME/godot/godot}"
cd "$(dirname "$0")/.."
"$GODOT" --headless --path . -s res://tools/balance_drops.gd 2>&1 | grep -vE "^Godot Engine|^$GODOT" 
