# Changelog

## 3.3.6

- We've fixed a gold bar sometimes staying across the tracker, often at login: when an objective's count changed, its line flashes gold, and if the tracker redrew before the flash ended without that line, the flash stayed on where the line had been.

## 3.3.5

- We've made Hereabouts ready for WoW: Forever 1.60.2 (on the test realm now): it lists both 1.60.1 and 1.60.2, so it won't show as out of date when 1.60.2 arrives. We checked what it uses against 1.60.2's code and nothing it needs changes.

## 3.3.4

- We've fixed The Barrow Deeps showing under Instances in Azshara: its entrances are in Mount Hyjal and Winterspring (the way in from Azshara is a portal inside Blackmaw Hold). In Winterspring its row now says Winterspring.

## 3.3.3

- We've fixed the addon's description at the top of the settings window running under the search box when several of our addons are installed: it now stops short of it, in a smaller font on two lines when it's long.

## 3.3.2

- We've made the list attach under Siobi Minimap with FlareUI or EllesmereUI installed too, while Siobi Minimap's map is the one in use (Siobi Minimap 1.3.0): one frame in your UI's look, the session rows inside it.
- We've made the list follow EllesmereUI's look (its Appearance page): EllesmereUI Style's flat box, WoW Forever's bronze frame, Blizzard Style's slim bronze line or Classic WoW UI's tooltip border, with Blizzard's gold in the last two.
- We've replaced "the game's" with Blizzard in the settings and chat (the quest tracker, maps and map pin).

## 3.3.1

- We've fixed Instances leaving out Ruins of Lordaeron in the Undercity, where its entrance is (it shows in Tirisfal Glades too).
- We've added Burning Steppes and Searing Gorge to Blackrock Depths and Lower and Upper Blackrock Spire: the mountain has an entrance from each.

## 3.3.0

- We've renamed Dungeons to Instances: it lists raids as well as dungeons now, each marked (Dungeon) or (Raid). Raids are level 60: The Barrow Deeps and Hyjal Summit (Mount Hyjal) and Onyxia's Lair (Dustwallow Marsh); the others join the list when they open on Forever.
- We've changed what All shows: the instances in your zone, every one you're the level for, and every one you have quests for. Zone still shows every one in your zone.
- We've removed the how-many setting from every section: each one now lists everything it has (the list scrolls once it's taller than the tracker). /hab quests <n> is gone with it.
  The Barrow Deeps' and Hyjal Summit's entrances are from guide sites (unverified): neither Questie's data nor Blizzard's tables have them yet.

## 3.2.1

- We've fixed Progression missing dungeon quests filed under a dungeon's inside, among them Sunken Temple's Into the Depths (The Stone Circle), The Temple of Atal'Hakkar and In Eranikus' Own Words, and more chains for Gnomeregan, Razorfen Kraul, Uldaman and Zul'Farrak. Quests started by an item that drops inside (The Unsent Letter, Baron Aquanis) and a few more are now listed too.
- We've added WoW: Forever's own dungeons to Progression, from the Hall of Thanes to the Shaper's Terrace, with their quest chains and other quests, and the tier 0.5 armor quests (Saving the Best for Last). Where a dungeon's other quests now differ by faction, what you followed or set by hand there carries over.
- We've added Naxxramas' attunement to Progression: The Dread Citadel - Naxxramas, whichever of its three versions your Argent Dawn standing gives (Honored, Revered or Exalted). Zul'Gurub and both Ahn'Qiraj raids need none.

## 3.2.0

- We've refit the minimap to the player frame. The zone's name sits on a pill at the top, with the tracking button and the day / night badge right against it (both in the same round frame), above anything on the map, the clock, calendar, add-on count and the list's fold button (Hereabouts' logo while the list is folded) sit in one row at the bottom left, each in the same border, level with the coordinates in the bottom right, the settings button sits inside the top-right corner, N, E, W and S mark the edges, and the zoom buttons appear when you move the cursor over the map. The list opens under the map on the frame's own bronze band, with no extra lines over it or over the session stats. Folding the list, or one of its sections, under the minimap eases open and shut instead of popping. (With Siobi Minimap 1.2.0.)
- We've added a tip, shown once in chat when Siobi Minimap isn't installed: for the best experience, use Hereabouts with Siobi Minimap.

