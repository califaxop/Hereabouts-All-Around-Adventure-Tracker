-- What's new (the Changelogs tab in the settings window, Suite.lua): the latest versions, newest
-- first, in players' words ("We've fixed...", "We've added..."). Updated with each release.
local _, ns = ...
ns.Suite.Changes("Hereabouts", {
  { "2.3.1", {
    "We've pinned the Hereabouts bar (attached under Siobi Minimap) to the top of the list: its buttons stay put while the quests scroll under it.",
    "We've fixed quest item buttons showing outside the list (over the minimap) when you scroll: a button now shows only beside a quest wholly in view.",
    "We've given quest item buttons a bronze border and centred each one on its quest's whole entry.",
  } },
  { "2.3.0", {
    "We've added Hereabouts to Edit Mode, in Edit Mode's own look: drag its box to move the list, or click it for its scale, width, height, snapping and Reset. Once selected, the arrow keys move it (hold one to keep going; Shift: faster).",
    "We've added a Width setting (Settings, Look, and Edit Mode's panel).",
    "We've added snapping: while you drag it, the list lines up with the minimap, the middle and edges of your screen, Blizzard's frames, and Edit Mode's grid when it shows. Hold Shift to place it freely.",
    "We've made the list stay attached to what you put it against: under the minimap, it moves with the minimap when you move that.",
    "We've made the size sliders move 1 at a time (scale and opacity: 1%), and added a box beside each slider where you can type any value.",
    "We've added a Hereabouts bar on top of the list while it's attached under Siobi Minimap: its Hereabouts button folds the whole list into that bar (our addons' settings are small round buttons beside it), a slim strip under the minimap. Settings, Tracker: Collapsible bar with Siobi Minimap.",
    "We've made the list attach under Siobi Minimap when it's installed: flush under it, at its width, in its border (the player frame's), as one frame that moves with the minimap. Settings, Tracker: Attach under Siobi Minimap (untick to place the list on its own).",
  } },
  { "2.2.2", {
    "We've added a Changelogs tab to the settings window (the note icon at the end of the icon row): the latest changes to each of our addons you have installed.",
  } },
  { "2.2.1", {
    "We've fixed the issue where quests from the whole continent showed as in your zone inside WoW: Forever's new dungeons: now only the dungeon's own quests show.",
  } },
})
