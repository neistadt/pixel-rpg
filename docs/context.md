# Project context and history

Handoff notes for anyone (human or AI) picking up this project. `docs/vision.md` holds the
current decisions; this file explains how we got here, how work flows, and what's open.
Keep it current when something important changes.

## The owner and how he works

- David builds this entirely through Claude, mostly from his Android phone. No desktop GUI,
  no Godot editor: changes are verified by CI and tested on his phone.
- He wants options he can feel, not guesses: when a design question is open, build it as a
  toggle or slider in the in-game TUNE panel and let him compare.
- Prefers simple, direct solutions sized to actual scale. Discuss outside advice (e.g. from
  other AIs) before acting on it.
- He plays every build. Game feel, taste and security changes are his call.

## Product goals (long term)

- Procedural 2D pixel-art action RPG. Android first, iOS later.
- Heavy community content: outfits, weapon drops, monsters, later stories. Content is data
  (JSON schemas), validated with stat budgets, moderated.
- Rich effects later (shaders, particles, lighting, mixed pixel densities).
- Later: multiplayer, large persistent worlds, a custom backend for community features.
- Betas as a platform: one codebase, experiences toggled by flags/content packs, promoted
  based on player data and feedback.

## Timeline of key decisions

1. **Backend plan:** at first Cloudflare over Netlify, because Netlify charges credits per production
   deploy. Dec 25, 2026: David chose Netlify, where he has a subscription, for a first small server in its own
   repository, `pixel-rpg-server` (bug reports). It is released apart from the game. The rest of the
   prototype is offline.
2. **Pixel art as data:** sprites are palettes + indexed pixels in JSON, rendered by the
   client with nearest filtering and whole-number scaling. Palette swaps make variants.
3. **License:** PolyForm Strict 1.0.0 (source-available; commercial rights reserved).
   The repo is public so GitHub Actions minutes are free. `LICENSE.md` holds the
   full official text.
4. **First stack:** native Kotlin + libGDX. Built the two-thumb prototype, shield and
   momentum physics there. Preserved on git history before the Godot merge (commit
   `766b916`).
5. **Engine switch (Dec 17, 2026):** moved to Godot 4.8 (typed GDScript) for the official
   iOS export, built-in 2D lighting/particles/shaders, a real UI system and multiplayer API.
   Ported 1:1 with all tests; merged to `main` in PR #5.

## Gameplay as built (see docs/vision.md for rules)

- Full-screen procedural dungeon (random-walk caves + rooms), camera follows the hero.
- Two thumbs: left thumb drags anywhere to steer (offset from where it touched); right thumb
  presses the floating ATK button (mirrored in left-handed mode). Point and trackpad
  steering remain as options. Auto-aim on by default.
- Shield faces the steering direction and blocks hits from that arc with a bounce.
- Momentum-conserving bumps by mass, player-vs-enemy and enemy-vs-enemy (TUNE toggle);
  immovable enemies make the player rebound. Touching
  an enemy always hurts and knocks the player back unless the shield blocks it (Dec 18).
- Test enemies: pip (light), slime, red slime (charger), brute (heavy, 2x), stone slime
  (immovable, 2x).
- Juice: hitstop, screen shake, knockback, hit flash, attack haptics.
- TUNE panel exposes every feel value; values persist on the device. Gameplay pauses while
  the TUNE or GEAR screen is open. Its rows are built for
  thumbs (`src/view/touch_controls.gd`): a tap flips a big switch, only a sideways drag moves
  a slider, and up/down drags just scroll. Themed tabs (wrapping rows, `TuningPanel.TABS`,
  one `_tab_<name>()` builder each) pick the group shown; the last tab is remembered in
  settings. Only David and testers he picks have it, GEAR, LOG and BOT RUNS (Dec 31, `docs/bug-reports.md`, "Who gets the dev tools");
  what every player may set (sound, left-handed, signing in...) is in `SettingsPanel`, from the title and the stats of the character screen. New controls go in the fitting tab; rows must wrap, never widen the panel
  (portrait phones cut off the right side otherwise).
- HUD text, the TUNE button and the attack button stay inside the system safe area (notch)
  plus a "Screen edge margin" setting for curved corners; the hero is centered in that area. Defaults live in
  `assets/tuning/defaults.json`; just change them there: a device drops its own value for a field
  when that field's default changes, and keeps the rest (`Tuning.with_overrides`).