## 3.1.0

- We've added Dungeon & Raid Progression (/hab progression, or Settings, Lists): Onyxia's Drakefire Amulet (Alliance and Horde), Molten Core and Blackwing Lair attunement, the Seal of Ascension and the Scholomance Skeleton Key. Open a dungeon or raid for every step, who gives it, what's left and what comes next.
- We've added every classic dungeon's quest chains to Progression, from Ragefire Chasm to Stratholme: each chain step by step with its lead-in quests, side quests marked optional, and each dungeon's other quests. Class quests show only for that class; WoW: Forever's own dungeons aren't covered yet (Questie has no quests for them).
- We've made each quest in the Progression window clickable: a waypoint to where you pick it up (for a quest giver inside a dungeon, its entrance), or, once it's in your log, to what's left of it or its turn-in.
- We've made taking a quest from a chain, key or attunement start following it in the tracker's Progression section (untick it in the window to stop; Settings, Lists turns this off). Chains you're already on are followed when you log in.
- We've listed each followed chain's current quest under it in the tracker: in your log, left-click opens it and right-click offers Focus Quest like any quest (its objectives show in Active Quests); not taken yet, who gives it, and a click puts a waypoint there.
- We've added a Progression section to the tracker: tick a track in the window to follow it there, with its status and next step. Where the game can't tell, mark steps done by hand, or set a whole track to By hand.
- We've evened out the lines under the zone name and above the session stats: they now end as far from the frame's right edge as they start from its left.
- We've made the list start, when you open it from the bar, just where the folded frame ended, instead of moving up into the bar's row.
- We've sharpened the frame's bottom corners: the box's bottom edge now sits on a whole screen pixel, so the corners' art no longer blurs into a bright knot.

## 3.0.2

- We've switched WoW: Forever's own dungeons to the level ranges Blizzard's group finder suggests (the numbers you see stay the same).

## 3.0.1

- We've made Dungeons show every dungeon in your zone, whatever your level, coloured by how it fits you: red while it's above you (with how many levels to go), grey once you're past it. With All, the ones that fit you best come first.

## 3.0.0

- We've given Hereabouts one look of its own: the bronze frame of WoW: Forever's player frame on the Game Menu's dark background, the same frame as Siobi Minimap. The Classic look (and its Border and Classic section headings settings) is gone; FlareUI and EllesmereUI users keep their UI's look.
- We've restyled the buttons after the damage meter's: Zone / All in its session box, its collapse / expand buttons for each section, and its settings gear (one settings button on the top bar).
- We've made the top bar name your zone, a size above the section headings. With Siobi Minimap 1.1.0 or later, the minimap's header drops its own zone name while the bar shows (turn Top bar off and it comes back).
- We've added dungeons in your zone you're not level for yet (up to 10 levels early): dimmed, with how many levels to go, instead of "None in this zone". The Shaper's Terrace is now 58-60, as Blizzard's map shows.
- We've removed Zone / All from Quests Nearby (it's always about where you are), and made quest item buttons a little larger, centred in the list's margin.

## 2.4.0

- We've made right-clicking a session bar ask "Do you want to reset your current session stats?" (Yes / No) before it resets, so a stray click no longer clears your session. The Reset button in the settings and `/hab session` still reset at once.

## 2.3.2

- We've fixed Active Quests' zone filter counting a quest as in your zone when its marker was only on a neighbouring zone's edge of your map (Krom'Grul, in the Burning Steppes, showed in Rivergladess). A quest marker on your zone's map now counts only if it's in your zone (the marker's own map
  and the map at its position); `/hab zone` says when one was left out, and why.

## 2.3.1

- We've pinned the Hereabouts bar (attached under Siobi Minimap) to the top of the list: its
  buttons stay put while the quests scroll under it.
- We've fixed quest item buttons showing outside the list (over the minimap, past the list's edges)
  when you scroll: a button now shows only beside a quest wholly in view.
- We've given quest item buttons a border (a bronze line, like the list's) and centred each one on
  its quest's whole entry, title to last line.

## 2.3.0

