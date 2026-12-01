-- Suggested level ranges for dungeons (classic ranges; Forever may tune these).
-- Forever's own dungeons (2.2.0): from its game tables (wago.tools, product wowf, build 1.60.1.71139):
-- the name from LFGDungeons, the level from its ContentTuning (one level per dungeon: the minimum),
-- the zone from AreaTable (an outdoor area of the same name, and the zone it's in). Forever gives no
-- top level: shown up to 8 above it, the width of the Classic ranges here (assumed). zone = nil: not
-- in the game's tables (shown only with "dungeons in this zone only" off).
local _, ns = ...
local function forever(name, zone, level) return { name = name, zone = zone, min = level, max = math.min(60, level + 8), forever = true } end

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
  { name = "Blackrock Depths",        zone = "Searing Gorge",        min = 52, max = 60 },
  { name = "Lower Blackrock Spire",   zone = "Burning Steppes",      min = 55, max = 60 },
  { name = "Dire Maul",               zone = "Feralas",              min = 55, max = 60 },
  { name = "Scholomance",             zone = "Western Plaguelands",  min = 58, max = 60 },
  { name = "Stratholme",              zone = "Eastern Plaguelands",  min = 58, max = 60 },
  { name = "Upper Blackrock Spire",   zone = "Burning Steppes",      min = 58, max = 60 },
  -- WoW: Forever's own
  forever("Hall of Thanes",            nil,                13),
  forever("Ruins of Lordaeron",        "Tirisfal Glades",  15),
  forever("Excavation Site: Wetlands", "Wetlands",         26),
  forever("City of Dalaran",           nil,                28),
  forever("The Drowned City",          nil,                35),
  forever("Krol'dok Stronghold",       "Riverglades",      40),
  forever("Alcaz Prison",              nil,                48),
  forever("Blackmaw Hold",             "Azshara",          55),
  forever("The Shaper's Terrace",      "Un'Goro Crater",   60),
}
