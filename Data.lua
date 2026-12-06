-- The data foundation (3.1.0): what Hereabouts knows, and where each piece comes from.
-- Allowed sources only (DATA_SOURCES.md): WoW Forever's own client tables (ClientData.lua, built by
-- tools/data/build_client.py), the game itself in play (its API, read live), and the wiki (marked
-- unverified). Never Wowhead, an emulator's data or Questie's database. Unknown stays unknown (nil).
--
-- /hab data: a probe of what the game can tell us live, to decide what the client tables can't
-- (each dungeon's level range and entrance): it only reads and prints, nothing is stored or used yet.
local _, ns = ...
local D = {}
ns.Data = D

local function Vals(...)
  local out = {}
  for i = 1, select("#", ...) do out[#out + 1] = tostring((select(i, ...))) end
  return table.concat(out, ", ")
end

-- the dungeons the probe asks about: one classic dungeon whose client level and classic range
-- disagree, and Forever's own with the ranges the game's map was seen to show
D.PROBE_DUNGEONS = {
  { id = 7, seen = nil },                  -- Shadowfang Keep (client 18; our classic list 22-30)
  { id = 3273, seen = "13-20" },           -- Hall of Thanes
  { id = 3271, seen = "28-35" },           -- City of Dalaran
  { id = 3270, seen = "35-42" },           -- The Drowned City
  { id = 3269, seen = "48-55" },           -- Alcaz Prison
  { id = 3267, seen = "58-60" },           -- The Shaper's Terrace
}

-- the zone you're in, as a UiMap ID (the map for you, up to its zone)
local function ZoneMap()
  local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local guard = 0
  while m and guard < 8 do
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(m)
    if not info or (info.mapType and info.mapType <= 3) then return m, info end
    m, guard = info.parentMapID, guard + 1
  end
  return m
end

function D.Report()
  local L = {}
  local C = ns.CLIENT
  local _, build = GetBuildInfo()
  L[#L + 1] = format("client tables: build %s; you're on %s%s", C and C.build or "none", tostring(build),
    (C and build and not C.build:find(tostring(build), 1, true)) and " (a newer build: tables may be stale)" or "")

  -- 1. each dungeon's levels from the game's group finder data
  if type(GetLFGDungeonInfo) == "function" then
    L[#L + 1] = "GetLFGDungeonInfo(id): name, type, subtype, minLevel, maxLevel, recLevel, minRecLevel, maxRecLevel"
    for _, p in ipairs(D.PROBE_DUNGEONS) do
      local ok, a = pcall(function() return Vals(GetLFGDungeonInfo(p.id)) end)
      local client = C and C.dungeons[p.id]
      L[#L + 1] = format("  %d (client %s, map seen %s): %s", p.id, tostring(client and client.level), p.seen or "-",
        ok and (a ~= "" and a:sub(1, 120) or "(nothing)") or "error")
    end
  else
    L[#L + 1] = "GetLFGDungeonInfo: not in this client"
  end

  -- 2. the group finder's activities (another place the game may keep level ranges)
  local LL = C_LFGList
  if type(LL) == "table" and type(LL.GetActivityInfoTable) == "function" and type(LL.GetAvailableActivities) == "function" then
    local ok, acts = pcall(LL.GetAvailableActivities)
    L[#L + 1] = format("C_LFGList: %s activities", ok and type(acts) == "table" and #acts or "?")
    if ok and type(acts) == "table" then
      for _, id in ipairs(acts) do
        local ok2, t = pcall(LL.GetActivityInfoTable, id)
        local name = ok2 and type(t) == "table" and tostring(t.fullName or "") or ""
        if name:find("Shaper", 1, true) or name:find("Shadowfang", 1, true) then
          -- (test 2) only the fields about levels and size: test 1's whole list was cut off before them
          local f = {}
          for k, v in pairs(t) do
            if type(v) ~= "table" and (k:lower():find("level") or k:lower():find("player")) then f[#f + 1] = k .. "=" .. tostring(v) end
          end
          table.sort(f)
          L[#L + 1] = "  " .. name .. ": " .. (#f > 0 and table.concat(f, " ") or "(no level fields)")
        end
      end
    end
  else
    L[#L + 1] = "C_LFGList activities: not in this client"
  end

  -- 3. dungeon entrances on your zone's map (where each one is)
  local zone, info = ZoneMap()
  local EJ = C_EncounterJournal
  if type(EJ) == "table" and type(EJ.GetDungeonEntrancesForMap) == "function" and zone then
    local ok, list = pcall(EJ.GetDungeonEntrancesForMap, zone)
    L[#L + 1] = format("entrances on %s (map %s): %s", tostring(info and info.name), tostring(zone),
      ok and type(list) == "table" and #list or "error")
    if ok and type(list) == "table" then
      for _, e in ipairs(list) do
        local pos = e.position
        local x, y
        if pos and pos.GetXY then x, y = pos:GetXY() end
        L[#L + 1] = format("  %s: journal %s, at %s, %s", tostring(e.name), tostring(e.journalInstanceID),
          x and format("%.1f", x * 100) or "?", y and format("%.1f", y * 100) or "?")
      end
    end
  else
    L[#L + 1] = "C_EncounterJournal.GetDungeonEntrancesForMap: not in this client"
  end
  L[#L + 1] = "/hab data pin, then hover a dungeon on the world map: shows what draws its tooltip"
  return L
end

-- (test 2) Who draws the world map's dungeon tooltip ("The Shaper's Terrace 58-60, 11 bosses")? The
-- game's API has no entrances there and only one level per dungeon, so it may be another add-on's:
-- the next tooltip (within a minute) whose first line is a dungeon's name reports the add-ons in the
-- call stack that showed it, and its lines.
local DUNGEON_NAMES
local function IsDungeon(text)
  if not DUNGEON_NAMES then
    DUNGEON_NAMES = {}
    for _, d in pairs(ns.CLIENT and ns.CLIENT.dungeons or {}) do DUNGEON_NAMES[d.name] = true end
    for _, d in ipairs(ns.DUNGEONS or {}) do DUNGEON_NAMES[d.name] = true end
  end
  return DUNGEON_NAMES[text] == true
end

-- the add-ons in a stack (Interface/AddOns/<name>/...), in order, ours left out
function D.StackAddOns(stack)
  local seen, out = {}, {}
  for name, file in tostring(stack):gmatch("AddOns[/\\]([^/\\]+)[/\\]([^:\"%]]+)") do
    if name ~= ns.name and not seen[name] then seen[name] = true; out[#out + 1] = name .. " (" .. file .. ")" end
  end
  return out
end

function D.WatchPin(print)
  print = print or ns.Print
  D.watching = GetTime and GetTime() or 0
  if not D.hooked and GameTooltip and hooksecurefunc then
    D.hooked = true
    hooksecurefunc(GameTooltip, "Show", function(tt)
      if not D.watching or (GetTime and GetTime() - D.watching > 60) then D.watching = nil; return end
      local l1 = _G.GameTooltipTextLeft1 and _G.GameTooltipTextLeft1:GetText()
      if not (l1 and IsDungeon(l1)) then return end
      D.watching = nil
      local who = D.StackAddOns(debugstack and debugstack(2, 20, 0) or "")
      D.print(format("%s's tooltip: shown by %s", l1, #who > 0 and table.concat(who, " <- ") or "the game alone (no add-on in the stack)"))
      local lines = {}
      for i = 2, math.min(6, tt.NumLines and tt:NumLines() or 1) do
        local fs = _G["GameTooltipTextLeft" .. i]
        local t = fs and fs:GetText()
        if t then lines[#lines + 1] = t end
      end
      if #lines > 0 then D.print("  its lines: " .. table.concat(lines, " / ")) end
    end)
  end
  D.print = print
  print("watching: hover a dungeon on the world map within a minute.")
end
