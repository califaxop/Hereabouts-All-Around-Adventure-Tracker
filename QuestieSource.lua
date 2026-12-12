-- Quests you can pick up, read from your installed Questie's database.
-- Uses Questie's own rules (QuestieDB.IsDoable: level, race, class, prerequisites,
-- already completed) and Questie's XP data (QuestXP), so it matches what Questie shows.
local _, ns = ...
local Q = {}
ns.Questie = Q

local Readable = ns.Readable
local Loc = ns.Locations
local candidates = {}   -- questID -> { id, name, level, xp, zoneID, zone, starter, starterZone }
local scanning, ready = false, false
Q.onUpdate = nil        -- called when a scan finishes

-- Questie's modules (QuestieLoader:ImportModule) and internals, all behind this boundary (1.9.0):
-- each one is looked up and checked here, nothing outside this section touches Questie's own
-- tables, and nothing is written into them (a hook is remembered in `hooks`, not on Questie's
-- module). Q.Capabilities() says which parts this Questie has; everything degrades to the game's
-- own data when a part is missing.
local QDB, QXP, TU, ZDB, QP, QM, QL, QA
local hooks = setmetatable({}, { __mode = "k" }) -- module -> true: hooked already
-- Questie's internals: tables, not a public API (they may change with any Questie version)
local function AvailableSet()   -- AvailableQuests.__availableQuests: questID -> anything
  local set = QA and QA.__availableQuests
  return type(set) == "table" and set or nil
end
local function QuestLogEntry(id) -- QuestiePlayer.currentQuestlog[questID]: { Objectives, SpecialObjectives }
  local log = QP and QP.currentQuestlog
  local e = type(log) == "table" and log[id]
  return type(e) == "table" and e or nil
end
local function MarkerFrames(id) -- QuestieMap.questIdFrames[questID]: its map marker frames
  local f = QM and QM.questIdFrames
  local byQuest = type(f) == "table" and f[id]
  return type(byQuest) == "table" and byQuest or nil
