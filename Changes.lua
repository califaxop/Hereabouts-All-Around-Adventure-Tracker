-- What's new (the Changelogs tab in the settings window, Suite.lua): the latest versions, newest
-- first, in players' words ("We've fixed...", "We've added..."). Updated with each release.
local _, ns = ...
ns.Suite.Changes("Hereabouts", {
  { "2.3.2", {
    "We've fixed Active Quests' zone filter counting a quest as in your zone when its marker was only on a neighbouring zone's edge of your map (Krom'Grul, in the Burning Steppes, showed in Rivergladess).",
  } },
  { "2.3.1", {
    "We've pinned the Hereabouts bar (attached under Siobi Minimap) to the top of the list: its buttons stay put while the quests scroll under it.",
    "We've fixed quest item buttons showing outside the list (over the minimap) when you scroll: a button now shows only beside a quest wholly in view.",
    "We've given quest item buttons a bronze border and centred each one on its quest's whole entry.",
  } },
  { "2.2.2", {
    "We've added a Changelogs tab to the settings window (the note icon at the end of the icon row): the latest changes to each of our addons you have installed.",
  } },
  { "2.2.1", {
    "We've fixed the issue where quests from the whole continent showed as in your zone inside WoW: Forever's new dungeons: now only the dungeon's own quests show.",
  } },
})
