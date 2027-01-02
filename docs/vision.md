# Vision and decisions

Living record of what has been decided. Agents: treat this as the source of
truth; propose changes via PR, don't silently diverge.

## Game

- 2D, top-down, pixel-art action RPG, Android first (iOS later), built in Godot 4.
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
- Menus are drawn in art pixels sized by the screen's short side. One that wouldn't fit, mostly on tablets, is drawn a whole step smaller (`MenuScreen.needs`).
- Look: 16-bit top-down action RPG (original art), slightly angular and stylized. Tiles are
  16 px; the camera shows about 13 tiles on the screen's short side by default (TUNE
  "View tiles", snapped to a whole-number scale).
- Characters are paper dolls (`assets/characters/`): 24x24 frames (square, boxy: block head on a box body, stubby legs) in three directions
  (down, up, side mirrored for left), idle + walk frames. A look stacks parts (body
  template by sex, boots, clothes, hair; later armor, facial hair, makeup, tattoos) and
  fills their letters from swappable color ramps (skin, hair, cloth), so recolors are free.
  Creation (`assets/characters/creation.json`; David, Dec 22: its own step (`HeroView`) after NEW
  GAME, never on the title; CONTINUE shows the heroes there are; its name is picked there too): the player picks male or female and a race
  (human, elf, orc); the rest is rolled from pools (hair style, brows, eyes, nose, mouth or
  orc tusks, skin, hair and cloth colors), with REROLL. Humans use natural skin tones, elves
  magical palettes and long ears, orcs green/grey/red palettes and tusks. Sex, race and the
  roll's seed are saved. A full character editor can pick from the same pools later.
- Lighting (prototype, every piece a TUNE toggle under "Lighting"): the dungeon is dimmed to a
  cool ambient and lights brighten it, computed per art pixel in stepped bands with dithered
  edges (`src/view/light_overlay.gd`: a multiply pass, plus an additive glow pass for hot
  cores). Flickering torches hang on wall faces above floor, spaced apart (`src/game/torches.gd`;
  boss-arena torches burn green); the hero gives off no light (David, Dec 23; TUNE "Hero lantern" brings the old glow back); elemental waves,
  blasts, slime balls, elemental arrows, burning/stunned/frozen enemies, fusing exploders and
  a charging weapon light their surroundings. Characters cast drop shadows and the floor at a
  wall's foot is shaded. Light never shows through solid rock. Not built: torch-cast wall
  shadows (costly on phones), fog, vignette, hit flashes.
- Sight reads as awareness, never as a light the hero shines (David, Dec 23): what is in view fades out softly, more so
  farther away (`SightLayer`, TUNE Lighting "Blur at the edge of sight"). Things one or two cells big (pillars, lone rocks) never
  hide what is behind them (`Sight.is_narrow`); real walls do. Forts are half as dark as dungeons.
- Later ideas, not built: zoom-ins for special moves/level-ups with high-res effects and
  optional edge smoothing; a slight whole-screen zoom for bosses.
- Server renders PNG previews for moderation and thumbnails (later).

## Outdoors and terrain (prototype, Dec 19)

- One world map (Dec 20, `Overworld`): the dungeon sits inside a mountain along the
  outdoors' north edge; its way-out corridor runs straight into the outdoors' cave mouth, so
  you walk between them with no swap or loading. Each cell has a zone (`DungeonMap.zone`:
  outdoors, dungeon; later villages, castles, houses) that sets sight range, the area title
  and the light. A new world starts on `Overworld.placeholder` (the dungeon alone, already at
  its world position) while `Overworld.merge` builds the whole map in the background;
  `GameWorld.join` then switches maps without anything moving. Each zone keeps its own enemy
  count; enemies more than 40 tiles away wait (`GameWorld.WAKE_DIST`).
- From outside the mountain covers the dungeon (`DungeonMap.roof`) except the cave mouth's
  first cells, seen dark. Light is per pixel and per zone (`LightOverlay` zone map) with
  eye adaptation (`EyeAdaptation`): from inside the outdoors glares washed-out bright, from
  outside the dungeon looks nearly black; stepping through, the eyes settle over TUNE Juice
  "Eyes adjust time". No beam comes out of a dungeon (David, Dec 23; TUNE Lighting "Daylight falls into dungeons"):
  daylight falls in through the mouth, the land shows as a soft, wide half circle around it that grows as you get
  near, and stepping out all of it comes into view at once, evenly bright, before the eyes settle. TUNE "Outdoors" has "Go outdoors / back in" and "Go to the door".
- The mountain is real height seen from outside (Dec 21, David: a layered rock face over the
  entrance, tall enough for a dungeon under it, never walkable): `Overworld` stores a cover
  layer (`DungeonMap.cover_ground`/`cover_tiers`) of stepped ledges and rock faces drawn with
  the cliff pieces, and the cave mouth is an arch cut into the face (`GroundBaker._arch`).
  Shapes are data (terrain.json generator.mountain).
  Next step David wants: a height-aware world model that gives both outside and inside.
