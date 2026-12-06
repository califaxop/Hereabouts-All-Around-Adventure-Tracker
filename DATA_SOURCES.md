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
| `LFGDungeons` + `ContentTuning` | 35 dungeons and raids | name, one level each (not a range), faction |
| `UiMap`, `UiMapAssignment` | 60 maps | map names, parents, types, areas |
| `QuestV2` | 6,626 | quest IDs only: no names, givers or places |
| `QuestPOIBlob`, `QuestPOIPoint` | 57 / 121 | objective spots for some of Forever's new quests (not used yet) |
| `QuestLine`, `QuestLineXQuest` | 3 / 22 | Forever's quest lines (not used yet) |
| `AreaPOI` | 372 | towns and 5 dungeon entrances (not used yet) |

Not in the client tables: quest names, givers, turn-in NPCs, objectives' places for classic quests,
dungeon level ranges, most dungeon entrances. Those have to come from the game in play (`seen`):
`/hab data` checks what this client's API can tell.
