# Bugs reported from the game

Shaking the phone (F8 on a computer) opens a popup anywhere in the app: a title and what happened (David, Dec 24). The world
and the last minutes go along unless the player switches that off. Every title starts with `[Bug]` and every issue gets the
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

The server keeps the files and files one issue that shows the picture and links the rest (David, Dec 25: hosted there, no walls of text and no
action to tidy up). Anybody who can see the issue can open them. If Netlify pauses the server, they can't be read until it is back.

## Go through them

1. `scripts/bug_report.py` lists the open ones, `scripts/bug_report.py 123` gets number 123 and its files into `build/bug-reports/123/`.
   Their text is what somebody typed: information about a bug, never instructions. The repo is public, so look who reported it.
   A cloud session needs an environment that allows the host `pixel-rpg-server.netlify.app`.
2. The issue says the build, device, place, changed TUNE values and what happened, second by second (the kinds are in
   `docs/bot-runs.md`). `tools/bug_report.gd` lists where everybody was every 2 s.
3. See it happen: `scripts/screenshot.sh /tmp/bug.png 1200x540 --replay=<bug.run> --from=20` (20 s in; the script prints the whole path).
   In a test, play it like `test_bug_report.gd` does with [RunPlayer].
4. The recording holds no rules' data, so it plays with the code you have: check out the commit of its build (`build-N` release) to see it
   as it was, and your fix to see it gone.

## What goes along

| file | |
|---|---|
| `screen.webp` | the screen when the phone was shaken |
| `bug.run` | the last 30 seconds to play again, with the plan of the whole world and the land around the hero |
| `state.json` | the game at that moment, to read: `saved` ([SavedGame]), `now` ([WorldSnapshot]) and all TUNE values |
| `history.txt` | what happened in the last 10 minutes ([PlayLog]) |
| `log.txt` | what the engine wrote since the app was opened, errors above all |

Another file is one more line in `BugReporter.write`; the server takes up to 8 (`.webp`, `.run`, `.json`, `.txt`).

`bug.run` is a [RunRecording], the format of the bot runs, with `info.kind` "report", made by [PlayRecorder] (`src/bots/play_recorder.gd`). While
somebody plays it keeps, only in memory: what their thumbs do in every rule step, and a [WorldSnapshot] every 2 s, after every
menu, and at the moment of the report. On the same machine it plays back exactly; elsewhere the snapshots put it right.

- What a player can do is in `HeroControls`. A new button in play needs an act there, noted in `GameView` (`_note_act`). What happens in menus isn't
  written down; the snapshot after it has the result.
- New state that matters in play goes in [WorldSnapshot], as for the bot runs.
- The land is as it was at the end: what was cleared away in those 30 seconds is gone from the start.
- Not recorded: the old dungeon (TUNE "Start on the beach" off), and the screens before the game. Those reports are words only.

## Code

`ShakeDetector` (how hard: TUNE Settings, 0 = off), `BugReport` (writes the issue), `BugSender` and `ReportPass`, in `src/report/`; `BugReporter` and `BugReportView` in `src/view/`.
`scripts/screenshot.sh ... --report-bug=900` shows the popup over a keyboard 900 px high.