end
-- what this Questie offers, by part: { name, available, what it's for, optional }. An optional
-- part has a stand-in that does the same job (its database, the game's data), so going without it
-- loses nothing (Questie 12.15.0 has no `currentQuestlog`: its map markers and database cover it).
function Q.Capabilities()
  local function fn(m, k) return m ~= nil and type(m[k]) == "function" end
  return {
    { "database", QDB ~= nil and fn(QDB, "IsDoable") and fn(QDB, "GetQuest"), "quests you can pick up, quest givers" },
    { "spawns", QDB ~= nil and fn(QDB, "QueryNPCSingle") and fn(QDB, "QueryObjectSingle"), "where quest givers, mobs and objects are" },
    { "quest XP", QXP ~= nil and fn(QXP, "GetQuestLogRewardXP"), "XP of quests to pick up" },
    { "zones", ZDB ~= nil and fn(ZDB, "GetUiMapIdByAreaId"), "Questie's zones on Blizzard's maps" },
    { "quest levels", QL ~= nil, "required levels", true },
    { "available set", AvailableSet() ~= nil, "Questie's own list of quests to pick up (its settings)", true },
    { "its quest log", QP ~= nil and type(QP.currentQuestlog) == "table", "where your quests' objectives are", true },
    { "its map markers", QM ~= nil and type(QM.questIdFrames) == "table", "where Questie draws your quests", true },
  }
end
local function Bind()
  if not (QuestieLoader and QuestieLoader.ImportModule) then return false end
  local ok1, a = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
  local ok2, b = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestXP")
  local ok3, c = pcall(QuestieLoader.ImportModule, QuestieLoader, "TrackerUtils")
  if not (ok1 and ok2 and a and b and a.IsDoable and a.GetQuest and b.GetQuestLogRewardXP) then return false end
  QDB, QXP, TU = a, b, ok3 and c or nil
  local ok4, z = pcall(QuestieLoader.ImportModule, QuestieLoader, "ZoneDB")
  ZDB = ok4 and z or nil
  local ok5, qp = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestiePlayer")
  QP = ok5 and qp or nil
  local ok6, qm = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieMap")
  QM = ok6 and qm or nil
  local ok7, ql = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieLib")
  QL = (ok7 and ql and ql.GetEffectiveQuestLevel) and ql or nil
  -- Questie's own "available quests" set (what it draws on the map, by its settings)
  local ok8, qa = pcall(QuestieLoader.ImportModule, QuestieLoader, "AvailableQuests")
  QA = (ok8 and qa) or nil
  if QA and type(QA.CalculateAndDrawAll) == "function" and not hooks[QA] then
    hooks[QA] = true
    -- Questie recalculates (level up, settings, quest turned in...): follow it shortly after
    hooksecurefunc(QA, "CalculateAndDrawAll", function() C_Timer.After(2, function() Q.RescanSoon() end) end)
  end
  return true
end

function Q.Available() return ready end
function Q.Count()
  local n, ignored = 0, ns.db.ignoredQuests or {}
  for id in pairs(candidates) do if not ignored[id] then n = n + 1 end end
  return n
end
function Q.IsScanning() return scanning end
local function AddonLoaded(name)
  if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) and true or false end
  return IsAddOnLoaded and IsAddOnLoaded(name) and true or false
end
-- Installed: Questie's addon is loaded or its loader exists. Doesn't rely on Questie.API.
function Q.Installed()
  return (AddonLoaded("Questie") or (QuestieLoader ~= nil and type(Questie) == "table")) and true or false
end

-- /hab questie: what Hereabouts sees of Questie, to tell apart "not loaded" from "loaded but broken",
-- and which of its parts are there.
function Q.Diagnose(print)
  local api = type(Questie) == "table" and Questie.API
  local ver = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("Questie", "Version")
  print(format("Questie addon loaded: %s, version: %s", tostring(AddonLoaded("Questie")), tostring(ver)))
  print(format("Questie global: %s, QuestieLoader: %s, API: %s, isReady: %s",
    type(Questie), type(QuestieLoader), tostring(api and true or false), tostring(api and api.isReady)))
  if C_AddOns and C_AddOns.GetNumAddOns and C_AddOns.GetAddOnInfo then
    for i = 1, C_AddOns.GetNumAddOns() do
      local name = C_AddOns.GetAddOnInfo(i)
      if name and name ~= "Questie" and (name:lower():find("questie", 1, true)) then
        print(format("Other Questie-named addon: %s (loaded: %s)", name, tostring(AddonLoaded(name))))
      end
    end
  end
  print(format("Hereabouts bound to Questie's database: %s, quests found: %d", tostring(ready), Q.Count()))
  for _, c in ipairs(Q.Capabilities()) do
    print(format("  %s%s|r: %s", c[2] and "|cff60ff60" or "|cff999999", c[1], c[2] and c[3]
      or ("not available: " .. c[3] .. (c[4] and " from Questie's database or Blizzard's data instead (nothing lost)" or " (missing)"))))
  end
end

-- Rescan shortly after settings change (coalesces slider drags).
local rescanToken = 0
function Q.RescanSoon()
  rescanToken = rescanToken + 1
  local mine = rescanToken
  C_Timer.After(0.6, function()
    if mine ~= rescanToken then return end
    if scanning then Q.RescanSoon() else Q.Scan() end
  end)
end

local function ZoneName(id)
  if not id or id <= 0 then return nil end
  if TU and TU.GetZoneNameByID then
    local ok, n = pcall(TU.GetZoneNameByID, TU, id)
    if ok and n then return n end
  end
  local ok, n = pcall(C_Map.GetAreaInfo, id)
  return ok and n or nil
end

local function StarterInfo(quest)
  local npcs = quest.Starts and quest.Starts.NPC
  if type(npcs) == "table" and npcs[1] and QDB.QueryNPCSingle then
    local okN, name = pcall(QDB.QueryNPCSingle, npcs[1], "name")
    local okZ, zone = pcall(QDB.QueryNPCSingle, npcs[1], "zoneID")
    return okN and name or nil, okZ and ZoneName(zone) or nil
  end
  if quest.Starts and quest.Starts.Item and quest.Starts.Item[1] then
    -- (1.10.0: the item's name, "Starts from Monogrammed Sash")
    local okI, iname = false, nil
    if QDB.QueryItemSingle then okI, iname = pcall(QDB.QueryItemSingle, quest.Starts.Item[1], "name") end
    return (okI and type(iname) == "string") and ("Starts from " .. iname) or "Starts from an item", nil
  end
  if quest.Starts and quest.Starts.GameObject and quest.Starts.GameObject[1] then return "Starts from an object", nil end
end

local function InLogOrDone(id)
  if C_QuestLog.GetLogIndexForQuestID then
    local ok, idx = pcall(C_QuestLog.GetLogIndexForQuestID, id)
    if ok and idx then return true end
  end
  if C_QuestLog.IsQuestFlaggedCompleted then
    local ok, done = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
    if ok and done then return true end
  end
  return false
end

-- Area ID (Questie) -> the game's map ID for that zone.
local function UiMapFor(areaId)
  if not (ZDB and ZDB.GetUiMapIdByAreaId and areaId) then return nil end
  local ok, m = pcall(ZDB.GetUiMapIdByAreaId, ZDB, areaId)
  return ok and type(m) == "number" and m or nil
end

-- Questie's NPCs, objects and items as locations (Locations.lua, 1.10.0): the one place Questie's
-- spawns are read.
local function Query(kind, id, key) -- kind: "npc" | "object" | "item"
  local fn = QDB and ((kind == "npc" and QDB.QueryNPCSingle) or (kind == "object" and QDB.QueryObjectSingle)
    or (kind == "item" and QDB.QueryItemSingle))
  if not (fn and id) then return nil end
  local ok, v = pcall(fn, id, key)
  return ok and v or nil
end
-- where an NPC or object stands: lkind (Locations.KINDS), prefix for its label ("turn-in: ")
local function Where(lkind, kind, id, prefix, thing)
  local name = Query(kind, id, "name")
  local label = (prefix or "") .. tostring(name or ("#" .. tostring(id))) .. (kind == "npc" and " (mob/NPC)" or " (object)")
  local list = Loc.FromSpawns(Query(kind, id, "spawns"), lkind, label, UiMapFor)
  -- what it's for, by name (an objective's mob, object, or the item it drops): to tell done ones
  for _, l in ipairs(list) do l.name = thing or name end
  return list
end
local function Append(dst, src) for _, x in ipairs(src) do dst[#dst + 1] = x end return dst end
-- where an item drops: the NPCs and objects that drop it
local function ItemSources(lkind, itemId, prefix)
  local out = {}
  local iname = Query("item", itemId, "name")
  local label = (prefix or "drops ") .. tostring(iname or "item") .. ": "
  for _, n in ipairs(type(Query("item", itemId, "npcDrops")) == "table" and Query("item", itemId, "npcDrops") or {}) do Append(out, Where(lkind, "npc", n, label, iname)) end
  for _, o in ipairs(type(Query("item", itemId, "objectDrops")) == "table" and Query("item", itemId, "objectDrops") or {}) do Append(out, Where(lkind, "object", o, label, iname)) end
  return out
end
-- where you pick a quest up: its quest giver, or (a quest that starts from an item) where the item
-- drops (1.10.0: before, such quests had no place, and Show on Map said "no location known")
local function StartLocations(c)
  local out = {}
  if c.starterNpc then Append(out, Where("giver", "npc", c.starterNpc)) end
  if c.starterObj then Append(out, Where("giver", "object", c.starterObj)) end
  if #out == 0 and c.starterItem then Append(out, ItemSources("itemsource", c.starterItem, "starts from ")) end
  return out
end

-- The zones (map IDs) where you can pick a quest up (see StartLocations); the quest's own zone
-- when none are known.
local function StartMaps(c, zoneOrSort)
  local maps = {}
  for m in pairs(Loc.Maps(StartLocations(c))) do maps[m] = true end
  if not next(maps) and zoneOrSort and zoneOrSort > 0 then
    local m = UiMapFor(zoneOrSort)
    if m then maps[m] = true end
  end
  return maps
end

-- A map ID raised to its zone (sub-maps like caves and city districts count as their zone).
local function ZoneLevel(id)
  local zoneType = Enum and Enum.UIMapType and Enum.UIMapType.Zone or 3
  local guard = 0
  while id and guard < 6 do
    local info = C_Map.GetMapInfo(id)
    if not info or not info.mapType or info.mapType <= zoneType or not info.parentMapID or info.parentMapID == 0 then break end
    id, guard = info.parentMapID, guard + 1
  end
  return id
end
Q.ZoneLevel = ZoneLevel

-- The zone you're in, as a map ID.
local function CurrentZoneMap()
  return ZoneLevel(C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
end
Q.CurrentZoneMap = CurrentZoneMap

-- The game's own quest map data (its built-in objective areas and turn-in markers): the zone
-- where it places a quest in your log right now. nil if the game gives no map for it.
function Q.GameQuestZone(id)
  local f = _G.GetQuestUiMapID or (C_QuestLog and C_QuestLog.GetQuestUiMapID)
  if not f then return nil end
  local ok, m = pcall(f, id)
  if not ok or type(m) ~= "number" or m <= 0 then return nil end
  return ZoneLevel(m), m
end

-- Where an active quest is done, from Questie's database, as a set of map IDs (nil if Questie
-- can't say). Ready to turn in: wherever its turn-in NPC or object stands. Still in progress:
-- wherever its objectives are (mobs and objects to kill or use, and the mobs and objects that
-- drop its items); the quest's own zone only when those places aren't known.
local activeMaps = {}
-- each map remembers why it counts (for /xpp zone): e.g. "objective: Twisted Elemental (mob)"
local function AddSpawns(maps, kind, id, why)
  for m, label in pairs(Loc.Maps(Where("objective", kind, id, why))) do
    if not maps[m] then maps[m] = label end
  end
end
local function Field(id, key)
  if not (QDB and QDB.QueryQuestSingle) then return nil end
  local ok, v = pcall(QDB.QueryQuestSingle, id, key)
  return ok and v or nil
end
-- logObjectives: the quest log's objective lines ({ text, done }). An objective already done
-- (its name appears in a finished line, e.g. "Twisted Air Totem: 5/5") doesn't count.
-- Questie's own quest log: each objective, whether it's done, and where it spawns (what its map
-- markers come from, including special objectives like "find the crown in the Badlands crypt").
-- Returns a set of map IDs ({} = nothing left with a known place), or nil if Questie has no entry.
local function FromQuestieLog(id)
  local q = QuestLogEntry(id)
  if not q then return nil end
  local maps, sawObjective = {}, false
  local function scan(list)
    if type(list) ~= "table" then return end
    for _, o in pairs(list) do
      if type(o) == "table" then
        sawObjective = true
        if not o.Completed and type(o.spawnList) == "table" then
          for _, sp in pairs(o.spawnList) do
            if type(sp) == "table" and type(sp.Spawns) == "table" then
              for areaId in pairs(sp.Spawns) do
                local m = UiMapFor(areaId)
                if m and not maps[m] then
                  maps[m] = "objective: " .. tostring(sp.Name or o.Description or "?") .. " (Questie's map)"
                end
              end
            end
          end
        end
      end
    end
  end
  local ok = pcall(function() scan(q.Objectives); scan(q.SpecialObjectives) end)
  if not ok or not sawObjective then return nil end
  return maps
end

-- The map markers Questie has drawn for a quest (its objectives while in progress, its turn-in
-- once complete): the maps they sit on. nil if Questie has drawn none for it.
local function FromQuestieMarkers(id)
  local byQuest = MarkerFrames(id)
  if not byQuest then return nil end
  local maps, any = {}, false
  pcall(function()
    for k, v in pairs(byQuest) do
      local f = (type(v) == "table" and v) or (type(v) == "string" and _G[v]) or (type(k) == "string" and _G[k]) or nil
      if type(f) == "table" then
        local data = f.data
        local typ = type(data) == "table" and data.Type or nil
        if typ ~= "available" then
          local m = f.UiMapID or f.uiMapId or (type(data) == "table" and (data.UiMapID or data.uiMapId))
          if type(m) == "number" then
            any = true
            if not maps[m] then
              local what = type(data) == "table" and (data.Name or (type(data.ObjectiveData) == "table" and data.ObjectiveData.Description)) or nil
              maps[m] = "Questie's map marker" .. (what and (": " .. tostring(what)) or "")
            end
          end
        end
      end
    end
  end)
  if not any then return nil end
  return maps
end
Q.FromQuestieMarkers = FromQuestieMarkers

function Q.ActiveQuestMaps(id, complete, logObjectives)
  if not (ready and QDB and id) then return nil end
  -- first choice: where Questie has drawn the quest's markers (not cached: it follows progress)
  local mk = FromQuestieMarkers(id)
  if mk then return mk end
  if not complete then
    -- next: Questie's own quest log (objectives, done or not, and where they spawn)
    local m = FromQuestieLog(id)
    if m then return m end
  end
  -- what's still to do, by name, so finished objectives drop out (and the cache follows progress)
  local doneKeys, todoKey = {}, {}
  for _, o in ipairs(logObjectives or {}) do
    if type(o.text) == "string" then
      if o.done then doneKeys[ns.ObjectiveKey(o.text)] = true else todoKey[#todoKey + 1] = o.text end
    end
  end
  local key = id .. (complete and ":done" or (":todo:" .. table.concat(todoKey, "|")))
  if activeMaps[key] ~= nil then return activeMaps[key] or nil end
  -- a mob, object or item is finished when a finished objective line names exactly it (1.8.0:
  -- "Wolf Pelt: 5/5" no longer finishes "Wolf"; before, any line containing the name did)
  local function finished(name) return ns.ObjectiveMatches(name, doneKeys) end
  local function nameOf(query, oid)
    local ok, n = pcall(query, oid, "name")
    return ok and n or nil
  end
  local maps = {}
  local remaining = 0
  if complete then
    local fb = Field(id, "finishedBy") -- { npc IDs, object IDs }
    if type(fb) == "table" then
      for _, n in ipairs(type(fb[1]) == "table" and fb[1] or {}) do AddSpawns(maps, "npc", n, "turn-in: ") end
      for _, o in ipairs(type(fb[2]) == "table" and fb[2] or {}) do AddSpawns(maps, "object", o, "turn-in: ") end
    end
  else
    local obj = Field(id, "objectives") -- { creatures, objects, items, reputation, ... }
    local hasAny = false
    if type(obj) == "table" then
      for _, c in ipairs(type(obj[1]) == "table" and obj[1] or {}) do
        local nid = type(c) == "table" and c[1] or c
        hasAny = true
        if not finished(QDB.QueryNPCSingle and nameOf(QDB.QueryNPCSingle, nid)) then
          remaining = remaining + 1
          AddSpawns(maps, "npc", nid, "objective: ")
        end
      end
      for _, o in ipairs(type(obj[2]) == "table" and obj[2] or {}) do
        local oid = type(o) == "table" and o[1] or o
        hasAny = true
        if not finished(QDB.QueryObjectSingle and nameOf(QDB.QueryObjectSingle, oid)) then
          remaining = remaining + 1
          AddSpawns(maps, "object", oid, "objective: ")
        end
      end
      for _, it in ipairs(type(obj[3]) == "table" and obj[3] or {}) do
        local itemId = type(it) == "table" and it[1] or it
        hasAny = true
        local iname = QDB.QueryItemSingle and nameOf(QDB.QueryItemSingle, itemId)
        if itemId and not finished(iname) then
          remaining = remaining + 1
          for m, label in pairs(Loc.Maps(ItemSources("objective", itemId))) do
            if not maps[m] then maps[m] = label end
          end
        end
      end
      if type(obj[4]) == "table" and obj[4][1] ~= nil then hasAny = true end
    end
    -- the quest's own zone only for quests with no listed objectives at all (e.g. "talk to...");
    -- objectives still to do whose places Questie doesn't know don't make it count as here
    if not hasAny and not next(maps) then
      local zone = Field(id, "zoneOrSort")
      if type(zone) == "number" and zone > 0 then
        local m = UiMapFor(zone); if m then maps[m] = "the quest's zone (it lists no objectives)" end
      end
    end
  end
  if not next(maps) then
    -- Questie knows the quest but nothing left to do is placed anywhere: say "not here" (an empty
    -- set), rather than "can't say", which would fall back to the quest log's zone heading
    local known = complete and Field(id, "finishedBy") or (not complete and Field(id, "objectives"))
    maps = known and {} or false
  end
  activeMaps[key] = maps
  return maps or nil
end

-- Where a finished quest is turned in, as zone names (for Quests to Turn In with All zones):
-- Questie's turn-in NPC or object, else the game's own map for the quest. Returns the text
-- ("Westfall", or "Stormwind City or Ironforge") and whether that's where you are; nil if unknown.
local turnInMaps = {} -- quest -> { map IDs } (Questie's data doesn't change while you play)
local function MapName(m)
  local info = m and C_Map.GetMapInfo and C_Map.GetMapInfo(m)
  return info and type(info.name) == "string" and info.name ~= "" and info.name or nil
end
function Q.TurnInZone(id)
  if not id then return nil end
  local list = turnInMaps[id]
  if not list and ready and QDB then
    local set = {}
    local fb = Field(id, "finishedBy") -- { npc IDs, object IDs }
    if type(fb) == "table" then
      for kind, ids in pairs({ npc = fb[1], object = fb[2] }) do
        local query = (kind == "npc") and QDB.QueryNPCSingle or QDB.QueryObjectSingle
        for _, oid in ipairs(type(ids) == "table" and ids or {}) do
          local ok, sp = pcall(query, oid, "spawns")
          if ok and type(sp) == "table" then
            for areaId in pairs(sp) do
              local m = ZoneLevel(UiMapFor(areaId))
              if m then set[m] = true end
            end
          end
        end
      end
    end
    list = {}
    for m in pairs(set) do list[#list + 1] = m end
    table.sort(list)
    turnInMaps[id] = list
  end
  if not list or #list == 0 then -- the game's own map for the quest
    local gz = Q.GameQuestZone(id)
    list = gz and { gz } or nil
  end
  if not list then return nil end
  local here = CurrentZoneMap()
  local names = {}
  for _, m in ipairs(list) do
    if m == here then return MapName(m), true end -- turned in where you are
    local n = MapName(m)
    if n and #names < 2 then names[#names + 1] = n end
  end
  if #names == 0 then return nil end
  return table.concat(names, " or ") .. (#list > 2 and " ..." or ""), false
end

-- /xpp qinfo <questID>: what each source holds, as short lines
function Q.Inspect(id)
  local out = {}
  local function keys(t, n)
    local k = {}
    if type(t) ~= "table" then return tostring(t) end
    for key in pairs(t) do k[#k + 1] = tostring(key); if #k >= (n or 12) then break end end
    return "{" .. table.concat(k, ", ") .. "}"
  end
  local function maps(m) if not m then return "nothing" end local t = {} for k, v in pairs(m) do t[#t + 1] = k .. " " .. tostring(v) end return #t > 0 and table.concat(t, "; ") or "no places" end
  out[#out + 1] = "here = map " .. tostring(CurrentZoneMap())
  local gz, graw = Q.GameQuestZone(id)
  out[#out + 1] = "Blizzard's quest map: " .. (gz and ("map " .. graw .. " (zone " .. gz .. ")") or "none")
  local okW, wm = pcall(function() return C_QuestLog.GetNextWaypoint and C_QuestLog.GetNextWaypoint(id) end)
  out[#out + 1] = "Blizzard's next waypoint map: " .. tostring(okW and wm or "none")
  out[#out + 1] = "markers: " .. (QM and ("questIdFrames " .. keys(MarkerFrames(id), 6)) or "QuestieMap not found")
  out[#out + 1] = "  -> " .. maps(FromQuestieMarkers(id))
  local e = QuestLogEntry(id)
  out[#out + 1] = "log: " .. (QP and (e and ("entry " .. keys(e, 14)) or "no entry") or "QuestiePlayer not found")
  if e then
    out[#out + 1] = "  Objectives " .. keys(e.Objectives, 6) .. "  SpecialObjectives " .. keys(e.SpecialObjectives, 6)
    local o = type(e.Objectives) == "table" and select(2, next(e.Objectives))
    if type(o) == "table" then out[#out + 1] = "  first objective " .. keys(o, 14) end
  end
  out[#out + 1] = "  -> " .. maps(FromQuestieLog(id))
  out[#out + 1] = "database objectives: " .. keys(Field(id, "objectives"), 8) .. "  zoneOrSort " .. tostring(Field(id, "zoneOrSort"))
  return out
end

-- The quests Questie lists as available right now (nil if this Questie doesn't expose them)
local QuestieSet = AvailableSet

-- What the last scan saw of Questie's available set (1.7.0): a copy of its quest IDs, compared
-- with the set as it is now, id by id. Exact (count-plus-sum, before, took different sets for the
-- same one: {1, 4} and {2, 3}), and no sorting: one pass, and it stops at the first difference.
function Q.Snapshot(set)
  local copy, n = {}, 0
  for id in pairs(set) do copy[id] = true; n = n + 1 end
  return { ids = copy, n = n }
end
function Q.SameSet(set, snap)
  if not snap then return false end
  local n = 0
  for id in pairs(set) do
    if not snap.ids[id] then return false end
    n = n + 1
  end
  return n == snap.n
end

-- Questie fills and updates its available set in the background, over several seconds:
-- check it every few seconds and rescan whenever it has changed since the last scan.
local watcher
local function WatchQuestieSet()
  if watcher or not C_Timer.NewTicker then return end
  watcher = C_Timer.NewTicker(3, function()
    if not ready or scanning then return end
    local set = QuestieSet()
    if set and not Q.SameSet(set, Q.seen) then Q.Scan() end
  end)
end

local function Consider(id, fromQuestie)
  if InLogOrDone(id) then return end
  if not fromQuestie then -- Questie's set is already filtered by its own rules and settings
    local okD, doable = pcall(QDB.IsDoable, id)
    if not (okD and doable) then return end
  end
  local okQ, quest = pcall(QDB.GetQuest, id)
  if not (okQ and quest) or quest.isHidden then return end
  -- keep every level (Questie already drops what you can't take yet); the level range, or
  -- "Show all levels", is applied when listing, so changing it needs no rescan
  -- level to accept: Questie's "can take" check leaves that to its own level filter
  local me = UnitLevel("player")
  local reqLvl, reqMax
  if QL then
    local okL, lvl, rl, rm = pcall(QL.GetEffectiveQuestLevel, id, me)
    if okL then reqLvl = (type(rl) == "number" and rl > 0) and rl or lvl; reqMax = rm end
  else
    reqLvl = Field(id, "requiredLevel")
  end
  if not fromQuestie then
    if type(reqLvl) == "number" and reqLvl > me then return end              -- too low to take it yet
    if type(reqMax) == "number" and reqMax > 0 and me > reqMax then return end -- too high for it
  end
  local okX, xp = pcall(QXP.GetQuestLogRewardXP, QXP, id, false)
  xp = (okX and Readable(xp) and type(xp) == "number") and xp or 0
  -- (repeatable and no-XP quests: listed when Questie lists them, i.e. by Questie's settings)
  local starter, starterZone = StarterInfo(quest)
  local zoneID = quest.zoneOrSort
  candidates[id] = {
    id = id, name = quest.name, level = quest.level, xp = xp,
    repeatable = quest.IsRepeatable and true or nil,
    zoneID = (zoneID and zoneID > 0) and zoneID or nil,
    zone = starterZone or ZoneName(zoneID),
    starter = starter,
    starterNpc = quest.Starts and type(quest.Starts.NPC) == "table" and quest.Starts.NPC[1] or nil,
    starterObj = quest.Starts and type(quest.Starts.GameObject) == "table" and quest.Starts.GameObject[1] or nil,
    starterItem = quest.Starts and type(quest.Starts.Item) == "table" and quest.Starts.Item[1] or nil,
  }
  candidates[id].maps = StartMaps(candidates[id], zoneID)
end

-- Scan every quest in Questie's database, a slice per frame so the game never stutters.
function Q.Scan()
  if not ready or scanning then return end
  scanning = true
  local ids = {}
  local set = QuestieSet()
  Q.seen = set and Q.Snapshot(set) or nil -- what this scan saw (see the watcher above)
  -- Questie's available quests when it exposes them; otherwise its whole database, checked here
  for id in pairs(set or QDB.QuestPointers or {}) do ids[#ids + 1] = id end
  local fromQuestie = set ~= nil
  local fresh, i = {}, 1
  local old = candidates
  candidates = fresh
  -- (timed for /hab perf: quests looked at, frames used, the longest frame, the whole scan's work)
  local stats = { ids = #ids, from = fromQuestie and "Questie's available set" or "Questie's database", slices = 0, ms = 0, max = 0 }
  local function step()
    local t = ns.Clock()
    local stop = math.min(i + 250, #ids)
    for n = i, stop do Consider(ids[n], fromQuestie) end
    i = stop + 1
    local ms = ns.Clock() - t
    stats.slices, stats.ms, stats.max = stats.slices + 1, stats.ms + ms, math.max(stats.max, ms)
    if i <= #ids then
      C_Timer.After(0, step)
    else
      scanning = false
      Q.lastScan = stats
      if Q.onUpdate then Q.onUpdate() end
    end
  end
  if #ids == 0 then
    candidates = fromQuestie and fresh or old; scanning = false
    if fromQuestie and Q.onUpdate then Q.onUpdate() end
    return
  end
  step()
end

-- Drop a quest right away when you accept or finish it (no full rescan needed).
function Q.Remove(id) if id then candidates[id] = nil end end

-- Ranked list. Score = XP, with a bonus for quests in the zone you're in (less travel).
-- Ranked list: quests you can pick up (optionally only in your zone, always within your level
-- range), best XP first. Quests in your zone get the zone bonus when the zone filter is off.
function Q.Ranked(limit)
  local db = ns.db
  local hereMap = CurrentZoneMap()
  local ignored = db.ignoredQuests or {}
  local list, elsewhere = {}, 0
  for _, c in pairs(candidates) do
    c.here = (hereMap and c.maps and c.maps[hereMap]) or false
    if not ignored[c.id] then -- which quests at all: Questie's settings decide
      if c.here or not db.pickupZoneOnly then
        c.score = c.xp * (c.here and db.zoneBonus or 1)
        list[#list + 1] = c
      else
        elsewhere = elsewhere + 1 -- hidden by the current-zone filter
      end
    end
  end
  table.sort(list, function(a, b)
    if a.score ~= b.score then return a.score > b.score end
    return (a.level or 0) < (b.level or 0)
  end)
  local out = {}
  for n = 1, math.min(limit or #list, #list) do out[n] = list[n] end
  return out, #list, elsewhere
end

local function OnReady()
  if ready then return end
  if Bind() then
    ready = true
    Q.Scan()
    WatchQuestieSet()
  else
    ns.Print("Questie found, but its database couldn't be read. Using the map instead.")
  end
end

-- Ready once Questie says so; without its API, once its quest list exists. Gives up after ~2 min.
local function PollReady(tries)
  if ready then return end
  local api = type(Questie) == "table" and Questie.API
  local qdbOk, qdb = false, nil
  if QuestieLoader and QuestieLoader.ImportModule then
    qdbOk, qdb = pcall(QuestieLoader.ImportModule, QuestieLoader, "QuestieDB")
  end
  if (api and api.isReady) or (not api and qdbOk and type(qdb) == "table" and qdb.QuestPointers) then
    return OnReady()
  end
  if tries > 0 and C_Timer then C_Timer.After(2, function() PollReady(tries - 1) end) end
end

function Q.Init()
  if not Q.Installed() then return false end
  local api = type(Questie) == "table" and Questie.API
  if api and type(api.RegisterOnReady) == "function" then
    local ok = pcall(api.RegisterOnReady, OnReady)
    if not ok then PollReady(60) end
  else
    PollReady(60)
  end
  return true
end

---------------------------------------------------------------------------
-- Where to pick a quest up (Quests Nearby: Show on Map, distances): the nearest of its quest
-- giver's spawns (1.10.0: the nearest, not the first in your zone), or where its item drops.
---------------------------------------------------------------------------
function Q.Location(id)
  local c = candidates[id]
  if not (c and QDB) then return nil end
  return (Loc.Nearest(StartLocations(c), nil, C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")))
end

-- Every place Questie knows for a quest (in your log or not): its quest giver (or where its item
-- drops), its objectives (mobs, objects, item drops) and its turn-in, as locations. For /hab where
-- and the active quests' waypoints.
function Q.QuestLocations(id)
  local out = {}
  if not (ready and QDB and id) then return out end
  local okQ, quest = pcall(QDB.GetQuest, id)
  if okQ and type(quest) == "table" then
    local st = quest.Starts or {}
    Append(out, StartLocations({ starterNpc = type(st.NPC) == "table" and st.NPC[1] or nil,
      starterObj = type(st.GameObject) == "table" and st.GameObject[1] or nil,
      starterItem = type(st.Item) == "table" and st.Item[1] or nil }))
  end
  local obj = Field(id, "objectives")
  if type(obj) == "table" then
    for _, c in ipairs(type(obj[1]) == "table" and obj[1] or {}) do Append(out, Where("objective", "npc", type(c) == "table" and c[1] or c, "objective: ")) end
    for _, o in ipairs(type(obj[2]) == "table" and obj[2] or {}) do Append(out, Where("objective", "object", type(o) == "table" and o[1] or o, "objective: ")) end
    for _, it in ipairs(type(obj[3]) == "table" and obj[3] or {}) do Append(out, ItemSources("objective", type(it) == "table" and it[1] or it)) end
  end
  local fb = Field(id, "finishedBy")
  if type(fb) == "table" then
    for _, n in ipairs(type(fb[1]) == "table" and fb[1] or {}) do Append(out, Where("turnin", "npc", n, "turn-in: ")) end
    for _, o in ipairs(type(fb[2]) == "table" and fb[2] or {}) do Append(out, Where("turnin", "object", o, "turn-in: ")) end
  end
  return out
end

-- One quest as Questie's database has it (Dungeon & Raid Progression, 3.1.0): its name, who starts
-- and ends it (and where), its levels, its prerequisites and objective text. nil when Questie isn't
-- there or doesn't know the quest. Read-only, like everything here.
local function Who(fb, prefix)
  if type(fb) ~= "table" then return nil, nil end
  local npc = type(fb[1]) == "table" and fb[1][1]
  if npc then return Query("npc", npc, "name"), ZoneName(Query("npc", npc, "zoneID")) end
  local obj = type(fb[2]) == "table" and fb[2][1]
  if obj then return Query("object", obj, "name"), ZoneName(Query("object", obj, "zoneID")) end
  local item = type(fb[3]) == "table" and fb[3][1]
  if item then
    local n = Query("item", item, "name")
    return (prefix or "") .. (type(n) == "string" and n or "an item"), nil
  end
  return nil, nil
end
function Q.QuestInfo(id)
  if not (QDB and QDB.QueryQuestSingle and id) then return nil end
  local name = Field(id, "name")
  if type(name) ~= "string" then return nil end
  local starter, starterZone = Who(Field(id, "startedBy"), "Starts from ")
  local ender, enderZone = Who(Field(id, "finishedBy"))
  local function list(v) return type(v) == "table" and v or {} end
  local text = Field(id, "objectivesText")
  return {
    name = name, starter = starter, starterZone = starterZone, ender = ender, enderZone = enderZone,
    reqLevel = tonumber(Field(id, "requiredLevel")), level = tonumber(Field(id, "questLevel")),
    preAll = list(Field(id, "preQuestGroup")), preOne = list(Field(id, "preQuestSingle")),
    text = type(text) == "table" and type(text[1]) == "string" and text[1] or nil,
  }
end

-- A dungeon's entrances (Questie's ZoneDB:GetDungeonLocation: { { area, x, y }, ... }, 0-100; the
-- same entrances Questie puts a quest giver's pin on when the giver is inside), as locations.
function Q.Entrances(areaId, label, kind)
  local out = {}
  if not (ZDB and type(ZDB.GetDungeonLocation) == "function" and areaId) then return out end
  local ok, list = pcall(ZDB.GetDungeonLocation, ZDB, areaId)
  if not (ok and type(list) == "table") then return out end
  for _, e in ipairs(list) do
    if type(e) == "table" and type(e[1]) == "number" and type(e[2]) == "number" and type(e[3]) == "number" then
      local m = UiMapFor(e[1])
      local l = m and Loc.New(kind or "giver", m, e[2] / 100, e[3] / 100, label)
      if l and l.x then out[#out + 1] = l end
    end
  end
  return out
end

-- Where to pick a quest up (Progression, 3.1.0), in your log or not: its giver's spawns (or where
-- its item drops); a giver inside a dungeon: the dungeon's entrance. Only places with a point.
function Q.PickupPlaces(id)
  local out = {}
  if not (QDB and id) then return out end
  local sb = Field(id, "startedBy")
  if type(sb) ~= "table" then return out end
  local npc = type(sb[1]) == "table" and sb[1][1] or nil
  local obj = type(sb[2]) == "table" and sb[2][1] or nil
  local item = type(sb[3]) == "table" and sb[3][1] or nil
  local all = StartLocations({ starterNpc = npc, starterObj = obj, starterItem = item })
  for _, l in ipairs(all) do if l.x then out[#out + 1] = l end end
  if #out > 0 then return out end
  -- inside a dungeon: its entrance
  local kind, who = npc and "npc" or (obj and "object"), npc or obj
  local spawns = kind and Query(kind, who, "spawns")
  local name = kind and Query(kind, who, "name")
  for area in pairs(type(spawns) == "table" and spawns or {}) do
    Append(out, Q.Entrances(area, tostring(name or "the quest giver") .. ", inside " .. tostring(ZoneName(area) or "the dungeon")))
  end
  return out
end
