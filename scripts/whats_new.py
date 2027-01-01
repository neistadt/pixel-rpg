#!/usr/bin/env python3
"""Writes what changed in every build of Faethorne for its "What's new" screen (src/view/whats_new_view.gd), from the titles of the
merged pull requests. CI runs it before each build, so that a game knows its own notes without a network.

scripts/whats_new.py 1466 > whats_new.json      (the number the build of HEAD gets; needs the tags build-N)

Players read these titles. What isn't about the game starts with "Behind the scenes:" and is left out.
"""
import json
import re
import subprocess
import sys

BEHIND = "behind the scenes:"
# The last build of the old app, Pixel RPG: notes begin after it.
BEFORE = "build-1443"
# Pull requests whose title doesn't tell a player enough (""= nothing in it for players).
SAID_BETTER = {
    213: "The game has its name now: Faethorne",
    216: "Settings for every player, on the title and in your hero's menu",
    219: "",
    220: "",
    221: "The title screen tells you when a new version is ready",
}
# Signs the game's font doesn't have.
PLAIN = str.maketrans({"\u2018": "'", "\u2019": "'", "\u201c": "'", "\u201d": "'", '"': "'", "\u2013": "-", "\u2014": "-", "\u2026": "..."})


def for_players(title):
    """The title as players read it, "" if it isn't for them."""
    numbers = re.search(r"((?: \(#\d+\))+)$", title)
    text = title[:numbers.start()] if numbers else title
    if numbers:
        text = SAID_BETTER.get(int(re.findall(r"\d+", numbers.group())[-1]), text)
    text = text.strip()
    # A pull request is built from a merge commit that GitHub makes up.
    return "" if text.lower().startswith((BEHIND, "merge ")) else text.translate(PLAIN)


def git(*words):
    return subprocess.run(["git", *words], capture_output=True, text=True, check=True).stdout.splitlines()


def builds(newest):
    """Newest first: [{"build": 1456, "time": unix seconds, "changes": [...]}]."""
    numbers = {}
    for line in git("for-each-ref", "refs/tags/build-*", "--format=%(objectname) %(refname:lstrip=2)"):
        commit, _, tag = line.partition(" ")
        if re.fullmatch(r"build-\d+", tag):
            numbers[commit] = int(tag[6:])
    found, number = [], newest
    for line in git("log", "--first-parent", "--format=%H %ct %s", f"{BEFORE}..HEAD"):
        commit, time, title = line.split(" ", 2)
        number = min(number, numbers.get(commit, number))
        text = for_players(title)
        if not text:
            continue
        if not found or found[-1]["build"] != number:
            found.append({"build": number, "time": int(time), "changes": []})
        found[-1]["changes"].append(text)
    return found


if __name__ == "__main__":
    print(json.dumps({"builds": builds(int(sys.argv[1]))}, indent=1))
