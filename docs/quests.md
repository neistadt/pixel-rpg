# Quests as data

A quest is one JSON file in `assets/content/quests/`. It says how the quest goes on and who can answer
what. It holds no words, only their keys, and no behavior, only conditions and effects from two short lists.
Quests are meant to be generated later (David, Dec 24), so everything here can be made and checked by code.

- `QuestDef` (`src/content/quest_def.gd`) reads a file and refuses one with mistakes: names that don't exist, a talk
  that can end up without an answer.
- `Quest` (`src/game/quest.gd`) plays it, and is what is saved. It doesn't know where anybody stands.
- `QuestCheck` (`src/content/quest_check.gd`) walks every way through it, with things happening in any order, and
  says where it can get stuck and what nobody ever gets to hear. A test runs it on every file; a generator
  should throw away what it finds fault with.
- `QuestLog` (`src/game/quest_log.gd`, `GameWorld.quests`) holds all quests of a game and which one is tracked.

```mermaid
classDiagram
  QuestLog "1" --> "*" Quest : quests
  Quest "1" --> "*" Stage : stages
  Quest "1" --> "*" Talk : talks
  Stage "1" --> "*" Goal : goals
  Talk "1" --> "*" Entry : entries
  Talk "1" --> "*" Node : nodes
  Node "1" --> "*" Choice : choices
  class QuestLog {
    tracked quest id
  }
  class Quest {
    id
    title word key
    from word key, who gave it
    start stage
    places[]
    facts[]
    calls word keys[]
    nearby bool
    after quest id
  }
  class Stage {
    final bool
    once Condition[] and Effect[]
    text word key, how it ended
  }
  class Goal {
    at place
    text word key
    mark spot or turn_in
    until Condition[]
  }
  class Talk {
    speaker
  }
  class Entry {
    when Condition[]
    goto node
    news bool
    offers bool
  }
  class Node {
    lines word keys[]
    do Effect[]
  }
  class Choice {
    say word key
    when Condition[]
    do Effect[]
    goto node
  }
```

## How it is played

- **Stages**: the quest is in one at a time. Its first goal that isn't reached yet is the place to go to, once that
  place is marked on the map. `final` stages end the quest; there can be several.
- **The list of quests** (`QuestsView`, a tab of the character screen) shows a quest from the first stage that has goals: its `title`, who it is `from`, the
  `text` of each goal reached so far and of the next one, and in the end the `text` of its final stage.
- **Tracked** is one quest at a time; the map shows where that one goes on. A new quest is tracked by itself if no other
  is, and when the tracked one is over the next one is. The player can also track none.
  A quest with `nearby` goes on right where it is taken on, so it is tracked at once and the earlier one comes back when it is over.
- **By itself**: a stage can have `once`: `{"when": conditions, "do": effects}`, done as soon as the conditions hold, without a talk. It has to
  lead to another stage. Its XP shows over the hero with the quest's title.
