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
    start stage
    places[]
    facts[]
  }
  class Stage {
    final bool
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
- **The list of quests** (`QuestsView`, from the hero's menu) shows a quest from the first stage that has goals: its `title`, the
  `text` of each goal reached so far and of the next one, and in the end the `text` of its final stage.
- **Tracked** is one quest at a time; the map shows where that one goes on. A new quest is tracked by itself if no other
  is, and when the tracked one is over the next one is. The player can also track none.
- **Facts**: what happened, in any order and at any time, also before the quest was even offered. Game code reports
  them (`Quest.learn`, or `Quest.happened` for what is kept elsewhere, like `Rescue.FACTS`), and so can an effect.
- **Talks** begin at the first entry whose conditions hold; the last one has none, so somebody always has something to say.
  `news` shows the "!" over their head.
- **Nodes** say their lines, a page each. Then the hero answers, or the talk ends and `do` happens. `choices` can
  name another node to share its answers. The same answer can be there more than once: the first whose conditions hold counts.
- **Lines** are keys into the words of this game (`Quest.words`; the first mission's come from `MissionBook`). A list is
  said in full; `{"next": key}` says one line of it, another one each time. The words of an answer are `hero_<say>`.

| Condition (all must hold) | |
|---|---|
| `{"stage": id}` | is in this stage, or one of a list |
| `{"fact": id}` | that happened |
| `{"race": id}` | the hero is one |
| `{"wears": "shield"}`, `"armor"` | has one on |
| `{"has": "shield"}` | owns one, worn or in the bag |
| `{"holds": "shield"}` | could block with it right now: on the arm, with a hand free |
| `{"left": key}` | not all lines of that list were told yet |
| `{"not": condition}` | the other way around |

| Effect (in order) | |
|---|---|
| `{"stage": id}` | goes on to that stage |
| `{"fact": id}` | remembers it |
| `{"mark": place}` | marks it on the hero's map |
| `{"give": id}` | a shield or armor; whoever has one, worn or in the bag, keeps theirs |
| `{"heal": true}`, `{"xp": 40}` | |
| `{"start": id}` | something in code, like the blocking lesson; when it is over the talk of that name opens |

| Mark of a goal (`QuestDef.MARKS`) | on the map |
|---|---|
| `spot` (if none is given) | a red X: a place to go to |
| `turn_in` | a green "!": it can be turned in there. Whoever takes it has one over their head too, once they have something to say |

Yellow "?" for people with a quest to give comes with the first of them (David, Dec 24).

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

Its fight, its pet, the lesson and the child who leads the hero home are code (`Rescue`, `Mission`, `MissionChild`). `Mission` also says where the neighbor stands.

## Not there yet

- A second quest. The list, the map and saved games can hold several; it needs its own people and places in the land, like
  `Mission` for the first one.
- Quest givers with a yellow "?", standing with the races.
- The generator. A generated quest must be saved whole with its game, like generated land.
