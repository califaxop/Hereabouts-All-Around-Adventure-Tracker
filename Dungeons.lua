-- Dungeons (3.1.0): from WoW Forever's own client tables (ClientData.lua: the group finder's
-- dungeons, the level ranges it suggests, and where the tables say the entrance is), plus the
-- entrance zones the tables don't hold, typed in here and marked unverified (DATA_SOURCES.md).
-- (Until 3.0.0 the ranges were typed in too: classic ranges, and for Forever's own dungeons ranges
-- read off the world map, which turned out to be another add-on's (OpenMap's) tooltip.)
local _, ns = ...

-- Entrance zones the client tables don't give (no outdoor area with the dungeon's name), by the
-- dungeon's name before any ":" wing. Unverified: known from play, not from a source we can cite.
ns.DUNGEON_ZONES_UNVERIFIED = {
  ["Ragefire Chasm"] = "Orgrimmar",
  ["Hall of Thanes"] = "Ironforge",          -- (by The Commons)
  ["Wailing Caverns"] = "The Barrens",
  ["Deadmines"] = "Westfall",
  ["Stormwind Stockades"] = "Stormwind City",
  ["City of Dalaran"] = "Alterac Mountains",
  ["Scarlet Monastery"] = "Tirisfal Glades",
  ["The Drowned City"] = "Stranglethorn Vale", -- (the Vile Reef)
  ["Maraudon"] = "Desolace",
  ["Alcaz Prison"] = "Dustwallow Marsh",     -- (Alcaz Island)
  ["Sunken Temple"] = "Swamp of Sorrows",
  ["Blackrock Depths"] = "Searing Gorge",
  ["Lower Blackrock Spire"] = "Burning Steppes",
  ["Upper Blackrock Spire"] = "Burning Steppes",
  ["Scholomance"] = "Western Plaguelands",
}

-- Quest log headings for a dungeon's quests the tables don't give (the instance has no area name)
local QUEST_HEADINGS = {
  ["Deadmines"] = { "The Deadmines" },
  ["Scarlet Monastery"] = { "Scarlet Monastery" },
}

local function Base(name) return (name:match("^(.-):") or name) end

-- the list Suggest.lua reads: { name, zone, zoneSource ("client" / "unverified" / nil), min, max,
-- ids (group finder activities), headings (quest log headings that mean this dungeon) }
ns.DUNGEONS = {}
for _, d in ipairs(ns.CLIENT and ns.CLIENT.dungeons or {}) do
  local base = Base(d.name)
  local zone, src = d.zone, d.zone and "client" or nil
  if not zone and ns.DUNGEON_ZONES_UNVERIFIED[base] then zone, src = ns.DUNGEON_ZONES_UNVERIFIED[base], "unverified" end
  local headings = { d.name, base }
  if d.area then headings[#headings + 1] = d.area end
  for _, h in ipairs(QUEST_HEADINGS[base] or {}) do headings[#headings + 1] = h end
  ns.DUNGEONS[#ns.DUNGEONS + 1] = { name = d.name, zone = zone, zoneSource = src, min = d.min, max = d.max,
    ids = d.ids, headings = headings, instance = d.instance }
end

-- (3.1.0 test 4) its entrance's zone, and where that comes from: seen in game (you walked in from
-- there: Data.lua) first, then the client tables, then the typed-in list (unverified)
function ns.DungeonZone(d)
  local seen = ns.Data and ns.Data.SeenEntrance(d)
  if seen then return seen, "seen" end
  return d.zone, d.zoneSource
end

-- Is it in the game's group finder right now? (C_LFGList's available activities: the tables also
-- hold Season of Discovery's, which WoW: Forever doesn't offer.) nil when the game can't tell: then
-- it's shown.
local available
function ns.DungeonAvailable(d)
  if available == nil then
    local LL = C_LFGList
    if not (type(LL) == "table" and type(LL.GetAvailableActivities) == "function") then return nil end
    local ok, acts = pcall(LL.GetAvailableActivities)
    if not (ok and type(acts) == "table" and #acts > 0) then return nil end   -- (not ready yet: asked again)
    available = {}
    for _, id in ipairs(acts) do available[id] = true end
  end
  for _, id in ipairs(d.ids or {}) do if available[id] then return true end end
  return false
end
function ns.ResetDungeonAvailable() available = nil end