- **Calls**: lists of words that game code lets somebody call out, one line at a time, apart from the talks (the ox's bell).
- **After**: a quest with `after` is only spoken of once the quest of that id is over.
- **Facts**: what happened, in any order and at any time, also before the quest was even offered. Game code reports
  them (`Quest.learn`, or `Quest.happened` for what is kept elsewhere, like `Rescue.FACTS`), and so can an effect.
- **Talks** begin at the first entry whose conditions hold; the last one has none, so somebody always has something to say.
  `news` shows the "!" over their head, `offers` a yellow "?": a quest to take on. A giver the hero knows has that "?" on the map as well.
- **Nodes** say their lines, a page each. Then the hero answers, or the talk ends and `do` happens. `choices` can
  name another node to share its answers. The same answer can be there more than once: the first whose conditions hold counts.
- **Lines** are keys into the words of this game (`Quest.words`; the first mission's come from `MissionBook`). A list is
  said in full; `{"next": key}` says one line of it, another one each time. The words of an answer are `hero_<say>`.

- **Gifts and rewards** (David, Jan 2): what a talk gives (`give`, `xp`) is shown as pictures in its box; a tap on an item says what it does and
  its story. It comes with the last page of the node, or with the line written as `{"gives": key}`; what an answer gives is shown with what is said next. What the
  hero won't get, because they have one, isn't shown. A node can also promise a `reward` (`[{"give": id}, {"xp": 40}]`), shown over the answers. That is only what
  the giver hands over when the quest is turned in, never what lies on the way: they can't know that (David). `QuestDef` refuses a promise that no end of the quest keeps.

- **The hero's name** (`Acquaintances`; David, Dec 27) is only used by those who were told it. A line has a version for them and one for
  everybody else: `"Go well[, {hero}|]."` or `"[{hero}! Come in|Welcome]."`. It is filled in when it is said, not when the words of
  a game are picked. All speakers of a quest count as one household (`Quest.circle`), shared by the neighbor's two quests.

| Condition (all must hold) | |
|---|---|
| `{"stage": id}` | is in this stage, or one of a list |
| `{"fact": id}` | that happened |
| `{"race": id}` | the hero is one |
| `{"wears": "shield"}`, `"armor"` | has one on |
| `{"has": "shield"}`, `"bow"`, `"magic"` | owns one (magic: a wand or staff), worn or in the bag |
| `{"holds": "shield"}` | could block with it right now: on the arm, with a hand free; `"bow"`: has it in hand |
| `{"knows": "name"}` | the people of this quest know the hero's name (also when the hero has none to tell) |
| `{"left": key}` | not all lines of that list were told yet |
| `{"not": condition}` | the other way around |

| Effect (in order) | |
|---|---|
| `{"stage": id}` | goes on to that stage |
| `{"fact": id}` | remembers it |
| `{"mark": place}` | marks it on the hero's map |
| `{"give": id}` | a shield, armor, bow or arrows; whoever has one, worn or in the bag, keeps theirs |
| `{"heal": true}`, `{"xp": 40}` | |
| `{"introduce": true}` | the hero told them their name |
| `{"start": id}` | something in code, like the blocking lesson; when it is over the talk of that name opens |

| Mark of a goal (`QuestDef.MARKS`) | on the map |
|---|---|
| `spot` (if none is given) | a red X: a place to go to |
| `turn_in` | a green "!": it can be turned in there. Whoever takes it has one over their head too, once they have something to say |

A new kind goes in both lists in `QuestDef`, in `Quest`, and in `QuestCheck` if it changes where one can go. Only
add one when a quest needs it.

## The first mission

```mermaid
stateDiagram-v2
  [*] --> new
  new --> new : the child leads the hero home
  new --> asked : asks what happened
  asked --> search : offers to help / shield, mark, lesson
  search --> done : pet_home, hears the truth / XP, healed
  done --> [*]
```

Its fight, its pet, the lesson, the hunter's camp, the ice on the den, the cart on the town road, those who come up to the hero in town and the child who leads the hero home are code (`Rescue`, `Mission`, `HunterCamp`, `DenIce`, `CartStop`, `TownCaller`, `MissionChild`).
In `search` the first goal is the hunter, who marks the ruins; it is over as soon as they are known in any way (`ruins_known`). `Mission` also says where the neighbor stands.

## The way to the first big town

`first_town` (David, Dec 24): right after the neighbor has told all they know about the storm, they say where the first big town of the hero's
people is and mark it on the map. It is done, for 25 XP on top of what finding a town gives, as soon as the hero walks in. In a game where the pet was home
before this quest existed the neighbor has a "?"; whoever found the town first hears something else and gets the same XP. Until the hero is there, and a few times after, the neighbor
talks about the town and about everything else in turns.

Its words are in `assets/content/quest_words/first_town.json`: `QuestBook` picks them for each game and can do so for any quest with a file there. What
is specific to it is in `Mission` (whose town, which way, whether it was found).

## The carter's ox

`carters_ox` (David, Jan 2), the first side quest. Once the cart on the town road is free of its ice the carter asks, in the same breath, for help with
their ox: it ran into a grove some 25 to 40 tiles off the road (`Homestead.find_ox`), and slimes stand around it. No is an answer; the carter
keeps a yellow "?". With the slimes beaten the ox follows the hero, and the carter thanks them at the cart (30 XP, healed). What happens out there is
`StrayOx`; who the slimes are and where they stand is the scene `ox_grove` in `scenery.json`. Worlds from before get a grove as well,
and who freed the cart earlier can still be asked. Where there is no room for a grove the carter waits for the ox as before.

## Not there yet

- People in towns who give quests, standing with the races.
- The generator. A generated quest must be saved whole with its game, like generated land.
