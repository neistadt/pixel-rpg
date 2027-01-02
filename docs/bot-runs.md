# Bot runs: testing the balance

Bots play the real rules without a screen, much faster than a person, so that numbers can be
judged from hundreds of fights instead of a feeling. Playing costs no AI tokens: it is a script,
on GitHub or on any machine with Godot. An agent only reads the one-page summary, and searches
the data behind it when something needs explaining.

## Start one

- From a phone: GitHub, Actions, "Balance runs", Run workflow. The summary shows on the run's
  page. The release `bot-runs` holds the newest recordings and data (`data.zip`); the phone looks there.
- Every batch is also kept as its own release, `bot-runs-<number>` (the newest 50; `scripts/publish_bot_runs.sh`),
  with the commit and the values tried in its title and the summary as its text.
- GitHub splits a batch over several machines (`balance.yml`: enough that every journey has a processor to
  itself, at most 15), so more journeys hardly take longer. The results are the same as on one machine.
- While it plays, BOT RUNS shows how far it is, and each run can be watched soon after it is finished
  (`scripts/live_bot_runs.py`, `src/view/live_batch.gd`).
- Locally: `scripts/balance.sh` (all cores), results in `build/bot-runs/`. Under a minute:
  `scripts/balance.sh --duels=2 --groups=4 --bosses=0 --journeys=0`.
- To try a change before making it: `--set=enemyCount=12,knockback=120` (keys of
  `assets/tuning/defaults.json`; the workflow has the same field).
- The same command on the same code gives the same runs. `--only=<part of a run's name>` plays
  just those again and keeps their recordings.
- `scripts/balance.sh drops` is the older drop frequency simulation.

## What is played

Nine kinds of bot: clumsy, average or skilled, with a sword, a bow, or both
(`assets/content/bots.json`). Each plays the fights; journeys all start with nothing on the beach, so they only
differ in skill and use the sword that is found there:

| Kind | What | Ends after at most |
|---|---|---|
| `duel` | one enemy (or one swarm) in a small arena | 60 s |
| `group` | three common enemies | 90 s |
| `boss` | the dungeon's boss, at the level journeys arrive with | 4 min |
| `journey` | a new game: washed ashore, wander, find a dungeon, beat its boss | 30 min |

Besides, two journeys for each skill (`--passers=`, at most 8 min) say "not now" to the first mission and follow the road to town (style `passer`).
They only show how the beginning goes and are left out of all other numbers. Wanted (David, Jan 1: bow and magic must be hard to miss): at least
95% of the journeys used sword, bow and magic before they come to the first town, and all before they leave it; somebody in town has to
walk up to at most 1 in 10; the ice melts in under 30 s. Bots try out a bow or a wand that they were given as soon as nothing is going on.

What is wanted (`tools/balance_plan.json`, David, Dec 23, "feels right for now"; an average player
in a zone at their level): an enemy takes 3-6 s, a group costs about a third of the health, a boss takes 2-4
tries, a level about every 10 minutes early on.

The bots play like people as far as we can tell, which is for David to judge from the replays:
they act on what was on the screen a moment ago, move two thumbs at a limited speed, misjudge
distances, miss tells and drift off now and then. On a journey nobody tells them where a dungeon
is: they only know what the hero has seen. They start with nothing, like a new player, and take the sword from
the beach. They explore like someone with the minimap in the corner
(`BotScout`; David, Dec 23): they go and look at creatures and forts that are new to them, follow a shore or river
for a while, head for big dark places nearby, don't like to turn back or wade, and stop now and then to look at
the map. They don't rush (David, Dec 23): they find their feet first, go to see a pond, a wood, tall grass or mud the first time
(`sights` in `bots.json`), and stroll on over ground they haven't walked on yet, there and in each new part of the land for a while (`curious` in `bots.json`,
seconds; sooner over when there is nothing fresh left nearby). They walk up to forts but don't go in yet. When they see the signpost they read it, speak to the child there and follow it home, take on the first
mission, stay for the lesson, shoot the hunter's pack down on the way, beat the guardian in the ruins, open its chest, melt the ice on the den with the wand from it, let the pet run into their shield and bring it
home (`BotGuide._errand`, `Bot._is_with_pet`), before anything else they might look for.

They learn (`BotLearning`; David, Dec 23). A new game starts with someone who can move and tap ATK, and
clumsily: slow, aiming wide, missing tells. Every second of fighting makes them better, up to the numbers in
`bots.json`. Nobody tells them about the rest: they find out by accident (holding ATK too long, tapping in a
panic), by seeing it work (a shot that lands though it was aimed elsewhere, a blow the shield stops) or by
trying a button when it is quiet, or because a tip of the tutorial shows them (`tip`; David, Dec 23: some are tapped away unread, `skipsTips` in `bots.json`: clumsy bots half of them, average ones a quarter, skilled ones hardly any), and then use it more and more. In a fight, a bow bot therefore starts with its
sword. How fast each kind learns is `learns`. Fights that start at a level get the practice journeys have by then
(`learning` in `bots.json`; at level 1 it is their first minute of fighting). The summary says which features they found out about and after how long:
**what few of them find, players may never find either**. They don't learn a certain boss by heart: the tenth
try only profits from the general practice. A new feature that has to be discovered goes into `BotLearning.FEATURES`.