- Sword prototype (Dec 17): tap/hold/release charge levels (swing, spin, shockwave), swipe-off-ATK
  dash attack and a double-tap steering dash, each with TUNE controls, to test attack variety
  before locking down classes and skill trees. `scripts/screenshot.sh ... --pose=swing|charge|spin|wave|dash`
  stages a move for art reviews. Gesture brainstorm mock-ups live in the project files.
- Hero art (Dec 17): layered paper-doll heroes, male or female picked for a new game,
  bigger square 24x24 sprites with a wider view. `scripts/screenshot.sh` renders the game under
  Xvfb for art reviews before an APK.
- Races (Dec 17): human, elf, orc with randomized features and REROLL. Dec 22: moved off the
  title to a step of its own after NEW GAME (`scripts/screenshot.sh ... --make-hero`).
- Enemy traits (Dec 18): mix-and-match armor, leap and explode-on-death traits with a TUNE
  enemy spawner; David's long-term goal is randomly generated enemies mixing these traits
  (wish list in docs/vision.md "Enemy traits"). `scripts/screenshot.sh ... --pose=enemies`
  stages them for art reviews.
- Boss (Dec 18): bigger 24x24 enemies, then the Stone Slime boss in a boss room with a locking
  door; `--pose=boss` and `--pose=boss_bare` stage the fight for screenshots.
  Later a minion cap and a death ceremony (room freezes, explosions, melt, corpse).
- Clinger grip (Dec 18): pips and other clingers have a hidden grip meter that hits and dashes
  wear down before damage gets through; knocked-off clingers always hop off, and every enemy
  now has a death effect. Grip changes are written to the world's debug event log.
- Lighting (Dec 18): dimmed dungeon with flickering wall torches, hero lantern, glowing
  elemental effects, drop shadows and wall-foot shading, all TUNE toggles to compare look and
  phone performance. `scripts/screenshot.sh ... --seed=N` fixes the dungeon layout.
- Event log (Dec 18): a debug combat log (damage dealt and taken with enemy ids, blocks,
  deaths, sticky grip) on screen in debug overlay mode, with a LOG button for the full log
  that pauses. `scripts/screenshot.sh ... --pose=fight --log=strip|full` stages it.
- Stamina (Dec 18): health bar with HP inside and a stamina bar under it; shield blocks,
  charging and dashes (Jan 2) spend stamina, running dry makes the hero tired (sweat, panting, slow, shield
  down). `scripts/screenshot.sh ... --pose=tired --face=down|left|right|up` stages it.
- Weapon sets and drops (Dec 19): melee and ranged weapon sets with a SWAP button above ATK,
  a limited quiver, and rare need-based heart/arrow drops that pop out of beaten enemies.
  `scripts/screenshot.sh ... --pose=drops|drops_landed [--weapon=bow]` stages them;
  `scripts/balance.sh drops` prints the drop frequency simulation (first piece of issue #22).
- Outdoors (Dec 19): a door in the dungeon leads to a procedural outdoor area with hills
  (tiers, cliffs, stairs), lakes in depressions, sand, dirt, pebbles, short and tall grass
  and sun lighting. Tile types are data with attributes so they can drive behavior later;
  the generator plugs into the world through one callable, ready for a bigger world engine.
  `scripts/screenshot.sh ... --outdoors [--pose=hills|door|ledge]` stages it. Height cues and
  ledge hops followed in a second PR after David's playtest. Connected cliff pieces and layered ground
  edges followed (Dec 20). Then half-step hill pieces with banks (Dec 20).
- World seed (Dec 20): one seed makes the whole world (outdoors = seed + 7919). The settings'
  "Debug" part copies the last world's, TUNE World shows it (tap to copy), and every report says it.
  David pastes it in a thread to talk about a map; `scripts/screenshot.sh ... --seed=N` reproduces it.
- Field of view (Dec 20, first step of the big-world plan): `Sight` (shadowcasting plus a
  straight-line check) decides cells in sight and remembered; `SightLayer` traces shadows on
  the GPU from the hero's exact position into a small offscreen image (one pixel per art
  pixel, upscaled smoothly: phones were stuttering at full resolution), walls light smoothly
  along their open face, remembered places dim, enemies out of sight hidden. Open country
  (nothing in range blocks) skips tracing. Sight is all around the hero. Outdoors only cliffs
  3+ levels above the eye block (normal hills never). TUNE Lighting has the toggles.
- Map (Dec 22): minimap and full-screen world map (`WorldChart` rules, `MapView` drawing, icons
  in `assets/sprites/map/`). `scripts/screenshot.sh ... --pose=map|map_beaten|map_mini|map_menu`
  stages them after a simulated walk.