- We've added Hereabouts to Edit Mode, in Edit Mode's own look: drag its box to move the list, or
  click it for its scale, width, max height, snapping and Reset position. Once selected, the arrow
  keys move it 1 at a time (Shift: 10); hold one to keep it moving. `/hab editmode` shows what your
  client offers. The box covers all you see of the list: its border and the session bars.
- We've added a Width setting (Settings, Look, and Edit Mode's panel).
- We've added snapping: while you drag it (in Edit Mode, or by a heading when unlocked), the list
  lines up with the minimap, the middle and edges of your screen, Blizzard's frames, and Edit Mode's
  grid while it shows. Gold guide lines show what it's lining up with. Hold Shift to place it freely.
- Put it against the minimap (or another frame) and it stays attached: it moves with the minimap
  when you move that in Edit Mode. Lined up with a frame across the screen, it stays put instead. Settings, Tracker: Snap to frames, Snap to Edit Mode's grid.
- We've made the size sliders move 1 at a time (scale and background opacity: 1%), and added a
  box beside every slider (Settings and Edit Mode's panel) where you can type any value; press
  Enter to use it.
- We've added a Hereabouts bar on top of the list while it's attached under Siobi Minimap: its Hereabouts button (left; our addons' settings as small round buttons beside it) folds the
  whole list (and the session bars) into that bar, a slim strip under the minimap; click it again to open it.
  Settings, Tracker: Collapsible bar with Siobi Minimap (on by default).
- We've made the list attach under Siobi Minimap when it's installed: flush under the minimap, at its
  width, in its border (the player frame's bronze border), as one frame: four corner studs, the list
  starting right at the map's bottom edge, the session bars as rows inside the same frame. It moves with the minimap (move the minimap in Edit Mode).
  Settings, Tracker: Attach under Siobi Minimap (on by default; untick to place the list on its
  own). The bar and attaching work only between our own addons: not while FlareUI
  or EllesmereUI style the list (they bring their own minimaps).

## 2.2.2

- We've added a Changelogs tab to the settings window (the note icon at the end of the icon row): the latest changes to each of our addons you have installed.

## 2.2.1

- Fixed: in WoW: Forever's new dungeons (Krol'dok Stronghold...), "quests in your zone" listed
  quests from all over the continent. Those dungeons have no map of their own, so the game answers
  "where are you" with the whole continent, and every quest on it counted as here. A continent (or
  the world) is no longer taken for your zone: the dungeon's own quests (filed under its name in your
  quest log) are listed, the rest counted as elsewhere. `/hab zone` shows the map the game gives.

## 2.2.0

- WoW: Forever's own dungeons are suggested too: Hall of Thanes, Ruins of Lordaeron, Excavation
  Site: Wetlands, City of Dalaran, The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw
  Hold and The Shaper's Terrace, with their zones and level ranges as Blizzard's map shows them
  (from Forever's own game tables, and checked in game).

## 2.1.0

- A new settings window in Blizzard's own Settings design: the same frame, the pages listed down
  the left under headings, each page's title with its divider, gold setting names on the left with
  Blizzard's checkboxes, sliders (with arrows) and buttons on the right, under white section
  headings. Hover a setting for what it does.
- Search: type part of a setting's name in the box at the top right, then pick it (or press Enter)
  to jump to it, flashing.
- Defaults (on the Status page) asks before putting every setting back.
- The settings, Ignored Quests and Bugs & Feedback windows always use Blizzard's look now,
  whatever UI is installed; the tracker still follows FlareUI and EllesmereUI.
- Zone / All on the list's headings: Blizzard's red button with classic headings too (as with the
  clean ones), and EllesmereUI's flat button in its style. FlareUI keeps its bronze box.
- Tidied: the settings windows' old FlareUI / EllesmereUI styling and the unused border colour
  setting are gone.
- With several of the author's addons installed, each settings window shows them all as icon tabs at its top left: click one for its settings, in the same place.

## 2.0.0 (the development plan: Milestones 1-7)

The first release of the development plan. 1.7.0 to 1.12.0 below were test builds of its
milestones (not published); 2.0.0 is all of them, plus Milestone 7:

- New "Bugs & Feedback" window (the button at the top right of the settings window, or `/hab report`), for bug reports, feedback and feature requests: the form's link
  at the top and one line to copy into it with everything a report needs: version and client, the
  connected add-ons and any missing parts, where your quests count (here, elsewhere, can't tell,
  and what decided), the quest item buttons, the session, your sections and the errors caught.
  Never your name, realm or guild.
- The session bar: XP per hour and time to level are one choice and one bar, gold per hour and
  gold gained another. Hover the XP bar for everything on XP (per hour, time to level, this
  session, quests, rested), the gold bar for everything on gold (per hour, gained, and what
  training costs now, with What's Training). Your earlier choices carry over.
- New: `/hab perf`: how long building and drawing the list takes, and the last Questie scan.

## 1.12.0 (Milestone 6: modular interface; test build)

- New Layout tab: put the sections in your own order (Up / Down) and show or hide each.
- Presets: Questing, This zone, Dungeons, Minimal, Leveling (they change what shows, never the
  look).
- Three slots to save your layouts and load them back; "Reset to defaults" keeps them.

## 1.11.0 (Milestone 5: character progression; test build)

- Session history: each session is kept when it ends (your next login, or a reset), up to 20;
  the session bar's tooltip shows the last one.
- New `/hab progress`: your level, this session, your past sessions' totals and XP an hour, your
  professions and weapon skills (and how far each weapon skill is below your level's cap).
- Dungeons say how many of your quests are for each, and (unless sorting by level) list those first.
- Training says how much you're short when your money doesn't cover it.

## 1.10.0 (Milestone 4: one location model; test build)

- Quests that start from an item have a place: Show on Map goes to where the item drops (it said
  "no location known"), and Quests Nearby's zone filter counts them there.
- Show on Map goes to the quest giver's nearest spawn, not the first one in your zone.
- Right-click an active quest: "Waypoint to the nearest objective" (what's still to do) or
  "Waypoint to the turn-in" (with Questie).
- New `/hab where <quest>`: every place known for a quest, the nearest of each kind, and what's
  left in nearest-first order.
- Under the hood: one location model for every place Hereabouts knows.

## 1.9.0 (Milestone 3: integration compatibility; test build)

- Fixed: a change in What's Training could stop the whole tracker; now only its Training section
  empties.
- Fixed: with EllesmereUI, a tracker setting Hereabouts couldn't read switched "replace the quest
  tracker" on by itself.
- Fixed: turning tracker replacement off brought Blizzard's tracker back fully shown, even if
  another addon had faded it.
- Show on Map keeps one TomTom arrow from Hereabouts instead of adding one each time.
- Questie: Hereabouts no longer writes into Questie's own tables, reads its internals in one
  checked place, and `/hab questie` and the Status page show which of Questie's parts are there.
- The Status page lists EllesmereUI too, and says when an add-on works without some of its parts.

## 1.8.0 (Milestone 2: quest and location intelligence; test build)

- With "only this zone" on, a quest Hereabouts can't place stays listed (it was hidden as
  "elsewhere").
- A quest over two zones shows where what's left to do is, not only where Blizzard's map points.
- Fixed: finishing an item objective could drop a mob objective with a similar name ("Wolf Pelt"
  and "Wolf") from where the quest counts as here.
- Combat focus: the lit objective follows as objectives change; mobs fighting you are found by the
  game's threat information too (not only the English "Threat" line).
- `/hab zone` says here / elsewhere / can't tell, why, and how sure; new `/hab focus` shows what
  combat focus sees.

## 1.7.0 (Milestone 1: reliability and data integrity; test build)

- Fixed: "Quests this session (~N to level)" used each quest's money reward as its XP.
- Fixed: "Reset to defaults" didn't reset the "hide in combat / in dungeons" choices, the session
  stats shown or the border colour (changing them changed the defaults too).
- Fixed: in combat, a quest item button could end up beside another quest when the list changed
  (a quest finished, a section hidden in combat, a scroll). Such a button now dims, its tooltip
  says which quest it's for, and it moves back beside its quest when combat ends.
- Fixed: Quests Nearby could miss a change in Questie's available quests and not update.
- The session survives damaged saved data (it starts afresh instead), and XP across more than one
  level-up at once is marked approximate ("~").
- Gold in the session bar is "gold gained": money in, spending not taken off (the labels say so).
- Errors are shown once and kept: `/hab errors`. New: `/hab status`.

Earlier versions: see "Recent changes" in README.md.
