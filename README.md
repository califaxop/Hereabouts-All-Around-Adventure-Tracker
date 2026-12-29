# Hereabouts: All-Around Adventure Tracker

**Your quest tracker, filtered to where you are.**

> For the best experience, use Hereabouts with **Siobi Minimap**: the list attaches under its square map as one frame.

Hereabouts shows only the quests you can work on in the zone you're in, judged by where their objectives and turn-ins are, not just the quest log heading. It also shows what to hand in, what to train and which dungeons fit your level. It works on its own; Questie and What's Training add more.

## Highlights
- **Zone-aware tracking:** active quests with objectives here, and quests ready to turn in here. One click on Zone / All switches to everywhere.
- **No tracking limit:** the zone filter decides what shows, not Blizzard's tracked-quest cap.
- **Quests to Turn In:** everything ready to hand in, in its own section.
- **Quests Nearby** (with Questie): the best-XP quests to pick up, with how far each quest giver is in yards and a one-click waypoint. Follows Questie's own settings.
- **Training** (with What's Training): what your trainer has for you, and what each city charges with your reputation.
- **Quest item buttons:** a button beside each quest with a usable item, in the margin left of its title (the list doesn't move for it): one click (or a keybind for the first three) uses it.
- **Session bars:** slim bars under the tracker. The XP bar (XP per hour, time to level): hover it for XP and quests this session and rested XP too. The gold bar (gold per hour, gained this session): hover it for what training costs you now. XP and quests this session, and rested XP, can have bars of their own.
- **Waypoints:** right-click an active quest for a waypoint to its nearest objective left, or to its turn-in once it's done (with Questie; TomTom's arrow too).
- **Combat focus:** in a fight, the quest of what you're fighting lights up where it is in the list.
- **Instances:** dungeons and raids, marked (Dungeon) or (Raid): the ones in your zone, or (All) also every one you're the level for or have quests for, and how many of your quests are for each.
- **Dungeon & Raid Progression:** Onyxia, Molten Core and Blackwing Lair attunements, the Seal of Ascension, the Scholomance key, and every classic dungeon's quest chains: every step, what's next, and the ones you follow in the tracker. Mark steps by hand where the game can't tell.
- **Your way:** order the sections, presets (Questing, This zone, Dungeons, Minimal, Leveling) and your own saved layouts; hide sections in dungeons or combat, replace Blizzard's tracker, FlareUI style.

## What each add-on unlocks
| | On its own | + Questie | + What's Training |
|---|---|---|---|
| Active Quests, Quests to Turn In | Yes, via Blizzard's quest map | Sharper zone matching | |
| Instances | Yes | | |
| Progression | Your progress, from the game | Quest givers, levels, prerequisites | |
| Quests Nearby | | Yes | |
| Training | | | Yes |

## Quick start
1. Optional: install **Questie** and **What's Training** (see the table above).
2. Type `/hab` to set it up. Move the list in Edit Mode (drag the Hereabouts box; it snaps to the minimap, the screen and the grid), or drag a heading when unlocked.

## Commands
| Command | Does |
|---|---|
| `/hab` (or `/hereabouts`) | Open settings |
| `/hab lock` / `unlock` | Lock or move the list |
| `/hab replace` | Replace Blizzard's quest tracker |
| `/hab zone` | Why each quest counts as in this zone, elsewhere, or can't tell, and how sure |
| `/hab focus` | In a fight: what combat focus sees and how it found it |
| `/hab where <quest>` | Every place known for a quest (or the focused one), nearest first |
| `/hab progression` | Dungeon & Raid Progression: attunements, keys, their steps |
| `/hab progress` | Your level, this and past sessions, professions and weapon skills |
| `/hab session` | Reset the session bar's numbers |
| `/hab questie` | What Hereabouts sees of Questie |
| `/hab status` | Version, Questie / What's Training, session, item buttons, errors |
| `/hab errors` | Errors caught this session |
| `/hab perf` | How long building and drawing the list takes, and the last Questie scan |
| `/hab report` | Bugs & Feedback: the form's link and a report to paste into it |

## Good to know
- With Questie, which quests show in Quests Nearby follows Questie's own settings (level, low-level, repeatable, dungeon and PvP quests).
- Without Questie there's no Quests Nearby: the game itself doesn't list quests you could pick up.
- Dungeon level ranges are the classic ones; WoW: Forever may differ.
- A quest Hereabouts can't place stays listed when the list is set to this zone (`/hab zone` says why).
- Works on English clients for dungeon zone matching.

## Updates
New versions come out every **Wednesday at 12:00 UTC** (8 PM Philippine time, 8 AM US Eastern). Urgent fixes ship sooner.

## Feedback
Found a bug, have feedback or want a feature? Click **Bugs & Feedback** at the top right of the settings window (or type `/hab report`): it gives you the form's link and, for a bug, a line to paste into it with everything we need. Or [open an issue](https://github.com/califaxop/Hereabouts-All-Around-Adventure-Tracker/issues/new/choose) directly: there's a short form for each.

## Recent changes
- **3.3.6:** We've fixed a gold bar sometimes staying across the tracker after an objective flashed (often at login).
- **3.3.5:** Ready for WoW: Forever 1.60.2: loads on 1.60.1 and 1.60.2.
- **3.3.4:** We've fixed The Barrow Deeps showing under Instances in Azshara: its entrances are in Mount Hyjal and Winterspring (the way in from Azshara is a portal inside Blackmaw Hold). In Winterspring its row now says Winterspring.
- **3.3.3:** We've fixed the addon's description at the top of the settings window running under the search box when several of our addons are installed: it now stops short of it, in a smaller font on two lines when it's long.
- **3.3.2:** We've made the list attach under Siobi Minimap with FlareUI or EllesmereUI installed too, while Siobi Minimap's map is the one in use (Siobi Minimap 1.3.0): one frame in your UI's look, the session rows inside it. We've made the list follow EllesmereUI's look (its Appearance page): EllesmereUI Style's flat box, WoW Forever's bronze frame, Blizzard Style's slim bronze line or Classic WoW UI's tooltip border, with Blizzard's gold in the last two. We've replaced "the game's" with Blizzard in the settings and chat (the quest tracker, maps and map pin).
- **3.3.1:** Ruins of Lordaeron shows in Instances in the Undercity (and Tirisfal Glades); the Blackrock instances show in both Burning Steppes and Searing Gorge.
- **3.3.0:** Dungeons is now Instances: dungeons and raids, marked (Dungeon) or (Raid); raids are level 60 (The Barrow Deeps, Hyjal Summit, Onyxia's Lair, and the rest as they open). All shows the ones in your zone, the ones you're the level for and the ones you have quests for. No section has a how-many setting any more: each lists everything (the list scrolls).
- **3.2.1:** Progression lists the dungeon quests it missed: Sunken Temple's Into the Depths (The Stone Circle) and Temple of Atal'Hakkar chains, more Gnomeregan, Razorfen Kraul, Uldaman and Zul'Farrak chains, and quests started by items that drop inside. WoW: Forever's own dungeons are in too, the tier 0.5 armor quests, and Naxxramas' attunement.
- **3.2.0:** With Siobi Minimap 1.2.0's map window, the list starts right under the map, with no bar of its own: the fold button sits in the minimap's bottom-left row after its clock, calendar and add-on count, in the same border as them, the settings button inside its top-right corner, and folded, only the map window shows. Folding the list, or one of its sections, under the minimap eases open and shut instead of popping.
- **3.0.2:** Forever's own dungeons use the level ranges Blizzard's group finder suggests (the same numbers as before).
- **3.1.0:** Dungeon & Raid Progression (`/hab progression`): Onyxia's Drakefire Amulet (both factions), Molten Core and Blackwing Lair attunement, the Seal of Ascension, the Scholomance Skeleton Key and every classic dungeon's quest chains, step by step; follow any of them in the tracker's new Progression section. Steps can be marked by hand where the game can't tell.
- **3.0.1:** Dungeons shows every dungeon in your zone, whatever your level: red while it's above you (with how many levels to go), grey once you're past it. With All, the best fits come first.
- **3.0.0:** One look of our own: the bronze frame of Forever's player frame, shared with Siobi Minimap (the Classic look is gone; FlareUI and EllesmereUI keep theirs). Buttons styled after the damage meter's (Zone / All, collapse / expand, the settings gear). The top bar names your zone, and Siobi Minimap 1.1.0 drops its own while it shows. Dungeons in your zone show up to 10 levels early, dimmed; The Shaper's Terrace is 58-60. No Zone / All on Quests Nearby; larger quest item buttons.
- **2.4.0:** We've made right-clicking a session bar ask "Do you want to reset your current session stats?" (Yes / No) before it resets, so a stray click no longer clears your session.
- **2.3.2:** We've fixed Active Quests' zone filter counting a quest as in your zone when its marker was only on a neighbouring zone's edge of your map (Krom'Grul, in the Burning Steppes, showed in Rivergladess).
- **2.3.1:** We've pinned the Hereabouts bar (attached under Siobi Minimap) to the top of the list: its buttons stay put while the quests scroll under it. Fixed: quest item buttons showed outside the list (over the minimap) when you scrolled; now they show only beside a quest wholly in view. Quest item buttons also have a bronze border and sit centred on their quest's entry.
- **2.3.0:** Hereabouts in Edit Mode, in Edit Mode's own look: drag its box to move the list, click it for scale, width, height, snapping and Reset; arrow keys nudge it. While you drag, it snaps to the minimap, the screen's middle and edges, Blizzard's frames and Edit Mode's grid (hold Shift to place it freely), and stays attached to what it snapped to. Sliders now move 1 at a time, and you can type any value. With Siobi Minimap installed, the list attaches flush under the minimap as one frame, with a Hereabouts button that folds the list into a slim bar and quick buttons for our addons' settings.
- **2.2.2:** We've added a Changelogs tab to the settings window (the note icon at the end of the icon row): the latest changes to each of our addons you have installed.
- **2.2.1:** Fixed: inside WoW: Forever's new dungeons, "quests in your zone" listed quests from the whole continent (those dungeons have no map of their own). Now only the dungeon's own quests show.
- **2.2.0:** WoW: Forever's own dungeons are suggested too (Hall of Thanes, Ruins of Lordaeron, Excavation Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold, The Shaper's Terrace), with their zones and level ranges as Blizzard's map shows them.
- **2.1.0:** A new settings window in Blizzard's own Settings design (the same with any UI installed): pages down the left, Blizzard's checkboxes, sliders and buttons, and a search box that jumps to any setting. Zone / All matches the headings' style: Blizzard's red button (classic headings too), EllesmereUI's own button in its style. With several of the author's addons installed, each settings window shows them all as icon tabs at its top left: click one for its settings, in the same place.
- **2.0.0:** A thorough rework in seven steps, each tested in game. The zone filter is smarter: a quest Hereabouts can't place stays listed, a quest over two zones shows where what's left is, and `/hab zone` explains each decision. Quests that start from an item have a place (where it drops), and right-click an active quest for a waypoint to its nearest objective or its turn-in. Fixed: quest money counted as XP, "Reset to defaults" missing some settings, a quest item button ending up beside another quest in combat (it now dims until combat ends), a change in What's Training stopping the whole tracker. Session history and `/hab progress` (levels, sessions, professions, weapon skills). A Layout tab: order the sections, presets, three saved layouts. The session bar is two bars now: XP (per hour, time to level) and gold (per hour, gained); hover each for all its numbers, training costs included. "Bugs & Feedback" (top right of the settings) gives the form's link for bug reports, feedback and feature requests, and a report to paste into a bug report. New commands: `/hab status`, `/hab errors`, `/hab zone`, `/hab focus`, `/hab where`, `/hab progress`, `/hab perf`, `/hab report`. Full list: CHANGELOG.md.
- **1.12.0 (test build):** New Layout tab: order the sections yourself and show or hide each, pick a preset (Questing, This zone, Dungeons, Minimal, Leveling), and save up to three layouts of your own to load back. Presets and layouts change what shows, never the look.
- **1.11.0 (test build):** Session history: each session is kept when it ends (your next login or a reset); the session bar's tooltip shows the last one. New `/hab progress`: your level, this and past sessions (totals, XP an hour), professions and weapon skills (how far below your level's cap). Dungeons show how many of your quests are for each, and Training says how much you're short.
- **1.10.0 (test build):** Quests that start from an item now have a place: Show on Map goes to where the item drops instead of "no location known". Show on Map picks the quest giver's nearest spawn. Right-click an active quest for "Waypoint to the nearest objective" or "Waypoint to the turn-in" (with Questie). New `/hab where <quest>` lists every place known for a quest and what's left, nearest first.
- **1.9.0 (test build):** Sturdier add-on connections. Fixed: a change in What's Training could stop the whole tracker (now only the Training section empties); with EllesmereUI, an unreadable tracker setting switched tracker replacement on by itself; turning replacement off brought Blizzard's tracker back fully shown even if another addon had faded it. Show on Map keeps one TomTom arrow. Hereabouts no longer writes into Questie's tables, and `/hab questie` and the Status page show which parts of Questie (and What's Training) are available.
- **1.8.0 (test build):** Smarter zone filter: a quest Hereabouts can't place stays listed instead of being hidden as "elsewhere", and a quest over two zones shows where what's left to do is. Fixed: finishing an item objective ("Wolf Pelt") could drop a similarly named mob objective ("Wolf") from the zone check. Combat focus follows objective changes and also uses Blizzard's threat information to find mobs fighting you. `/hab zone` explains each decision and how sure it is; new `/hab focus`.
- **1.7.0 (test build):** Fixed: "Quests this session (~N to level)" counted each quest's money as its XP. Fixed: "Reset to defaults" didn't reset the hide-in-combat / in-dungeons choices, the session stats or the border colour. Fixed: in combat a quest item button could end up beside another quest when the list changed; it now dims (its tooltip says which quest it's for) and moves back when combat ends. Fixed: Quests Nearby could miss a change in Questie's quests. The session bar says "gold gained" (spending isn't taken off) and marks XP across several level-ups at once as approximate. New: `/hab status`, `/hab errors`.
- **1.6.1:** Quest item buttons are bigger (20 px, from 14) and sit in the margin left of their quest's title, so the Active Quests list no longer shifts right when a quest has an item. Fixed: with EllesmereUI installed, the list's text is readable again (EllesmereUI's quest tracker shrinks Blizzard's tracker fonts to 1 px, and Hereabouts took its font sizes from them). No style settings any more: the tracker's look follows EllesmereUI or FlareUI on its own whenever one is installed.
- **1.6.0:** Quests to Turn In shows where to turn each quest in (its zone, or "here") when the section is set to All zones.
- **1.5.0:** Quest item buttons now sit beside their quest in Active Quests: a small button left of the quest's [level] (the active quests move over a little to make room, all aligned), instead of a separate bar. In combat, the quest of what you're fighting is highlighted where it is instead of moving to the top. Soft animations: an objective that progresses flashes its count, and the combat highlight fades in and out (Settings, Lists: Soft animations).
- **1.4.0:** Works with FlareUI and EllesmereUI: Hereabouts takes over their quest trackers (it turns itself on the first time it finds one; /hab to change), and in EllesmereUI's style the tracker, session bar and settings use its panel colour, accent and font (the settings window painted by EllesmereUI's own skinning API).
- **1.3.0:** In combat, the quest of what you're fighting (to kill it, or for what it drops) is marked light blue and moved to the top of Active Quests, with the objective it counts for lit up: your target first, else the enemies fighting you (from their nameplates, so a mob that jumps you counts too). Back to normal when combat ends (Lists, "In combat: mark my enemy's quests", on by default).
- **1.2.1:** Session stats survive a `/reload`: they only start over when you log in again (or reset them yourself).
- **1.2.0:** Cleaner section headings: the title with one bronze line under it, Blizzard's own +/- to collapse, and Zone / All as a proper button. Prefer the earlier look? Tick "Classic section headings" in /hab, Tracker.
- **1.1.4:** Native look: the tracker, session bars and settings use Blizzard's own tooltip border in bronze (without FlareUI style), and the session numbers are in the quest names' gold so they stand out from their labels.
- **1.1.3:** Lighter: the tracker skips rebuilding when a quest log update changes nothing it shows, and entering or leaving combat only redraws it.
- **1.1.2:** The "Report a bug / suggest" link box is solid now and stays put over the settings window until you close it.
- **1.1.1:** The old XPPlanner carry-over folder is gone (the CurseForge app removes it for you). If you never logged in with 1.1.0, your settings start fresh.
- **1.1.0:** The addon folder is now **Hereabouts**. Your settings come over automatically on first login (a small "XPPlanner" carry-over addon shipped alongside for that). Quest item keybinds stay as they were.
- **1.0.0:** First full release as Hereabouts: says hello on login ("Type /hab to set up Hereabouts") and the feedback button links to the new repo.
- **0.22.1:** New short command `/hab` (also `/hereabouts`); the old `/xpp` still works.
- **0.22.0:** XP Planner is now **Hereabouts**: same addon, same settings, a name that says what it does.
- **0.21.2:** Fix: the tracker shrinks again in combat when sections hide (the quest item buttons had locked its size).
- **0.21.1:** Quest colors (low-level grey, ready-to-turn-in green, far quest givers dimmed); Quests Nearby's distance moves to the right of the quest name.
- **0.21.0:** Quest item buttons (with keybinds) and session bars: XP per hour, time to level, gold per hour and more.
- **0.20.1:** Quests Nearby fills in by itself once Questie is ready (no more Rescan). New "Report a bug / suggest" button in the settings.
- **0.20.0:** Quests to Pick Up is now Quests Nearby, with distances in yards, and follows Questie's own settings. Active quests and turn-ins no longer need Questie.
- **0.19.0:** Quest tracking ticks no longer hide or dim quests (the Zone / All switch decides); "Show every quest I can take" for Quests to Pick Up (any level you can take, repeatable, no XP). Quests above your level to accept no longer show.
- **0.18.1:** Your focused quest stays in Active Quests, even when it's ready to turn in.
- **0.18.0:** New Quests to Turn In section, with its own Zone / All switch.
- **0.17.0:** Training shows what each city charges with your reputation.
- **0.16.3:** Works with Questie's latest update again; new `/hab questie` check.
- **0.16.2:** Click a quest to pick up for a map waypoint on its quest giver.
- **0.16.1:** Dungeon quests count inside the dungeon; hide sections in dungeons or combat; finished objectives hidden.
- **0.16.0:** Zone / All switch for Dungeons.
- **0.15.2:** Zone filter follows Blizzard's quest map and your unfinished objectives.
