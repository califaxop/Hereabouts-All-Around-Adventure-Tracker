-- Suggested level ranges for dungeons (classic ranges; Forever may tune these).
-- Forever's own dungeons (3.0.2): the level range the game's group finder suggests for each, from
-- its client table GroupFinderActivity (MinLevel - MaxLevelSuggestion; wago.tools, product wowf,
-- build 1.60.1.71309; the same ranges C_LFGList's activities give in game). The zone from AreaTable
-- (an outdoor area of the same name, and the zone it's in). (Until 3.0.1 these ranges were read off
-- the world map's dungeon tooltips, which turned out to be OpenMap's: the numbers are the same.)
local _, ns = ...
local function forever(name, zone, min, max, zones) return { name = name, zone = zone, zones = zones, min = min, max = max, forever = true } end

ns.DUNGEONS = {
  { name = "Ragefire Chasm",          zone = "Orgrimmar",            min = 13, max = 18 },
  { name = "Wailing Caverns",         zone = "The Barrens",          min = 17, max = 24 },
  { name = "The Deadmines",           zone = "Westfall",             min = 17, max = 26 },
  { name = "Shadowfang Keep",         zone = "Silverpine Forest",    min = 22, max = 30 },
  { name = "Blackfathom Deeps",       zone = "Ashenvale",            min = 24, max = 32 },
  { name = "The Stockade",            zone = "Stormwind City",       min = 24, max = 32 },
  { name = "Scarlet Monastery: Graveyard", zone = "Tirisfal Glades", min = 26, max = 36 },
  { name = "Gnomeregan",              zone = "Dun Morogh",           min = 29, max = 38 },
  { name = "Razorfen Kraul",          zone = "The Barrens",          min = 29, max = 38 },
  { name = "Scarlet Monastery: Library", zone = "Tirisfal Glades",   min = 29, max = 39 },
  { name = "Scarlet Monastery: Armory",  zone = "Tirisfal Glades",   min = 32, max = 42 },
  { name = "Scarlet Monastery: Cathedral", zone = "Tirisfal Glades", min = 35, max = 45 },
  { name = "Razorfen Downs",          zone = "The Barrens",          min = 37, max = 46 },
  { name = "Uldaman",                 zone = "Badlands",             min = 41, max = 51 },
  { name = "Zul'Farrak",              zone = "Tanaris",              min = 44, max = 54 },
  { name = "Maraudon",                zone = "Desolace",             min = 46, max = 55 },
  { name = "Sunken Temple",           zone = "Swamp of Sorrows",     min = 50, max = 56 },
  { name = "Blackrock Depths",        zone = "Searing Gorge",        min = 52, max = 60, zones = { "Searing Gorge", "Burning Steppes" } },
  { name = "Lower Blackrock Spire",   zone = "Burning Steppes",      min = 55, max = 60, zones = { "Searing Gorge", "Burning Steppes" } },
  { name = "Dire Maul",               zone = "Feralas",              min = 55, max = 60 },
  { name = "Scholomance",             zone = "Western Plaguelands",  min = 58, max = 60 },
  { name = "Stratholme",              zone = "Eastern Plaguelands",  min = 58, max = 60 },
  { name = "Upper Blackrock Spire",   zone = "Burning Steppes",      min = 58, max = 60, zones = { "Searing Gorge", "Burning Steppes" } },
  -- WoW: Forever's own (the group finder's range: GroupFinderActivity ID in brackets)
  forever("Hall of Thanes",            "Ironforge",          13, 20),   -- [1984] (by The Commons: Dun Morogh, inside Ironforge)
  forever("Ruins of Lordaeron",        "Undercity",          15, 22, { "Undercity", "Tirisfal Glades" }),   -- [1982] entrance on the Undercity map (QuestieDB Forever: 1497, 72.41, 11.37)
  forever("Excavation Site: Wetlands", "Wetlands",           26, 33),   -- [1981]
  forever("City of Dalaran",           "Alterac Mountains",  28, 35),   -- [1983]
  forever("The Drowned City",          "Stranglethorn Vale", 35, 42),   -- [1985] (the Vile Reef)
  forever("Krol'dok Stronghold",       "Riverglades",        40, 47),   -- [1986]
  forever("Alcaz Prison",              "Dustwallow Marsh",   48, 55),   -- [1980] (Alcaz Island)
  forever("Blackmaw Hold",             "Azshara",            55, 60),   -- [1979]
  forever("The Shaper's Terrace",      "Un'Goro Crater",     58, 60),   -- [1978]
}

-- Raids (3.3.0): every raid is level 60 (no range). Entrances: Questie's Forever data
-- (QuestieDB support/Forever/Zones/dungeons.lua: the zones its entrances are in), the same zones the
-- client's Map table puts each raid's corpse point in (Map.CorpseMapID / Corpse, UiMapAssignment).
-- `zones`: every zone with an entrance (in that zone, it's listed under Zone); `zone`: the one shown.
-- WoW: Forever's own raids (The Barrow Deeps, Hyjal Summit: client Map 3052 and 2981) have no entrance
-- in Questie's data or the client's tables yet: theirs are EllesmereUI's (Forever Essentials' map
-- travel data, 14 December 2026): Hyjal Summit in Mount Hyjal (89.8, 32.7); The Barrow Deeps in Mount
-- Hyjal (68.9, 62.5) and Winterspring (49.8, 47.2). (3.3.4) Not Azshara: its way in there is a portal
-- inside Blackmaw Hold, not in the zone.
-- `later`: not open on Forever yet (raids opened 9 December 2026 with The Barrow Deeps, Hyjal Summit
-- and Onyxia's Lair; Questie's Forever content phases put the rest later). Not listed until they open.
ns.RAID_LEVEL = 60
ns.RAIDS = {
  { name = "The Barrow Deeps",    zone = "Mount Hyjal",         zones = { "Mount Hyjal", "Winterspring" } },
  { name = "Hyjal Summit",        zone = "Mount Hyjal",         zones = { "Mount Hyjal" } },
  { name = "Onyxia's Lair",       zone = "Dustwallow Marsh",    zones = { "Dustwallow Marsh" } },
  { name = "Molten Core",         zone = "Burning Steppes",     zones = { "Burning Steppes", "Searing Gorge" }, later = true },
  { name = "Blackwing Lair",      zone = "Burning Steppes",     zones = { "Burning Steppes", "Searing Gorge" }, later = true },
  { name = "Zul'Gurub",           zone = "Stranglethorn Vale",  zones = { "Stranglethorn Vale" }, later = true },
  { name = "Ruins of Ahn'Qiraj",  zone = "Silithus",            zones = { "Silithus" }, later = true },
  { name = "Temple of Ahn'Qiraj", zone = "Silithus",            zones = { "Silithus" }, later = true },
  { name = "Naxxramas",           zone = "Eastern Plaguelands", zones = { "Eastern Plaguelands" }, later = true },
}
