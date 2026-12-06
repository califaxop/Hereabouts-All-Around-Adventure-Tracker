-- What's new (the Changelogs tab in the settings window, Suite.lua): the latest versions, newest
-- first, in players' words ("We've fixed...", "We've added..."). Updated with each release.
local _, ns = ...
ns.Suite.Changes("Hereabouts", {
  { "3.1.0", {
    "We've moved dungeons onto WoW: Forever's own data: each one's level range is now the one the game's group finder suggests (Shadowfang Keep 20-30, The Shaper's Terrace 58-60), and dungeons the game doesn't offer aren't suggested. Click a dungeon to see where its data comes from; `/hab data` shows it all.",
    "We've made Hereabouts learn where each dungeon's entrance is: when you walk into one, it notes the zone you came from, and uses that from then on.",
  } },
  { "3.0.0", {
    "We've given Hereabouts one look of its own: the bronze frame of WoW: Forever's player frame on the Game Menu's dark background, the same frame as Siobi Minimap. The Classic look (and its Border and Classic section headings settings) is gone; FlareUI and EllesmereUI users keep their UI's look.",
    "We've restyled the buttons after the damage meter's: Zone / All in its session box, its collapse / expand buttons for each section, and its settings gear (one settings button on the top bar).",
    "We've made the top bar name your zone, a size above the section headings. With Siobi Minimap 1.1.0 or later, the minimap's header drops its own zone name while the bar shows (turn Top bar off and it comes back).",
    "We've added dungeons in your zone you're not level for yet (up to 10 levels early): dimmed, with how many levels to go, instead of \"None in this zone\". The Shaper's Terrace is now 58-60, as the game's map shows.",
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
  { "2.2.1", {
    "We've fixed the issue where quests from the whole continent showed as in your zone inside WoW: Forever's new dungeons: now only the dungeon's own quests show.",
  } },
})
