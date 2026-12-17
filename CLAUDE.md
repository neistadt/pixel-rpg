# Instructions for AI agents

- Read `docs/vision.md` (decisions) and `docs/context.md` (history, workflow, open items)
  before starting work; follow them, and update them when something important changes.
- Keep changes small: one issue, one PR. Include tests for logic changes.
- Engine: Godot 4 (GDScript), driven headlessly. Never rely on the editor:
  - Build nodes in code. `scenes/main.tscn` is the only scene; keep it that way unless asked.
  - Static typing is enforced (`untyped_declaration` is an error): type every variable,
    parameter, return, loop variable and lambda. Never use `:=` on a Variant value.
  - Game rules live in `src/game` as pure RefCounted classes (no nodes), unit tested in `test/`.
    Rendering and input live in `src/view`.
  - Godot class names you can't use for our classes: TileMap, World, Physics... check before naming.
- Validate like CI does (`.github/workflows/godot.yml`): import, `test/run_tests.gd`, the smoke run
  (`--quit-after 900 -- --smoke`), then the Android export.
- Native Android code lives in Godot Android plugins under `plugins/` (Kotlin, built by CI
  into `addons/<name>/bin/`). Keep it minimal; prefer GDScript.
- Prefer simple, direct solutions over clever ones. Don't add plugins or dependencies the
  current phase doesn't need.
- The prototype is offline: no network calls from the game, except the dev-only update
  check against this repo's GitHub releases (`src/update/`, title screen,
  `plugins/pixel_updater_android`).
- Content and sprites are data (JSON in `assets/`). Don't hardcode content in GDScript.
- Never commit secrets, keystores or API keys.
- Change `LICENSE.md` only when David asks for it.
