# Bugs reported from the game

Shaking the phone (F8 on a computer) opens a popup anywhere in the app: a title and what happened (David, Dec 24). The world
and the last 30 seconds go along unless the player switches that off. Every title starts with `[Bug]` and every issue gets the
label `in-game bug`.

## Sending

Players sign in with GitHub, and **without that shaking does nothing** (David, Dec 24 and 25). The small server in
[`pixel-rpg-server`](https://github.com/neistadt/pixel-rpg-server) files the reports with a GitHub token that may only write issues. David approves,
blocks and signs out players on its page, with his own GitHub login.

1. TUNE, Settings, "Sign in with GitHub": the phone makes up its pass and shows four letters. The browser opens with the pass's fingerprint only.
2. The player signs in there and says that the letters are the same, so that nobody approves somebody else's phone.
3. Back in the game it asks the server whether the pass counts now. A new player waits for David; their reports wait on the phone.

The pass (`ReportPass`) is only in the app's private storage (`user://report_pass`): never in the repo, the app, a report or a log. It ends after
90 days without use, or when David blocks the player or signs their phones out.

`BugSender` sends a report whole, with an id that stays the same, so trying again files nothing twice. Reports wait in `user://bug_reports` while
there is no connection or the pass doesn't count, and go out with the next report, or when the app is opened or comes back.

### Tidied up on GitHub

David wants to see the screenshot and no walls of text (Dec 25). GitHub's API takes no files with the Issues permission, and
the way its website uploads them is undocumented, takes pictures only and gives addresses the cloud workspace can't open. So the recording
still goes there as comments, and `.github/workflows/bug-reports.yml` turns them, within a minute or so, into files on the branch
`bug-reports` (`<issue>/bug.run`, `<issue>/screen.webp`), shows the picture in the issue, links the recording, and removes the comments. It only
touches issues with the label, which only somebody who may write to this repository can give. If it fails, the comments stay and
everything still works; Actions, Bug reports, Run workflow does it again. The picture shows only while the repository is public.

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
hero, the plan of the world (flat outside that land, to be small), and the screen when the phone was shaken. About 120-200 KB, three
to five comments until it is tidied up.

- What a player can do is in `HeroControls`. A new button in play needs an act there, noted in `GameView` (`_note_act`). What happens in menus isn't
  written down; the snapshot after it has the result.
- New state that matters in play goes in [WorldSnapshot], as for the bot runs.
- The land is as it was at the end: what was cleared away in those 30 seconds is gone from the start.
- Not recorded: the old dungeon (TUNE "Start on the beach" off), and the screens before the game. Those reports are words only.

## Code

`ShakeDetector` (how hard: TUNE Settings, 0 = off), `BugReport` (writes the issue), `BugSender` and `ReportPass`, in `src/report/`; `BugReporter` and `BugReportView` in `src/view/`.
`scripts/screenshot.sh ... --report-bug=900` shows the popup over a keyboard 900 px high.
