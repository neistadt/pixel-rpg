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

- Two thumbs, no virtual joystick. Movement thumb: touch anywhere in the play area
  and the hero runs toward the finger; drag to steer, lift to stop. A dead zone
  around the hero lets you stand still.
- Action thumb: buttons in an action zone (one attack button for now). Pressing
  never interrupts movement.
- Portrait: action zone is a strip along the bottom. Landscape: a column on the
  left (or right in left-handed mode). Handedness is a player setting.
- Camera follows the hero; the dungeon extends in every direction.
- Open questions are toggles in the dev tuning panel: speed curve, auto-aim,
  attack arc, hitstop, shake, knockback.

## Engine and code layout

- libGDX (Kotlin). `core/` holds all game code (pure logic in `core/game`, rendering
  and input in `PixelGame`). `app/` is the Android launcher plus the title screen and
  dev updater. `desktop/` runs the same game on a computer (`./gradlew :desktop:run`;
  mouse = movement thumb, Space = attack). `assets/` is shared by all of them.
- Chosen for GPU effects later: shaders, particles, and off-screen buffers so effects
  like fire can use a finer pixel grid than characters.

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
