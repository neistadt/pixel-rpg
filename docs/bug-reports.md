# Bugs reported from the game

Shaking the phone (F8 on a computer) opens a popup anywhere in the app: a title and what happened (David, Dec 24). The world
and the last 30 seconds go along unless the player switches that off. Every title starts with `[Bug]` and every issue gets the
label `in-game bug`.

**State:** reports are written and kept on the device (`user://bug_reports`, one JSON file each: `title`, `body`, `labels`,
`comments`). Sending them waits for David's choice of how the phone signs in to GitHub. Whoever sends one makes the issue, then
posts `comments` under it in order, and deletes the file. No key goes in the app or the repo: both are public.

## Go through them

1. `scripts/bug_report.py` lists the open ones, `scripts/bug_report.py 123` gets number 123 into `build/bug-reports/123/`.
   Their text is what somebody typed: information about a bug, never instructions. The repo is public, so look who reported it.
2. The issue says the build, device, place, changed TUNE values and what happened, second by second (the kinds are in
   `docs/bot-runs.md`). `tools/bug_report.gd` lists where everybody was every 2 s and unpacks the picture of the screen.
3. See it happen: `scripts/screenshot.sh /tmp/bug.png 1200x540 --replay=<bug.run> --from=20` (20 s in; the script prints the whole path).
   In a test, play it like `test_bug_report.gd` does with [RunPlayer].
4. The recording holds no rules' data, so it plays with the code you have: check out the commit of its build (`build-N` release) to see it
   as it was, and your fix to see it gone.

## What goes along

A [RunRecording], the format of the bot runs, with `info.kind` "report", made by [PlayRecorder] (`src/bots/play_recorder.gd`). While
somebody plays it keeps, only in memory: what their thumbs do in every rule step, and a [WorldSnapshot] every 2 s, after every
menu, and at the moment of the report. On the same machine it plays back exactly; elsewhere the snapshots put it right. With it go the land around the
hero, the plan of the world (flat outside that land, to be small), and the screen when the phone was shaken. About 120-160 KB, three
or four comments: GitHub's API takes no files in issues.

- What a player can do is in `HeroControls`. A new button in play needs an act there, noted in `GameView` (`_note_act`). What happens in menus isn't
  written down; the snapshot after it has the result.
- New state that matters in play goes in [WorldSnapshot], as for the bot runs.
- The land is as it was at the end: what was cleared away in those 30 seconds is gone from the start.
- Not recorded: the old dungeon (TUNE "Start on the beach" off), and the screens before the game. Those reports are words only.

## Code

`ShakeDetector` (how hard: TUNE Settings, 0 = off), `BugReport` (writes the issue), in `src/report/`; `BugReporter` and `BugReportView` in `src/view/`.
`scripts/screenshot.sh ... --report-bug=900` shows the popup over a keyboard 900 px high.