They do notice when something is too hard (`BotPlan`; David, Dec 23): after a few losses (`patience`
in `bots.json`) to the boss, in one dungeon or outdoors, they leave it be until they are a level
stronger. Meanwhile they do the first of these they can: missions (once the game has them),
exploring (the rest of the dungeon, other dungeons, new land), and only when that is too hard as
well, grinding the easy places around the beach. **Nobody should have to grind much**: the summary says
what was too hard and how much of the time went into exploring and grinding. They heed an animal's warning (yellow "!") when badly
hurt, or when one like it killed them and they aren't a level stronger yet: they walk around it. A new activity that makes
the hero stronger goes into that order.

## Read the results

1. `summary.md`: what is outside the targets, then three small tables. Start here, and stop
   here if it answers the question.
2. `scripts/bot_query.py "<SQL>"` searches the rest (`--fetch` first gets the newest runs from
   GitHub; without SQL it lists the columns). Don't read the CSV files whole: `events.csv` has tens of
   thousands of lines.

   ```
   # what kills average bots on journeys
   scripts/bot_query.py "SELECT e.what, count(*) n FROM events e JOIN runs r USING (run)
     WHERE e.kind='died' AND r.kind='journey' AND r.skill='average' GROUP BY 1 ORDER BY n DESC"
   # the costliest fights, and one of them blow by blow
   scripts/bot_query.py "SELECT run, fight, start, foes, hp_lost FROM fights ORDER BY hp_lost DESC LIMIT 10"
   scripts/bot_query.py "SELECT t, kind, what, hp FROM events WHERE run='...' AND t BETWEEN 60 AND 75"
   # how much time journeys spend among trees, and how many hits they take there
   scripts/bot_query.py "SELECT run, round(sum(amount)) s FROM events WHERE kind='woods' AND what='out' GROUP BY 1"
   ```

- Before and after a change: `--batches` lists what is kept, and `--batch=9 --against=7` puts two side
  by side (the tables of 7 are `old.runs`, `old.fights`, `old.events`). Play both with the same journeys,
  minutes and fights: then the same bots play the same fights.

- `runs`: one row per run (`dungeon_at`: when a journey first came into a dungeon, -1 = never;
  `gave_up`: "boss@612s:lv3" = too hard then; `explore_s`, `grind_s`: seconds spent getting stronger; `learned`: "dash@122s" = found out then, "dash" =
  knew it from the start, "-dash" = never; `fought_s`: seconds of fighting practice at the end;
  `walked`, `again`: patches of 3x3 tiles they came to outdoors while nobody bothered them, and those of them they had left
  less than a minute before: `again / walked` of much more than 0.1 is pacing back and forth, `src/bots/bot_tracks.gd`; `skipped`: the tips it tapped away;
  `met`: when (s) it first used a sword, a bow and magic; `town_at`, `town_met`: when it came to the first town and how many of the three it had used by then; `left_at`, `left_met`:
  the same when it left; `callers`: how often somebody walked up to it in town; `ice_s`: how long the first ice took; `first_mission_at`: when the first mission was done; -1 = never).
  `trees`: the skills it had learned in the end, "heavy_hands:2" = two upgrades. What each style learns, in order, is `learns` under `styles` in
  `bots.json`; fights that start at a level begin with what that level's points buy.
- `fights`: from the first blow to the last, with 5 s of peace between two (`src/bots/fight_list.gd`).
- `events`: everything that happened (below), with the hero's health, level, place and tile then.

## Events

The rules note what happens through `GameWorld.note(kind, what, amount)` ([PlayLog],
`src/game/play_log.gd`). It doesn't know who is playing, so the same rows could later come from
real players; in a player's game the last half minute is kept in memory, and only leaves it
with a bug they report (`docs/bug-reports.md`).

**Every new feature that matters to how the game plays notes what it does**, so that runs can be
evaluated. Add the kind here. A kind never changes its meaning.

