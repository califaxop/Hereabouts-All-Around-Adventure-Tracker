# Data sources

Hereabouts is becoming standalone (no Questie, no What's Training). Every piece of data it ships or
shows has to come from a source we're allowed to use, and say which.

## Allowed

| Source | How it's used | Marked |
|---|---|---|
| WoW Forever's client tables (DB2), as exported by [wago.tools](https://wago.tools) (product `wowf`), one pinned build | `tools/data/build_client.py` → `ClientData.lua` (generated; never edited by hand) | `client` + build |
| The game in play: its API, read live (quest log, maps, group finder...) | read at run time; what's learned is kept per build | `seen` |
| The WoW Forever wiki | only where neither of the above has it | `unverified` |

## Not allowed

- Wowhead (scraped or copied data, including its drop rates and quest givers).
- Emulator data (vmangos, cMaNGOS, AzerothCore, TrinityCore...).
- Questie's database (QuestieDB), even its WoW Forever data.

Unknown stays unknown: a value no allowed source gives is left out (nil) and shown as unknown, never
guessed or filled in from another game version.

## The "fkb" database (wow_forever.db, gBlaku/wow-forever-kb): not used

Checked 2026-12 against its build scripts (`build_db.py`, `questie_sources.py`, `vmangos_loot.py`) and
its README's source table:

| Its data | Its source | For Hereabouts |
|---|---|---|
| Item names, stats, effects, crafting | Forever client tables (wago.tools) | Allowed, but we read the client tables ourselves instead |
| Items still hidden in the client ("estimated") | vmangos (emulator) | Not allowed |
| Hand-checked overrides (`forever_overrides.json`) | Checked on Wowhead or in game | Not allowed (can't tell which) |
| Quests, quest givers, vendors, NPCs | Questie's WoW Forever database | Not allowed |
| Creature and chest loot, drop chances | vmangos (emulator) | Not allowed |

Every quest row also carries a Wowhead link. So Hereabouts uses none of it, and reads the client
tables directly.

## What the client tables hold (build 1.60.1.71309; unchanged from 71139)

| Table | Rows | Use |
|---|---|---|
| `GroupFinderActivity` (category 2) | 35 dungeons (after merging) | name, the level range the group finder suggests (`MinLevel`–`MaxLevelSuggestion`), group size, instance map. Used for Hereabouts' dungeons since 3.1.0 |
| `Map` + `AreaTable` | | the instance's own area name (the quest log's heading); the entrance's zone, where an outdoor area has the dungeon's name (14 of 35) |
| `LFGDungeons` + `ContentTuning` | 35 dungeons and raids | one level each (not a range): not used |
| `QuestV2` | 6,626 | quest IDs only: no names, givers or places |
| `QuestPOIBlob`, `QuestPOIPoint` | 57 / 121 | objective spots for some of Forever's new quests (not used yet) |
| `QuestLine`, `QuestLineXQuest` | 3 / 22 | Forever's quest lines (not used yet) |
| `AreaPOI` | 372 | towns and 5 dungeon entrances (not used yet) |

Not in the client tables: quest names, givers, turn-in NPCs, objectives' places for classic quests,
and the entrance zone of 21 dungeons (those are typed into `Dungeons.lua`, marked unverified). Those
have to come from the game in play (`seen`).

## Seen in game

- A dungeon's entrance zone: noted when you walk in (the zone you were in just before the loading
  screen, `PLAYER_LEAVING_WORLD`; the instance from `GetInstanceInfo`), never after a summon. Kept in
  `HereaboutsDB.seen.entrances` with the build, and used first (before the tables and the typed-in
  list). `/hab data` lists where one differs from what the tables or the list say.

## Checked in game (3.1.0 test builds)

- `GetLFGDungeonInfo`: one level per dungeon (min = max = recommended), the same as `ContentTuning`.
- `C_LFGList` activities: the same ranges as `GroupFinderActivity` (Shadowfang Keep 20-30, The
  Shaper's Terrace 58-60); 79 of the table's 114 are offered (`GetAvailableActivities`), which is
  how Season of Discovery's dungeons in the table are left out.
- `C_EncounterJournal.GetDungeonEntrancesForMap`: no entrances (Un'Goro Crater).
- The world map's dungeon tooltips with level ranges are OpenMap's (an add-on), not the game's: the
  ranges Hereabouts 2.2.0-3.0.0 "saw on the game's map" came from there, and are gone.