- Ground types are data with attributes (`assets/content/terrain.json`, `GroundDef`):
  walkable, speed, hides (share of a body it covers), wade, slide (hills pull you down it),
  blocksShots, layer (edge blending), step (footstep sound). Rules read the attributes, never ground ids, so new tile behaviors are new
  attributes. Built: grass, short grass, tall grass (hides feet, slower), mud (slower, slippery), dirt, sand
  (slower), pebbles, shallow water (wade, hides, slow), deep water (swim in it, see below; enemies
  can't enter, shots fly over), cliff face, cliff top, stairs, cave door.
- Generation is decoupled from the rules: `GameWorld.outdoor_maker` is any
  `func(seed, w, h) -> DungeonMap`; today it is `Terrain.generate` (`src/game/terrain.gd`),
  later a whole-world engine can replace it. The map carries ground per cell, a smooth
  height field and height tiers.
- `Terrain`: a noise height field snapped into tiers (3). Neighbors on one tier join by
  slopes; a cell next to higher ground is cliff (a rock face when the higher ground is north,
  else a rock rim). Depressions fill with water to their rim (priority flood) plus the lowest
  lowland; water touching shore is shallow, the rest deep; sand rings it. Stairs are cut
  through thin cliffs until every level is reachable from the cave door. Rule for all generated
  land (David, Dec 22): nowhere you can get into, by foot or by hopping down, may be without a
  way back out. Low spots no stairs reach become water (`_flood_pits`). Open land picks
  its ground from noise patches listed in the data.
- Hills: slower uphill and faster downhill (TUNE slider); most ground gives sure footing,
  only slippery ground (mud, by its slide attribute; David, Dec 19) slides you downhill (TUNE
  slider); each ground's speed applies (toggle). Outdoors is lit by the sun (warmth slider)
  with shadows falling down-right; slopes are shaded smoothly with dithered pixel bands,
  facing the upper left brighter (`src/view/ground_layer.gd`). The ground is painted once
  per map into one image (`src/view/ground_baker.gd`) with ragged edges where ground types
  meet. Not built: rolling objects, water flowing at runtime, deep pits dropping to a lower
  level, interior ramps.
- Height reads at a glance (David found cliffs a "brown barrier", Dec 19): each level up is
  brighter (TUNE "Height: brighter per level up"), cliff faces are lit at the lip and dark at the
  foot ("Height: cliffs lit on top, dark at the foot"), and higher ground casts a shadow down-right onto lower ground
  ("Height: high ground casts shadows on low ground"). The hero hops down a one-level cliff when pushed against it from
  above, never up (TUNE "Hop down small cliffs", David's idea).
- One-tile gaps are hopped over, by pushing against them like at a ledge (David, Dec 22; TUNE "Hop
  over one-tile gaps"): deep water or a cleft in the rock lower than the hero, with open ground on
  the same level right behind it (`GameWorld.gap_landing`). This wins over jumping in to swim, and
  works out of breath too. Rock as high as the hero stays a wall. Every such hop can be hopped back,
  so it never traps anyone, and it opens no way through the ridges around mountains.
- Connected cliffs (David, Dec 20; TUNE "Cliff style" 3, the default): each cliff cell is one
  piece picked by its 8 neighbors (straight drop, outer corner, inner corner and their
  mirrors), drawn from the distance to the higher and lower ground around it so pieces
  join with no seam (`src/view/cliff_tiles.gd`). A drop south shows a full wall, east or west
  a narrower strip, north only a rim. No grass tufts on the rock: ground edges are a thin
  layer on top, by each ground's `overhang` (data: grass overhangs a few pixels with a soft
  shadow, dirt and pebbles just end; TUNE "Layered ground edges"). Diagonal ridges still
  step cell by cell.
- Hill pieces (David, Dec 20; TUNE "Hills: half-step pieces", default on): smooth slopes
  didn't read, so within each level land is flat or raised a half step (`Terrain._half_steps`,
  map `rise`), with a one-cell bank between (map `banks`, `DungeonMap.bank_slope`). Only banks
  slow you uphill or slide you on mud. Banks are drawn as connected pieces like cliffs
  (`CliffTiles.make_bank`): shading only, one tone by which way they face (David found
  crest/toe/hatch lines too busy); raised patches are big (40+ cells) and half a level
  brighter. Dust puffs
  when you climb a bank, mud streaks while sliding. Off = the old smooth hills.

## Trees and forests (Dec 23, David: the land felt barren)

- Trees stand alone and in groups in every land, and whole zones are forest: large, dark green on
  the map, with their own names. About a quarter of the zones that would be plains, hills or lakeland (`share`
  and `from` of the `forest` land in `world.json`), and one of them always near the start.
- All data: kinds of trees in `terrain.json` (`trees`), which grow where and how thickly per land in
  `world.json` (`trees`), pictures in `assets/sprites/trees/`. A new kind goes at the end of the list:
  stored land knows them by number.
- **A tree only stands where all eight tiles around it are open** (`Woods`), so none can ever close off a way.
  Visited land stores its trees; land visited before trees existed stays bare, and worlds planned before have no
  forests, only trees in new land.
- Trunks are thin: whoever walks into one slips around it. A dash or a charge runs into it, and tall
  trees stop arrows and shots, the enemies' too. Trees don't block sight.
- A tree in front of the hero, an attacker or something to pick up turns see-through (`TreeLook`).
- TUNE Worldgen: share of forests, amount of trees, whether trunks stop shots, how see-through, shadows.
- Broken branches (David, Dec 23): sporadic heaps that stop everybody, and only a sword clears them (swing, charged
  swing or dash strike; no punch, arrow or shockwave). Most lie in the open. Rarely (about 1 chunk in 50) some lie across a narrow way
  between rocks, and **only where there is another way around**, so nobody without a sword is ever shut in
  (`LandMaker._shut_way`; never near a dungeon, fort or the start). Cleared ones stay gone (`LandChunk.CUT`). TUNE Worldgen: how
  many (new land), and how many blows (2).
- Not yet: chopping trees, climbing, burning, leaves falling, other biomes' trees.

## Inventory (Dec 24, David)

- `InventoryView`, a tab of the character screen: what the hero wears around their picture (weapons, shield, quiver
  and eight places for armor) and what else they found in the bag. The GEAR screen stays for testing variants.
- By touch (David, Dec 24): a tap on an item opens a popup with a zoomed picture, what there is to know about it (`Equipment.details`; it
  grows with the lines, richer items will need them), EQUIP or UNEQUIP, and arrows to the other items. Items can be dragged on, off and
  to any pocket (`Equipment.pockets`, saved); a taken one swaps. The bag takes all the room that is left on the page; once it is
  full it scrolls, up and down held upright, left and right held sideways (David, Jan 1).
- Scroll or drag (`BagTouch`, Claude's calls): in a bag that scrolls a swipe along it scrolls; hold an item 0.25 s, or drag it across,
  to pick it up. Everywhere else dragging picks up at once. The popup closes after equipping. An item that can't go where the other came from
  goes in the first empty pocket.
- Only what was really found is in it (`Equipment.found`, saved with the game). Things can't be thrown away yet.
- Nothing is put on for the player (David, Dec 24: what is better won't be obvious once items get richer), unless it replaces nothing: the
  sword goes in the empty hand, the shield on the empty arm (`Equipment.find`). Rags count as something. Everything else waits in the bag.
- COMPARE in the popup (David, Dec 24): what is worn there next to the item, line by line, better in green, worse in red (`Equipment.compare`).
- Item stories (David, Jan 2; `ItemStories`, `item_stories.json`): under its numbers every item the hero can find so far has a few words on what it is
  made of, what it has been through and one odd detail, put together from written pieces. An item keeps the text it got (`Equipment.told`). The
  pieces have to fit what the item does; with rolled loot they can hint at what was rolled (later).
- Gifts and rewards in talks (David, Jan 2; `Quest.Talk.gifts`, `TalkView`): what somebody gives goes straight into the inventory, and the talk shows its
  picture; a tap on it opens the same closer look. The same for what a quest pays in the end, and for a promised reward, shown over the answers. A promise
  holds only what the giver hands over at the end, never what lies in a chest on the way (David).
- Keyring (David, Dec 24; `Keyring`, `keys.json`): keys don't lie in the bag. KEYS in the inventory lists every key by name, where it was
  found and what it opens, if anybody can know; one that did its work stays on the ring, dimmed (Claude's call). The first is the key to the den.
- Its lesson (David, Dec 24; `GearLesson`, `LessonView`, words in `gear_lesson.json`): the first time something in the bag could be
  swapped with what is worn, whatever it is and whether or not the first quest was played (David, Dec 24: tutorials are tied to actions, not to
  story beats), with the tutorial on and no enemy near, the real screens are darkened but for the thing to tap: the character screen, its inventory tab, the item, what it does, comparing, equipping. Without a shirt on, the
  compare button is only explained; the tunic then waits in the bag all the same, so there is something to equip (Claude's call). SKIP ends it.
- Defense (David, Dec 24): armor never adds health, it adds to the hero's defense, and every enemy's `attack` strength
  (`enemies.json`, `animals.json`) is held against it, so that strong enemies overpower armor to nothing and better armor has to be found.
  An attack as strong as the defense loses 25% of its harm, one half as strong 75% (the most), one twice as strong or more nothing
  (`GameWorld.softened`; the curve and the numbers are Claude's). The padded tunic has 10: a slime (8) loses 37%, a brute (16) 6%,
  the Stone Slime boss (25) and a bear (22) nothing.
- Hits are whole points, so what armor takes away adds up from hit to hit (`GameWorld._spared`): at 25% every fourth hit of 1 does
  nothing, shown as "ARMOR" over the hero. Blasts ignore armor (Claude's call). TUNE Weapons: armor strength.
- Armor has eight places (David, Dec 24): helmet, amulet, coat, shirt, gloves, belt, leggings, boots (`slot` in `armors.json`). So far there are a
  ragged shirt, ragged leggings and the padded tunic (a shirt).
- Claude's calls: the bag weighs as much as wearing it (swimming).
- Rags (David, Dec 24): the ragged shirt and leggings every hero starts in are items, only for their looks (0 defense), to be sold one day.
  With nothing on, men wear white underwear and women white underwear and a tank top. The hero looks like what they wear, piece by
  piece (`looks` in `armors.json`, `PaperDoll.dressed`); they stay barefoot until there are boots. For quests rags don't count as armor.

## Swimming and weight (Dec 22, David)

- Pushing against deep water wider than one tile hops the hero in as if down a ledge (`Swimming`; ground attribute
  `swim` in terrain.json, its `speed` is the swimming speed), also off a small cliff into water
  one level down. In the water: no attacks, dashes or shield; stamina only drains, and never
  refills. Out of breath (tired), the hero won't go in.
- Weight: every weapon, shield and arrow has a `weight` in kg in its data. The hero carries both
  weapons, the shield, what they wear, what is in the bag and the arrows left (`GameWorld.carried_weight`, shown on the
  gear screen and in the inventory). Stamina drains by TUNE Stamina "Swimming cost per second"
  (6 of 100) plus 0.5 per kg: about 8 s with the starting gear (12 kg), 16 s with nothing.
- The way out: any shore, or up a small cliff (one level), the reverse of jumping in. So every
  way into water is also a way out, and the no-traps rule holds (`test_swimming.gd` checks it).
- Out of stamina the hero goes under (arms wave, the head sinks, bubbles) and comes back where
  they went in, with the health they had then, higher or lower, so drowning can't be used to heal.
  They are still out of breath. This is in `Respawn.after_drowning`. Dying in the water from a
  hit is a normal death.

## Title screen (Dec 31, David)

- Very cinematic: a view over a beach with the tide washing in and out and its sound, the indigo storm far out at sea, and with
  every flash the outline of a small boat with somebody in it, bobbing (`TitleSceneView`; its times are `assets/ui/title_scene.json`).
  Beach, grass and the water close by have natural colors; the purple dark belongs to the distance.
- The outline stays vague, so it can be any hero, and leads over to the storm a new game opens with. So the title no longer shows
  the last hero walking (Claude's call).
- It fades in from black, then the name (`assets/ui/faethorne.json`, its own lettering), then the menu on the sand; a tap brings the menu at
  once. After the first time since the app started everything is there right away (Claude's call). When a game starts, picture and
  sound fade out.
- Every screen before the game (new game, hero, name, hero cards, settings) stands in the middle over the same living scene (David), on dark
  see-through panels: `PixelScreen.backdrop` and `_draw_panel`. `main.gd` hands the scene from one screen to the next, so waves and
  storm go on. The game's name shows on the title only (David). BOT RUNS keeps its plain background.
- As little on it as most games have (David, Jan 1): CONTINUE, which shows the heroes, the one played last first; NEW GAME; SETTINGS under
  them; WHAT'S NEW small at the top; the build in fine print, in the middle and away from the round corners. An update button only when
  there is an update. Seed, app report and bot runs are under "Debug" in the settings, for [DevTools] only.
- WHAT'S NEW (David, Jan 1): everything that changed since the player last opened it, to scroll through, however many updates they
  skipped. Claude's calls: older changes stay readable under the new ones, and a new player starts with nothing unread.
- Flashes are at least 0.5 s apart, for players who can't take flicker.
- App icon (David): the F of the name in the eye of the storm, `assets/icon/` (round, square, and one color for themed icons).

## Zones with floors (Dec 22, David)

- Generation will get several zone types; the dungeon is the first. A dungeon has 1 or more
  floors, always going down, with the boss on the deepest one. Harder dungeons go deeper:
  `assets/content/dungeons.json` gives the floor range per difficulty (1 to 5; TUNE World
  "Dungeon difficulty", or an exact "Dungeon floors"), the stairs per floor (1 to 3) and how
  much each floor down adds (more enemies, and tougher ones more often).
- All floors are on the one world map (`DungeonBuilder`): the ground floor in its real place, each
  floor below as its own block of rows past everything else (`DungeonMap.floors`, zone ids 1, 2,
  3...). Nothing loads or swaps on the stairs, and other floors' enemies stand still.
- Stairs (`Stairwell`): two flights around a landing, drawn so they never read as wall
  bricks. One picture per look (`assets/sprites/stairs/`), going down on its left half and going
  up on its right. Each zone type names its look (`stairsLook` in `dungeons.json`): dungeons
  have worn grey stone (no moss: no sunlight down there); the red carpet is kept for a future castle. The same stairwell is built into both
  floors; from the middle of the landing neither end is in view, and there the hero, the
  camera and anything on the stairs move to the other floor's copy, so nothing visible changes.
  Both copies must look identical: same torch, same shading, no other torches near.
- The area title has the floor as its subtitle: Ground floor, B1, B2...
- Map: each floor is a level, drawn where it is under the ground floor. In a dungeon the full map
  has LEVEL UP / LEVEL DOWN for the levels you have been on; arrows mark discovered stairs.
- Open question, TUNE toggle: dying on a lower floor puts you back at the stairs you came down
  by (on) or at the start (off). Everything about coming back after a death is in
  `src/game/respawn.gd`, on its own because David will revisit it.
- When you die, a boss starts over: full health and shell, back at its spot, its minions gone (David,
  Dec 23; TUNE "Bosses heal when you die"). Each try is a whole fight, so you win by playing better or
  coming back stronger, not by wearing it down.
- Killed monsters stay dead in a broad region around the hero, everywhere alike, and only come back once the
  hero has left it (David, Dec 23; `Fallen`). For now 200 tiles, about 27 s of walking (TUNE World "Stay dead", with
  a switch for the old endless ones). A dungeon and all its floors are where its entrance is, so its stairs never
  bring anybody back. Closing the game doesn't either. Nobody new ever appears in view, or
  settles within 40 tiles of where one fell.
- The world seed gives the same dungeon only with the same difficulty, floors and stairs settings.

## The larger world (Dec 22, David)

- A much larger world made in layers, each reading only the ones before it, so any can grow
  without touching the others: land (height, coast, rivers, lakes), zones, difficulty, features,
  names, then the walkable tiles. All but the tiles are planned once per seed by `WorldPlanner`
  into a `WorldPlan` (16x16 tiles per cell); what there is to choose from is
  `assets/content/world.json`. Built so far: the plan and its preview (TUNE Worldgen, with all
  sizes and amounts as sliders). WALK in the preview goes into that world. A new game starts
  on its beach (David, Dec 22); TUNE Worldgen "Start on the beach" off brings back the old
  dungeon with its own outdoors, for testing. There is no starting over in the same world (David, Jan 1: no REPLAY button).
- Walking in it (David, Dec 22: it must run smoothly, everywhere must be walkable, and land you
  come back to must be the same):
  - `LandMaker` makes 32x32-tile chunks from the plan, the same in any order. Inside a chunk all
    ground is joined (stairs, fords), and neighbors agree on a way over their border, so the
    whole land is one piece without traps. How the land looks per zone is data (`walk` and
    `lands` in `world.json`).
  - Only a window of 5x5 chunks around the hero is in play (`LandWindow`, a `DungeonMap` with an
    `origin`). `LandStream` makes the next one on a background thread and `GameWorld` moves over,
    so the world's size costs nothing while playing. Never keep something for the whole world
    in per-tile arrays or textures.
  - Visited land is stored, compressed (`LandStore`, `user://worlds/<seed>-<settings>`, about 1 KB
    a chunk), with the plan. David: the generator will change between updates, and a saved world
    must not. **Raise `LandMaker.VERSION` with every change that makes different land**; new
    chunks next to land of another version are fitted to its edges.
- Continue (David, Dec 22): the title goes on where the hero left off (`SavedGame`, `game.bin` in the
  world's folder): place, also in a dungeon or in the water, hit points, arrows, stamina, look, and
  bosses beaten, which stay dead. Saved when the app is hidden, when you leave the game, when a boss
  falls and every 10 seconds; the file before the newest is kept in case that one breaks. Living enemies
  and loot on the floor are new after closing the game; killed ones stay dead. Gear is saved for all games together.
  The old dungeon start isn't saved.
- Heroes and their names (David, Dec 27 and 31): a hero is given a name when made (typed, up to 12 letters, or suggested to fit
  the race); one from before is asked for it when played again. It is saved with the look. People call the hero a stranger until they
  introduce themselves, which is an answer in the talk: the first neighbor's household, and each shopkeeper (`Acquaintances`,
  `docs/quests.md`). Whoever passes by in the street never learns it yet. Bots have no name.
- CONTINUE on the title shows the heroes (`HeroesView`; David, Dec 27 and Jan 1), the one played last first: a card for each with name, level,
  place, when they were played, and OUT OF DATE if their world is (nothing if not). A world only counts as older when it lacks something that only new worlds get: **add an entry to
  `assets/content/world_changes.json` with every such change** (`WorldAge`). DELETE on a card asks first. The hero step says
  whose world a new game costs. Moving a hero to a new world comes later.
- Old worlds (David, Dec 22): the last 5 played are kept; starting a new game deletes the ones
  played longest ago (`LandStore.forget_worlds`). TUNE Worldgen "Saved worlds to keep", 0 = all.
- Size (David, Dec 24: twice as wide): about 10 minutes to walk across, 4096 tiles, some 70 to 80 zones; TUNE
  Worldgen "World size". A typical zone takes about a minute. Fast travel comes with the waypoints, only between them.
- Whose land it is (David, Dec 24; `PeoplePlanner`, `peoples` in `world.json`): humans, elves and orcs each own one
  connected land of about a sixth of the zones; about half of all zones belong to nobody. TUNE Worldgen sets the share
  for new worlds, 0 = none. Zone names there come from the race's own words.
  - Each land has 4 to 5 towns and one capital, far from the coast where the hero wakes up. A town is a place in the
    plan (`town`, `capital`, with its own name): 72x64 tiles of level, dry, bare ground (`WorldPlan.site_of`).
  - The hero washes ashore at the edge of their own race's land. Every race has its start in every world
    (`WorldPlan.origins`), so each race has its own beach in the same world. The land is the same
    for all; difficulty counts from each start.
  - The first town is 600 to 1100 tiles on foot from the start. A road leads there from the first beach, past the first
    neighbor's (`Homestead.branch` joins the two).
  - Roads across the map (David, Dec 25): all towns are joined by one net of roads, whoever's they are, and new ones branch
    off from those there are (`PeoplePlanner.join_towns`; worlds from before get the missing ones when they are opened, stored in
    their plan). A road has its own ground, laid over the land in play (`LandMaker.lay_roads`). Over a river goes a bridge, straight
    from bank to bank (`LandMaker.bridges`, ground `bridge_*`), raised over it with a ramp on land at each end and no waves over it (David,
    Dec 26; `GroundBaker._raise_bridge`). One gets onto it at its ends only (David, Jan 2): its sides stop everybody (`DungeonMap.decks`,
    `has_rail`), the hero can hop off them, never back up, and swims under it, hidden by it; from where they can stand they duck under it. Where a waypoint is on a road, the road goes around it on all sides. Signposts (`RoadSigns`, `RoadNet`) stand where roads meet, with a line
    for each way: what one comes to first (a town, or a dungeon or fort close to the road) and the direction; also along the way
    and beside those dungeons and forts. The player's map draws the roads the hero has seen.
  - Roads reflect whose land they are in (David, Dec 26). The towns of each people are joined first, on roads that never touch
    another people's land (through nobody's only where there is hardly another way); then the peoples are joined to each other.
    Worlds from before get the roads they lack added. `RoadWear` says what state a road or bridge is in: paved with cobblestones
    and stone bridges by the capital, then half paved, then dirt and wooden bridges, then rocky with holes in the bridges (never in
    their middle) at the far end of the land. In land nobody owns roads are overgrown and nobody mends bridges: about two in three
    have fallen in or are ruins. Below those is a ford, so a broken bridge never cuts anything off (Claude's call). The numbers
    are `roadWear` in `world.json`.
  - Old roads through nobody's land (David, Dec 26: more of them, as there will be more destinations): each people is joined to
    each other one, keeping out of owned land as far as can be, and roads branch off to all forts and some of the dungeons out there
    (`roadsTo` in `world.json`). They end a little short of them, by a signpost. New worlds only.
  - Roads are for carts on wheels (David, Dec 26): no stairs on them. Each keeps to one level as long as it can, cut through
    ridges and raised over dips, with the land sloping to it on both sides (`LandMaker._grade`, `_level_road`). Where it has to change
    level it goes up a slope, one level at a time. Land stored before that stays as it is.
  - The first neighbor sends the hero there once their pet is home (quest `first_town`, see docs/quests.md; David, Dec 24): what they say is
    different in every game, the town is marked on the map, and walking in completes it for a little XP.
  - Otherwise the player's map says nothing about any of this until it is discovered: a town, or the capital, is on it with its
    name once the hero has walked in (`WorldAtlas.towns`, stored with the world), and the
    gem beside it once its waypoint is awake (David, Dec 24: beside, not instead). The debug map shows the towns, and the
    preview has a view of who owns what.
  - The hero is a stranger here (David, Dec 24): only once somebody in a town has told them whose land is whose
    (`WorldAtlas.knows_owners`, stored with the world) does the full map get a LANDS button. It colors the land already
    discovered by who owns it, and outlines all of each people's land with their name in it, but nothing of what is there (David, Dec 25). The first innkeeper they speak to tells them. TUNE Worldgen turns the button on for testing.
  - Worlds from before keep their size and have no territories.
- Set places (David, Dec 24): what is built by hand and has to be in every world is a `places` entry in `world.json`, and
  the world is planned around it. The planner picks the best spot, mends the few cells that are wrong with it and
  keeps rivers, cliffs, towns, dungeons and forts off (`WorldPlan.reserved`); the land there is made level. The first
  one is the first beach with its valley, one for each race. How a place looks still varies from world to world.
- While a new world is made, a bar shows how far it is; an existing one says "Returning to your world" (David, Dec 24).
- Edges: one or two are ocean, the rest impassable mountains. Every river ends in the ocean.
- Rivers (David, Dec 22: the first ones looked unnatural): a few rounds of running water carve
  the heights first, so streams gather down valleys into rivers that bend and widen toward the
  sea (`WorldPlan.river_curves`).
- Zones have no fixed size or shape (only a smallest and largest) and their borders follow the
  land: rivers, shores, the feet of mountains. Each has one main land that gives its character,
  a difficulty and a generated name. Later: missions; village and castle names in made-up
  local languages; biomes.
- Difficulty rises with the walk from the start, but for the odd dangerous pocket. To be
  adjusted once heroes and monsters have levels.
- Features (dungeons, forts and the places of towns now; towers, castles, ruins, mines later) are data: density per
  zone, lands they may be in, ground they like. `required` lists what every world must have and
  how far from the start; missions will rely on it. One dungeon is always near the start.
- Crossing between zones: open by default. Mountains are shut off from every other land by a
  ridge of rock, but for a few passes (`PassPlanner`, `borders` in world.json; TUNE Worldgen sets
  how far apart, 0 = open). A trail leads through each pass and the map marks the ones seen.
  Rivers and deep lakes cut through the ridge, so a swimmer can get past it. Every world is
  planned so that all land can still be walked to. Worlds from before keep their open borders.
- Zones closed until earned wait for the missions, which will open them (David, Dec 22).
- The hero starts on an ocean beach by a broken rowboat, washed ashore (`Scenery`; what stands
  where is data, `assets/content/scenery.json`). It is laid over the land in the window, not
  stored in it. More props and scenes go the same way.
- First comes a storm at sea (David, Dec 24; `Storm` with its times in `assets/ui/storm.json`, drawn by
  `StormView`): the hero in the rowboat, seen from the side, at night, in rain and lightning, thrown about by
  waves while purple and red magic tears the sky and strikes the water; a last wave, a cut to black, then the
  beach. The hero still wears whole clothes. A tap goes on to the beach, a second one skips that too. Flashes
  are never closer than half a second (flicker is dangerous to some players). TUNE Juice turns it off.
  The magic is the barrier around the land that the first mission asks about.
- Then it opens like a film (David, Dec 22; `Opening`, timing in `assets/ui/opening.json`): out of
  black, letterboxed and zoomed in on the hero lying on the beach with sword and shield dropped
  in the sand; they get up while the zone's name comes and wipes away; then the view moves back.
  A tap skips to standing. Enemies wait (`GameWorld.staged`). TUNE Juice: on/off, play it again.
  Only this camera move uses scales between whole numbers.
  Nothing draws the eye meanwhile (David, Dec 24): no trees, cliffs or sword in what the camera shows, sideways or
  upright ("view" of the shipwreck in `scenery.json`). The sword lies just outside, in sight once the view moves back.
- The beginning teaches by playing (David, Dec 23), in three steps, all built: the bare start,
  the tips and deep mud.
  - The hero wakes in torn clothes, barefoot (items, see "Inventory"), with nothing in hand. A short sword lies by a skeleton beside the wreck and stays
    until it is taken (`WashedAshore`). No bow and no SWAP yet; those are found later.
  - No rock walls stand out in the sea (David, Dec 23): you can swim out, but a current (`Cove.current`), stronger the
    farther out, carries you back until you have been through the deep mud once; after that the sea is open, also for
    who wakes up here again after a death (David, Dec 24: fine once the tutorial is done). Where the cliffs run into the
    water, half-sunken boulders, low rocks and pebbles (`Reef`, "reef" in `scenery.json`) go on through the shallows and
    thin out in the deep, to show there is no way past. Where the way out runs along the sea it keeps its cliffs.
  - On land rocks shut the beach in (`Cove`, laid over the land like a dungeon's outside; pieces and foes are
    data, "cove" in `scenery.json`). The beach is wide and has no monsters: room to learn walking. The only way
    out is a narrow gap off to one side where a stubborn crab sits half under the sand: fists bounce off, nobody
    gets past, a sword makes it jump out and scuttle off. In front of the gap lies open dry beach, eleven tiles wide
    ("landing"; David, Dec 24: it was too close to the water). Behind it lies one wide valley (David, Dec 23: a row of
    rooms between rocks felt too much like a gauntlet): trees, tall grass, rabbits, a pond, no set path. Its edges are
    cliffs behind thick woods and water. Crabs hide in a sandy hollow in the middle, come out all around whoever walks
    in and close in slowly; you can walk around them. Deep mud lies across the far end, the only way on; its banks
    wind and its rim is wide here and gone there (`wander`; David, Dec 23: not a rectangle).
    So only two things have to be passed, the stubborn crab and the mud.
    Every world has its own version of it (David, Dec 24: he wants variety, also here): one of seven kinds of valley
    (meadow, lake with an island, woods with a trail, dunes, brook, marsh, crags) with one of five kinds of beach (bare, rocky,
    grassy, tide pools, wooded), either way round, and what is in them moves about a little (`CoveDef.varied`). What
    teaches something is in all of them: the wreck, the sword, the crab in the gap, the hollow, the mud.
    The way out leads where there is land beyond it and the first home with its road has room (David, Dec 24: one
    ended at the shore, with neither); if they have none there, it is laid in another direction.
  - Both crabs also live on other beaches (`lives` in `animals.json`; David, Dec 23). A pack like that hides in a
    ring in the sand (`buried`) until the hero walks in among them.
  - Whoever is beaten there stays beaten (saved). Worlds from before keep their open beach; the
    sword is there all the same.
  - TUNE Worldgen "Start with nothing" turns the bare hands off.
  - Tips (`Tips`, data in `assets/content/tips.json`): when a move would help that the player hasn't made
    yet, the game pauses, once, and shows it: a little scene in the real engine with the player's own hero
    (`TipPlayer` plays it, `TipView` shows it), and a thumb on the button. Take the sword (after wandering off
    without it), swing, dash, spin, block (with the first shield), swap (with the second weapon, from anywhere), shoot (with the first bow in hand), stamina (in deep mud), spinning mud off. They work anywhere, not only on the beach. A change of a move changes its scene
    by itself; a test checks that every scene still shows its move.
  - Deep mud (`Mud`, ground attribute `mire`): walked into without a hop, then swum through slowly, and it eats
    stamina (`Swimming.MUD_DRAIN`). The first time ever it can't pull anyone under. Whoever comes out is covered in
    it and slower (TUNE Stamina: how much, how long) until it wears off, or a spin flings it off. Water washes it off
    too; players are to find that out alone, so no tip, hint or update note may say it (David, Dec 23). It lies in the wettest
    spots of the generated land (`deep_mud` in `world.json`); animals just wade in it.
  - The step that makes the hero offers to go without the tutorial: the opening and the beach
    stay, only the tips along the way don't come up (David, Dec 25).
  - The character screen ("Character screen" below) is behind the button with the hero's face by the minimap. The tutorial is switched on or
    off in the settings (on = it starts over). MENU keeps the testing tools.
- The first mission (David, Dec 23): the road, the neighbor, the shield, the ruins with a simple boss and a chest, the den
  behind it, and the pet that comes home with the hero.
  - Where the beach's way out opens into the land a road begins (`Homestead`, laid over the land like the cove), with a
    signpost that can be read; it only says whose home it points to. It leads to the home of somebody of the hero's own race: a farm, an elf grove or an orc
    camp (Claude's suggestion; TUNE Worldgen "Home fits the race"). Animals that attack keep off the road (TUNE).
  - Near a person, sign or chest the ATK button shows a speech bubble, a book or an open chest (icons, not words: David, Dec 24). The world stands still during a talk (`Mission`, `TalkView`).
  - The neighbor's small child waits at the signpost (David, Dec 24; `MissionChild`, drawn by `ChildSprites` from the
    parent's looks). It runs up to the hero and asks to be heard, but only the action button starts the talk, so that everybody
    learns about it; rings go out from the button. Whoever walks off hears "Over here!" and turns back by themselves. Then it leads
    them home, waits when they fall behind, and calls them back the same way when they stray (TUNE Worldgen, 6 tiles; not in a fight).
    If something is in the way it comes and gets them. At home the neighbor speaks right away.
  - Nobody there lives alone: no line may sound childless (David, Dec 24). Once the pet is home the child runs about the yard with it.
  - The hero asks about the storm out at sea. The neighbor would love to explain but can't think of anything but their
    lost pet; the hero offers to look for it. They give the hero an old shield before the trip and teach blocking on the
    spot: three soft throws to face. Whoever walks off keeps the shield.
  - Whoever has a shield already, on the arm or in the bag, gets none; the neighbor asks if they want to train instead (David, Dec 24).
    Either answer goes on. In the bag, or with both hands full, they are told to put it on first and come back.
  - The neighbor doesn't mark the ruins but the camp of a hunter about halfway there (David, Jan 1: sword, bow and magic are
    to be met early, and hard to miss). The hunter's arm was broken in the ruins, so the hero gets their bow and arrows (whoever
    has a bow keeps theirs), and cuts down the pack that hangs in the tree, which no sword reaches (`HunterCamp`). Without an enemy
    near, the shot finds the pack by itself. Then the hunter marks the ruins. The neighbor's last words name the hunter again, and in the
    few worlds without room for a camp on that way the mark is on the one by the town road (David, Jan 2: the start directs to the hunter). Whoever walks off keeps the bow, and whoever finds the ruins
    alone can go on without the hunter. Worlds from before get the camp too; where the ruins are marked already they stay the goal.
  - Whoever gives a mission and knows the place marks it on the map (David: a rule for all missions).
  - The list of quests (David, Dec 24; `QuestsView`): what was done, what comes next, how it ended. One quest is tracked, and both
    maps show where that one goes on, if the hero knows: a red X on a place to go to, a green "!" where it can be turned in (also over that
    person's head). While that place is off the minimap, an arrow in the color of its mark points there from the edge (David, Dec 24). So the X on the ruins goes away once the pet is found, and the "!" shows its home. Later, people with
    a quest to give get a yellow "?". Claude's suggestions: a new quest is tracked by itself if no other is, the
    player can track none, and the neighbor's home keeps its house on the map.
  - Missions are data (David, Dec 24: later they are to be generated): stages, goals and talks as graphs, with fixed lists of
    conditions and effects, checked so that none can get stuck. See `docs/quests.md`.
  - Every new game tells it differently (David: "a lot of variety"): written pieces picked by the world's seed
    (`MissionBook`, `assets/content/first_mission.json`): who it is, their temper, the pet, how it got lost, the
    ruins, and what they believe the storm is. **Beliefs are guesses, differ, and may be wrong**; new ones must
    never settle what the storm really is.
  - The storm is new (David, Dec 24): it began some years ago, in one night. Nobody says how many
    (David, Dec 25: it must not tie us down), only that it is recent. No legends, rhymes or family stories
    about it; everybody remembers the time before.
  - The ruins lie a trip away (David, Dec 24: "further away but in the same zone"; Claude picked the distance): about 180
    tiles from the home in the home's zone, some 30 to 35 seconds on foot, with a way there on dry land. Home, road and ruins
    stay free of attackers, the land between is ordinary easy land. Where a zone has no such place they are nearer.
    Worlds already started keep theirs.
  - The ruins (`Rescue`, drawn by `PetLook`): a stone guardian, slow and with a long windup, so dodging or blocking is
    enough. Beaten, it falls to pieces block by block into its rubble (`CrumbleLook`, `crumbles` in enemies.json), and
    throws out, clear of it (David, Dec 24), a treasure chest with the first armor, a padded tunic (10 defense; `armors.json`), and
    the key to the den, a stone house behind it (kind "den" in `homes.json`). Tunic, key and defense are Claude's choice.
  - The guardian sits there like a statue (David, Dec 24), its eyes dark, and gets up once the hero is within 6 tiles and can see it; only then
    does its name come up. Until it is up nobody can hurt it or be hurt; a blow or an arrow wakes it. Left alone it sits down again (`sits` in enemies.json works for any enemy).
  - Chests (David, Jan 2; `Chest`, `ChestView`): nothing is taken by itself. An open chest shows everything in it; a tap on a thing opens the closer
    look with what it does and its story, arrows to the others and TAKE, or TAKE ALL takes the lot. No talk follows. What is left behind waits in it:
    players may make their own mistakes. Only in the tutorial's first chest (`chest_lesson.json`) everything has to be taken; who skips that
    lesson may leave things (Claude's call). So far this is the only chest that opens.
  - The chest also holds a willow wand, and ice keeps the den's gate shut (David, Jan 1: everybody meets magic before the first town; a wand is the
    first magic weapon, and Fire Bolt the spell everybody has). Three Fire Bolts melt it, and they find it by themselves; then the key opens the
    gate. Anything else only chips it, and it grows back (`DenIce`). The ice is there from the start, so the hero sees what the wand is for
    before they have it. Whoever owns a staff or wand keeps theirs and finds none; without any magic steel gets through in the end, so nobody
    is stuck. The wand usually lands in the bag, as sword and bow are carried: the lesson about the inventory is about it, and comes again on
    each visit to the ice until it is carried. What the hero thinks there (words at their feet) says what to do, also without the tutorial, and never where
    the ice comes from. Worlds where the chest was opened before have no ice.
  - Whoever walks past all that meets bow and magic on the way to the first big town, or there at the latest (David, Jan 1: very
    difficult to skip accidentally). Beside the town road, some 30 to 80 tiles after the way from the first home joins it, the same hunter
    camps for a hero without a bow (`HunterCamp`; they move only while nobody sees it, and the ruins stay the goal of whoever took on
    the quest). Further on a carter's cart is frozen to the ground (`CartStop`): they give a willow wand to whoever has no magic, and fire
    frees the cart (15 XP). The ice is the den's (`DenIce`), but steel never gets through. Both stand near the road, with open land around
    them, where whoever walks by has them on the screen (12 tiles across, 6 up; the bots walked past half of the hunters before), and they call out from 13 tiles away, at the screen's edge if they are out of sight.
    The hunter is there from the start for whoever said no or was never asked, and at the ruins for whoever goes to look for the pet (`Homestead.find_road_stops`), also in worlds from before.
    Then the carter asks for help with their ox, a side quest (David, Jan 2; `StrayOx`, `quests/carters_ox.json`): it stands in a grove off the road
    with four slimes in a ring around it that jump at it, until the hero comes near; then they turn on the hero, two at a time (bots at level 1 kept dying to all four; the carter also heals the hero before they go). Its bell and its lowing
    lead there, it can't be hurt, and once it is free it follows the hero back to the cart. Claude's calls: the map turns to it at once, 30 XP, no is an answer.
    In town the hunter, then the carter, walk up to whoever still lacks a bow or magic and give them theirs (`TownCaller`). No is an
    answer; they ask again on the next visit. Whoever has their own gets no second one. A world without a first neighbor has none of this.
  - Once the guardian is beaten the pet calls from the den in its own voice and rattles the gate, every 5 seconds and every 3 when the
    hero walks away, until the gate is open (David, Dec 24: his daughter nearly left without opening it). The words stay at the
    screen's edge if the gate is out of sight.
  - Whoever dies while the errand is under way (from hearing about the pet until it is over) wakes up healed in the neighbor's bed, not on the beach, as long as no waypoint is awake:
    the neighbor found them and brought them back, and says so in other words each time, or with the pet, that it stayed beside them (David, Dec 24:
    "a unique case"). They stay by the bed until the hero is on their way (`Recovery`). In a dungeon you still wake by its stairs.
  - Pots stand about the ruins (David, Dec 24). `Pots`: any prop with `breaks` in scenery.json breaks at one blow of anything and can hold what the hero
    lacks, here hearts: likelier the more they are hurt, none in full health. They are whole again once the hero has been far away, as after a death.
  - The pet is on edge: it warns, charges, bonks into the shield and sees stars, then comes closer slowly, smells the hero, and
    hearts appear (David). Without a shield it runs the hero over, which doesn't hurt, and is tired after three runs, so
    nobody gets stuck. It wades, swims and goes through grass like any animal. It can't be hurt, and follows the hero home from then on, also after a death or a saved game.
  - Back home the neighbor thanks the hero (experience, wounds healed, a shield if they have none) and at last tells what
    they know about the storm: still only their belief.
  - Its tone is serious (David, Dec 23): the first neighbor sets the tone of the world and the stakes. A land shut in by a
    storm that has taken somebody from everyone; plain words, grief and warmth, no jokes. Funny characters come later.
  - Worlds from before have no road; the rare new one where none fits goes without.
- **All buildings have real space inside** (David, Dec 23): like the fort, what you see from outside is what fits inside, with
  proper room for basic furniture. A home (`HomeSite`, a `FortSite` of one storey) is walked into through its door and
  shows its rooms with the walls cut open. `assets/content/homes.json` (`HomeDef`) has for each kind (farmhouse, hollow
  tree, longhouse) the picture from outside, its walls, and at least three ground plans with furniture; the world's
  seed picks one. A new plan keeps the size, door and windows of the picture; tests check that nothing is shut off.
- Hero poses outside the walk cycle (lying, sitting, crouching) are recipes in
  `assets/characters/poses.json` put together from any look's own frames (`HeroPoses`). "lie" is
  meant to be reused for death, with blood layered on.
- Ocean waves (`ShoreWaves`, David, Dec 22): along ocean beaches the water draws back a tile or
  two, showing wet sand, and washes in shallow with foam, slightly out of step along the coast.
  Drawn in the ground's shader from a per-cell distance to the shoreline made with each window.
  Only a look: where you wade or swim doesn't change. `Surf` times the sounds to the wave at the
  nearest beach. TUNE Juice: on/off, seconds per wave. Lakes, rivers and pools cut off from the sea have none.
- The map must never show unvisited zones or their borders; a debug warp shows all zones and
  teleports to the one tapped.
- Full-screen maps: drag to look around, pinch to zoom, out to everything discovered. Nothing on
  them says where the world ends: one color for all that is unknown, no outline along the rim,
  and panning stops at what is known (David, Dec 22).
- The map of a larger world (`LandMap`, fed by `WorldAtlas`, stored with the world): land seen,
  plus the name of zones the hero has been in and the stretches of their borders they have seen
  (David, Dec 22: a whole outline gives the world away). For the same reason a name stands amid
  the seen part and zooming out stops at what was seen. Zone names come in once
  zoomed in far enough. The debug map (testing, on by default; a button on the full map turns it
  on and off) shows the whole plan. A tap goes there, or asks where to when the zone has
  features: that spot or any of them, whatever their kind (David, Dec 22). Turn its default off
  for real play. Coming to another zone shows its name.
- Dungeons (`DungeonSite`): near each planned spot a rocky hill with an arched cave mouth is laid
  over the land, only where it closes no way off. Inside is a hall with stairs down; the floors
  (B1 and deeper, more in harder zones, boss at the bottom) are a map of their own. The switch
  happens halfway down the stairs, where neither end is in view, so nothing loads and nothing
  shows. The land and every dungeon stay as they were left (`Place`) until the game closes (beaten bosses for good; other killed monsters until the hero goes far away); a
  dungeon's floors and what was seen of them are stored with the world, its enemies aren't yet.
  Entrances the hero has seen are marked on the map with an arch. In a dungeon the full map's
  LEVEL UP goes on from the ground floor (the hall) to the map of the whole land, with the hero at
  the entrance (David, Dec 22).
- Mountain dungeons (`MountainSite`, David, Dec 22): a feature of its own in mountains and hills,
  besides the plain ones. A mountain with 2 to 4 raw cave mouths, no windows and no fitted stone,
  some of them in its west or east side (kept short, so they look like the others). They all lead
  into one ground floor with enemies and the stairs down; below it goes on like any dungeon. Every
  mouth is marked on the map once seen. Density in TUNE Worldgen; worlds planned before keep
  theirs. A dungeon can have several mouths facing any way (`DungeonSite.mouths`), which other
  features can use. Not yet: caves up on a ledge.
- Forts (`FortPlan`, `FortSite`, David, Dec 22): built for defence and nothing else; a castle, much
  more lavish, comes later. A fort stands by itself on any land but mountains. It is laid out from
  the seed like something built from blocks ("think like it's built in Minecraft"): what you see
  from outside is exactly what fits inside. Different every time: its size, how wide, deep and high
  each tower is, timber roofs, the keep, the balcony, where the rooms are and what is in them. One
  gate, solid wall all round. Barracks, weapon rooms, a kitchen by the hall, smithy, workshop, guard
  room; racks everywhere, catapults on the roofs and in front. Pieces, rooms and sizes are data
  (`assets/content/fort.json`).
  Stairs turn round the inside of the towers, one flight a storey; doors lead out onto the roofs of
  the rooms, which are the wall walks. Every storey is a map of its own over the same land, and the
  hero changes to it halfway up a flight. From up there the land below is still in view. Windows and
  arrow slits let daylight fall in and give a narrow view out. Walls and roofs in
  front of the hero, of houses too, disappear around them (David, Dec 27 and Jan 2), so that the open ground behind, and who is
  there, can be seen; rooms keep their roofs (`FortLook.see_through`; TUNE: how much of the walls stays, how far around). The basement is an ordinary dungeon with the boss (for now: a reason to climb the towers
  comes later). Density in TUNE Worldgen; worlds planned before keep what they had.
- Waypoints (`WaypointSites`, `Waypoints`, `WaypointLook`, `TravelView`; David, Dec 24): an old stone with a gem, one in the
  middle of every town's square and one in every other zone. It sleeps until the hero comes close, then it stays awake for
  good. At one that is awake the action button shows a gem and opens the list of all the others awake, nearest first,
  with a map; the hero dissolves into light and comes together there. Fast travel is only between waypoints. The world
  stands still meanwhile, and the light swells and fades slowly, never a flash. Neither map nor list tells of one that
  still sleeps. After dying in the open the hero comes to at the nearest one awake, before there is any at the beach
  or, during the first errand, in the neighbor's bed (David, Dec 24).
  Their places follow from the plan and the land, so worlds planned before have them too; the first ruins have theirs
  within 30 tiles or so. TUNE World: wake at waypoints, list opens by itself (off).
- Finding things gives XP once (`Discoveries`; David, Dec 24): a new zone, dungeon, fort or town, more where it is more
  dangerous. The amounts are data (`world.json`: `discovery`, `xp` of a feature), TUNE scales them. The zone the hero
  starts in gives none, nor does what an older saved game had seen already.
- Steps left: more missions (the first has begun, see above) and closed zones. The easy zones hold animals (see "Animals"); monsters
  picked by difficulty for the harder ones wait: David wants to design them at length first.
- David adds content through Claude for now; everything being data keeps player-made zones possible.

## Towns (Dec 24, David)

- A town is 6 to 8 houses around a square. Whoever sells something uses their home as the shop. People sleep on a second
  floor or in a back room, and every town has an inn with a guest or two. Every house has real space inside that matches
  its outside. Pictures approved by David ("Looks really good").
- Three looks: human (timber houses, cobble), elf (hollow trees, a grove), orc (hides and poles behind a palisade).
- As built (`TownSite`, data in `towns.json`, houses in `homes.json`): an inn, four shops and two or three homes around the
  square. All doors face south. The world's seed picks who lives where, the furniture's variant, gardens and trees. A street
  leads in from the middle of each side, always at the same place, because roads and waypoints of the land rely on it.
- Towns are laid out differently too (David, Dec 24): six ground plans per people (`plans`), dealt out in turn like the looks
  and mirrored half the time. The inn heads the square, stands at its side or by the south gate; there is a terrace of four
  shops, a long row, a crescent, and for orcs a ring around the square.
- Every town looks different (David, Dec 24): each people has six looks (`looks` in `towns.json`), enough for five towns
  and a capital, dealt out in turn from a start the seed picks. A look has its own roof or crown colors, paving, square,
  trees and gardens, and may be crooked, or have a wall or not. What stands on the square always leaves the waypoint free.
- Kept free for later: the middle of the square (`TownSite.heart`, 7x7 tiles) for a waypoint, and a round stone floor
  in the inn (`stash()`) for the magic stash.
- Tiny bits of character (David: "a wide variety"): every shop has a sign with its own name, every way in a sign with the
  town's name and what it is known for ("Origin of hogmead"). Whoever has to do with that brings it up: the innkeeper their
  signature drink. All of it is words that combine in `town_tales.json`; more can be added there without code.
- Townsfolk (`Townsfolk`): shopkeepers behind the counter, guests and families at home, others stroll, children run.
  Speak to them with the action button. Nothing fierce comes into a town.
- Not yet: gold, buying and selling, the stash.

## Names of places (Dec 25, David)

- Every dungeon and fort of the larger world has a name, like the towns ("Fernglen Crypt", "Fort Goldmead"): `PlaceNames`
  makes them from the words of their land and the patterns in `world.json`, out of the world's seed, so older worlds have them too.
  It is the title on every floor (with the floor under it), when one is found, and on both maps (on the world map from close up).

## Food and drink (Dec 24, David)

- Hogmead and the like give back a few hearts in the wild; too much of it sways the screen for a while. Other foods too;
  "start with some fun ideas and we can expand later". They are data (`foods.json`, `Provisions`).
- So far (Claude's picks): the inn's brew (2 hearts, at once), the food shop's pie (3, over 6 s), the herbalist's tea (1, full
  stamina, sobers up), the hunter's jerky (2, over 2 s), the smith's anvil biscuit (1). Each town has its own name for them; one
  known for its drink or dish hands out that.
- Until there is gold, shopkeepers give one to whoever speaks to them, up to 2 of a kind and 8 in all (Claude's calls).
- A button eats: in the place of SWAP until there is something to swap, then above it. Both are in line with the outer edge of
  the attack button (David, Dec 24), SWAP with the white arrows around it (David, Jan 1). It always opens a big panel to pick from, a row each with name and what it does, and that stays
  until something is eaten, the button is touched again or the hero attacks (David, Dec 25: eating by accident was too easy). What a
  bite did shows over the hero: the food, rising pluses, "+2 HEALTH", "+ STAMINA", "- TIPSY". Buying gets its own screen, with gold. 1.5 s between bites.
- One drink does nothing. From the second within 45 s on the view sways and the feet stray; it wears off by itself.
  TUNE Movement: how much it sways, 0 = not at all.

## Map (Dec 22, David)

- A minimap in the top right corner shows the land around the hero; tapping it opens a
  full-screen world map (game paused) that you drag to look around. CLOSE, Android back or M
  closes it. TUNE World has the minimap on/off and size, and the zoom of both maps. In a house both show the storey the hero is
  on, as large as fits (David, Dec 26).
- Both show only what has been discovered (`WorldChart`, fed by `Sight`; one map pixel per tile).
- Both show the place the hero is in, never two at once (David, Dec 22). Outside: only the surface,
  with an arch at each entrance found. In a dungeon: only its inside, with a bright arch at the way
  out once found. On the full map a tap beside the dungeon goes to the surface, and a tap on an arch
  there shows what was explored of that dungeon, from anywhere.
- A boss you have met gets a red horned face, a grey skull once beaten.
- Zones you have entered show their name, the area title in `assets/ui/moments.json`.
- Discovery lasts as long as the world does; in the larger world it is stored with it.
- TUNE, GEAR and LOG fold into a MENU button left of the minimap.

## Controls (experimental, being tuned)

- The dungeon fills the screen; the camera follows the hero in every direction.
- Movement thumb (left by default): touch anywhere and drag; the offset from where the
  thumb landed sets direction and speed ("drag" steering). "Point" and "trackpad"
  steering remain as alternatives in the tuning panel.
- A see-through joystick shows that one spot is enough (David, Dec 24: his children dragged across the whole screen): faint in its
  corner, then around the spot where the thumb lands, with a knob that follows the thumb up to the rim, where the hero is at full
  speed. Touching anywhere still steers. TUNE Steering turns it off.
- Attack thumb (right by default): an attack button floating in the bottom corner.
  Pressing never interrupts movement. Left-handed mode mirrors it.
- Auto-aim is on by default: attacks swing at the nearest enemy in reach.
- Attack variety (prototype, every gesture has a TUNE toggle or slider): tap ATK swings;
  holding it charges through the weapon's levels (sword: wide swing, spin, shockwave) and
  releasing fires that move; swiping off ATK dash-attacks that way (auto-aim bends it toward
  a nearby enemy); two quick taps with the steering thumb dash where you steer. Dashes
  can't be hurt mid-dash, share a cooldown and cost stamina.
- Skills (later) are tied to the hero's class and run on cooldowns that progression shortens.
  Auto-aim stays the default so the controls never feel like a barrier.
- Gear screen (GEAR button, dev-only): lists each slot (head, body, hands, feet: empty for now;
  right hand weapon, left hand shield, quiver), switches between the data's weapon, shield and
  arrow variants,
  and has up/down arrows for their properties (element, AoE radius, charge levels, charge time;
  block arc, block bounce). Picks and tweaks are saved on the device; Reset gear restores data.
- Shields are data too (`assets/content/shields.json`): sprite, block arc and bounce.
- Weapon moves are data (`assets/content/weapons.json`): sprites and palette, grip, the basic
  swing, the charged move per level and the dash strike, scaled from the TUNE attack values.
  Each weapon sets its element (none, electric, fire, ice), AoE radius, charge time per level
  and how many levels it reaches (some stop at 2). The sword flashes at each level; at full
  charge an elemental blade crackles, burns or frosts, and releasing it sends out that
  element's area attack (electric stuns, fire burns for extra damage, ice freezes).
- Elemental status looks are fitted to each enemy's outline and size (`src/view/status_fx.gd`),
  so they work on any enemy shape: a burning enemy is engulfed in flames (see-through over
  its body) and takes 1 damage a second; a frozen one sits inside see-through ice
  that follows its outline in angular, gem-like facets; a stunned one has lightning wrapping around it. Ice puts out fire.
  Piercing arrows (any quiver with pierce) make every enemy they hit bleed: gashes that
  spurt and drip, a pool under it, 1 damage per second, alongside any element. Durations are
  TUNE sliders ("Elements": burn 3 s, freeze 2.5 s, stun 1 s, bleed 3 s by default).
- Two-handed weapons (bow, longsword) leave no hand for the shield. The longsword's benefit
  is reach: its swings and charged moves go farther (`reach` in the weapon data).
- Ranged weapons (bow): tap ATK to shoot on release, hold to draw (2 levels). Auto-aim locks
  the nearest enemy inside the bow's aim cone around where you steer; a swipe off ATK aims
  the shot instead of dashing. Level 1 flies faster with more damage and kick; level 2 with
  elemental arrows bursts into the element's area attack where it lands. The bow sets arrow
  speed, momentum (knockback), range, aim cone and charge speed; the arrows
  (`assets/content/arrows.json`, the Quiver slot) carry element, burst radius, pierce and
  damage.
- Any two weapons (Jan 1, David; before, one place was for a sword or staff and one for a bow): sword, bow, staff and wand in
  any pair, also two of a kind (Claude's call). A SWAP button above ATK (showing the other weapon; Q on a keyboard) switches between
  them; attacks wait out TUNE "Weapon swap time" (0.25 s) and any charge is dropped. Claude's calls:
  - The one shield goes along and is up whenever the weapon in hand leaves a hand for it: swords but the longsword, wands, fists.
  - A find goes in an empty place, and what is in hand stays there. With two carried it goes in the bag; equipping it asks which
    one makes room, dropping it on a place in the inventory answers that. Dragging one place onto the other trades them.
  - Games saved before keep what they had: the sword or staff is weapon 1, the bow weapon 2 (`Equipment.hands_of`).
- Magic, a first version to try out (Dec 31, David; to be revamped): a staff or a wand (`type: magic` in `weapons.json`)
  is one of the two weapons. A staff has four spell slots and
  takes both hands; a wand has two and leaves one for the shield. Hold ATK and a wheel opens with the spells around the
  button, each a pizza slice in the spell's color, in a fan from the side toward the middle of the screen over the top,
  where the thumb doesn't cover them, and the button shrinks away under it. A spell is grey until it can be cast again
  (David). Flick toward one to cast it, slide back to the middle to cast none, and tap to cast the last one again (never
  a ward). No charging: a long press is for the wheel (David). The world runs slower while the wheel is open, for a moment
  only (TUNE). Spells aim by themselves and are data (`assets/content/spells.json`, rules in `src/game/magic.gd`): Fire
  Bolt bursts and burns, Lightning jumps between enemies, Frost Ring freezes those around, and a Ward takes a set number
  of hits (TUNE, 3) before it shatters (David). Everybody has Fire Bolt, the others are learned in the magic tree ("Skill trees") or from
  scrolls ("Spell book and scrolls"), and put on the wheel on the Spells tab. Staffs can't be found yet: TUNE
  "Magic" hands them out. Spells cost mana, which comes back by itself: a blue bar right under the health, only with a
  staff or wand in hand, so that nobody takes it for stamina. It comes back slowly (TUNE, 1.5 of 100 a second); in a fight
  enemies drop blue bottles with 25 of it, 3 times as often as hearts (TUNE) and oftener the less is left (David, Dec 31). TUNE has a cooldown per spell instead.
  Poses `magic...` of `scripts/screenshot.sh`.
- Quiver: holds TUNE "Quiver size" arrows (20); every shot spends one, an empty bow can't draw
  and its count under the stamina bar blinks (TUNE toggle: empty quiver swaps to the other weapon, off).
  It refills on respawn. Arrow types are still picked on the gear screen; switching types in
  play comes later. Limited arrows are the ranged nerf: melee stays the main way to fight.
- Drops (Dec 19, David): beaten enemies sometimes drop a heart (+1 HP) or an arrow bundle (+4),
  rarely on purpose. Each enemy's `drops {chance, rolls}` in `assets/content/enemies.json` sets
  its rate; big ones roll more than once (brute 3, boss 6). Nothing drops that the hero has no
  room for, and the lower they are the likelier a drop and that kind (`src/game/loot.gd`; TUNE
  "Drop rate" and "Drop need boost": 1 doubles the chance when nearly out). Pickups
  (`assets/content/pickups.json`) pop out of the body in arcs, bounce to a stop, bob and glint,
  are collected by walking over them (only with room for them), and blink then fade after TUNE
  "Pickups fade after" (15 s). `scripts/balance.sh drops` simulates drop frequency per enemy and play
  style (`tools/balance_drops.gd`).
- Empty slots (Dec 19, David): both weapon places, the shield and the arrows can each be empty. An
  empty hand is Fists (`type: unarmed` in weapons.json): a short jab that can't charge
  and does TUNE "Punch damage" (0.34 of a hit; fractions add up per enemy). The SWAP button
  shows with two weapons, or with a single one that can run out (bow, staff, wand): then it shows a fist. No
  arrows equipped: the bow can't shoot and the quiver reads NONE.
  The arms are their own pieces (`arms` in `assets/characters/parts.json`: each arm's pixels
  and shoulder per direction). A punch lifts the punching arm out of the body sprite (the gap
  gets an outline) and draws it reaching from the shoulder to the target and back: a short
  sleeve, the bare forearm and a fist in the hero's skin colors, with speed lines; behind the
  body when punching up the screen. Facing down or up it uses the arm on the target's side.
  `--pose=punch_45 --face=right` stages it.
- The ATK button shows the weapon in use (fists in the hero's skin colors). A swap animates
  (0.35 s): ATK and SWAP spin around each other and trade places (David's pick, Dec 19); TUNE
  "Swap animation: buttons trade places" off makes both flip over like coins instead.
  `--pose=swap_flip_40|swap_trade_50` (share of the animation) stages it.

## Shield and weight

- The shield always faces where the player is steering and blocks hits from that arc. It is
  drawn in the hero's left hand and the sword in the right, on their own sides for every
  facing. While an attack charges, the shield hangs at the side and blocks nothing.
- Bodies trade momentum when they bump (impulse along the contact normal, split by
  inverse mass), player-vs-enemy and enemy-vs-enemy. Heavier things win: the player
  shoves light enemies aside, heavy
  chargers knock the player back, immovable enemies make the player rebound.
- Touching an enemy always hurts and throws the player back (David, Dec 18: otherwise the
  shield adds nothing). A shield block turns it into a harmless bounce: the enemy is shoved
  away and the player only gets a small push. Clinging pips and fusing exploders never hurt
  by touch; dashing passes through safely. TUNE: "Touching enemies always hurts" (off = the
  old rule, only above the aggression speed) and "Touch knockback".
- Stamina (Dec 18, David): a bar under the health bar (top left, HP shown inside it). Every
  shield block and every charge-up spend it (charging drains per second held, so longer
  charges cost more; a bow's draw counts), and so does every dash (David and Levi, Jan 2: stamina didn't hold
  anybody back; 25 of 100, and it refills at 25 a second instead of 40); plain swings are free. It refills after a short
  pause with nothing spent. Running dry makes the hero tired: sweat drops and panting, slower
  movement, the shield swung out to the side (blocks nothing), no charging, no dashing (TUNE toggle), and a longer
  pause before refilling; tired lasts until the bar is back to "Tired until" (full by
  default). All numbers are TUNE "Stamina" sliders (`src/game/stamina.gd`); open question
  toggle: running dry mid-charge releases the move reached (on) or fizzles.
- Enemy mass, size (radius and sprite scale) and immovability are content data in
  `assets/content/enemies.json`.

## XP and levels (Dec 22, David)

- Beaten enemies and animals give XP (`xp` in their data, about their hit points plus how dangerous
  they are); enough of it is a new level. All of it is `Leveling`: level, XP toward the next one,
  and all XP ever earned, kept apart so that death can later take back what was earned since a
  checkpoint without ever costing a level. Saved with the game; a new game starts at 1.
- Pace (David: 15 to 20 hours for a playthrough, quick early levels and slower later ones): level n
  takes 30 x n^1.5 XP, 50 levels at most. A first guess until zones and enemies have levels; TUNE
  "Levels" has it all as sliders.
- A new level is a moment: light around the hero, a sound, a short zoom, "Level 5" in large letters.
  It waits for a boss's death or another title to be over. HUD: "LV 5" and a thin bar under stamina.
- Open questions, TUNE toggles: a new level fills health and stamina (on); animals that only
  run away give XP (on, very little).
- Points (`HeroStats`, `assets/content/stats.json`): 2 for each level, placed freely into health (+1 hit
  point each), stamina (+10), mana (+5), speed (+2%), melee, ranged and magic (+10% damage each, fists are melee, burns are
  magic) and critical hits (+3% chance of double damage); 20 in one at most. Magic also makes wind push harder, and the ward takes one
  more hit at 10 and at 20 points. Damage adds up in fractions on each
  enemy, so every point counts. TUNE Levels: points per level, how much one does, critical damage.
- They are spent on the stats tab of the character screen (`StatsView`), also behind the gold button under the bars. Points placed can be taken back until the screen is closed. Later: undone for gold
  (TUNE has a button that takes all back for now).

## Spell book and scrolls (Jan 2, David)

- Lightning, Ward, Frost Ring and Gale stay in the magic tree; every further spell is taught by a scroll (`Scrolls`, `scroll` in `spells.json`). So
  the tree makes a mage strong and exploring gives them more to choose from. Found spells are different, not better.
- A scroll asks for a level and maybe for skills of the trees. It waits on the Spells tab until the hero has it all; learning costs no points and uses it up.
- The Spells tab (`SpellbookView`): the wheel as in a fight (touch a slice, then a spell), the spell book with the spells the hero knows, and the
  scrolls. What they don't know and have no scroll of isn't shown (David). The tab is there from the first staff, wand or scroll on.
- Until chests can be opened everywhere, each boss leaves a scroll the hero doesn't have, others seldom (TUNE), none more than 5 levels too high and only for
  heroes with a staff or wand. Scrolls don't fade.
- The first four: Ice Lance (level 3), Flame Ring (5), Static Field (7, Lightning) and Vortex (9, Gale), which pulls enemies together where most of them are.
- A play button shows the video of the spell in the slice picked, and of a scroll's before it is learned.
- Later: more spells (a wall, healing, a helper). Poses `spells`, `spells=wand`, `new`, `all`, `look`, and `magic_vortex` and the like.

## Character screen (Jan 1, David)

- One screen (`HeroBook`) with five tabs: items (the inventory), skills, spells, stats, quests. The tabs are at the bottom held upright and on the left
  sideways. It opens where it was left; the gold buttons under the bars open their tab. Each tab works alike: tap something, read about it in
  the box, press the one gold button. All tabs have the same size, so nothing jumps.
- A number on a tab says how many points wait to be spent, until the player has looked (Claude's call); it comes back with new ones.
- Stats: level and XP on top, the points below, the settings behind the gear. Quests: those going on and done, TRACK, and SHOW MAP.
- Every move gets a video behind a play button, to watch before it is learned (David). What everybody can do from the start is in the trees as
  well, as basics under each tree. The videos are the tutorial's tips (`of` in `tips.json`), so there is no menu of videos. Deep mud's is at Stamina.
  None for passives. In a scene the hero knows only the skills it names (`learned`), and has its `spells` in the slots; `asked` tips never come up by themselves.
- Eight stats (David, Jan 1: "a way to improve magic passively"): Mana, Melee, Ranged and Magic came, Damage and Blocking went. Stats say how much and how
  strong, skills say how you fight; so the passive Deep Well (more mana) became Mana Hunger (mana for each enemy beaten). Heroes saved before got their
  points back once (`HeroStats.EDITION`). The draft had +4% damage a point; bots beat the first boss a third less often with it (44 of 288 tries, 69 before),
  so it stayed at +10% (59). Bots don't fight with magic yet, so its numbers are not tested.
- Poses `hero_menu`, `points`, `skills=...`, `inventory=...`, `home=trip_quests`, `home=trip_show`.

## Skill trees (Jan 1, David)

- Melee, ranged and magic each have a tree of skills, moved through as the hero levels (`Skills`, data in
  `assets/content/skills.json`). Attacks needn't work alike in every path: no wheel or charge for all. Nobody can fill all the trees:
  specialists get the spectacular skills, mixers more answers.
- Two kinds of points: each level gives 2 for stats, as before, and 1 for skills (TUNE "Skills"). Heroes from before have one
  waiting for each level they reached.
- A tree: ten skills in five tiers, costing 1 to 5, and four passives with three upgrades, costing 1, 2 and 3. The tiers open at 0, 3,
  8, 15 and 24 points spent in that tree, passives included. A few skills also need one further down.
- Built: tiers 1 and 2, and all passives (tier 2 asks for 3 points and tier 1 has only 2 skills). The rest is shown and can't be learned
  yet (`later` follows from the tier). On top is a master's signature move (David: no practice, a quest; no respec after it).
- Melee: every third quick swing in a row and a swing right after a block hit twice as hard (gold; both at once: three times); a dash
  that kills readies the next; the Shockwave, which then every sword has as its third charge.
- Ranged: a power shot is three arrows for the price of one, a shot right out of a dash is fully drawn, a flicked shot nails enemies to the
  ground, a full draw goes through everybody and makes them bleed.
- Magic: Lightning, Ward, Frost Ring and Gale (blows enemies and shots away, unharmed, and carries fire on). Fire Bolt is free for
  everybody (David). A new spell goes into the first empty slot; the wheel only has what is known.
- The screen (`SkillsView`; David picked it from mock-ups): one tree a page, no scrolling, a bar in the middle that fills and opens the tiers, lines only
  where a skill needs another. Touching a locked one lights its path and says what is missing. What was learned last can be undone until the screen
  is closed. Points kept for something dearer don't nag: the gold button comes back with the next one.
- First opening (David, Jan 1: the choice comes early, but after trying all three): with a point to spend, once the hero has used a sword, a bow
  and magic (`Skills.used`) and it is quiet, a lesson on the real screens leads to the trees and leaves the player there to choose
  (`Tips.SKILL`, `skill_lesson.json`). In the first mission that is the walk home with the pet. At level 4 it comes anyway and says which weapon is
  still missing. Until then the gold button doesn't point there; the screen itself is never locked.
- Until the hero leaves the first town they come to after learning something, every skill that no other stands on can be undone for free (UNDO).
- Dev tools only: DEV on that screen sets the level (its stat and skill points come with it; what was spent stays unless the level
  gives fewer, then that kind comes back whole) and clears the trees (David).
- Later: respec for gold in town, tiers 3 to 5, the masters. Poses `skills=...`, `skill_...` of `scripts/screenshot.sh`.

## Balance (Dec 23, David)

- Judged by many simulated runs, not by feeling alone. Targets that "feel right for now", for an average player in a
  zone at their level: a normal enemy takes 3 to 6 seconds, a group costs about a third of the health, a
  boss takes 2 to 4 tries, a level about once per 10 minutes at first, every 30 to 60 minutes later.
- Bots have a goal (find a dungeon, beat its boss) and a time limit. Without signs on where to go they
  wander like a person would; how long they need says something about the world too.
- Nobody should need to grind much (David, Dec 23). When something is too hard, there should be something better to
  do that makes you stronger: small missions first, then exploring. Bots choose in that order and grind
  only when exploring is too hard as well, so the runs show where the game leaves nothing but grinding.
- David can watch any recorded run in real time on his phone.
- Every future feature logs enough that bot runs can be evaluated. Later the same log could show
  how real players do, all together; that isn't built.

## Animals

- The easy zones (difficulty 1 to 4) are home to 18 kinds of normal animals (David, Dec 22:
  "Build them all!"), later zones get tougher things. Three tempers: shy ones run (rabbit, field
  mouse, deer, grouse, shore crab, frog), others fight back when bothered (buck, mountain goat,
  badger, goose, wild boar, wild horse, bees), and some attack (wolf, snake, bear, mountain lion,
  hawk). The nearer the start, the more harmless; wolf packs, mountain lions and the rare bear
  only at difficulty 4.
- All data: `assets/content/animals.json` (its `notes` explain every key), pictures in
  `assets/sprites/animals/`, sounds in `assets/audio/animals.json`. The rules are `Wildlife`
  (what they do) and `Habitat` (who lives where: land, ground, near water or a ledge, difficulty).
- Every attack has a tell: antlers down, a hiss, a rattle, a rearing bear, a "!" above those that warn.
- Boar, buck, goat, badger and goose warn from afar and attack only up close (David, Dec 23: "If you back
  away they stop deciding to charge you"): a yellow "!" within `sees`, for as long as you stay there; a red one within
  `attacks`, inside it, and after 0.7 s they go for you. Backing out of that range stops them, even as they
  get ready to charge. One you hit fights on for 5 s after the last blow. TUNE Enemies: off = as before.
  Hunters (wolf, bear, snake, mountain lion, hawk) still attack whoever they notice.
- Slow ones that never run (David, Dec 24: "we need some slower less frequent enemies that are easy to hit on the
  way to the boss and also to get health"): giant snail, old toad (one hop, then a long rest), tortoise (safe in its shell
  after a hit until it looks out) and hedgehog (rolls up when you are close; bumping into it then stings). They drop a heart
  at least half the time. A few live all over the easy zones, and one waits every 24 tiles on the way from the
  first neighbor to the ruins (`Homestead.along_the_way`).
- Four-legged animals walk and gallop as real ones do, each foot landing on its own (David, Dec 22:
  "not two front legs at a time"): 8 pictures a stride, played by the ground covered.
- Unlike monsters, calm or fleeing animals don't hurt to touch, and auto-aim prefers attackers.
  They drop only hearts. TUNE Enemies: on/off, how many, a share of monsters among them; Juice: volume.

## Enemy traits

- Enemies are built from small traits that mix freely on any enemy (data in
  `assets/content/enemies.json`), so random enemies can later combine them. Each trait pushes
  the player toward a different tool. Built so far:
  - **Armor** (`armor`): hits from its front arc only shove it (steel plate, sparks); it turns
    toward the player at a set speed (slowed to 60 degrees/s after playtesting; TUNE
    scales it), so dash or step around it.
  - **Leap** (`leap`): crouches (blinking), jumps to where the player stood at takeoff (shadow
    and a red landing ring), and hurts whoever is under it. The shield can't stop it; moving or
    dashing away does. It can't be hit mid-air (TUNE toggle).
  - **Explode on death** (`onDeath.explode`): the body blinks faster with its blast reach
    marked, can still be knocked away, then bursts, hurting the player (the shield doesn't stop
    it; TUNE toggle) and other enemies, which can chain.
  - Movement behaviors: wander, charge, chase.
- Sizes: regular enemies use 24x24 sprites like the hero (slime, Shield Grunt, Hopper,
  Boomling); pips stay 16x16; brutes and stone slimes are drawn at 2x.
- Test enemies: Shield Grunt (armor, chase), Hopper (leap), Boomling (explode, chase), Pop
  Hopper (leap + explode, to show traits mixing).
  - **Shell** (`shell`): takes the damage until it breaks, cracking through one sprite per
    stage (visible damage progression), slower while it holds; chunks fly when it breaks.
  - **Fist** (`fist`): stone arms; a fist pulls back and blinks, then punches out (the shield
    blocks it: TUNE toggle). `ArmLook` draws real arms (David, Dec 23): shoulder, elbow and fist, drawn back elbow first
    and thrust out while the body leans into it, the other arm up as a guard. `shoulder`, `arm` and `colors` are data.
  - **Shoot** (`shoot`): balls fired at the player; the shield stops them.
  - **Burst** (`burst`): shakes, then bursts out 4 to 6 minions picked from a list.
  - **Cling** (`cling`): when you come close it tenses (blinking), shoots at you and sticks on.
    Clingers don't hurt; each slows you (TUNE scales it, capped by "Max slow"). Each has a hidden
    grip meter (`cling.grip`, per enemy type, plus TUNE "Extra clinger grip"), refilled on every
    new stick: hit points wear the grip down first and only what's left does damage (damage taken
    stays across sticks), so stronger clingers take more swings to knock off. A swing's points go
    one per clinger, weakest first; a charged swing gives every clinger its full damage (TUNE, on),
    so a level 1 charge knocks pips off and kills them while a plain swing only knocks one off.
    A dash tears the hero's dash power (a character stat, 1 for now) off every clinger's grip and
    never damages them (TUNE "Dash loosens clingers", on). Once its grip is gone a clinger always
    jumps off in a little arc and, if the hit killed it, dies where it lands. Area attacks hit
    every clinger (on); the shield bats them away (off).
  - Every enemy gets a death effect, never just vanishing: exploders burst, the boss shatters,
    the rest flash, squash flat and pop into droplets (`--pose=unstick` stages it).
  - **Swarm** (`swarm`): a random spawn of this type brings a clustered group at its chance
    (TUNE scales it). Pips are a clinging swarm.
  - Fist, shoot and burst can be limited to a phase: `shelled` or `bare`.
- Boss: the Stone Slime (`boss: true`, weight 0) waits in each dungeon's boss room, a walled
  20x16-tile arena at the top of its deepest floor reached through one door. The door locks behind you
  until it falls (TUNE toggle). It waits at its spot until you step into the room and walks
  back if you leave, so it never camps the door. In its shell it is slow and punches; bare it shoots slime balls
  and bursts into slimes of different shapes and sizes. A health bar shows the shell (grey) and
  the slime (green). TUNE "Go to the boss door" jumps there.
  - It keeps at most TUNE "Boss max minions alive" (8) of its minions alive; bursts skip or
    shrink at the cap.
  - Its death is a ceremony (TUNE toggle and length, 3.5 s): everything in the room freezes,
    explosions ripple across it faster and faster, then it melts down until it is its corpse
    (`MeltLook`; David, Dec 25: squashed flat it turned into another picture)
    (`corpse` sprite in the enemy data) that stays on the floor. Its minions collapse one by one
    wherever they are; nothing hurts the hero meanwhile and the door opens at the end.
    `--pose=boss_death|boss_melt|boss_corpse` stages it.
- Planned traits from David's list: burrowers (pop up under you, unblockable), split
  into minis on death, passive until hit then enraged, summoners, elemental auras (melee or
  bumping burns/freezes/shocks you, pushing ranged and AoE).
- TUNE "Enemy test": buttons drop one of each type in front of the hero, a picker limits random
  spawns to one type, and toggles hold the open questions.
- A value changed in TUNE is saved with the default it replaced. When an update changes that
  default, the change is reset; all others stay (David, Dec 23).

## Engine and code layout

- Godot 4 (GDScript, statically typed), developed headlessly through CI. Chosen over
  libGDX for the official iOS export, built-in 2D lighting/particles/shaders, a real UI
  system and a built-in multiplayer API. The Godot version is `main`; the
  libGDX version is preserved in git history (commit `766b916`).
- `src/game`: pure rules (RefCounted, no nodes), unit tested. `src/view`: drawing, input,
  tuning panel, title screen. `src/update`: dev updater. `assets/`: JSON art, content,
  tuning. `test/`: headless test runner and tests.
- `GameWorld` holds the world state and coordinates the rules; rule areas are being moved
  out into their own classes of static functions that take the world (`Drops`, `Clingers`;
  issue #57), one area per PR with no gameplay change.
- Sound (issue #54): retro effects are synthesized at startup by `SfxSynth` from a few
  numbers per sound in `assets/audio/sfx.json` (no audio files). Raw noise crackles "like fire"
  (David); `lowpass` softens it into water, as in the surf. Rules call
  `GameWorld.sound(id)`; `SoundFx` (view) plays the queue each frame on an "Effects" bus
  (a "Music" bus exists for later). Settings: sound on/off and effects volume.
  A sound can be put together from `layers`, and have `variants` for what is heard over and over.
- Sounds outside (David, Dec 22: every surface a little different, never overpowering): each ground
  type names its footstep (`step` in terrain.json), played in time with the drawn walk
  (`Footsteps`). Water steps are bubbles, not noise; mud must not sound like water (David). Birds sing now and then (`Birds`, data in
  `assets/audio/birds.json`), fading out toward the surf. TUNE Juice: volume of both, and
  footsteps inside dungeons too (off). Enemies are heard jumping, landing, fizzing and exploding.
- Big moments (issue #54): rules call `GameWorld.cue(id)` ("area:dungeon", "area:outdoors",
  "boss:<id>" once per map on entering the boss room); `Cinematic` (view) stages them from
  `assets/ui/moments.json`: letterbox bars (boss) and large pixel text, with effects dipped
  under the bars. A boss intro also fills the boss's health bar under its name (with a
  rising sound) and flies it up to its HUD place as the name wipes away. TUNE Juice toggles each part.
  Names of places pan in and away slowly and steadily (David, Dec 22; TUNE "Area names"). Screenshot poses: moment_boss, moment_area.
- Slow motion: `GameWorld.start_slow_motion()` (boss deaths) scales the rules' dt inside
  `update` for a real-time length, easing back over its second half; UI and input keep
  normal speed. TUNE Enemies: on/off, speed, length.
- Zoom punch-in: cue "zoom:<s>" (top charged move, boss death) raises the whole-number
  pixel scale by TUNE Juice "Zoom punch-in" steps for that long, so art stays crisp. Smooth
  (fractional) zoom would need the layers to render at fractional scale: not built.
- Game rules advance in fixed steps (`FixedStep`, 120 per second by default, TUNE Movement)
  so the game plays the same on 30-120 Hz screens and seed replays match; the view still
  draws every frame. Tests step the world directly with a fixed dt.
- Debug event log: rules call `GameWorld.log_event(text)` for combat events (hits and damage
  on enemies and the hero with the attacker, shield and armor blocks, status ticks, bursts,
  deaths, clinger grip). Enemies are named by `Enemy.tag()` ("slime#4", a serial per world).
  With TUNE "Show debug overlay" on, the newest 5 lines float under the top buttons in small
  outlined text with no background; the LOG button opens the whole log (last 200 lines) and
  pauses the game. Dev-only, never saved.
- CI (`.github/workflows/godot.yml`): import, tests, a scripted smoke run of the game,
  builds the updater plugin, then a signed Gradle-based Android export. Pushes to `main`
  publish release `build-N` with N = 1000 + run number (above the old libGDX builds 1-9,
  then the package `com.neistadt.pixelrpg` and the same key, so old installs update in place).
- Dev updater: the title screen checks for a newer `build-N` release. The native Android
  plugin `PixelUpdater` (`plugins/pixel_updater_android`, Kotlin, added to exports by
  `addons/pixel_updater`) downloads and installs it; without the plugin it opens the APK
  in the browser. Android exports therefore use Gradle builds.

## Platform plan

- **Prototype:** fully offline. Content as local JSON in `assets/content/`,
  behind a `ContentSource` interface (`LocalContentSource` now,
  `RemoteContentSource` later). In-game debug panel for tuning feel.
- **Dev update pipeline:** CI signs release APKs with a permanent key (GitHub
  Secrets `SIGNING_KEYSTORE_BASE64`, `SIGNING_PASSWORD`; alias `pixelrpg`) and
  publishes each `main` build as release `build-N`. The app checks GitHub for a
  newer `build-N` on resume and can install it. This is the only network call
  in the prototype; remove or gate it before a Play release.
- **Backend:** a small server on Netlify in its own repository (`pixel-rpg-server`), so far for bug
  reports, for players who sign in with Google, GitHub or a code from David and are approved by him. The creator portal comes later.
- **Google:** Play testing tracks, Play Integrity, Firebase
  Analytics / Crashlytics / Remote Config.
- **Betas:** one codebase, experiences toggled by flags + content packs, each
  defined by a manifest with graduation criteria written up front.

## Factory

- GitHub is the factory floor: specs in `docs/`, issues as small tasks, agents
  open PRs, CI (build, tests, emulator smoke test) gates merges.
- Humans own: game feel, security review, destructive migrations.
- Never commit secrets or signing keys; use GitHub Secrets.
