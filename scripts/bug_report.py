#!/usr/bin/env python3
"""Bugs reported from the game (docs/bug-reports.md).

scripts/bug_report.py             lists the open ones
scripts/bug_report.py 123         gets issue 123 and its files into build/bug-reports/123/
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
SERVER = "https://pixel-rpg-server.netlify.app"
# As the server links them. Nothing else in an issue is fetched, whoever wrote it.
FILE = re.compile(re.escape(SERVER) + r"/reports/[0-9a-f]{32}/([a-z0-9_-]+\.(?:webp|run|json|txt))\b")
# Where the first reports have theirs (up to Dec 25, 2026). Goes with the branch once those are done.
OLD_FILE = re.compile(rf"https://(?:github\.com/{REPO}/blob|raw\.githubusercontent\.com/{REPO})/bug-reports/(\d+/(?:bug\.run|screen\.webp))")
ROOT = pathlib.Path(__file__).resolve().parent.parent


def api(path):
    return json.loads(subprocess.run(["gh", "api", f"repos/{REPO}/{path}"], check=True, capture_output=True, text=True).stdout)


def download(url):
    got = subprocess.run(["curl", "-sSf", "--max-time", "60", "--max-filesize", "20000000", url], capture_output=True)
    if got.returncode != 0:
        sys.exit(f"{got.stderr.decode().strip()}\n{url} can't be read from here. In a cloud session the environment has to allow {SERVER} "
                 "(docs/bug-reports.md).")
    return got.stdout


def fetch(what):
    """Its name, title, text, and files (name -> bytes)."""
    if what.endswith(".json"):
        report = json.loads(pathlib.Path(what).read_text())
        return pathlib.Path(what).stem, report["title"], report["body"], {n: base64.b64decode(t) for n, t in report["files"].items() if re.fullmatch(r"[a-z0-9_.-]+", n)}
    issue = api(f"issues/{int(what)}")
    files = {m[1]: download(m[0]) for m in {m[1]: m for m in FILE.finditer(issue["body"])}.values()}
    for path in set(OLD_FILE.findall(issue["body"])):
        files[path.split("/")[1]] = download(f"https://raw.githubusercontent.com/{REPO}/bug-reports/{path}")
    return what, issue["title"], f"Reported by {issue['user']['login']}, {issue['created_at']}\n\n{issue['body']}", files


def main():
    if len(sys.argv) < 2:
        for i in api(f"issues?labels={LABEL.replace(' ', '%20')}&state=open&per_page=100"):
            print(f"#{i['number']}  {i['title']}  ({i['user']['login']}, {i['created_at'][:10]})")
        return
    name, title, body, files = fetch(sys.argv[1])
    folder = ROOT / "build" / "bug-reports" / name
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "report.md").write_text(f"# {title}\n\n{body}\n")
    print(f"# {title}\n\n{body}\n")
    for file, data in files.items():
        (folder / file).write_bytes(data)
    here = folder.relative_to(ROOT)
    print(f"In {here}: {', '.join(files) or 'no files'}")
    if "bug.run" in files:
        print(f"  what is in it:  ~/godot/godot --headless --path . -s res://tools/bug_report.gd -- {here}/bug.run\n"
              f"  a moment of it: scripts/screenshot.sh /tmp/bug.png 1200x540 --replay={folder}/bug.run --from=20")


if __name__ == "__main__":
    main()
