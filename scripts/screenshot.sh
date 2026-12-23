#!/usr/bin/env bash
# Renders the game under a virtual display and saves a PNG (for art reviews before an APK).
# Usage: scripts/screenshot.sh out.png [WIDTHxHEIGHT] [extra args: --title, --make-hero (the hero step of a new game), --manifest=latest.json --build=1050 (title update notes), --hero=female,elf,7, --tune, --tune-tab=Outdoors, --safe=x,y,w,h, --ui-scale=2.6, --pose=swing|charge|full|spin|wave|dash|shot|status|enemies|boss|boss_bare|boss_death|boss_melt|boss_corpse|swarm|unstick|fight|fight_zoom|tired|points (the screen to spend them on)|level_gain|level_up_40 (40% into its light)|drops|drops_landed|hills|door|moment_boss|moment_boss_out|moment_area|map|map_beaten|map_below|map_mini|map_menu|map_surface|map_mini_surface|stairs_down|stairs_first|stairs_middle|stairs_middle_below|stairs_second|stairs_up|moment_floor|worldgen|worldgen_danger|land|land_ledge|land_map|land_map_zoom|opening=6.5 (its opening scene, 6.5 s in)|cove=sword (the first beach; also armed, gate, ambush, closing, crabs, deep_mud, muddy, exit)|tip=spin=1.8 (a tip, 1.8 s into its scene)|hero_menu|land_pass=2|land_forest=1 (the second forest)|land_branches=1 (the second broken branches across a way; land_branches_cut=1: chopping)|land_mountain=1 (its second cave; also _mouth, _in, _in_map)|land_animals=calm|wary|fierce|run|land_fort=yard (a fort; also front, passage or a kind of room, see fort.json)|land=3 (the larger world, at its start or in zone 3), --weapon=storm_sword, --arrows=fire_arrows, --shield=tower_shield, --gear, --face=down, --seed=42, --log=strip|full, --outdoors, --beach (start as a real game does), --pose=hills (with --outdoors), --pose=door, --pose=ledge|gap_water|gap_rock (with --outdoors; land_ledge, land_gap_water, land_gap_rock in the larger world), --pose=swim|swim_hop|swim_60 (going under, 0.6 s in; with --outdoors), --set=cliffStyle=2 (a numeric tuning value)]
# The game part plays itself (smoke input) for ~2.5 s before the shot. Needs Xvfb.
set -euo pipefail
GODOT="${GODOT:-$HOME/godot/godot}"
out="$(realpath -m "$1")"; shift
res="${1:-2400x1080}"; [ $# -gt 0 ] && shift
cd "$(dirname "$0")/.."
xvfb-run -a -s "-screen 0 ${res}x24" "$GODOT" --path . --rendering-driver opengl3 \
  --resolution "$res" --quit-after 600 -- --screenshot="$out" "$@" 2>&1 | grep -E "SCREENSHOT|ERROR" || true
[ -f "$out" ] || { echo "No screenshot written" >&2; exit 1; }
