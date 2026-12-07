# Hereabouts: development notes

Hereabouts is a quest tracker and adventure companion for WoW: Forever (Interface 16001, a
Midnight 12.x client running Classic content): quests here, turn-ins, quests nearby (Questie),
training (What's Training), dungeons, quest item buttons, combat focus and session statistics.
This file holds the architecture, conventions, milestone plan and progress. Game and add-on APIs
and their verification status: [API_COMPATIBILITY.md](API_COMPATIBILITY.md). Where locations come
from and how far to trust them: [LOCATION_SOURCES.md](LOCATION_SOURCES.md). Player-facing changes:
[CHANGELOG.md](CHANGELOG.md).

## Milestones

| # | Milestone | Status |
|---|---|---|
| 1 | Reliability and data integrity | Done in 1.7.0, verified in game, reviewed |
| 2 | Quest and location intelligence | Done in 1.8.0, verified in game, reviewed |
| 3 | Integration compatibility (Questie / What's Training adapters, tracker replacement) | Done in 1.9.0, verified in game, reviewed |
| 4 | Unified location engine | Done in 1.10.0, verified in game, reviewed |
| 5 | Character progression and analytics | Done in 1.11.0, verified in game, reviewed |
| 6 | Modular interface | Done in 1.12.0, verified in game, reviewed |
| 7 | Diagnostics and release | **Done in 2.0.0 (offline); in-game checks pending** |
| — | 3.0.0 visual overhaul: one look (the bronze frame), the damage meter's buttons, the zone handed over to Siobi Minimap (its API 4) | Done in 3.0.0, checked in game over test builds 1–9 |

## Conventions

- Evolve, don't rewrite. Saved variables (`HereaboutsDB`, `HereaboutsCharDB`) keep their shape;
  old saved data loads.
- No API, event, field or frame name is used before it's checked: API_COMPATIBILITY.md labels
  each one **Verified in WoW Forever**, **Verified through documentation / source**, **Inferred
  but untested**, or **Unsupported**. Untested behaviour is never reported as verified.
- Questie's and What's Training's modules are outside code: every use is protected (`pcall`,
  type checks) and has a fallback; Questie's tables are never written to.
- Protected frames (the quest item buttons, Blizzard's tracker) are never moved, shown, hidden or
  given attributes in combat. In combat only their look changes.
- A quest item button never appears to belong to another quest (see "Secure quest item buttons").
- Expensive work is sliced (Questie's scan: 250 quests a frame) or event-driven; periodic timers
  only where nothing else tells (listed below).
- No unused code or settings. Offline tests for logic (`tests/run_tests.py`); game behaviour is
  checked in game (checklists below), never claimed from the tests.

## Architecture (1.12.0)

Load order (Hereabouts.toc): Core → Dungeons → Locations → QuestieSource → TrainerData → Training → Suggest → Session →
Progress → QuestItems → Tracker → Integrations → Options → Replace. Bindings.xml: the first three quest item buttons.

| File | Module | Does |
|---|---|---|
| Core.lua | `ns` | Settings defaults (`ns.DEFAULTS`), `LoadDB` / `ResetDB` (deep copies), the ignore list, `IsTrivial`, the error log (`NoteError`) |
| Dungeons.lua | `ns.DUNGEONS` | Static dungeon list: name, entrance zone, level range (Classic ranges, not verified for Forever) |
| Locations.lua | `ns.Locations` | The location model (1.10.0): `New` (checked map ID and 0-1 point), `FromSpawns` (Questie's 0-100 spawns by area → locations), `Filter` (by kind), `Maps`, world positions and yards (`WorldPos`, `PlayerPos`, `Yards`), `Nearest`, `Route` (nearest-next order) |
| QuestieSource.lua | `ns.Questie` | Binds Questie's modules (`QuestieLoader:ImportModule`); quests to pick up (a sliced scan of Questie's available set or database); where active quests are done (`ActiveQuestMaps`, `TurnInZone`, `GameQuestZone`); the set watcher; `/hab questie`, `/hab qinfo` |
| TrainerData.lua | `ns.TRAINER_DATA` | Trainer cities per class and faction, weapon masters' cities, the reputation discount (data only, 1.11.0) |
| Progress.lua | `ns.Progress` | Professions and weapon skills (`C_SkillInfo.GetSkillLineInfoByID`), history totals, `/hab progress` (1.11.0) |
| Training.lua | `ns.Training` | What's Training (`WT_API`): spells to train, trainer cities and prices with reputation |
| Suggest.lua | — | The quest log (`LogQuests`), zone filter (`InZone`), the quest log fingerprint (`QuestLogStamp`), combat focus (`CombatQuests`, `CombatFocusKey`, `ObjectiveKey`), `BuildSuggestions` (ranking, sections) |
| Session.lua | `ns.Session` | Session statistics (XP, gold gained, quests, rested), saved across a `/reload`; the session bars |
| QuestItems.lua | `ns.QuestItems` | Secure quest item buttons beside their quests (out of combat placed; in combat marked stale when the list changes) |
| Tracker.lua | — | The tracker frame, skins (Blizzard / FlareUI / EllesmereUI), pools, sections, animations, waypoints, the refresh scheduler, events, `/hab` |
| Integrations.lua | — | Every add-on Hereabouts works with, in one list (`ns.Integrations`): state (on / partial / loading / off) and what it gives, for the settings window and `/hab status` (1.9.0) |
| Suite.lua | `ns.Suite` | The author's addons together: each installed one's settings window shows them all as icon tabs (a shared list, `CalifaxOPAddons`); the same file in every addon |
| Options.lua | — | The settings window |
| Replace.lua | — | Replacing Blizzard's, FlareUI's and EllesmereUI's trackers |

### Refresh path

Events → `ns.Refresh(kind)` (merged: 0.2 s) → `Run`:
- `redraw`: draw the last list again (combat changed which sections show);
- `log`: rebuild only if `QuestLogStamp` (quests, completion, tracking, focus, items, headers, XP,
  level, objective texts) changed;
- full: `BuildSuggestions` → `Render`. Since 1.7.0 every step is protected and errors go to
  `ns.NoteError` (printed once, `/hab errors`).

Timers: the session bar repaints every 2 s while shown; distances in the list every 1 s; Questie's
set is watched every 3 s (only while bound and not scanning); combat focus is checked at most
twice a second (only in combat, on target / threat / nameplate events).

### Saved variables

- `HereaboutsDB` (account): settings (`ns.DEFAULTS` keys, `sectionOrder` since 1.12.0), `pos`,
  `ignoredQuests` (questID → { name, level }), `collapsedSections`, `hidden`, `borderVersion`,
  `layouts` (1.12.0: three slots { savedAt, values = the LAYOUT_KEYS }; kept by "Reset to defaults").
  `LoadDB` gives each missing setting a deep copy of its default; a table setting that's present
  stays as the player left it (in `sessionStats` and `hideIn*`, a missing key means off).
  `ResetDB` wipes and reloads the defaults, keeping `pos` and `ignoredQuests`.
- `HereaboutsCharDB` (per character): `session` (saved at `PLAYER_LOGOUT`, which also fires on
  `/reload`; restored when `PLAYER_ENTERING_WORLD` says it's a reload and it's under 15 minutes
  old and passes `Session.Check`; at a real login it goes into the history and is cleared);
  `history` (1.11.0: past sessions, newest first, at most 20: { at, dur, xp, quests, questXP,
  gold, from, to, approx }).

## Path traces (M1)

**Session.** `PLAYER_LOGIN` → `Session.Reset` (baseline: XP, max, level, money).
`PLAYER_ENTERING_WORLD (isInitialLogin, isReloadingUi)` with a reload → `Restore` (checked) →
`OnXP` / `OnMoney` count what came in during the loading screen. `PLAYER_XP_UPDATE` → `OnXP`
(`Gain`: one level up exact, more than one marked approximate). `PLAYER_MONEY` → `OnMoney` (money
in only). `QUEST_TURNED_IN (questID, xpReward, moneyReward)` → `OnQuest(xpReward)`.
`PLAYER_LOGOUT` → `Save`. Values: XP/h and time to level from the session's XP rate (after its
first minute); quests to level from the session's average quest XP.

**Saved variables.** `ADDON_LOADED` → `LoadDB` → `PlaceFrame`, `CreateOptions`. Reset (settings
window) → `ResetDB` → `PlaceFrame`, rescan, restyle.

**Questie.** `PLAYER_LOGIN` → `Questie.Init` → `Bind` (imports QuestieDB, QuestXP, TrackerUtils,
ZoneDB, QuestiePlayer, QuestieMap, QuestieLib, AvailableQuests; needs `IsDoable`, `GetQuest`,
`GetQuestLogRewardXP`) → polls Questie's readiness → `Scan` (sliced) over `AvailableQuests.
__availableQuests` when present (Questie's own rules and settings), else `QuestieDB.QuestPointers`
checked with `IsDoable`. The watcher rescans when the available set changes (`SameSet` against the
last scan's snapshot); `QUEST_ACCEPTED` drops one, `QUEST_REMOVED` / turn-ins / level-ups and
Questie's `CalculateAndDrawAll` (hooked) rescan.

**Secure quest item buttons.** `BuildSuggestions` → `LogQuests` (`GetQuestLogSpecialItemInfo`
per log index) → `Render` adds `{ itemID, icon, title, questID, row }` for shown active quests →
`QuestItems.Update`. Out of combat: `Apply` places button i at its row's screen spot (a secure
button anchored to a row would protect the rows), sets `item`, and records `questID` and the spot
(`at`). In combat: the list is kept for later (`pending`) and each shown button is checked
(`IsStale`): its quest still in the list, its row visible at the same spot → as is; else stale
(alpha 0.3, desaturated, a tooltip line). `PLAYER_REGEN_ENABLED` → `Apply(pending)`. Counts and
cooldowns repaint on `BAG_UPDATE_DELAYED` / `BAG_UPDATE_COOLDOWN` (not protected).

## Milestone 1 audit (1.6.1 source)

Severity: High = wrong data or a misleading control in normal play; Medium = in some situations;
Low = cleanup.

### Confirmed defects, fixed in 1.7.0

| # | Sev. | Defect | Fix |
|---|---|---|---|
| 1 | High | `QUEST_TURNED_IN`: the handler takes the first argument (questID) as `arg1`, then `select(2, ...)` of the rest: the **money** reward. "Quests this session (~N to level)" divided by money. | `OnQuest((...))`: the XP reward (Tracker.lua) |
| 2 | High | `LoadDB` handed out the default tables themselves (`hideInInstance`, `hideInCombat`, `sessionStats`, `borderColor`): a changed setting changed the default, so "Reset to defaults" restored the player's own choices. | Deep copies (`ns.Copy`) on load and reset (Core.lua) |
| 3 | High | Quest item buttons in combat: the list redraws (a quest done, sections hidden in combat, combat focus, a scroll), the secure buttons can't move, so a button could sit beside another quest's title. | Each button keeps its quest and spot; in combat a button no longer beside its quest is marked stale (dimmed, tooltip); placed again when combat ends (QuestItems.lua, Tracker.lua passes `questID`) |
| 4 | Medium | Questie's set watcher compared count and ID sum: different sets with equal counts and sums ({1,4}, {2,3}) looked unchanged, so no rescan. | An exact snapshot of the set, compared ID by ID (`Snapshot`, `SameSet`): no sorting, stops at the first difference (QuestieSource.lua) |
| 5 | Medium | Saved session restored without checks: a non-number or negative value (a hand-edited or damaged file) went into the totals or errored. | `Session.Check`: every field a finite, non-negative number of a sane size, else a fresh session (with the reason in `/hab status`) |
| 6 | Medium | XP across several level-ups between two readings counted only the first and last levels, silently. | Counted the same, marked approximate ("~", tooltip, `/hab status`); `Session.Gain` (pure) |
| 7 | Low | "Gold this session" / "Gold per hour" count money in only (spending isn't taken off), which the labels didn't say. | "Gold gained…" labels and a tooltip line on what counts |
| 8 | Low | A drawing error after a successful build wasn't caught (`Render` outside `pcall` on a full rebuild); every error printed on every rebuild. | Every step protected; `ns.NoteError` prints once, counts after; `/hab errors`, `/hab status` |

### Confirmed defects for later milestones (not changed in M1)

| # | Defect | Milestone |
|---|---|---|
| L1 | `Bind` writes `QA.xppHooked = true` into Questie's AvailableQuests module to remember its hook (writes to Questie's tables). | Fixed in 1.9.0 |
| L2 | `ns.EUITrackerOn` returns true when EllesmereUI's setting can't be read (`not (ok and on == false)`): unreadable counts as enabled. | Fixed in 1.9.0 |
| L3 | Questie internals read directly: `QuestiePlayer.currentQuestlog`, `QuestieMap.questIdFrames`, `AvailableQuests.__availableQuests` (protected, with fallbacks, but not behind one boundary). | Fixed in 1.9.0 |

### Potential risks (to investigate)

| # | Risk | Milestone |
|---|---|---|
| R1 | Zone filter: the game's quest map (`GetQuestUiMapID`) wins over Questie when present; a quest whose objectives span zones counts only where the game places it. | 1.8.0: fixed (defect 10) |
| R2 | Objective matching by text (`ObjectiveKey`, `finished(name)` substring match in `ActiveQuestMaps`): similar names can match ("Wolf" in "Wolf Pelt"). | 1.8.0: fixed (defect 11) |
| R3 | Combat focus reads unit tooltips (`C_TooltipInfo.GetUnit`) and the English "Threat" text; other locales fall back to the target only. Its fingerprint (`CombatFocusKey`) holds quest IDs, not objectives. | 1.8.0: the threat API added (defect 13), objectives in the fingerprint (defect 12); the tooltip's quest lines remain the only source of which quests a unit is for |
| R4 | Dungeon ranges and trainer cities / weapon masters are static Classic data; the reputation discount (10% at Honored and above) isn't verified on Forever. | M3 / M5 |
| R5 | Tracker replacement: Blizzard's tracker is re-parented to a hidden frame out of combat, alpha 0 as a backup in combat; restoring alpha and parent, and other addons' trackers, not yet audited. | 1.9.0: audited (defects 17, L2); FlareUI's own "Never" setting can't be read, see M3 |
| R6 | Quest item buttons: `SetAlpha` and texture changes on a protected button in combat are assumed allowed (only position, size, shown state and attributes are protected). Inferred, to verify in game. | M1 check |
| R7 | A quest item that runs out mid-fight is shown desaturated until the list is rebuilt out of combat. | — (by design) |

## Milestone 2 (1.8.0)

Audit of the location and combat focus code (1.7.0):

| # | Sev. | Defect | Fix |
|---|---|---|---|
| 9 | High | A quest no source could place counted as **elsewhere**: hidden by "only this zone" though nothing said it was elsewhere ("no match", and Questie "what's left has no known place"). | Three answers: here, elsewhere, can't tell; can't tell stays listed (`ns.LocationDecide`) |
| 10 | Medium | When the game's map named a zone for a quest, Questie wasn't asked: a quest over two zones counted only where the game's map put it, though what was left to do was here. | Every source is gathered; here when the game or Questie places what's left here |
| 11 | Medium | A finished objective line containing a name finished it: "Wolf Pelt: 5/5" finished the "Wolf" objective, so its places dropped out. | Exact match of the objective's words (`ns.ObjectiveMatches`) |
| 12 | Medium | Combat focus's fingerprint held quest titles only: when the objectives you were fighting for changed, the highlighted objective didn't follow until another change. | Each quest with its objectives, sorted (`ns.FocusKey`, pure); who you're fighting is left out (it isn't shown) |
| 13 | Low | Enemies fighting you were found by the English "N% Threat" tooltip line only. | The threat API too (`UnitThreatSituation`: on its threat list); either is enough, neither rules a unit out |
| 14 | Low | Enemy counting compared each name with the first one only (A, B, B counted 3 kinds). | Counted one by one and by distinct name ("Wolf x2", "3 enemies") |

Changes:
- `Suggest.lua`: `ns.LocationDecide(evidence)` (pure: here / elsewhere / nil, why, source),
  `InZone` gathers the evidence; callers keep a can't-tell quest listed. `ns.ObjectiveMatches`.
  Combat focus: `Fighting` (threat API or text), counting, `ns.FocusKey`, `ns.CombatFocusReport`.
- `QuestieSource.lua`: finished objectives by exact match.
- `Tracker.lua`: `/hab zone` shows here / elsewhere / can't tell, why, and the source's confidence;
  `/hab focus`.

## Milestone 3 (1.9.0)

Audit of the integrations (1.8.0), besides L1-L3 above:

| # | Sev. | Defect | Fix |
|---|---|---|---|
| 15 | Medium | What's Training: a missing or changed part of its API (`Status`, `GetSpells`, `IsReady` erroring) errored inside the list build: the **whole** tracker stopped, not just the Training section. | Each part checked (`Training.Capabilities`); a missing one empties only what it's for |
| 16 | Medium | L2's consequence: on the first login with EllesmereUI, an unreadable tracker setting switched "replace the tracker" on by itself (and said EllesmereUI's tracker was replaced). | `EUITrackerOn`: true / false / nil (can't tell); only a readable "on" switches replacing on |
| 17 | Low | Turning replacing off set Blizzard's tracker to alpha 1, not to the alpha it had (another addon's fade). | Its alpha is kept when Hereabouts takes its place and given back |
| 18 | Low | Every "Show on Map" added another TomTom waypoint; they piled up. | The previous Hereabouts waypoint is removed first (`TomTom:RemoveWaypoint(uid)`) |
| 19 | Low | The settings window's "Connected addons" had no EllesmereUI row, and didn't say when Questie or What's Training worked without some parts. | One list (`ns.Integrations`), with "partial" and what's missing; `/hab status` uses it |

Questie boundary (QuestieSource.lua): every module is imported and checked in `Bind`; Questie's
internals are read only through `AvailableSet`, `QuestLogEntry` and `MarkerFrames` (type-checked);
nothing is written into Questie's tables (hooks are remembered in a local weak table);
`Questie.Capabilities()` lists the parts this Questie has (database, spawns, quest XP, zones,
quest levels, available set, its quest log, its map markers), shown in `/hab questie`, the settings
window and `/hab status`. Every missing part falls back as before (the game's quest log and maps).

Tracker replacement, as audited: out of combat Blizzard's tracker (`ObjectiveTrackerFrame`, or the
older `QuestWatchFrame` / `WatchFrame`) is re-parented to a hidden frame (its original parent and
alpha remembered), alpha 0 as a backup if Blizzard shows it in combat; in combat nothing is
re-parented (`pending`, applied after combat); applied at `PLAYER_ENTERING_WORLD` and again 2 s
later (FlareUI and EllesmereUI set up their trackers around login). FlareUI's tracker: `SetNever`
(and its own "Never" calls are overruled while replacing); turning replacing off calls
`SetNever(false)` only if Hereabouts set it. Limitation: whether the player had set FlareUI's
tracker to "Never" before Hereabouts did can't be read, so turning replacing off shows it again.
EllesmereUI's: `_EQT_SetSuppressed("Hereabouts", on)`, Hereabouts' own suppression only.

## Milestone 4 (1.10.0)

One location model (Locations.lua): every place is `{ kind, map, x, y, label, source, name }`:
kind giver / objective / turnin / itemsource; the game's map ID; a point in 0-1 or none (somewhere
on that map); where it comes from; and for objectives what it's for (the mob, object or item, to
tell finished ones). Questie's spawns are turned into locations in one place (`Where`,
`ItemSources`, `StartLocations` in QuestieSource.lua, through `Locations.FromSpawns`), and every
user of them reads locations: the zone filter (`ActiveQuestMaps`, via `Locations.Maps`), Quests
Nearby (`StartMaps`, `Location`), the turn-in zone, the distances in the list, Show on Map, the new
active-quest waypoint and `/hab where`.

Findings and changes (1.9.0 source):

| # | Sev. | Finding | Change |
|---|---|---|---|
| 20 | Medium | Quests that start from an item had no place: Show on Map said "no location known" (seen in game: The Monogrammed Sash, Cortello's Riddle), and Quests Nearby's zone filter used the quest's own zone. | Where the item drops (its NPCs and objects) is where you pick it up (`itemsource`) |
| 21 | Low | Show on Map for a quest giver used the first spawn in your zone (else the first anywhere), not the nearest. | The nearest of all its spawns on your continent (`Locations.Nearest`) |
| 22 | Low | Spawn reading and conversion (area ID → map ID, 0-100 → 0-1, instance points -1,-1) was repeated in four places, distances in another. | One model; points outside the map become "somewhere on that map", never a false point |
| 23 | — | No way to go to an active quest's next place. | Right-click an active quest: "Waypoint to the nearest objective" (what's left, finished objectives dropped by exact name) or "Waypoint to the turn-in" (with Questie) |
| 24 | — | No route planning. | `Locations.Route`: a nearest-next visiting order (`/hab where` shows the order of what's left); the base for later route features |

Trainers and dungeon entrances: Dungeons.lua and Training.lua know them only by zone or city
name, with no map IDs or points that have been checked on Forever; they join the model when
verified places do (Milestone 5), rather than being given made-up coordinates.

## Milestone 5 (1.11.0)

| # | Change | Notes |
|---|---|---|
| 25 | Session history | A session goes into `HereaboutsCharDB.history` when it ends: at the next real login (`PLAYER_ENTERING_WORLD` isInitialLogin; not a `/reload`, not a loading screen), or on a reset. Kept: a minute or more with XP, quests or gold gained. The session bar's tooltip shows the last one. The session also knows the level it began at (saved, checked, restored) |
| 26 | `/hab progress` | Your level and how far into it, rested XP, this session, the past sessions' totals (time, XP, XP an hour, quests, levels, gold) and the last three, your professions (rank / max) and weapon skills (with how far below your level's cap: 5 a level) |
| 27 | Professions and weapon skills | `C_SkillInfo.GetSkillLineInfoByID` per skill line; a line the game doesn't answer for, or one you don't have, isn't shown (nothing made up). Weapon lines: Blizzard's paper doll IDs (verified in game by Equip This!); profession lines: the game's Classic IDs (verified in game for Alchemy, Cooking, First Aid, Herbalism) |
| 28 | Dungeons: your quests | Each suggested dungeon says how many of your quests are for it (quest log headings: "Gnomeregan", "Scarlet Monastery" for its wings); without "sort by level", dungeons you have quests for come first. Dungeons.lua's list is no longer handed out to be changed (copies) |
| 29 | Training: can you afford it | The Training section's "N to train - cost" says how much you're short |
| 30 | Trainer data apart | TrainerData.lua (cities, weapon masters, the 10% Honored discount), from What's Training's source; Training.lua keeps the logic |

## Milestone 6 (1.12.0)

| # | Change | Notes |
|---|---|---|
| 31 | Sections as modules | `ns.MODULES` (Core.lua): each section's key, name and its settings (shown, how many, only this zone). `Render` draws each from its own function (`DRAW[key]`, Tracker.lua) in the order of `sectionOrder`; `ns.SectionOrder()` always gives every section once (an old, damaged or missing order still works); `ns.MoveSection` |
| 32 | Layouts | What shows and how (`ns.LAYOUT_KEYS`: the sections' settings and order, hide in dungeons / combat, the session bar and its stats, objective / XP / quest giver / training lines), never the look (position, scale, opacity, colours, border). Three slots (`SaveLayout`, `LoadLayout`), as copies; "Reset to defaults" keeps them |
| 33 | Presets | Questing (the defaults), This zone, Dungeons, Minimal, Leveling: each the defaults plus its own settings (`ns.PRESETS`); applying one never changes the look |
| 34 | Layout tab | The settings window's new tab: the sections top to bottom (shown, Up / Down), the presets (hover for what each does), and the three slots (Save / Load, when saved). The window is 40 px wider for its sixth tab |

The visual design is unchanged: sections, headings, colours, skins and animations are drawn by the
same code as before, only in the order chosen.

## Milestone 7 (2.0.0)

| # | Change | Notes |
|---|---|---|
| 35 | `/hab report` | One line to copy (`ns.Report`, Tracker.lua) into the bug report form: version, client (`GetBuildInfo`), class and level; each add-on's state and Questie's missing parts; your quests here / elsewhere / can't tell with the confidence of what decided; the item buttons (shown, waiting for combat); the session and history count; the sections in order (off ones marked) and tracker replacement; the last Questie scan; the errors caught. Shown in the bug report window (`ns.ShowReport`, Options.lua; laid out as Equip This!'s fight records export and Questie's trace export): the form's link to copy at the top (the bug form with the version filled in, or the ideas form), what to do, the report line selected and ready to copy, four counters (your quests, session, errors caught, add-ons connected) and what's included / never included. The settings window's "Bugs & Feedback" button (top right, by the ×; the other form: feedback and feature requests) opens the same window (before 2.0.0 the Status page's button gave the link only). All windows are solid and come to the front whole when opened or clicked (`SetToplevel`): with several of the author's addons' settings open, they showed through and into each other Each `|` doubled so the box shows it as typed |
| 36 | `/hab perf` | `ns.Measure` (Core.lua) times each list build, redraw and skipped rebuild (`debugprofilestop`, else `GetTime`); `/hab perf` prints counts, averages and maxima since the last `/hab perf` (or login), then counts afresh. Questie's scan records quests looked at, where from, frames used, its work and the longest frame (`Questie.lastScan`) |
| 38 | Session bars | `S.STATS` (Session.lua) is the bars, not single values: XP (per hour, time to level), gold (per hour, gained), XP and quests this session, rested XP. Each bar's tooltip is its kind's (XP: rate, time to level, session XP, quests, rested; gold: rate, gained, gold to train now from What's Training's `GetSpells`). `S.FoldStats` folds 1.12.0's separate values (`ttl`, `gold`, `quests`) into their bars, in the settings and saved layouts; asked for after the M7 checks |
| 37 | Release check | `tests/check_release.py`: the version in the toc, CHANGELOG and README match; the toc's files exist and every Lua file is loaded; the release zip leaves the developer files out; the offline tests pass |

Tests added: 1.6.1's saved settings and session (from the v1.6.1 tag) load, keep the player's
choices, fill the new settings, and its session goes into the history at a real login (a
1.6.1-shaped session without `startLevel` / `approx` carries on over a `/reload`); a full rebuild,
redraws, every list event, a reset and a preset in combat with quest item buttons shown: no error,
nothing protected touched, the button still its own quest's (dimmed), placed for the new list when
combat ends; a 9000-quest Questie database scanned in slices of at most 251 quests, timed; the report
and `/hab perf`. They found no new defects.

The offline scan timing says nothing about the game's speed (the mock does no real work); the
numbers that count are `/hab perf` in game (checklist below).

## Known limitations (2.0.0)

- Distances, the nearest place and routes work on your continent only; nothing is guessed across
  continents.
- A quest no source can place is "can't tell" and stays listed under "only this zone".
- The quest log heading (a zone's name) is a weak source; Questie's spawns are for the quest in
  general and can span zones.
- Dungeon level ranges and entrances, trainer cities and weapon masters are static Classic data,
  not checked one by one in Forever.
- Combat focus's threat text ("N% Threat") is read in English only; the threat API works in every
  language.
- In combat a quest item button can't move, hide or change item: it dims until combat ends.
- Questie's quest log (`currentQuestlog`) and map markers (`questIdFrames`) are its internals:
  Questie 12.15.0 has no `currentQuestlog`; without them Hereabouts uses Questie's database.
- XP gained across several levels between two readings is approximate (marked "~").
- Profession skill lines seen in game: Alchemy, Cooking, First Aid, Herbalism; the others use the
  same API, not yet seen.
- Layouts and presets change what shows, never the look (position, scale, colours, border).

## Dungeon chains data (3.2.1)

`DungeonChainsData.lua` is generated, never edited by hand:

    lua5.1 tools/gen_dungeon_chains.lua <Questie Forever DB folder> <NeedRoll>/Data > DungeonChainsData.lua

- Five dungeons have two area IDs (entrance and inside); Questie files their quests under the inside one.
- NeedRoll's `Data/Quests.lua` (quests per dungeon) and `Data/Chains.lua` (chains, step info) are read at generation time; nothing of NeedRoll's ships. Questie comes first; a quest Questie's raw DB lacks (WoW: Forever's own) is made from NeedRoll's name, level, side, classes and the step before it in its chain. NeedRoll's raid attunement data isn't used: its source is CMaNGOS and Wowhead.
- Forever's own dungeons use their instance's area ID from AreaTable (client 1.60.1.71309).
- Left out: curated tracks (ProgressionData.lua), the Scepter of the Shifting Sands chain (Brood of Nozdormu reputation), profession quests (no skill check yet).
- A chain through several dungeons keeps its key where its last quest is done, else where Questie itself finds one of its quests, so followed tracks keep their keys. "Other quests" that became per faction (`dq-zulfarrak-other`, `dq-stratholme-other`) are moved to `-other-a` / `-other-h` once (`PR.MoveRenamed`).
- Raids (ProgressionData.lua, by hand): Onyxia, Molten Core, Blackwing Lair and (3.2.1) Naxxramas (9121 / 9122 / 9123, one of them by Argent Dawn standing). Questie's Forever data has no attunement quest for Zul'Gurub, Ruins or Temple of Ahn'Qiraj, and no quests for Hyjal.
- Coverage check: every quest NeedRoll lists for a dungeon is in that dungeon's tracks (or a chain listed there with "also"), except the curated, profession and Scepter ones.

## Testing

### Offline

```
pip install lupa
python3 tests/run_tests.py
```

35 tests (2.0.0): 1.6.1's saved data, a full rebuild in combat, a large Questie scan, the report
and `/hab perf`; the sections' order (old or damaged orders, moving, drawing in any order),
presets (what shows, never the look), layouts (copies, empty slots, kept by a reset), the settings
window building; session history (real login, reset, not on a /reload or zoning, minimum,
cap), progress (totals, weapon skill caps, skills from the game, report), dungeons' quests; the location model (checked maps and points, Questie's spawns, caps, filters),
distances / nearest / route on a mock world, Questie's places for a quest (givers, item starts,
objectives, turn-ins), an active quest's places left and its waypoint, `/hab where`; the Questie boundary (nothing written into its tables, missing parts reported,
a broken quest log), What's Training's parts, tracker replacement (parent and alpha back, nothing in
combat, an unreadable EllesmereUI setting), TomTom's one arrow; the location rule (every source, unknown kept), the zone filter keeping a quest
it can't place, exact objective matching, the combat focus fingerprint, enemies and threat (API or
text), quest ordering; the files load against the mock client; nested defaults (copies, reset, saved
settings kept, future nested defaults); the turn-in event's XP and money; XP across level-ups;
session save / restore and bad saved data; gold gained; Questie set changes; quest item buttons
(association, stale in combat, nothing protected changed in combat, placed again after); errors
and `/hab status`. The mock raises an error on any protected change to a secure button in combat.

### In-game checklist (Milestone 1 → 2)

1. Install 1.7.0, `/reload`: the tracker, its sections and its look as before; no Lua errors.
2. `/hab status`: version 1.7.0; Questie and What's Training as you have them; "errors caught: 0".
3. Session: note "Quests this session (~N to level)", turn in a quest that gives XP and money;
   ~N should be about (XP to level) / (the quest's XP), not / its money. `/reload`: the session
   numbers carry on.
4. Settings: tick a few "hide in combat" / "hide in dungeons" boxes, untick a session stat, change
   the border colour; Reset to defaults: they're back to the defaults (border brown, XP/h, time to
   level, gold/h on, nothing hidden); position and ignored quests unchanged. `/reload`, reset
   again: the same.
5. Quest item buttons: with two quests that have items, start a fight and finish one quest (or
   scroll the list, or let combat hide a section) during it: a button not beside its quest
   dims, its tooltip says so; no button sits at full brightness beside another quest's title.
   After combat: every button beside its own quest. No "action blocked" message.
6. Questie (if installed): the Quests Nearby section updates after accepting / turning in quests
   and on level-up as before.
7. Any error: `/hab errors`, screenshot it.

Results (1.7.0 test build):
- 1, 2: pass. `/hab errors`: "no errors caught this session".
- 3 (first part): pass. After one quest: "1 quest (~54 to level)" with 1,650 XP this session and
  1 h 52 m to level at 46.9k XP/h (about 87k XP left): about 1,600 XP a quest, the quest's XP (the
  money reward would have given a very different number). The new tooltip lines show.
- 3 (`/reload` carry-over), 4, 5, 6: pass (reported by the author: the session carries over a
  `/reload`; Reset to defaults restores the hide-in-combat / in-dungeons choices, session stats and
  border colour, keeping position and ignored quests; quest item buttons dim when the list changes
  in combat and are back beside their quests after; Quests Nearby updates).

Milestone 1 verified in game and reviewed.

### In-game checklist (Milestone 2 → 3)

1. Install 1.8.0, `/reload`: the tracker as in 1.7.0; no Lua errors.
2. `/hab zone`: each quest says here / elsewhere / can't tell, why, and which source (authoritative,
   Questie's data, quest log heading, unknown). Note any that look wrong (screenshot with the quest).
3. With "Active Quests: only this zone" on: a quest whose objectives are here but which is filed
   under another zone's heading (or spans two zones) shows; a quest that's really elsewhere doesn't.
4. A quest with an item objective named like a mob ("Wolf Pelt" and "Wolf", if you have one): after
   finishing the pelts, the quest still counts as here where the wolves are.
5. Combat focus: fight a quest mob without targeting it (it pulls you), then one you target; `/hab
   focus` in the fight names it and how it was found ("threat API" or "threat text"); the quest is
   highlighted, and the objective you're fighting for lights up; when that objective finishes the
   highlight follows.
6. Two mobs of one kind on you: `/hab focus` says "Name x2"; two kinds: "2 enemies".

Results (1.8.0 test build):
- 2: pass. In Orgrimmar, 15 quests, every one elsewhere, each with its reason: 11 by the game's map
  ("…places it in Stranglethorn Vale; Questie agrees", authoritative; one Forever quest, 96988,
  "Source of Power", in Alterac Mountains), 4 by Questie's data alone (Shadowshard Fragments, Scarab
  Shells, Tiara of the Deep, Gahz'rilla: no game map for them). None "can't tell".
- 3: pass. In Stranglethorn Vale: Mok'thardin's Enchantment, Voodoo Dues, The Bloodsail Buccaneers
  "here: the game's map places it here" (authoritative); the rest elsewhere with their reasons
  (Necklace Recovery's game map moved from Badlands to Loch Modan as the quest progressed).
- 5 (target): pass. `/hab focus`: "fighting Maury "Club Foot" Wilkins (found by your target's
  tooltip): Voodoo Dues: maury's clubbed foot"; "fighting Naga Explorer: Mok'thardin's Enchantment:
  naga explorer; Akiris by the Bundle: akiris reed" (one mob, two quests: a kill and a drop).
- 1: pass (no Lua errors on 1.8.0).
- 5 (no target): pass. Two Naga Explorers on you, no target: "fighting Naga Explorer (found by
  enemy nameplates (threat API))", then "fighting Naga Explorer x2 (found by enemy nameplates (threat
  API))": the threat API answers solo on Forever.
- 6: pass ("Naga Explorer x2").

Milestone 2 verified in game; awaiting review before Milestone 3.

### In-game checklist (Milestone 3 → 4)

1. Install 1.9.0, `/reload`: the tracker as in 1.8.0; no Lua errors.
2. `/hab questie`: each Questie part green (there) or grey (not available); send the list.
3. `/hab` > Status: five rows (Questie, What's Training, FlareUI, EllesmereUI, TomTom), each with
   its state; nothing overlaps.
4. Quests Nearby and Training as before (with Questie and What's Training).
5. "Replace the quest tracker": on, then off: Blizzard's tracker comes back as it was (if another
   addon fades it, faded as before); try turning it on in combat: it happens when combat ends.
6. TomTom (if installed): "Show on Map" on two quests: one Hereabouts arrow, not two.

Results (1.9.0 test build):
- 2: Questie 12.15.0, bound, 311 quests to pick up; every part there except "its quest log"
  (`QuestiePlayer.currentQuestlog` isn't a table in this version). Not new: 1.x read it the same way
  and found nothing; its map markers and database did the job. The Status page showed Questie as
  "partial" for it: such stand-in parts are now optional (`Capabilities()` 4th field) and only a
  missing essential part makes it partial.
- 3: pass. Five rows, each with its state; nothing overlaps.
- 4: pass. Quests Nearby and Training as before.
- 6: pass (TomTom installed since): Status "TomTom: Connected"; Show on Map on The Cook in the Cage:
  one arrow ("Wendel Mathers, 2621 yards away"). The Questie row green after the optional-parts
  change ("Connected: 311 quests you can pick up.").
- Seen: Show on Map on quests that start from an item (The Monogrammed Sash, Cortello's Riddle):
  "no location known" (their start is an item, not a quest giver). For Milestone 4 (one location
  model: an item start can point at where the item drops).
- 5: replacing off: the tracker (FlareUI's / Blizzard's) came back; Hereabouts, dragged to the same
  place, sits over it (its position is the player's; "Move under quest tracker" puts it below).
  In combat: pass (turned on mid-fight: it waited, and took effect when combat ended; no "action
  blocked").

Milestone 3 verified in game; awaiting review before Milestone 4.

### In-game checklist (Milestone 4 → 5)

1. Install 1.10.0, `/reload`: the tracker as in 1.9.0; distances in Quests Nearby as before; no
   Lua errors.
2. Quests Nearby: Show on Map on a quest that starts from an item (The Monogrammed Sash, Cortello's
   Riddle): a waypoint where the item drops ("starts from <item>: <mob>"), not "no location known".
3. Show on Map on a quest giver with several spawns: the nearest one.
4. Right-click an active quest: "Waypoint to the nearest objective"; it goes to the nearest place
   still to do (not to a finished objective's mobs). On a quest ready to turn in: "Waypoint to the
   turn-in".
5. `/hab where <questID>` (or with a quest focused, `/hab where`): places by kind with the nearest
   of each and its distance, and "left to do, nearest first: a > b > c". Send one.

Results (1.10.0 test build):
- 2: pass, with a fix: Show on Map on an item-started quest set a waypoint (23.2, 72.1) where
  there was none, but called it "Starts from an item". Now the waypoint names the item and who
  drops it ("starts from <item>: <mob>"), and the list line names the item ("Starts from <item>").
- 3: pass. "waypoint set: Wendel Mathers (44.3, 7.9)".
- 4: pass. "Waypoint to the nearest objective" on The Bloodsail Buccaneers: "objective: Captain
  Keelhaul (mob/NPC) (29.3, 88.3)".
- 5: pass. `/hab where 608`: 5 places; giver Fleet Master Seahorn (27.2, 77.0) 627 yd; 3 objectives,
  nearest Captain Keelhaul 1125 yd; turn-in Fleet Master Seahorn; "left to do, nearest first:
  Captain Keelhaul > Fleet Master Firallon > Captain Stillwater".
- 1: pass (the author: "M4 is good"); the item names on the list line and waypoint, checked.

Milestone 4 verified in game and reviewed.

### In-game checklist (Milestone 5 → 6)

1. Install 1.11.0, `/reload`: the tracker as before; no Lua errors.
2. `/hab progress`: your level, this session, "no past sessions yet"; your professions with their
   ranks, your weapon skills (send the output: which professions and weapons show is the check).
3. Play a few minutes (some XP), log out fully, log back in: `/hab progress` lists that session;
   the session bar's tooltip shows "Last session". A `/reload` in between doesn't add one.
4. Dungeons section: a dungeon you have quests for says "N of your quests".
5. Training: with less money than the total, the line says how much you're short.

Results (1.11.0 test build, Shaman 44):
- 1: pass.
- 2: pass. "professions: Alchemy 100/150, Cooking 18/75, First Aid 91/150, Herbalism 162/225";
  "weapon skills: Axes 195 (25 to go), Daggers 1 (219 to go), Defense 215 (5 to go), Maces 150,
  Staves 65, Two-Handed Axes 186, Two-Handed Maces 214 (6 to go), Unarmed 129": the profession
  skill lines answer on Forever; the cap is 5 a level (220 at 44).
- 3: pass. After logging out and in: "last 1 session: 1h 24m, 13.2k XP (9,450/h), 2 quests, gold
  gained 40s 42c"; this session started afresh.
- 4: pass. Zul'Farrak "3 of your quests", Uldaman "2 of your quests", listed first.
- 5: not applicable (enough money).

Milestone 5 verified in game; awaiting review before Milestone 6.

### In-game checklist (Milestone 6 → 7)

1. Install 1.12.0, `/reload`: the tracker exactly as in 1.11.0 (same sections, same order, same
   look); no Lua errors.
2. `/hab` > Layout: the five sections in order; move Dungeons to the top: the tracker follows at
   once; untick one: it goes.
3. Save the layout in slot 1. Apply "Minimal": active quests only, no session bar; the tracker's
   position, scale and colours unchanged. Load slot 1: back as it was.
4. Try "This zone" and "Dungeons" (hover each for what it does).
5. Reset to defaults (Status tab): slot 1 still says "saved".
6. The tabs fit the window (six of them), nothing overlaps on the Layout page.

Results (1.12.0 test build):
- 6: failed: the Layout page's section rows were drawn over "Your layouts" (their position was
  worked out on each refresh from a variable that had moved on to the last heading). Fixed (`top`).
- After the fix: 1-6 pass. The Layout page: five rows under their heading (Up greyed on the first,
  Down on the last), presets, three slots. Dungeons moved to the top: the tracker follows. Slot 1
  saved ("saved 28 Nov 01:15"). "This zone": Training and Dungeons off, the sections on "Zone".
  "Dungeons": Dungeons first, Quests Nearby off, Active Quests on "All". A reset keeps slot 1.

Milestone 6 verified in game; awaiting review before Milestone 7.

### In-game checklist (Milestone 7 → release)

1. Install 2.0.0, `/reload`: the tracker as in 1.12.0; no Lua errors. `/hab` > Status: every add-on
   as before.
2. Quest for a few minutes (a turn-in, a fight), then `/hab perf`: list builds, redraws and skips
   with their times, and the last Questie scan (quests, frames, ms). Run it again: "in the last N s"
   starts afresh. Note the numbers (the largest "at most" values especially).
3. `/hab report` (and "Bugs & Feedback", top right of the settings window): the bug report window: the form's link at
   the top, the note, the report line selected (Ctrl+C, paste it somewhere: version, client,
   add-ons, quests, buttons, session, sections, errors), the four counters. "Feedback / feature
   request": the link becomes the feedback / feature request form. Escape and Close close it.
4. In a fight with a quest item button shown, turn in or abandon a quest by its mob (or loot to
   finish one): no "action blocked", the button dims, then moves when combat ends.
5. Log out fully and back in: the session bar starts afresh, `/hab progress` lists the last one.
5b. (2.0.0, the merged bars) `/hab` > Session: two choices for XP and gold (your old ones kept).
   The XP bar reads "N XP/h · Level in …"; hover: XP per hour, time to level, XP and quests this
   session, rested. The gold bar: "…/h · +…"; hover: gold per hour, gained, gold to train now.
6. `python3 tests/check_release.py` (offline): passes.

Results (2.0.0 test build):
- 2: 540 s: 82 list builds, 15.02 ms on average, 37.80 ms at most; 82 redraws, 1.27 ms (2.58 at
  most); 10 skipped rebuilds, 0.53 ms. Questie's scan: 320 quests (its available set) over 2
  frames, 25.8 ms of work, 18.27 ms at most in a frame.
- 3: the report was complete (2.0.0, client 1.60.1 (71139), interface 16001; every add-on; 3 here,
  11 elsewhere, 0 can't tell; no errors). Asked for: a window like Equip This!'s fight records
  (Questie's trace export): the link at the top, what to do, the text to copy. Changed: the bug
  report window. Then: the button, renamed "Bugs & Feedback", moved to the settings window's top right, and the settings
  windows made solid and raised whole (several addons' windows open showed through each other).
- 4, 5: pass (history: two sessions listed; professions and weapon skills shown).

### Needs verification in WoW Forever

- `debugprofilestop` (rather than the `GetTime` fallback) giving `/hab perf`'s timings.
- Profession lines not yet seen (see Known limitations).
