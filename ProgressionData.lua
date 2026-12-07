-- Dungeon & Raid Progression (3.1.0): the definitions. Hereabouts owns them: which quests make up
-- each track, in what order, with what branches. Quest names, NPCs, levels and objectives come
-- from Questie and the game at run time (Progression.lua), never typed in here.
--
-- Where the chains come from: each was walked back from its final quest along the prerequisite
-- links in Questie's WoW: Forever quest data (QuestieDB data/Forever), and matches the wiki's
-- account. At run time every quest is checked against Questie and the game: a quest whose name
-- differs, or that the game doesn't know, is flagged in the window, never shown as done or not
-- done on a guess.
--
-- Organised by dungeon and raid (area: the zone ID Questie files it under, for its entrance). Each one has tracks; a track's kind:
--   attunement  raid access          key      a dungeon key (an item)
--   chain       a dungeon quest chain   access   other access requirements
--   optional    an important quest that isn't needed for access
-- A track's steps, in order: a quest ID, or
--   { all = { id, ... } }   every one of them, in any order (a branch that joins again)
--   { any = { id, ... } }   one of them (alternatives: the game lets you take only one)
--   { quest = id, ... }     one quest, with fields: optional = true (not needed to go on)
-- A quest appears once in PROG_QUESTS however many tracks use it (no copies).
local _, ns = ...

-- [quest ID] = its name, as Questie's Forever data has it (checked at run time)
ns.PROG_QUESTS = {
  -- Onyxia's Lair, Alliance: Drakefire Amulet
  [4182] = "Dragonkin Menace", [4183] = "The True Masters", [4184] = "The True Masters",
  [4185] = "The True Masters", [4186] = "The True Masters", [4223] = "The True Masters",
  [4224] = "The True Masters", [4241] = "Marshal Windsor", [4242] = "Abandoned Hope",
  [4264] = "A Crumpled Up Note", [4282] = "A Shred of Hope", [4322] = "Jail Break!",
  [6402] = "Stormwind Rendezvous", [6403] = "The Great Masquerade", [6501] = "The Dragon's Eye",
  [6502] = "Drakefire Amulet",
  -- Onyxia's Lair, Horde: Drakefire Amulet
  [4903] = "Warlord's Command", [4941] = "Eitrigg's Wisdom", [4974] = "For The Horde!",
  [6566] = "What the Wind Carries", [6567] = "The Champion of the Horde", [6568] = "The Testament of Rexxar",
  [6569] = "Oculus Illusions", [6570] = "Emberstrife", [6582] = "The Test of Skulls, Scryer",
  [6583] = "The Test of Skulls, Somnus", [6584] = "The Test of Skulls, Chronalis",
  [6585] = "The Test of Skulls, Axtroz", [6601] = "Ascension...", [6602] = "Blood of the Black Dragon Champion",
  -- Molten Core, Blackwing Lair
  [7848] = "Attunement to the Core",
  [7761] = "Blackhand's Command",
  -- Naxxramas (3.2.1): one of three, by Argent Dawn standing (Honored, Revered, Exalted)
  [9121] = "The Dread Citadel - Naxxramas", [9122] = "The Dread Citadel - Naxxramas",
  [9123] = "The Dread Citadel - Naxxramas",
  -- Upper Blackrock Spire: the Seal of Ascension
  [4742] = "Seal of Ascension", [4743] = "Seal of Ascension",
  -- Scholomance, Alliance: the Skeleton Key
  [5066] = "A Call to Arms: The Plaguelands!", [5090] = "A Call to Arms: The Plaguelands!",
  [5091] = "A Call to Arms: The Plaguelands!", [5092] = "Clear the Way", [5097] = "All Along the Watchtowers",
  [5533] = "Scholomance", [5537] = "Skeletal Fragments", [5538] = "Mold Rhymes With...",
  [5801] = "Fire Plume Forged", [5803] = "Araj's Scarab", [5505] = "The Key to Scholomance",
  -- Scholomance, Horde: the Skeleton Key
  [5093] = "A Call to Arms: The Plaguelands!", [5094] = "A Call to Arms: The Plaguelands!",
  [5095] = "A Call to Arms: The Plaguelands!", [5096] = "Scarlet Diversions", [5098] = "All Along the Watchtowers",
  [838] = "Scholomance", [964] = "Skeletal Fragments", [5514] = "Mold Rhymes With...",
  [5802] = "Fire Plume Forged", [5804] = "Araj's Scarab", [5511] = "The Key to Scholomance",
}

-- [item ID] = its name (the key or amulet a track ends with; checked against the bags at run time)
ns.PROG_ITEMS = {
  [16309] = "Drakefire Amulet",
  [12344] = "Seal of Ascension",
  [13704] = "Skeleton Key",
}

ns.PROGRESSION = {
  { key = "onyxia", name = "Onyxia's Lair", kind = "raid", area = 2159, tracks = {
    { key = "onyxia-alliance", kind = "attunement", name = "Drakefire Amulet", faction = "Alliance", item = 16309,
      steps = { 4182, 4183, 4184, 4185, 4186, 4223, 4224, 4241, 4242, 4264, 4282, 4322, 6402, 6403, 6501, 6502 } },
    { key = "onyxia-horde", kind = "attunement", name = "Drakefire Amulet", faction = "Horde", item = 16309,
      steps = { 4903, 4941, 4974, 6566, 6567, 6568, 6569, 6570, { all = { 6582, 6583, 6584 } }, 6585, 6601, 6602 } },
  } },
  { key = "moltencore", name = "Molten Core", kind = "raid", area = 2717, tracks = {
    { key = "moltencore-attunement", kind = "attunement", name = "Attunement to the Core", steps = { 7848 } },
  } },
  { key = "blackwinglair", name = "Blackwing Lair", kind = "raid", area = 2677, tracks = {
    { key = "blackwinglair-attunement", kind = "attunement", name = "Blackhand's Command", steps = { 7761 } },
  } },
  -- (3.2.1) Zul'Gurub and both Ahn'Qiraj raids need no attunement: none in Questie's Forever data
  { key = "naxxramas", name = "Naxxramas", kind = "raid", area = 3456, tracks = {
    { key = "naxxramas-attunement", kind = "attunement", name = "The Dread Citadel - Naxxramas",
      steps = { { any = { 9121, 9122, 9123 } } } },
  } },
  { key = "blackrockspire", name = "Blackrock Spire", kind = "dungeon", area = 1583, tracks = {
    { key = "ubrs-seal", kind = "key", name = "Seal of Ascension", item = 12344, steps = { 4742, 4743 } },
  } },
  { key = "scholomance", name = "Scholomance", kind = "dungeon", area = 2057, tracks = {
    { key = "scholomance-key-alliance", kind = "key", name = "Skeleton Key", faction = "Alliance", item = 13704,
      steps = { { any = { 5066, 5090, 5091 } }, 5092, 5097, 5533, 5537, 5538, 5801, 5803, 5505 } },
    { key = "scholomance-key-horde", kind = "key", name = "Skeleton Key", faction = "Horde", item = 13704,
      steps = { { any = { 5093, 5094, 5095 } }, 5096, 5098, 838, 964, 5514, 5802, 5804, 5511 } },
  } },
}

ns.PROG_KINDS = {
  attunement = "Attunement", chain = "Quest chain", key = "Key", access = "Access", optional = "Optional",
}