- Floors (Dec 22): dungeons go down several floors joined by seamless stairs (see vision "Zones
  with floors"). `scripts/screenshot.sh ... --set=dungeonFloors=3 --pose=stairs_down|stairs_first|
  stairs_middle|stairs_middle_below|stairs_second|stairs_up|map_below|moment_floor` stages them;
  `stairs_middle` and `stairs_middle_below` must look the same apart from the minimap.
- Larger world (Dec 22): planned with David in an interview (see vision "The larger world");
  first step is `WorldPlanner` and its preview in TUNE Worldgen.
  `scripts/screenshot.sh ... --pose=worldgen|worldgen_danger [--set=worldTiles=4096]` stages it.
  Second step: walking in it (WALK in the preview), staged by `--seed=42 --pose=land` or
  `--pose=land=10` (zone 10). `--pose=land_forest=0` (1, 2...) stands in a forest, `land_branches=0`
  (1, 2...) beside branches across a way (`land_branches_cut=0`: chopping them). `--pose=land_animals=calm|wary|fierce|marks|slow|run`
  shows the animals. `--pose=land_ledge --face=left` hops down a ledge there. `land_bridge_swim=0,-6` (see `GameView._stage_under_bridge`): by a bridge in the water. `Sight` looks around on another thread
  while playing (`background`; tests look right away), because doing it in the frame made every
  tile stepped onto stutter on a phone. `--pose=land_map|land_map_zoom` show its map (`--set=warpMap=0`: as
  a player will see it).
  `--seed=42 --beach --pose=land_mountain=1` shows a mountain dungeon's second cave, `land_mountain_in=1` inside it.
- Towns (Dec 24): see vision "Towns". `scripts/screenshot.sh ... --seed=42 --hero=female,human,7
  --pose=land_town=human,square` (also elf, orc; instead of square: sign, shop, south, inn, smith, home..., inn1 = upstairs,
  inn_talk; a third word `food` or `drunk` fills the pouch). Claude's choices David hasn't weighed in on: what the four shops are, no fierce animals near towns, sizes.
- Set places (Dec 24): see vision "Set places". To add one: an entry in `places` (`world.json`), a value for `where` in
  `WorldDef.parse` and `WorldPlanner` (only "start" is known so far), then lay it over the land like `Cove`. Old worlds have
  none, so whatever uses one has to cope without.
- Kinds of first beach (Dec 24): `looks` and `shores` of "cove" in `scenery.json`. `scripts/screenshot.sh out.png 2400x2400
  --seed=2 --pose=cove=above --cove=lake,rocky --set=viewTiles=76 --set=sightOutdoors=0` shows one whole.
- Territories, towns and the road (Dec 24): see vision "The larger world". `scripts/screenshot.sh ... --seed=42
  --pose=worldgen_owners` shows who owns what, `--pose=land_road=20` the road, `land_road=999` where the first town will
  stand. Planning a 4096-tile world takes about 2 s on the build machine (a 2048 one 0.6 s); tests use smaller worlds.
- Forts (Dec 22): see vision "The larger world". `scripts/screenshot.sh ... --seed=42 --beach
  --pose=land_fort=front|yard|passage|hall|kitchen|barracks|deck2` shows one from a place or in a
  kind of room (2 = the second such room); `--set=viewTiles=60` shows more of it at once.
  `FortPainter` paints it from the tiles in `assets/sprites/fort/`, ahead of time on a worker.
- Continue (Dec 22): see vision "The larger world". New state that must survive closing the game goes
  in `SavedGame` (as an added entry with a fallback, so older saves still load).
- Inventory (Dec 24): see vision "Inventory". `scripts/screenshot.sh ... --pose=inventory` (also `inventory=off`, `empty`, `bare`, `full`, `look`, `look_bow`, `compare`, `ring`, `keys`, `keys_none`, `keys_many`, `drag`, `scroll`; `lesson=N`, `lesson_bare=N`: step N of its lesson; `skill_lesson=N`, `skill_lesson_late=N`: of the one about the skill trees) shows it.
- XP and levels (Dec 22): see vision "XP and levels". `scripts/screenshot.sh ... --pose=level_gain|level_up_40`
  stages it (level_up_40: 40% into the light); `--pose=points` the tab to spend points on.
- Opening scene and ocean waves (Dec 22): see vision "The larger world".
- First beach as a tutorial (Dec 23): see vision "The larger world". `scripts/screenshot.sh ... --seed=42
  --pose=cove=sword|armed|gate|valley|ambush|closing|hollow|deep_mud|muddy|exit` stages each piece of the way out;
  `--pose=tip=spin=1.8` a tip, 1.8 s into its scene, `--pose=hero_menu` the character screen as it opens.
- A game from the title starts on the beach. Self-playing runs (`--smoke`, most poses) still
  start in the old dungeon; `--beach` starts them like a real game. `scripts/check.sh` runs both.
  `scripts/screenshot.sh ... --seed=42 --pose=opening=6.5` stages it 6.5 seconds in,
  `--pose=opening_storm=8.3` the storm before it.
- Swimming (Dec 22): hop into deep water, stamina drains by gear weight, going under puts you
  back at the shore (see vision "Swimming and weight"). `scripts/screenshot.sh ... --outdoors
  --seed=42 --pose=swim|swim_hop|swim_60 [--face=down|right|...]` stages it (swim_60: 0.6 s into
  going under).

Feedback so far: pointing at a destination made the thumb cover the view (fixed with drag
steering); auto-aim preferred; full-screen with the button overlaid preferred.

## How work flows (the "software factory")

- Agents work on a branch, open a PR, and CI ("Godot build") must pass before merging to `main`.
- CI (`.github/workflows/godot.yml`, Godot 4.8 on ubuntu-latest): import (fails on any
  script error), unit tests (`test/run_tests.gd`), a scripted headless smoke run, build of
  the native updater plugin (Kotlin AAR), then a signed Gradle-based Android export.
- Faster builds (Dec 25): the tests had grown to 8.5-13 minutes of a 10-16 minute build. `scripts/check.sh` now runs
  the files of `test/` side by side, one per core. How bots behave (`test/test_bots.gd`) is a check of its own on
  PRs (`bot-tests.yml`) that merging doesn't wait for (David, Dec 25); the first mission and replays
  (`test/test_bot_replays.gd`) are still waited for. `main` skips the unit tests when a PR has tested exactly
  the same files: the PR's run leaves an artifact named `tested-<git tree>`.
- Every push to `main` publishes release `build-N` (N = 1000 + run number) with the APK.
- On the phone: the title screen's update button finds the newer `build-N` and installs it
  through the native `PixelUpdater` plugin (`plugins/pixel_updater_android`).
  It reads `new-app.json` from the fixed `latest-build` release (CI rewrites it each main
  build), not the GitHub API: the API's 60 requests/hour per IP limit made checks fail (Dec 18).
- New name and package (David, Dec 31): the game is Faethorne, `com.indigosquall.faethorne`, before it goes to Google Play, where that can't
  change any more. Android takes it for another app than Pixel RPG (`com.neistadt.pixelrpg`), so it starts empty. The old app's last build
  offers the new one: it reads `new-app.json` in the release `latest-build`, installs what that names and opens it. The new app's first start
  (`MoveIn`, `SavesReader.kt`) fetches worlds, gear, settings and TUNE values from the old one, which gives them only to apps signed with the
  same key. What the new app has already stays, and it tries again until it worked. **Leave `latest.json` alone**: it is the old app's, and has
  to keep pointing at its last build for phones that haven't got it yet. The pass for bug reports isn't handed over: players sign in again.
- Two apps from every build (David, Jan 1). "Faethorne Test" (`com.indigosquall.faethorne.test`, red icon, "TEST BUILD" on the title, feature
  `test`) is the APK from GitHub, for David to play a change first; it updates itself and installs next to the real one, with heroes of its own.
  Its WHAT'S NEW says how many versions Google Play is behind, from `on-play.json` in the release `latest-build`, which `play.yml` writes.
  The `.aab` is the real one, for Google Play (export preset "Google Play", feature
  `play`, plugin flavor `play`), without bot runs, our own updater and the permission to install apps, which Play forbids (issue #1).
  Its update button only shows while Google Play has a newer build, and opens Play's in-app update (`src/play/.../Updater.kt`).
  `scripts/check_play_bundle.sh` fails the build if that slips in. Google signs what it hands out with its own key (David, Jan 1: the
  default, no export of ours), and ours is only the upload key. The Play version can't fetch saves from Pixel RPG. `scripts/screenshot.sh ... --title --from-play` shows its title.
- Google Play gets a build only when David says so, once he has played it in Faethorne Test (Jan 1; for an hour before that every merge went
  there). "Publish" means: run the workflow "Send to Google Play" (`play.yml`) for the newest build of main, or the number he names. `scripts/send_to_play.py` uploads that release's `.aab` to internal testing, with the update notes since the
  build that is there. It signs in with the secret `PLAY_SERVICE_ACCOUNT`, a Google service account that may only release Faethorne to
  testing. Until the app's setup in the Play Console is complete Google may take drafts only; then a tap there publishes it.
- Update notes (Dec 20): CI adds the merged commit subjects (squash-merged PR titles) since
  the previous build to `new-app.json` (`notes`, last 60 builds), and the title screen lists
  every build newer than the installed one under the update button (a right-hand column in
  landscape). PR titles are therefore what David reads on his phone: write them as short,
  plain descriptions of what changes in the game. `scripts/screenshot.sh ... --title
  --manifest=<latest.json> --build=<installed>` stages it.
- What's new (David, Jan 1, for his nephews): WHAT'S NEW on the title, gold with a number while there are changes the player hasn't
  read, lists those first and everything older under them (`WhatsNew`, `WhatsNewView`). Before each build CI writes the notes of all
  builds since 1445 into `whats_new.json` (`scripts/whats_new.py`, from PR titles and the `build-N` tags), so the game knows them without a
  network and skipped updates don't matter. Titles that start with "Behind the scenes:" are left out, there and in the Play Store's notes;
  a title that turned out badly can be said better in that script. `scripts/screenshot.sh ... --whats-new=1453` (read up to that build) shows
  it, after `scripts/whats_new.py 1466 > whats_new.json` (don't commit that).
- App report (Dec 22): a button under "Debug" in the settings copies how the app last ended
  (Android's exit list with native crash traces, a diary of the app being opened, hidden and
  closed, the last Java crash) for David to paste in a thread.
  After a crash the game sends a whole report by itself (`docs/bug-reports.md`).
  `AppReport.kt` in the updater plugin collects, `AppCrashReport` and `Tombstone` format.
  Built to find a crash when reopening after standby.
- Reopening after standby (Dec 25): Android can replace the idle screen with a new one in the same
  process. Godot can't start twice in a process, so it killed the app as it opened. `Reopener.kt`
  in the updater plugin restarts the app instead. Play builds (issue #1) must keep this part.
  Reproduce on a device or emulator: start the game, press Home, then
  `adb shell am start -f 0x10008000 -n com.indigosquall.faethorne/com.godot.game.GodotAppLauncher`.
- Fast local loop (Dec 17, 2026): Claude's workspace can now download Godot from GitHub
  releases. `scripts/setup_godot.sh` installs it (add `--templates` for exports) and
  `scripts/check.sh` runs import, unit tests and the smoke run in ~3 min. Agents run it before
  every push; CI runs the same script. PRs skip the slow APK export (~2.5 min of a ~3 min run)
  unless `plugins/`, `addons/`, `export_presets.cfg`, `project.godot` or `.github/` changed;
  `main` always builds and publishes it.
- Bot runs (Dec 23, `docs/bot-runs.md`): bots play fights and whole journeys on GitHub (Actions, "Balance
  runs", startable from the phone) and end in a one-page summary; David watches recorded runs in
  the game (title screen, BOT RUNS) to judge whether they play like people. The release
  `bot-runs` holds the newest recordings and data; each batch is kept as `bot-runs-<number>`.
- Bug reports (Dec 25, `docs/bug-reports.md`): shaking the phone opens a popup to report a bug or an idea (Dec 31: all private
  on the server, with states and comments; David can publish one here), a bug with the world and the last 30
  seconds to play it again; the server keeps the files. When David asks to go through the bugs, start in that file.
- Previews: for artwork work, show David screenshots before any APK build. Web builds
  (GitHub Pages) are on demand, or offered when they'd help validate a specific change.
  Neither is built yet; build each the first time it's needed.

## Infrastructure and secrets

- Repo: `neistadt/pixel-rpg` (public). Releases host the APKs.
- Android package `com.indigosquall.faethorne` (until Dec 31, 2026 `com.neistadt.pixelrpg`), signed with a permanent dev key (alias
  `pixelrpg`). GitHub Secrets: `SIGNING_KEYSTORE_BASE64`, `SIGNING_PASSWORD`. A backup of the
  keystore and its password is in David's Google Drive folder "Pixel RPG". Never commit
  keys. It is the upload key for Google Play too, so every `.aab` has to be signed with it.
- Old side-by-side test app "Pixel RPG (Godot)" (`com.neistadt.pixelrpg.godot`, releases
  `godot-3`/`godot-4`) is obsolete and can be uninstalled.

## Open items

- Google Play, invite only (David, Dec 31): the internal testing track, for his nephews. His Play
  Console account and the app there exist since Jan 1. Build 1458 went up by hand. Open: the testers.
- Next design steps: decide steering and combat defaults from playtesting, then start on
  content (weapons from parts with stat budgets, outfits on body templates).
- Chunks (Dec 20): outdoor ground is baked in 32x32-cell chunks near the camera
  (`GroundChunks`, background thread for the ring around the view, far ones dropped); the
  outdoors is 192x192 (TUNE Outdoors "Outdoor size") and is built in the background while you
  are in the dungeon (`BackgroundMaker`), with the ground around its door baked ahead.
  Generation itself is still one whole map; per-chunk generation is the next step.
- Magic to try out (Dec 31): staff, wand, four spells and the wheel (vision "Magic, a first version"). Next, once David
  has played it: what spells cost and how fast mana comes back, the spells themselves, how staffs, wands and spells are found, and bots that cast.
- Skill trees (Jan 1, vision "Skill trees"): tiers 1 and 2 and the passives are there to play with. David's order from here, each step when he
  asks: a new beginning in which players meet bow and magic, then tiers 3 to 5 and faster leveling tuned with bots, then the masters. Claude's
  numbers are first guesses; bots learn melee and ranged skills, no magic yet.
- Quests as data (Dec 24, `docs/quests.md`): the first mission runs on `Quest`/`QuestDef`. The list of
  quests, the tracked one and its marks on the map are there (`QuestLog`; poses `home=quests`, and `map`, `mini`, `quests` with `_back`: the pet on
  the way home; `quests_done`, `yard_news`: it can be turned in; `mini_near`: a little way from the ruins). Next, when David asks: a second quest with its
  own people and places, quest givers with a yellow "?", then the generator.
- First mission, part one (Dec 24): road, signpost, neighbor, talk, shield, lesson and the mark on the map (vision "The
  first mission"). Claude's suggestions David hasn't
  weighed in on: the home fits the race, no fierce animals on the road, a neighbor who speaks first (TUNE, off).
  Pictures: `scripts/screenshot.sh out.png 2400x1080 --pose=home=yard --seed=1 --hero=male,human,7`.
  Since then homes are real houses you can walk into (vision "All buildings have real space inside"; poses `home=inside`,
  `home=door`); worlds whose home had no rooms get a new place for it.
- First mission, part two (Dec 24): guardian, chest, den, pet and the way home (vision "The ruins"). Poses `home=guardian`, `sits`, `rise_NN` (that many hundredths of the way up), `pots`, `wake`, `wake_talk`, `wake_up` (the neighbor's bed), `trip`, `trip_talk`, `trip_map`, `trip_mini`, `trip_quests` (the way to the first town), `camp`, `camp_talk`, `camp_shoot`, `camp_fall`, `camp_down` (the hunter), `ice`, `ice_chip`, `ice_cast`, `ice_mid`, `ice_thin`, `ice_gone` (the frozen gate), `road_camp`, `road_cart`, `road_ask`, `road_cast`, `road_free`, `road_come` (the catches on the way to town),
  `chest`, `chest_read` (open), `chest_look1` (the second thing, closer), `chest_lesson2` (the tutorial, third step), `gift` (a talk gives something), `gift_look`, `gift_bow`, `gate`, `warn`, `charge`, `dazed`, `sniff`, `friend`, `follow`, `reunion`,
  `fall_NN` (the guardian NN hundredths into falling apart, from 100 the chest flying), `pet_<ground>` (the pet in it). Bots play it to the end.
  The neighbor's child who leads the hero there (Dec 24): poses `home=kid_hail`, `kid_ask`, `kid_met`, `kid_lead`, `kid_call`,
  `kid_play` (`--face=up`: resting together), `kid_home`. Works in worlds from before that have a home. Not weighed in on by David: what the chest holds, the reward at home.
- Big seamless world (planned Dec 20, in this order): field of view (built), map
  chunks streamed around the hero (built), the dungeon inside the same world with eye
  adaptation at doorways (built: one world map with zones, see vision "Outdoors"), then enemy
  respawn only after going far (bosses never; built Dec 23, `Fallen`). David wants every future zone (villages,
  castles, houses) joined the same way. Generation: a coarse large-world layer once per new game (saved), detail per chunk
  on the fly from it; save only changes. Continue/saving comes with chunks. Later wish:
  pseudo-cinematic effects (zoom, letterbox, big location/event text).
