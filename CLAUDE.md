# Instructions for AI agents

- Read `docs/vision.md` before starting work; follow its decisions.
- Keep changes small: one issue, one PR. Include tests for logic changes.
- Game code goes in `core/` (pure logic in `core/game`, unit tested). Android-only
  code goes in `app/`. Art, content, tuning and shaders go in `assets/`.
- Prefer simple, direct solutions over clever ones. Don't add services,
  frameworks or dependencies the current phase doesn't need.
- The prototype is offline: no network calls from the app, except the
  dev-only update check against this repo's GitHub releases (`update/`).
- Content and sprites are data (JSON). Don't hardcode content in Kotlin.
- Never commit secrets, keystores or API keys.
- Don't change `LICENSE.md`.
