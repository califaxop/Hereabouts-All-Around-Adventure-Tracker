-- The data foundation (3.1.0): what Hereabouts knows, and where each piece comes from.
-- Allowed sources only (DATA_SOURCES.md): WoW Forever's own client tables (ClientData.lua, built by
-- tools/data/build_client.py), the game itself in play (its API, read live), and the wiki (marked
-- unverified). Never Wowhead, an emulator's data or Questie's database. Unknown stays unknown (nil).
--
-- /hab data: where Hereabouts' dungeon data comes from right now (it only reads and prints).
-- (3.1.0 tests 1-2 probed the game's API: GetLFGDungeonInfo gives one level per dungeon, the same as
-- the tables' ContentTuning; C_LFGList's activities give the ranges, and so do the client's
-- GroupFinderActivity table, which is what's used; no dungeon entrances on the zone maps; the world
-- map's dungeon tooltips with ranges were OpenMap's.)
local _, ns = ...
local D = {}
ns.Data = D

-- ---------------------------------------------------------------------------------------------
-- Seen in game (3.1.0 test 4): each dungeon's entrance zone, noted when you walk in. The game says
-- which instance you're in (GetInstanceInfo: its Map ID, as the client tables' dungeons have it);
-- the zone is the one you were in just before the loading screen (PLAYER_LEAVING_WORLD). Not noted
-- after a summon (CONFIRM_SUMMON in the last 2 minutes: you weren't at the entrance), nor when you
-- weren't outdoors in a zone. Kept in HereaboutsDB.seen.entrances[Map ID] = { zone, build, at }.
-- ---------------------------------------------------------------------------------------------
local SUMMON_WINDOW = 120

-- the zone you're in, as a UiMap ID and its info (the map for you, up to its zone)
local function ZoneMap()
  local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local guard = 0
  while m and guard < 8 do
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(m)
    if not info then return nil end
    if info.mapType == 3 then return m, info end           -- a zone
    if info.mapType and info.mapType < 3 then return nil end -- a continent or bigger: not in a zone
    m, guard = info.parentMapID, guard + 1
  end
  return nil
end

local leftFrom, summonedAt, lastZone

-- (test 5) what the last zone-ins looked like (in game test 4 noted nothing going into Ragefire
-- Chasm): the last 4 steps, for /hab data
D.trace = {}
local function Trace(s)
  local t = D.trace
  t[#t + 1] = format("%.0f %s", GetTime and GetTime() or 0, s)
  if #t > 4 then table.remove(t, 1) end
end

local function Seen()
  if not HereaboutsDB then return nil end
  HereaboutsDB.seen = type(HereaboutsDB.seen) == "table" and HereaboutsDB.seen or {}
  local s = HereaboutsDB.seen
  s.entrances = type(s.entrances) == "table" and s.entrances or {}
  return s
end

-- (test 6) the zone you're in, kept whenever it changes: in game (test 5) the game has no map for
-- you any more by PLAYER_LEAVING_WORLD ("map nil" going into Ragefire Chasm)
function D.NoteZone()
  if IsInInstance and IsInInstance() then lastZone = nil; return end
  local _, info = ZoneMap()
  if info and info.name then lastZone = info.name
  elseif C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") then lastZone = nil end -- (a map, no zone)
end

function D.OnLeavingWorld()
  leftFrom = nil
  local inst = IsInInstance and IsInInstance()
  local _, info = ZoneMap()   -- (if the game still has it; else the one kept)
  local zone = info and info.name or lastZone
  Trace(format("leaving: in instance %s, zone %s%s, summoned %s", tostring(inst), tostring(zone),
    info and "" or " (kept)", summonedAt and format("%.0fs ago", GetTime() - summonedAt) or "no"))
  if inst then return end
  if summonedAt and GetTime() - summonedAt < SUMMON_WINDOW then return end
  leftFrom = zone
end

function D.OnEnteringWorld()
  local from = leftFrom
  leftFrom = nil
  local inst = IsInInstance and IsInInstance()
  local ii = {}
  if GetInstanceInfo then ii = { GetInstanceInfo() } end
  Trace(format("entering: from %s, in instance %s, instance info: %s", tostring(from), tostring(inst),
    #ii > 0 and table.concat((function() local o = {} for i = 1, math.min(#ii, 10) do o[i] = tostring(ii[i]) end return o end)(), ", ") or "none"))
  if not (from and inst and GetInstanceInfo) then return end
  local mapID = ii[8]
  if type(mapID) ~= "number" then return end
  for _, d in ipairs(ns.DUNGEONS or {}) do
    if d.instance == mapID then
      local s = Seen()
      if not s then return end
      local _, build = GetBuildInfo()
      s.entrances[mapID] = { zone = from, build = tostring(build), at = time and time() or 0 }
      return true
    end
  end
end

-- what's been seen for a dungeon's entrance (its zone), or nil
function D.SeenEntrance(d)
  local s = HereaboutsDB and type(HereaboutsDB.seen) == "table" and HereaboutsDB.seen.entrances
  local e = type(s) == "table" and d.instance and s[d.instance]
  return type(e) == "table" and type(e.zone) == "string" and e.zone or nil
end

do
  local f = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_LEAVING_WORLD", "PLAYER_ENTERING_WORLD", "CONFIRM_SUMMON", "ZONE_CHANGED_NEW_AREA",
    "ZONE_CHANGED", "ZONE_CHANGED_INDOORS" }) do pcall(f.RegisterEvent, f, e) end
  f:SetScript("OnEvent", function(_, event)
    local ok, err = true, nil
    if event == "CONFIRM_SUMMON" then summonedAt = GetTime()
    elseif event == "PLAYER_LEAVING_WORLD" then ok, err = pcall(D.OnLeavingWorld)
    elseif event == "PLAYER_ENTERING_WORLD" then
      ok, err = pcall(D.OnEnteringWorld)
      if ok then ok, err = pcall(D.NoteZone) end
    else ok, err = pcall(D.NoteZone) end
    if not ok then ns.NoteError("seen", err) end
  end)
end

function D.Report()
  local L = {}
  local C = ns.CLIENT
  local _, build = GetBuildInfo()
  L[#L + 1] = format("client tables: build %s; you're on %s%s", C and C.build or "none", tostring(build),
    (C and build and not C.build:find(tostring(build), 1, true)) and " (a newer build: tables may be stale)" or "")
  -- (test 3) the dungeons: what the tables give, what the game offers, where each entrance comes from
  local n, offered, unknownOffer, src, unknown, differ = 0, 0, 0, { seen = 0, client = 0, unverified = 0 }, {}, {}
  for _, d in ipairs(ns.DUNGEONS or {}) do
    n = n + 1
    local a = ns.DungeonAvailable(d)
    if a == true then offered = offered + 1 elseif a == nil then unknownOffer = unknownOffer + 1 end
    if a ~= false then
      local zone, from = ns.DungeonZone(d)
      if from then src[from] = src[from] + 1 else unknown[#unknown + 1] = d.name end
      -- seen somewhere other than the tables or the typed-in list say
      if from == "seen" and d.zone and d.zone ~= zone then differ[#differ + 1] = format("%s: seen %s, %s %s", d.name, zone, d.zoneSource, d.zone) end
    end
  end
  L[#L + 1] = format("dungeons: %d in the tables (levels: the game's group finder); %s", n,
    unknownOffer == n and "the game can't say which it offers (all shown)" or format("%d offered by the game", offered))
  L[#L + 1] = format("entrances: %d seen in game, %d from the game's tables, %d unverified, %d not known%s", src.seen, src.client,
    src.unverified, #unknown, #unknown > 0 and (": " .. table.concat(unknown, ", ")) or "")
  for _, l in ipairs(differ) do L[#L + 1] = "  differs: " .. l end
  if #D.trace > 0 then
    L[#L + 1] = "last zone-ins:"
    for _, t in ipairs(D.trace) do L[#L + 1] = "  " .. t end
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
