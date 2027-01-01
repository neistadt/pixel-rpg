# Instructions for AI agents

- Read `docs/vision.md` (decisions) and `docs/context.md` (history, workflow, open items)
  before starting work; follow them, and update them when something important changes.
- Keep changes small: one issue, one PR. Include tests for logic changes.
- PR titles become the update notes that every player reads on the "What's new" screen and in the Play Store: keep them short, plain
  and about what changes in the game (no file or class names, no spoilers of the story). Start the title of a PR that changes nothing
  for players with "Behind the scenes:", and they don't see it.
- Engine: Godot 4 (GDScript), driven headlessly. Never rely on the editor:
  - Build nodes in code. `scenes/main.tscn` is the only scene; keep it that way unless asked.
  - Static typing is enforced (`untyped_declaration` is an error): type every variable,
    parameter, return, loop variable and lambda. Never use `:=` on a Variant value.
  - Game rules live in `src/game` as pure RefCounted classes (no nodes), unit tested in `test/`.
    Rendering and input live in `src/view`.
  - Godot class names you can't use for our classes: TileMap, World, Physics... check before naming.
- Validate locally before every push: `scripts/setup_godot.sh` once per session, then
  `scripts/check.sh` (import, `test/run_tests.gd`, smoke run; ~3 min, same script CI runs).
  While fixing something, `scripts/check.sh test_rules.gd` runs just that file.
  Changed bots, or what they meet? `scripts/check.sh --bots` too. On a PR that is the "Bot tests" check:
  merging doesn't wait for it, but if it fails after the merge, fix it in a new PR.
  CI adds the Android export (on PRs only when plugins, addons, export or project settings change).
- Artwork changes: show David screenshots before any APK build (render the game under Xvfb;
  build that capability the first time it's needed). Offer a web build only when it would
  help validate a specific change, or when he asks.
- Native Android code lives in Godot Android plugins under `plugins/` (Kotlin, built by CI
  into `addons/<name>/bin/`). Keep it minimal; prefer GDScript.
- Every feature that matters to how the game plays logs what it does through `GameWorld.note`,
  with enough data to evaluate bot runs, and is listed in `docs/bot-runs.md`. The log must not
  depend on who plays (later, real players). Read that file before touching balance: it says how to
  run the bots and search the results without reading them all.
- Prefer simple, direct solutions over clever ones. Don't add plugins or dependencies the
  current phase doesn't need.
- The prototype is offline: no network calls from the game, except the dev-only update
  check and the recorded bot runs, both from this repo's GitHub releases (`src/update/`, title
  screen, `plugins/pixel_updater_android`; `src/view/runs_view.gd`), and the bug reports a player sends
  after signing in (`src/report/`), through the server in `neistadt/pixel-rpg-server`.
- Content and sprites are data (JSON in `assets/`). Don't hardcode content in GDScript.
- Never commit secrets, keystores or API keys.
- Change `LICENSE.md` only when David asks for it.
