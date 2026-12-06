-- What's new (the Changelogs tab in the settings window, Suite.lua): the latest versions, newest
-- first, in players' words ("We've fixed...", "We've added..."). Updated with each release.
local _, ns = ...
ns.Suite.Changes("Hereabouts", {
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
