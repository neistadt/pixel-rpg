#!/usr/bin/env bash
# Publishes a finished batch of balance runs (docs/bot-runs.md) from build/bot-runs, twice:
# - release "bot-runs-<batch>": kept, to compare with later ones; the oldest beyond KEEP go
# - release "bot-runs": always the newest batch, where the phone's BOT RUNS screen looks
#   scripts/publish_bot_runs.sh <batch number> <commit> [<game values tried>]
# Needs gh, signed in (GH_TOKEN). BUILD: the number of the build the commit became, for the title.
set -euo pipefail
batch="$1"
commit="$2"
tried="${3:-}"
KEEP="${KEEP:-50}"
[[ "$batch" =~ ^[0-9]+$ ]] || { echo "Not a batch number: $batch" >&2; exit 1; }
cd "$(dirname "$0")/../${OUT:-build/bot-runs}"
build="${BUILD:-0}"
[ "$build" = 0 ] && build="" || build="build $build, "
title="Bot runs $batch ($build${commit:0:7}${tried:+, trying $tried})"
zip -q data.zip summary.md runs.csv fights.csv events.csv

publish() {
  # No --target: Actions may not make a release at a commit whose workflows are older than main's,
  # and main can move on while the bots play. The title says which commit was played.
  # Fresh each time, so that nothing of an older batch stays behind.
  gh release delete "$1" --yes --cleanup-tag 2>/dev/null || true
  gh release create "$1" --prerelease --latest=false --title "$2" --notes-file summary.md \
    summary.md data.zip replays/*.run
  # The list last: once it is there, everything on it is.
  gh release upload "$1" replays/runs.json
}

publish "bot-runs-$batch" "$title"
# This also takes away live.json: nothing is playing any more.
publish bot-runs "Newest bot runs (batch $batch)"

# Only numbered batches, never the builds.
gh release list --limit 1000 --json tagName --jq '.[].tagName' | { grep -E '^bot-runs-[0-9]+$' || true; } \
  | sort -t- -k3,3nr | tail -n "+$((KEEP + 1))" | while read -r old; do
  echo "Deleting $old"
  gh release delete "$old" --yes --cleanup-tag
done
