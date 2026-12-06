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

function D.Report()
  local L = {}
  local C = ns.CLIENT
  local _, build = GetBuildInfo()
  L[#L + 1] = format("client tables: build %s; you're on %s%s", C and C.build or "none", tostring(build),
    (C and build and not C.build:find(tostring(build), 1, true)) and " (a newer build: tables may be stale)" or "")
  -- (test 3) the dungeons: what the tables give, what the game offers, where each entrance comes from
  local n, offered, unknownOffer, src, unknown = 0, 0, 0, { client = 0, unverified = 0 }, {}
  for _, d in ipairs(ns.DUNGEONS or {}) do
    n = n + 1
    local a = ns.DungeonAvailable(d)
    if a == true then offered = offered + 1 elseif a == nil then unknownOffer = unknownOffer + 1 end
    if a ~= false then
      if d.zoneSource then src[d.zoneSource] = src[d.zoneSource] + 1 else unknown[#unknown + 1] = d.name end
    end
  end
  L[#L + 1] = format("dungeons: %d in the tables (levels: the game's group finder); %s", n,
    unknownOffer == n and "the game can't say which it offers (all shown)" or format("%d offered by the game", offered))
  L[#L + 1] = format("entrances: %d from the game's tables, %d unverified, %d not known%s", src.client, src.unverified,
    #unknown, #unknown > 0 and (": " .. table.concat(unknown, ", ")) or "")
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
