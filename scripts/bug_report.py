#!/usr/bin/env python3
"""Bugs reported from the game (docs/bug-reports.md).

scripts/bug_report.py             lists the open ones
scripts/bug_report.py 123         gets issue 123 with its recording into build/bug-reports/123/
scripts/bug_report.py some.json   the same for a report taken off a device (user://bug_reports)
"""
import base64
import json
import pathlib
import re
import subprocess
import sys

REPO = "neistadt/pixel-rpg"
LABEL = "in-game bug"
PART = re.compile(r"<!-- pixel-rpg recording (\d+)/(\d+) -->.*?```\s*([A-Za-z0-9+/=\s]+?)\s*```", re.S)
ROOT = pathlib.Path(__file__).resolve().parent.parent


def api(path, **fields):
    """All pages of a list, or one thing."""
    out = []
    for page in range(1, 100):
        cmd = ["gh", "api", "-X", "GET", f"repos/{REPO}/{path}", "-F", "per_page=100", "-F", f"page={page}"]
        for key, value in fields.items():
            cmd += ["-f", f"{key}={value}"]
        got = json.loads(subprocess.run(cmd, check=True, capture_output=True, text=True).stdout)
        if not isinstance(got, list):
            return got
        out += got
        if len(got) < 100:
            return out
    return out


def join_parts(comments):
    """The recording from the comments it is in, or None if there is none."""
    parts, many = {}, 0
    for text in comments:
        found = PART.search(text.replace("\r\n", "\n"))
        if found:
            parts[int(found[1])], many = found[3], int(found[2])
    missing = [i for i in range(1, many + 1) if i not in parts]
    if missing:
        sys.exit(f"Parts {missing} of {many} of the recording are missing")
    return base64.b64decode("".join("".join(parts[i].split()) for i in range(1, many + 1))) if many else None


def fetch(what):
    if what.endswith(".json"):
        report = json.loads(pathlib.Path(what).read_text())
        return pathlib.Path(what).stem, report["title"], report["body"], report["comments"]
    issue = api(f"issues/{int(what)}")
    who = issue["user"]["login"]
    # Anybody can comment on a public issue: only what the reporter's own game wrote counts.
    comments = [c["body"] for c in api(f"issues/{int(what)}/comments") if c["user"]["login"] == who]
    return what, issue["title"], f"Reported by {who}, {issue['created_at']}\n\n{issue['body']}", comments


def main():
    if len(sys.argv) < 2:
        for i in api("issues", labels=LABEL, state="open"):
            print(f"#{i['number']}  {i['title']}  ({i['user']['login']}, {i['created_at'][:10]})")
        return
    name, title, body, comments = fetch(sys.argv[1])
    folder = ROOT / "build" / "bug-reports" / name
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "report.md").write_text(f"# {title}\n\n{body}\n")
    print(f"# {title}\n\n{body}\n")
    run = join_parts(comments)
    if run is None:
        print("No recording.")
        return
    (folder / "bug.run").write_bytes(run)
    here = folder.relative_to(ROOT)
    print(f"Recording: {here}/bug.run\n"
          f"  what is in it:  ~/godot/godot --headless --path . -s res://tools/bug_report.gd -- {here}/bug.run\n"
          f"  a moment of it: scripts/screenshot.sh /tmp/bug.png 1200x540 --replay={folder}/bug.run --from=20")


if __name__ == "__main__":
    main()
