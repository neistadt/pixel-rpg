#!/usr/bin/env python3
"""Bugs reported from the game (docs/bug-reports.md).

scripts/bug_report.py             lists the open ones
scripts/bug_report.py 123         gets issue 123 with its recording into build/bug-reports/123/
scripts/bug_report.py some.json   the same for a report taken off a device (user://bug_reports)
scripts/bug_report.py tidy 123    what .github/workflows/bug-reports.yml does with a new one: moves the recording from the
                                  comments to a file on the branch "bug-reports" and shows the picture of the screen in the issue
"""
import base64
import json
import pathlib
import re
import subprocess
import sys
import time

REPO = "neistadt/pixel-rpg"
LABEL = "in-game bug"
# Holds nothing but the files of the reports, a folder for each.
BRANCH = "bug-reports"
PART = re.compile(r"<!-- pixel-rpg recording (\d+)/(\d+) -->.*?```\s*([A-Za-z0-9+/=\s]+?)\s*```", re.S)
# As BugReport writes it.
WHERE = re.compile(r"The last (\d+) seconds and the world around the hero are in the comments below[^\n]*")
FACTS = "\n| | |\n|---|---|\n"
MOST_BYTES = 64_000_000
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


def send(method, path, **body):
    """Changes something. Returns GitHub's answer."""
    cmd = ["gh", "api", "-X", method, f"repos/{REPO}/{path}"] + (["--input", "-"] if body else [])
    got = subprocess.run(cmd, check=True, input=json.dumps(body), capture_output=True, text=True).stdout
    return json.loads(got) if got.strip() else None


def stored(path):
    """A file on the reports' branch, or None if there is none."""
    got = subprocess.run(["gh", "api", f"repos/{REPO}/contents/{path}?ref={BRANCH}", "--jq", ".sha"], capture_output=True, text=True)
    if "HTTP 404" in got.stderr:
        return None
    if got.returncode != 0:
        sys.exit(got.stderr)
    # As text: gh changes or refuses bytes that aren't.
    return base64.b64decode(api(f"git/blobs/{got.stdout.strip()}")["content"])


def store(path, data):
    """Puts a file on the reports' branch and makes sure that it is there."""
    if stored(path) != data:
        send("PUT", f"contents/{path}", message=f"Add {path}", branch=BRANCH, content=base64.b64encode(data).decode())
    for wait in (0, 2, 5):
        time.sleep(wait)
        if stored(path) == data:
            return
    sys.exit(f"{path} did not arrive whole")


def make_branch():
    """The reports' branch, without the game's history."""
    if subprocess.run(["gh", "api", f"repos/{REPO}/git/ref/heads/{BRANCH}"], capture_output=True).returncode == 0:
        return
    text = "The files of the bugs reported from the game: docs/bug-reports.md on the main branch.\n"
    tree = send("POST", "git/trees", tree=[{"path": "README.md", "mode": "100644", "type": "blob", "content": text}])
    commit = send("POST", "git/commits", message="Files of reported bugs", tree=tree["sha"], parents=[])
    send("POST", "git/refs", ref=f"refs/heads/{BRANCH}", sha=commit["sha"])


def picture_in(run):
    """The picture of the screen (WebP) in a recording (RunRecording.to_bytes), or None."""
    start = run.find(b"\x28\xb5\x2f\xfd")
    if start < 0:
        return None
    unpack = subprocess.Popen(["zstd", "-dcq"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL)
    # Godot fills up to 4 bytes behind it, which zstd grumbles about after unpacking everything.
    raw = unpack.communicate(run[start:])[0][:MOST_BYTES]
    at = raw.find(b"RIFF")
    while at >= 0:
        if raw[at + 8:at + 12] == b"WEBP":
            return raw[at:at + 8 + int.from_bytes(raw[at + 4:at + 8], "little")]
        at = raw.find(b"RIFF", at + 1)
    return None


def tidy_text(body, number, has_picture):
    """The issue's text with the picture right below the player's words and a link to the recording."""
    body = body.replace("\r\n", "\n")
    files = f"https://github.com/{REPO}/blob/{BRANCH}/{number}/bug.run"
    body = WHERE.sub(lambda m: f"[Recording]({files}) of the last {m[1]} seconds and the world around the hero. "
                               f"`scripts/bug_report.py {number}` gets it.", body)
    at = body.rfind(FACTS)
    if has_picture and at >= 0:
        # As high as fits a screen, whichever way the phone was held.
        show = f'\n<img src="https://raw.githubusercontent.com/{REPO}/{BRANCH}/{number}/screen.webp" height="500" alt="The screen when the phone was shaken">\n'
        if show not in body:
            body = body[:at] + show + body[at:]
    return body


def tidy(number):
    issue = api(f"issues/{number}")
    # Only those who may write in this repository can give a label, so nobody else's data gets on the branch.
    if LABEL not in [label["name"] for label in issue["labels"]]:
        sys.exit(f"#{number} is not a report from the game")
    comments = [c for c in api(f"issues/{number}/comments") if c["user"]["login"] == issue["user"]["login"] and PART.search(c["body"].replace("\r\n", "\n"))]
    try:
        run = join_parts([c["body"] for c in comments])
    except SystemExit as missing:
        print(f"{missing}. The last one starts this again.")
        return
    if run is None:
        print("No recording in the comments.")
        return
    make_branch()
    store(f"{number}/bug.run", run)
    picture = picture_in(run)
    if picture is not None:
        store(f"{number}/screen.webp", picture)
    send("PATCH", f"issues/{number}", body=tidy_text(issue["body"], number, picture is not None))
    # Last of all, now that everything in them is stored.
    for c in comments:
        send("DELETE", f"issues/comments/{c['id']}")
    print(f"#{number}: {len(run)} bytes of recording, {len(picture or b'')} of picture, {len(comments)} comments less")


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
        return pathlib.Path(what).stem, report["title"], report["body"], join_parts(report["comments"])
    issue = api(f"issues/{int(what)}")
    who = issue["user"]["login"]
    run = stored(f"{int(what)}/bug.run")
    if run is None:
        # Not tidied up. Anybody can comment on a public issue: only what the reporter's own game wrote counts.
        run = join_parts([c["body"] for c in api(f"issues/{int(what)}/comments") if c["user"]["login"] == who])
    return what, issue["title"], f"Reported by {who}, {issue['created_at']}\n\n{issue['body']}", run


def main():
    if len(sys.argv) < 2:
        for i in api("issues", labels=LABEL, state="open"):
            print(f"#{i['number']}  {i['title']}  ({i['user']['login']}, {i['created_at'][:10]})")
        return
    if sys.argv[1] == "tidy":
        tidy(int(sys.argv[2]))
        return
    name, title, body, run = fetch(sys.argv[1])
    folder = ROOT / "build" / "bug-reports" / name
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "report.md").write_text(f"# {title}\n\n{body}\n")
    print(f"# {title}\n\n{body}\n")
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
