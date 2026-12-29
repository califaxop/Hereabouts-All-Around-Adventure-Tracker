-- What's new (the Changelogs tab in the settings window, Suite.lua): the latest versions, newest
-- first, in players' words ("We've fixed...", "We've added..."). Updated with each release.
local _, ns = ...
ns.Suite.Changes("Hereabouts", {
  { "3.3.6", {
    "We've fixed a gold bar sometimes staying across the tracker, often at login: when an objective's count changed, its line flashes gold, and if the tracker redrew before the flash ended without that line, the flash stayed on where the line had been.",
  } },
  { "3.3.5", {
    "We've made Hereabouts ready for WoW: Forever 1.60.2 (on the test realm now): it lists both 1.60.1 and 1.60.2, so it won't show as out of date when 1.60.2 arrives. We checked what it uses against 1.60.2's code and nothing it needs changes.",
  } },
  { "3.3.4", {
    "We've fixed The Barrow Deeps showing under Instances in Azshara: its entrances are in Mount Hyjal and Winterspring (the way in from Azshara is a portal inside Blackmaw Hold). In Winterspring its row now says Winterspring.",
  } },
  { "3.3.3", {
    "We've fixed the addon's description at the top of the settings window running under the search box when several of our addons are installed: it now stops short of it, in a smaller font on two lines when it's long.",
  } },
  { "3.3.2", {
    "We've made the list attach under Siobi Minimap with FlareUI or EllesmereUI installed too, while Siobi Minimap's map is the one in use (Siobi Minimap 1.3.0): one frame in your UI's look, the session rows inside it.",
    "We've made the list follow EllesmereUI's look (its Appearance page): EllesmereUI Style's flat box, WoW Forever's bronze frame, Blizzard Style's slim bronze line or Classic WoW UI's tooltip border, with Blizzard's gold in the last two.",
    "We've replaced \"the game's\" with Blizzard in the settings and chat (the quest tracker, maps and map pin).",
  } },
  { "3.3.1", {
    "We've fixed Instances leaving out Ruins of Lordaeron in the Undercity, where its entrance is (it shows in Tirisfal Glades too).",
    "We've added Burning Steppes and Searing Gorge to Blackrock Depths and Lower and Upper Blackrock Spire: the mountain has an entrance from each.",
  } },
  { "3.3.0", {
    "We've renamed Dungeons to Instances: it lists raids as well as dungeons now, each marked (Dungeon) or (Raid). Raids are level 60: The Barrow Deeps and Hyjal Summit (Mount Hyjal) and Onyxia's Lair (Dustwallow Marsh); the others join the list when they open on Forever.",
    "We've changed what All shows: the instances in your zone, every one you're the level for, and every one you have quests for. Zone still shows every one in your zone.",
    "We've removed the how-many setting from every section: each one now lists everything it has (the list scrolls once it's taller than the tracker). /hab quests <n> is gone with it.",
  } },
  { "3.2.1", {
    "We've fixed Progression missing dungeon quests filed under a dungeon's inside, among them Sunken Temple's Into the Depths (The Stone Circle), The Temple of Atal'Hakkar and In Eranikus' Own Words, and more chains for Gnomeregan, Razorfen Kraul, Uldaman and Zul'Farrak. Quests started by an item that drops inside (The Unsent Letter, Baron Aquanis) and a few more are now listed too.",
    "We've added WoW: Forever's own dungeons to Progression, from the Hall of Thanes to the Shaper's Terrace, with their quest chains and other quests, and the tier 0.5 armor quests (Saving the Best for Last). Where a dungeon's other quests now differ by faction, what you followed or set by hand there carries over.",
    "We've added Naxxramas' attunement to Progression: The Dread Citadel - Naxxramas, whichever of its three versions your Argent Dawn standing gives (Honored, Revered or Exalted). Zul'Gurub and both Ahn'Qiraj raids need none.",
  } },
  { "3.2.0", {
    "We've refit the minimap to the player frame. The zone's name sits on a pill at the top, with the tracking button and the day / night badge right against it (both in the same round frame), above anything on the map, the clock, calendar, add-on count and the list's fold button (Hereabouts' logo while the list is folded) sit in one row at the bottom left, each in the same border, level with the coordinates in the bottom right, the settings button sits inside the top-right corner, N, E, W and S mark the edges, and the zoom buttons appear when you move the cursor over the map. The list opens under the map on the frame's own bronze band, with no extra lines over it or over the session stats. Folding the list, or one of its sections, under the minimap eases open and shut instead of popping.",
    "We've added a tip, shown once in chat when Siobi Minimap isn't installed: for the best experience, use Hereabouts with Siobi Minimap.",
  } },
  { "3.1.0", {
    "We've added Dungeon & Raid Progression (/hab progression, or Settings, Lists): Onyxia's Drakefire Amulet (Alliance and Horde), Molten Core and Blackwing Lair attunement, the Seal of Ascension and the Scholomance Skeleton Key. Open a dungeon or raid for every step, who gives it, what's left and what comes next.",
    "We've added every classic dungeon's quest chains to Progression, from Ragefire Chasm to Stratholme: each chain step by step with its lead-in quests, side quests marked optional, and each dungeon's other quests. Class quests show only for that class; WoW: Forever's own dungeons aren't covered yet (Questie has no quests for them).",
    "We've made each quest in the Progression window clickable: a waypoint to where you pick it up (for a quest giver inside a dungeon, its entrance), or, once it's in your log, to what's left of it or its turn-in.",
    "We've made taking a quest from a chain, key or attunement start following it in the tracker's Progression section (untick it in the window to stop; Settings, Lists turns this off). Chains you're already on are followed when you log in.",
    "We've listed each followed chain's current quest under it in the tracker: in your log, left-click opens it and right-click offers Focus Quest like any quest (its objectives show in Active Quests); not taken yet, who gives it, and a click puts a waypoint there.",
    "We've added a Progression section to the tracker: tick a track in the window to follow it there, with its status and next step. Where the game can't tell, mark steps done by hand, or set a whole track to By hand.",
    "We've evened out the lines under the zone name and above the session stats: they now end as far from the frame's right edge as they start from its left.",
    "We've made the list start, when you open it from the bar, just where the folded frame ended, instead of moving up into the bar's row.",
    "We've sharpened the frame's bottom corners: the box's bottom edge now sits on a whole screen pixel, so the corners' art no longer blurs into a bright knot.",
  } },
  { "3.0.2", {
    "We've switched WoW: Forever's own dungeons to the level ranges Blizzard's group finder suggests (the numbers you see stay the same).",
  } },
  { "3.0.1", {
    "We've made Dungeons show every dungeon in your zone, whatever your level, coloured by how it fits you: red while it's above you (with how many levels to go), grey once you're past it. With All, the ones that fit you best come first.",
  } },
  { "3.0.0", {
    "We've given Hereabouts one look of its own: the bronze frame of WoW: Forever's player frame on the Game Menu's dark background, the same frame as Siobi Minimap. The Classic look (and its Border and Classic section headings settings) is gone; FlareUI and EllesmereUI users keep their UI's look.",
    "We've restyled the buttons after the damage meter's: Zone / All in its session box, its collapse / expand buttons for each section, and its settings gear (one settings button on the top bar).",
    "We've made the top bar name your zone, a size above the section headings. With Siobi Minimap 1.1.0 or later, the minimap's header drops its own zone name while the bar shows (turn Top bar off and it comes back).",
    "We've added dungeons in your zone you're not level for yet (up to 10 levels early): dimmed, with how many levels to go, instead of \"None in this zone\". The Shaper's Terrace is now 58-60, as Blizzard's map shows.",
    "We've removed Zone / All from Quests Nearby (it's always about where you are), and made quest item buttons a little larger, centred in the list's margin.",
  } },
  { "2.4.0", {
    "We've made right-clicking a session bar ask \"Do you want to reset your current session stats?\" (Yes / No) before it resets, so a stray click no longer clears your session.",
  } },
  { "2.3.2", {
    "We've fixed Active Quests' zone filter counting a quest as in your zone when its marker was only on a neighbouring zone's edge of your map (Krom'Grul, in the Burning Steppes, showed in Rivergladess).",
  } },
  { "2.2.2", {
    "We've added a Changelogs tab to the settings window (the note icon at the end of the icon row): the latest changes to each of our addons you have installed.",
  } },
})
