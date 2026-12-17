# Vision and decisions

Living record of what has been decided. Agents: treat this as the source of
truth; propose changes via PR, don't silently diverge.

## Game

- 2D, top-down, pixel-art action RPG for Android, native Kotlin.
- Procedural runs (dungeon rooms, loot rolls, palette-swapped monster variants).
- Community content: outfits first, then weapons, monsters, and later stories.

## Community content principles

- Content is **data, not code**. Creators fill in schemas; the engine runs them.
- Weapons and monsters are built from parts and paid for out of a **stat
  budget**, validated server-side, so nothing is overpowered by construction.
- Outfits are cosmetic, layered on fixed body templates with anchor points.
- Schemas are versioned (`formatVersion`). Changes are additive only.
- Content made in a beta must keep working if that beta is cancelled.

## Pixel-art format

- Sprites are stored as data, not images: palette (≤16 colors) + 4-bit indexed
  pixels + frames + anchors. The client decodes to a texture atlas.
- Nearest-neighbor filtering and integer scaling only.
- Server renders PNG previews for moderation and thumbnails (later).

## Controls (experimental, being tuned)

- The dungeon fills the screen; the camera follows the hero in every direction.
- Movement thumb (left by default): touch anywhere and drag; the offset from where the
  thumb landed sets direction and speed ("drag" steering). "Point" and "trackpad"
  steering remain as alternatives in the tuning panel.
- Attack thumb (right by default): an attack button floating in the bottom corner.
  Pressing never interrupts movement. Left-handed mode mirrors it.
- Auto-aim is on by default: attacks swing at the nearest enemy in reach.

## Shield and weight

- The shield always faces where the player is steering and blocks hits from that arc.
- Bodies trade momentum when they bump (impulse along the contact normal, split by
  inverse mass). Heavier things win: the player shoves light enemies aside, heavy
  chargers knock the player back, immovable enemies make the player rebound.
- Touching only hurts when an enemy is moving into the player faster than the
  aggression speed; a shield block turns that into a bouncy, harmless collision.
- Enemy mass, size (radius and sprite scale) and immovability are content data in
  `assets/content/enemies.json`.
- Tuning defaults carry a `defaultsVersion`; bumping it replaces values saved on devices.

## Engine and code layout

- Godot 4 (GDScript, statically typed), developed headlessly through CI. Chosen over
  libGDX for the official iOS export, built-in 2D lighting/particles/shaders, a real UI
  system and a built-in multiplayer API. The libGDX version is kept on tag `libgdx-final`.
- `src/game`: pure rules (RefCounted, no nodes), unit tested. `src/view`: drawing, input,
  tuning panel, title screen. `src/update`: dev updater. `assets/`: JSON art, content,
  tuning. `test/`: headless test runner and tests.
- CI (`.github/workflows/godot.yml`): import, tests, a scripted smoke run of the game,
  then a signed Android export published as a `godot-N` prerelease. Dev builds install as
  "Pixel RPG (Godot)" (`com.neistadt.pixelrpg.godot`) alongside the libGDX app.
- Dev updater: the title screen checks for a newer `godot-N` release and opens the APK
  download; Android then offers to install it.

## Platform plan

- **Prototype:** fully offline. Content as local JSON in `assets/content/`,
  behind a `ContentSource` interface (`LocalContentSource` now,
  `RemoteContentSource` later). In-game debug panel for tuning feel.
- **Dev update pipeline:** CI signs release APKs with a permanent key (GitHub
  Secrets `SIGNING_KEYSTORE_BASE64`, `SIGNING_PASSWORD`; alias `pixelrpg`) and
  publishes each `main` build as release `build-N`. The app checks GitHub for a
  newer `build-N` on resume and can install it. This is the only network call
  in the prototype; remove or gate it before a Play release.
- **Backend (later):** Cloudflare Workers + D1 + Pages (creator portal).
  Chosen because agents deploy autonomously and Cloudflare doesn't charge per
  deploy.
- **Google:** Play testing tracks, Play Billing, Play Integrity, Firebase
  Analytics / Crashlytics / Remote Config.
- **Betas:** one codebase, experiences toggled by flags + content packs, each
  defined by a manifest with graduation criteria written up front.

## Monetization

- One-time "Creator Pass"-style unlock via Play Billing. No pay-to-win.
- Entitlements are verified server-side.

## Factory

- GitHub is the factory floor: specs in `docs/`, issues as small tasks, agents
  open PRs, CI (build, tests, emulator smoke test) gates merges.
- Humans own: game feel, billing/security review, destructive migrations.
- Never commit secrets or signing keys; use GitHub Secrets.
