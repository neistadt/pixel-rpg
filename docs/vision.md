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
