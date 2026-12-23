#!/usr/bin/env python3
"""Shows a batch of balance runs on the phone while it plays (docs/bot-runs.md).

  scripts/live_bot_runs.py start <batch> <machines>   before it plays: makes its release, "bot-runs-<batch>",
                                                      and points to it with live.json on "bot-runs"
  scripts/live_bot_runs.py follow <batch> <machine>   beside scripts/balance.sh: uploads the recordings as they
                                                      are finished, and live-<machine>.json with the results,
                                                      until the file OUT/played is there
  scripts/live_bot_runs.py cancel <batch>             after a failure: takes both away again

Needs gh, signed in. Uploads that fail while following are tried again with the next ones; the finished
batch is published whole by scripts/publish_bot_runs.sh anyway.
"""
import csv
import glob
import json
import os
import subprocess
import sys
import tempfile
import time

OUT = os.environ.get("OUT", "build/bot-runs")
# Seconds between two uploads. GitHub allows about 1000 calls an hour, for all machines together.
EVERY = float(os.environ.get("EVERY", "45"))
FORMAT = 1


def gh(*args):
    return subprocess.run(["gh", *args], capture_output=True, text=True)


def write(folder, name, data):
    path = os.path.join(folder, name)
    with open(path, "w") as f:
        json.dump(data, f)
    return path


def start(batch, machines):
    release = "bot-runs-" + batch
    gh("release", "delete", release, "--yes", "--cleanup-tag")
    done = gh("release", "create", release, "--prerelease", "--latest=false", "--title", "Bot runs %s (playing)" % batch, "--notes", "Still playing.")
    if done.returncode != 0:
        sys.exit("Can't make the release: " + done.stderr)
    if gh("release", "view", "bot-runs").returncode != 0:
        gh("release", "create", "bot-runs", "--prerelease", "--latest=false", "--title", "Newest bot runs", "--notes", "None yet.")
    with tempfile.TemporaryDirectory() as folder:
        live = write(folder, "live.json", {"format": FORMAT, "batch": int(batch), "machines": int(machines), "started": int(time.time())})
        done = gh("release", "upload", "bot-runs", live, "--clobber")
    if done.returncode != 0:
        print("Not shown on the phone: " + done.stderr, file=sys.stderr)


def results():
    """How many runs are done here, how many of them beat a boss, and how many the whole batch has."""
    done = won = 0
    for path in glob.glob(os.path.join(OUT, "runs.*.part")):
        with open(path, newline="") as f:
            # A line that is still being written has no end yet.
            rows = list(csv.reader(line for line in f if line.endswith("\n")))
        done += len(rows)
        won += sum("boss beaten" in row for row in rows)
    try:
        with open(os.path.join(OUT, "total")) as f:
            total = int(f.read())
    except (OSError, ValueError):
        total = 0
    return done, won, total


def follow(batch, machine):
    release = "bot-runs-" + batch
    sent = {}
    shown = None
    while True:
        last = os.path.exists(os.path.join(OUT, "played"))
        fresh = {}
        for path in glob.glob(os.path.join(OUT, "replays", "*.json")):
            run = path[:-5] + ".run"
            if run in sent:
                continue
            try:
                with open(path) as f:
                    info = json.load(f)
            except ValueError:
                continue
            info["file"] = os.path.basename(run)
            info["bytes"] = os.path.getsize(run)
            fresh[run] = info
        done, won, total = results()
        if fresh and gh("release", "upload", release, "--clobber", *fresh).returncode == 0:
            sent.update(fresh)
        state = {"format": FORMAT, "done": done, "won": won, "total": total, "runs": list(sent.values())}
        if total and state != shown:
            with tempfile.TemporaryDirectory() as folder:
                if gh("release", "upload", release, "--clobber", write(folder, "live-%s.json" % machine, state)).returncode == 0:
                    shown = state
        if last:
            return
        for _ in range(int(EVERY)):
            time.sleep(1)
            if os.path.exists(os.path.join(OUT, "played")):
                break


def cancel(batch):
    gh("release", "delete-asset", "bot-runs", "live.json", "--yes")
    gh("release", "delete", "bot-runs-" + batch, "--yes", "--cleanup-tag")


if __name__ == "__main__":
    {"start": start, "follow": follow, "cancel": cancel}[sys.argv[1]](*sys.argv[2:])