| Kind | What | Amount |
|---|---|---|
| `attack` | swing, charged N, shot N, punch, dash strike, spell and its id (`spells.json`) | |
| `chain` | the spell that jumped from enemy to enemy | how many it struck |
| `ward` | what the hero's ward took for them; shattered, with the last one it could | |
| `skill` | id of the skill from the trees ([Skills]) that just did its work (third_strike, riposte, blade_rush, split_shot, rolling_shot, pinning_shot: pinned somebody, piercing_shot, scavenger, gale: blew somebody away); settled: left the first town, so what was learned stays | |
| `weapon` | met sword, met bow or met magic: the first time the hero fights with one (wanted: all three before entering the first town in 95 of 100 journeys) | hero level |
| `learn` | id of the skill or passive learned | points in its tree now |
| `scroll` | found or learned, and the spell it teaches | hero level |
| `pull` | the spell that pulled enemies together (vortex) | how many were near its middle |
| `unlearn` | id: undone right after learning it, or later while that is free; or all: the trees were cleared | |
| `spread` | fire: a gale carried it on | to how many |
| `debug` | level: the dev tools set the hero's level | the level |
| `spell` | slot N and the spell the player put there (bots don't use magic yet: nobody can find a staff) | |
| `hit` | enemy | damage |
| `armor` | enemy whose armor stopped it | |
| `beaten` | enemy | XP |
| `hurt`, `died` | what did it ("red_slime bump") | damage |
| `block` | what was blocked | |
| `spared` | what hit the hero when their armor took harm away (a `hurt` comes with it only if some was left) | hit points |
| `left behind` | killed: these monsters stayed dead until now, but the hero is far enough away for new ones | how many |
| `newcomer` | enemy that came out of view and away from cleared ground, where there were fewer than there should be | tiles from the hero |
| `ambush` | who came out of the sand all around the hero | how many |
| `warned` | animal that began to warn the hero off (yellow "!") | |
| `roused` | animal the hero stayed too close to (red "!"): it goes for them | |
| `backed off` | animal that left off because the hero backed away in time | |
| `tired` | what used up the stamina | |
| `dash`, `hop`, `swap` | how, to what (bow, melee, magic) and which weapon that is | |
| `gear` | on, off and the item: equipped or put in the bag in the inventory (bots put on armor with more defense within a second); found, on / found, bag and the item: a find that went on by itself (nothing to replace) or in the bag; compare and the item; pair and the two weapons carried from then on (none = empty place) | |
| `drowned` | "mud" if in mud | |
| `drop`, `pickup` | item (`short_sword`: the one on the first beach) | hit points, arrows or mana gained |
| `level` | | the new level |
| `point` | stat | 1, or -1 taken back |
| `place` | outdoors, fort, home (inside a house), inn, shop (of a town), den (where the pet is), dungeon, dungeon B2 | |
| `zone` | its name | its difficulty |
| `cove` | the piece of the first beach's way out reached for the first time: beach, gate (the stubborn crab), valley, the places in it (hollow with the crabs, shore, shallows, pond, thicket, copse, grove, high_grass, flats, puddle and others, see `scenery.json`), mud, deep_mud, bank, exit, out; `kind lake,rocky` first: which kind of valley and beach it is; or `current`: so far out that the sea carried them back | |
| `mud` | in, out: swimming through deep mud; spun, dried, washed: how it came off the hero | out: stamina left |
| `key` | found, used and which key (`keys.json`); looked: the keyring was opened | |
| `tip` | tip of the tutorial that came up (`tips.json`), or gear, the lesson about the inventory: gear learned, gear skipped at and the step; skill, skill learned, skill skipped at: the same for the one about the skill trees; on, off = the player switched it | |
| `tip_skipped` | tip that was tapped away without looking at it (a bot's choice; a player's within 1.5 s) | |
| `video` | skill or stat whose video the player watched from the character screen | |
| `owner` | whose land it is (human, elf, orc, nobody), with each `zone` | |
| `land` | the kind of land (plains, forest), with each `zone` | its difficulty |
| `woods` | in, out: the hero comes among trees and leaves them | out: seconds spent there |
| `pot` | heart (what was in it), empty | hit points the hero had |
| `rises` | the enemy that sat like a statue and gets up (stone_guardian) | |
| `branches` | chopped, cleared, across cleared (they lay across a way); punch, arrow, shot: in vain | |
| `tree` | arrow or shot that a trunk stopped, or the enemy that charged into one | |
| `boss met` | boss | |
| `waypoint` | the zone or town whose waypoint the hero woke | how many are awake now |
| `travel` | the zone or town they went to from another waypoint (bots don't travel yet) | tiles between the two |
| `discovered` | the zone, or the id of the feature (dungeon, fort, town...), found for the first time | XP |
| `town` | came into a town: its people, its name, the id of what it is known for (`town_tales.json`) its look and its ground plan (`towns.json`) | |
| `folk` | spoke to somebody in a town: inn, smith, food, cloth, hunt, herbs (who runs it), or guest, family, child, folk. Bots don't yet | how often before, and once more |
| `food` | given or had, and what (`foods.json`); drunk, sobered up. Bots don't eat yet | given: portions carried; had: hit points it gives back |
| `lands` | an innkeeper told the hero whose land is whose (the map can show it now), and that innkeeper's people | |
| `sign` | farm, grove, camp: the signpost was read, and what it points to | |
| `talk` | met new, met asked, met search, met done: spoke to the neighbor, and how far the mission was; or the answer given: storm, all_right, what_happened, offer, ruins (asks about them), not_now, where, more, practice, train or no_training (the offer to whoever has a shield already), truth (what they know about the storm, at the end), name (tells it, see `introduced`), bye | met: how many times by now |
| `introduced` | who the hero told their name: first home, or the role of a shopkeeper (inn, smith...); never the name itself. Bots have none, so they are never asked | how many know it by now |
| `hunter` | met and how far the mission was; asks (the hero is to shoot down the pack); pack down; left (walked off before that); camps by the road, camps by the ruins: where they moved | shots so far |
| `chest` | opened; took and which thing; left (closed with things in it) | how many things are in it then |
| `gift` | what the hero was given besides shields and armor (bow, arrows, willow_wand), or kept own instead of it; looked and which one: the player tapped its picture in the talk | |
| `ice` | on the den's gate: met (the hero saw it; how far the mission was, `Rescue.Step`); chipped (by anything but fire, once in a while); melts (a Fire Bolt hit it); gone | melts: bolts still needed; gone: seconds before it with a wand or staff of their own (wanted: under 30) |
| `cart` | the frozen cart on the town road: met and how far the mission was; chipped, melts, gone as with `ice` | as with `ice` |
| `ox` | the carter's ox: marked ox, marked cart; stage going (said they would help), done; slimes turn (on the hero); slime beaten; free; home (beside the cart); xp | slimes turn, slime beaten: how many are beaten; xp: how much |
| `caller` | in town, to a hero without a bow or magic: hunter or carter, and comes, gave or refused. Whoever needs these was missed by everything before (wanted: at most 1 in 10) | |
| `mission` | marked home, marked hunter (the camp on the way), marked ruins (on the map); pet and which one is lost; stage asked, search, done, and of the quest to town going, arrived; marked town, town found; shield or armor and which one was given ("shield none": both hands are full), kept and the one they already had; xp; reached ruins; guardian beaten; den open; pet home; child home | xp: how much |
| `quest` | tracks and the id of the quest (`first_mission`, `first_town`, `carters_ox`), or none: which one the map shows from now on, by itself or by the player's choice | |
| `child` | met (the hero spoke to it at the signpost); called back (the hero walked off and is turned around); fetched the hero (who was stuck); home | called back: how far they were (tiles); home: how long the way took (s) |
| `pet` | calls (from the shut den: how many tiles away the hero was); bonked (ran into the shield), ran over (the hero, who had no shield up); friend | |
| `lesson` | blocked, missed (a throw came down on the shield or the hero); left (walked off) | left: throws blocked |
| `woke` | where the hero came back after a death in the open: home (the neighbor's bed), waypoint, beach | tiles from where they fell |
| `boss healed` | boss, when the hero died | hit points and shell it got back (0 = untouched) |

## Watch a bot play live

BOT RUNS, WATCH LIVE: pick a clumsy, average or skilled bot and it plays a new game on the phone, from the beach with
nothing like everybody (David, Dec 24: no weapon choices while all of them start there), in the game as it is there (its
TUNE values too), until it beats a boss ([LiveBot], `src/bots/live_bot.gd`). Needs no GitHub. Its world is
never stored, so David's own games stay as they are.

## Watch a run

Title screen, BOT RUNS (top right): the newest recordings, played again in the real game with
the bot's thumbs drawn. The list scrolls, newest build first; a tap picks a run
and PLAY starts it. Every card shows the hero, how good the bot is (three pips), and the build it was played on. PAUSE, SPEED (x1, x2, x4), and NEXT EVENT jumps to the next fight, place, boss or death.

A recording (`src/bots/run_recording.gd`) holds what the thumbs did in every rule step, a
snapshot of the whole world every 2 s, and the enemies, weapons, tuning and land it was played with. The
thumbs play the game again ([RunPlayer]); the snapshots put right what another processor or a
newer build does differently, so an old run still shows what happened. On the
machine it was made on, a run comes out exactly the same (tested).
[WorldSnapshot] finds the variables of the hero and enemies by itself; a new variable of [GameWorld]
that matters in play goes on its `WORLD` list.

## Code

- `src/bots/`: `Bot` (fighting), `BotGuide` (finding the way), `BotScout` (exploring the land), `BotLearning` (what it knows and how well it plays by now) and `BotPlan` (what to do when something is too hard) decide, `HeroControls` are the
  thumbs, `BotRun` plays one run, `RunReport` writes the summary.
- `tools/bot_runs.gd`: the script that plays many. `src/view/runs_view.gd`, `replay_bar.gd` and
  `GameView.replay`: watching.
