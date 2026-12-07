-- Builds DungeonChainsData.lua (Dungeon & Raid Progression's dungeon quest chains) from Questie's
-- WoW: Forever data. Run from the addon's folder:
--   lua5.1 tools/gen_dungeon_chains.lua <folder with foreverQuestDB.lua, foreverNpcDB.lua,
--     foreverItemDB.lua, foreverObjectDB.lua> > DungeonChainsData.lua
--
-- A quest belongs to a dungeon when Questie files it under the dungeon (zoneOrSort), or one of its
-- objectives (a mob, an object, or an item only dropped there) is found only inside. Its lead-in
-- quests (prerequisites) and follow-ups come with it, wherever they are. (3.2.1) So does a quest
-- NeedRoll lists for the dungeon, when given its Data/Quests.lua as a second argument:
--   lua5.1 tools/gen_dungeon_chains.lua <Questie folder> <NeedRoll>/Data/Quests.lua > DungeonChainsData.lua
-- (only its quest IDs per dungeon are read; everything else still comes from Questie).
-- Left out: quests ProgressionData.lua already has (attunements, keys); the tier 0.5 armor quests
-- and the Scourge Invasion's (TIER05 below).
-- Each faction's quests are worked out separately; a track both factions share has no faction.
-- A chain's steps: the quests leading to its last quest (the one with the longest lead-in), in
-- order; several at one point are "all of these", or "one of these" when Questie says one is
-- enough. Quests branching off the way to the end are optional. Quests on their own go into one
-- "Other quests" track per dungeon, each optional.
local dir = arg[1] or "."
local needroll = arg[2] -- optional: NeedRoll's Data/Quests.lua (see HINTS below)

local function load(file, dataKey, keysKey)
  local src = assert(io.open(dir .. "/" .. file)):read("*a")
  local DB = {}
  local env = setmetatable({ QuestieLoader = { ImportModule = function() return DB end } }, { __index = _G })
  local f = assert(loadstring(src)); setfenv(f, env); f()
  local d = DB[dataKey]; if type(d) == "string" then d = assert(loadstring(d))() end
  return d, DB[keysKey]
end
local Q, QK = load("foreverQuestDB.lua", "questData", "questKeys")
local N, NK = load("foreverNpcDB.lua", "npcData", "npcKeys")
local I, IK = load("foreverItemDB.lua", "itemData", "itemKeys")
local O, OK = load("foreverObjectDB.lua", "objectData", "objectKeys")

-- the curated tracks' quests (ProgressionData.lua)
local ns = {}
assert(loadfile("ProgressionData.lua"))("Hereabouts", ns)
local CURATED = ns.PROG_QUESTS

-- { area ID (Questie's zone for it), key, name }. (3.2.1) Where Questie files a dungeon's quests
-- under another area (the instance's) than the one kept for its entrance, both: { entrance's, Questie's }
-- (Sunken Temple: 1477 outside, 1417 inside; Gnomeregan 721 / 133; Razorfen Kraul 491 / 1717;
-- Uldaman 1337 / 1517; Zul'Farrak 1176 / 978). Before, their quests filed inside were missed.
local DUNGEONS = {
  { 2437, "ragefirechasm", "Ragefire Chasm" }, { 718, "wailingcaverns", "Wailing Caverns" },
  { 1581, "deadmines", "The Deadmines" }, { 209, "shadowfangkeep", "Shadowfang Keep" },
  { 719, "blackfathomdeeps", "Blackfathom Deeps" }, { 717, "stockade", "The Stockade" },
  { { 721, 133 }, "gnomeregan", "Gnomeregan" }, { { 491, 1717 }, "razorfenkraul", "Razorfen Kraul" },
  { 796, "scarletmonastery", "Scarlet Monastery" }, { 722, "razorfendowns", "Razorfen Downs" },
  { { 1337, 1517 }, "uldaman", "Uldaman" }, { { 1176, 978 }, "zulfarrak", "Zul'Farrak" }, { 2100, "maraudon", "Maraudon" },
  { { 1477, 1417 }, "sunkentemple", "Sunken Temple" }, { 1584, "blackrockdepths", "Blackrock Depths" },
  { 1583, "blackrockspire", "Blackrock Spire" }, { 2557, "diremaul", "Dire Maul" },
  { 2057, "scholomance", "Scholomance" }, { 2017, "stratholme", "Stratholme" },
}
local TIER05 = {
  ["Anthion's Parting Words"] = true, ["Just Compensation"] = true, ["An Earnest Proposition"] = true,
  ["Saving the Best for Last"] = true, ["Mea Culpa, Lord Valthalak"] = true, ["Three Kings of Flame"] = true,
  ["The Left Piece of Lord Valthalak's Amulet"] = true, ["The Right Piece of Lord Valthalak's Amulet"] = true,
  ["Dead Man's Plea"] = true, ["Anthion's Old Friend"] = true, ["Falrin's Vendetta"] = true,
  ["The Instigator's Enchantment"] = true, ["A Light in Dark Places"] = true, ["Bodley's Unfortunate Fate"] = true,
  ["Components of Importance"] = true, ["Never Ask Me About My Business"] = true, ["Kinelory Strikes"] = true,
  ["The Prophecy of Tyr's Fall"] = true, ["Seeking Spiritual Aid"] = true, ["Restoring Fiery Flux"] = true,
  ["Ogre Head On A Stick = Party"] = true, ["Lord Valthalak's Amulet"] = true, ["Rise, Lord Valthalak!"] = true,
}
local ALLIANCE, HORDE = 77, 178 -- race bits (Questie adds 2^32 / 2^33 as a marker)

-- (3.2.1) the Scepter of the Shifting Sands chain (Ahn'Qiraj raid content) starts with Malfurion in
-- Sunken Temple; every quest in it gives Brood of Nozdormu reputation, so that marks it
local NOZDORMU = 910
local function scepter(r)
  for _, rep in ipairs(type(r[QK.reputationReward]) == "table" and r[QK.reputationReward] or {}) do
    if rep[1] == NOZDORMU then return true end
  end
  return false
end
-- left out: the curated quests, tier 0.5, the Scepter chain, and profession quests (they need a skill: not checked yet)
local function skip(id)
  local r = Q[id]
  return not r or CURATED[id] or TIER05[r[QK.name]] or scepter(r) or r[QK.requiredSkill] ~= nil or false
end
-- (3.2.1) a dungeon's zone: one area ID, or several (the area the game names it by, and the one
-- Questie files its quests and spawns under, where they differ)
local function zin(v, z)
  if type(z) ~= "table" then return v == z end
  for _, x in ipairs(z) do if x == v then return true end end
  return false
end
local function onlyIn(spawns, z)
  if type(spawns) ~= "table" then return false end
  local any = false
  for zz in pairs(spawns) do if not zin(zz, z) then return false end any = true end
  return any
end
local function npcIn(id, z) local r = N[id]; return r and onlyIn(r[NK.spawns], z) end
local function objIn(id, z) local r = O[id]; return r and onlyIn(r[OK.spawns], z) end
local function itemIn(id, z)
  local r = I[id]; if not r then return false end
  local any, all = false, true
  for _, n in ipairs(r[IK.npcDrops] or {}) do any = true; if not npcIn(n, z) then all = false end end
  for _, o in ipairs(r[IK.objectDrops] or {}) do any = true; if not objIn(o, z) then all = false end end
  return any and all
end
local function first(c) return type(c) == "table" and c[1] or c end
-- (3.2.1) NeedRoll's dungeon quest lists: its dungeon -> ours; its own (Forever's new dungeons)
-- aren't read, as Questie has no data for their quests yet
local NR_KEYS = {
  RAGEFIRE = "ragefirechasm", WAILING_CAVERNS = "wailingcaverns", DEADMINES = "deadmines",
  SHADOWFANG = "shadowfangkeep", BLACKFATHOM = "blackfathomdeeps", STOCKADE = "stockade",
  GNOMEREGAN = "gnomeregan", RAZORFEN_KRAUL = "razorfenkraul", SM_GRAVEYARD = "scarletmonastery",
  SM_LIBRARY = "scarletmonastery", SM_ARMORY = "scarletmonastery", SM_CATHEDRAL = "scarletmonastery",
  RAZORFEN_DOWNS = "razorfendowns", ULDAMAN = "uldaman", ZULFARRAK = "zulfarrak", MARAUDON = "maraudon",
  SUNKEN_TEMPLE = "sunkentemple", BRD = "blackrockdepths", LBRS = "blackrockspire", UBRS = "blackrockspire",
  DM_EAST = "diremaul", DM_WEST = "diremaul", DM_NORTH = "diremaul", SCHOLOMANCE = "scholomance",
  STRAT_LIVE = "stratholme", STRAT_UNDEAD = "stratholme",
}
local HINTS = {} -- our dungeon key -> { [quest ID] = true }
if needroll then
  local src = assert(io.open(needroll)):read("*a")
  for nrKey, body in src:gmatch('RegisterQuests%("([%w_]+)", {(.-)\n}%)') do
    local ours = NR_KEYS[nrKey]
    if ours then
      HINTS[ours] = HINTS[ours] or {}
      for id in body:gmatch("{ id = (%d+),") do HINTS[ours][tonumber(id)] = true end
    end
  end
  assert(next(HINTS), "no dungeon quest lists found in " .. needroll)
end
local function inDungeon(id, z, key)
  local r = Q[id]
  if zin(r[QK.zoneOrSort], z) then return true end
  if HINTS[key] and HINTS[key][id] then return true end
  local ob = r[QK.objectives]
  if type(ob) ~= "table" then return false end
  for _, c in ipairs(ob[1] or {}) do if npcIn(first(c), z) then return true end end
  for _, c in ipairs(ob[2] or {}) do if objIn(first(c), z) then return true end end
  for _, c in ipairs(ob[3] or {}) do if itemIn(first(c), z) then return true end end
  for _, c in ipairs(ob[5] or {}) do
    if type(c) == "table" and type(c[1]) == "table" then for _, n in ipairs(c[1]) do if npcIn(n, z) then return true end end end
  end
  return false
end

local function forFaction(id, bits)
  local m = Q[id][QK.requiredRaces]
  if not m or m == 0 then return true end
  m = m % 4294967296
  if m == 0 then return true end
  for b = 0, 7 do
    local bit = 2 ^ b
    if math.floor(m / bit) % 2 == 1 and math.floor(bits / bit) % 2 == 1 then return true end
  end
  return false
end
local function pre(id)
  local r = Q[id]
  return r[QK.preQuestGroup] or {}, r[QK.preQuestSingle] or {}
end
local function prereqs(id)
  local g, s = pre(id)
  local out = {}
  for _, p in ipairs(g) do out[#out + 1] = p end
  for _, p in ipairs(s) do out[#out + 1] = p end
  return out
end

-- every quest's follow-ups (quests listing it as a prerequisite)
local NEXT = {}
for id in pairs(Q) do
  for _, p in ipairs(prereqs(id)) do NEXT[p] = NEXT[p] or {}; table.insert(NEXT[p], id) end
end
for _, l in pairs(NEXT) do table.sort(l) end

local function sorted(set) local t = {} for k in pairs(set) do t[#t + 1] = k end table.sort(t) return t end

-- one dungeon, one faction: its quests with their lead-ins and follow-ups, as connected groups
local function Groups(z, bits, key)
  local set = {}
  for id in pairs(Q) do if not skip(id) and forFaction(id, bits) and inDungeon(id, z, key) then set[id] = true end end
  -- lead-ins and follow-ups, as far as they go
  local todo = sorted(set)
  while #todo > 0 do
    local id = table.remove(todo)
    for _, p in ipairs(prereqs(id)) do
      if not set[p] and not skip(p) and forFaction(p, bits) then set[p] = true; todo[#todo + 1] = p end
    end
    for _, n in ipairs(NEXT[id] or {}) do
      if not set[n] and not skip(n) and forFaction(n, bits) then set[n] = true; todo[#todo + 1] = n end
    end
  end
  -- connected groups (by prerequisite links inside the set)
  local seen, groups = {}, {}
  for _, id in ipairs(sorted(set)) do
    if not seen[id] then
      local g, stack = {}, { id }
      seen[id] = true
      while #stack > 0 do
        local x = table.remove(stack)
        g[#g + 1] = x
        local links = prereqs(x)
        for _, n in ipairs(NEXT[x] or {}) do links[#links + 1] = n end
        for _, y in ipairs(links) do if set[y] and not seen[y] then seen[y] = true; stack[#stack + 1] = y end end
      end
      table.sort(g)
      groups[#groups + 1] = g
    end
  end
  return groups, set
end

-- a group's steps: the way to its last quest, the rest optional
local function Steps(g)
  local inG = {} for _, id in ipairs(g) do inG[id] = true end
  local depth = {}
  local function D(id, guard)
    if depth[id] then return depth[id] end
    guard = guard or {}
    if guard[id] then return 0 end
    guard[id] = true
    local d = 0
    for _, p in ipairs(prereqs(id)) do if inG[p] then d = math.max(d, D(p, guard) + 1) end end
    guard[id] = nil
    depth[id] = d
    return d
  end
  local last
  for _, id in ipairs(g) do
    local d = D(id)
    if not last or d > depth[last] or (d == depth[last] and (Q[id][QK.questLevel] or 0) > (Q[last][QK.questLevel] or 0)) then last = id end
  end
  -- the way: last and everything it needs
  local way = {}
  local function mark(id) if way[id] then return end way[id] = true; for _, p in ipairs(prereqs(id)) do if inG[p] then mark(p) end end end
  mark(last)
  -- "one of these": quests named together in some quest's preQuestSingle
  local oneOf = {}
  for _, id in ipairs(g) do
    local _, s = pre(id)
    local inside = {}
    for _, p in ipairs(s) do if inG[p] then inside[#inside + 1] = p end end
    if #inside > 1 then for _, p in ipairs(inside) do oneOf[p] = inside end end
  end
  local byDepth, maxD = {}, 0
  for _, id in ipairs(g) do
    local d = depth[id]
    byDepth[d] = byDepth[d] or {}
    table.insert(byDepth[d], id)
    if d > maxD then maxD = d end
  end
  local steps = {}
  for d = 0, maxD do
    local onWay, off = {}, {}
    for _, id in ipairs(byDepth[d] or {}) do if way[id] then onWay[#onWay + 1] = id else off[#off + 1] = id end end
    if #onWay == 1 then steps[#steps + 1] = onWay[1]
    elseif #onWay > 1 then
      local any = oneOf[onWay[1]]
      local allAlt = any ~= nil
      if allAlt then
        local alt = {} for _, x in ipairs(any) do alt[x] = true end
        for _, x in ipairs(onWay) do if not alt[x] then allAlt = false end end
      end
      steps[#steps + 1] = allAlt and { any = onWay } or { all = onWay }
    end
    for _, id in ipairs(off) do steps[#steps + 1] = { quest = id, optional = true } end
  end
  return steps, last
end

local function classes(g)
  local mask = 0
  for _, id in ipairs(g) do
    local c = Q[id][QK.requiredClasses]
    if c and c > 0 then
      -- (bitwise or)
      local m, b = 0, 1
      local a, bb = mask, c
      while a > 0 or bb > 0 do
        if a % 2 == 1 or bb % 2 == 1 then m = m + b end
        a, bb, b = math.floor(a / 2), math.floor(bb / 2), b * 2
      end
      mask = m
    end
  end
  return mask
end

local function stepText(s)
  if type(s) == "number" then return tostring(s) end
  if s.all then return "{ all = { " .. table.concat(s.all, ", ") .. " } }" end
  if s.any then return "{ any = { " .. table.concat(s.any, ", ") .. " } }" end
  return "{ quest = " .. s.quest .. ", optional = true }"
end
local function esc(s) return (s:gsub("\\", "\\\\"):gsub("\"", "\\\"")) end

-- build
local QUESTS, out = {}, {}
local placed = {} -- a chain's quests (as text) -> its track: a chain through two dungeons is listed once
local sig = function(g) return table.concat(g, ",") end
for _, dg in ipairs(DUNGEONS) do
  local z, key, name = dg[1], dg[2], dg[3]
  local tracks = {}
  local byFaction, singles = {}, {}
  for _, f in ipairs({ { "Alliance", ALLIANCE }, { "Horde", HORDE } }) do
    byFaction[f[1]], singles[f[1]] = {}, {}
    for _, g in ipairs((Groups(z, f[2], key))) do
      if #g == 1 then table.insert(singles[f[1]], g[1]) else table.insert(byFaction[f[1]], g) end
    end
  end
  -- a chain both factions have, quest for quest: one track for both
  local hordeSigs, both = {}, {}
  for _, g in ipairs(byFaction.Horde) do hordeSigs[sig(g)] = true end
  for _, g in ipairs(byFaction.Alliance) do if hordeSigs[sig(g)] then both[sig(g)] = true end end
  local function add(g, faction)
    local k = sig(g) .. ":" .. tostring(faction)
    local steps, last = Steps(g)
    local home = inDungeon(last, z, key) -- (a chain lives where its last quest is done)
    -- (3.2.1) else where Questie itself finds one of its quests, not only NeedRoll's list
    local found = false
    for _, id in ipairs(g) do if inDungeon(id, z) then found = true break end end
    local rank = (home and 2 or 0) + (found and 1 or 0)
    local t = placed[k]
    if t then
      if rank > t.rank then
        -- move it here; where it was becomes "also"
        for i, x in ipairs(t.list) do if x == t then table.remove(t.list, i) break end end
        t.also = t.also or {}
        table.insert(t.also, t.dungeon)
        t.key = "dq-" .. key .. "-" .. last .. (faction and ("-" .. faction:sub(1, 1):lower()) or "")
        t.home, t.rank, t.dungeon, t.list = home, rank, name, tracks
        tracks[#tracks + 1] = t
      else
        t.also = t.also or {}
        table.insert(t.also, name)
      end
      return
    end
    for _, id in ipairs(g) do QUESTS[id] = true end
    t = { key = "dq-" .. key .. "-" .. last .. (faction and ("-" .. faction:sub(1, 1):lower()) or ""),
      name = Q[last][QK.name], faction = faction, classes = classes(g), steps = steps,
      level = Q[last][QK.questLevel] or 0, home = home, rank = rank, dungeon = name, list = tracks }
    placed[k] = t
    tracks[#tracks + 1] = t
  end
  for _, g in ipairs(byFaction.Alliance) do add(g, not both[sig(g)] and "Alliance" or nil) end
  for _, g in ipairs(byFaction.Horde) do if not both[sig(g)] then add(g, "Horde") end end
  table.sort(tracks, function(a, b) if a.level ~= b.level then return a.level < b.level end return a.key < b.key end)
  -- quests on their own: per faction, one "Other quests" (everyone's) and one "Class quests" per class
  local lists = {}
  for _, f in ipairs({ "Alliance", "Horde" }) do
    local byClass = {}
    for _, id in ipairs(singles[f]) do
      local c = classes({ id })
      byClass[c] = byClass[c] or {}
      table.insert(byClass[c], id)
    end
    lists[f] = byClass
  end
  local classKeys = {}
  for _, f in ipairs({ "Alliance", "Horde" }) do for c in pairs(lists[f]) do classKeys[c] = true end end
  for _, c in ipairs(sorted(classKeys)) do
    local a, h = lists.Alliance[c] or {}, lists.Horde[c] or {}
    table.sort(a); table.sort(h)
    local function single(ids, faction)
      if #ids == 0 then return end
      local steps = {}
      for _, id in ipairs(ids) do steps[#steps + 1] = { quest = id, optional = true }; QUESTS[id] = true end
      tracks[#tracks + 1] = { key = "dq-" .. key .. (c > 0 and ("-class" .. c) or "-other") .. (faction and ("-" .. faction:sub(1, 1):lower()) or ""),
        name = c > 0 and "Class quests" or "Other quests", faction = faction, classes = c, steps = steps, loose = true }
    end
    if sig(a) == sig(h) then single(a, nil) else single(a, "Alliance"); single(h, "Horde") end
  end
  out[#out + 1] = { key = key, name = name, area = type(z) == "table" and z[1] or z, tracks = tracks }
end

-- write
print("-- GENERATED by tools/gen_dungeon_chains.lua from Questie's WoW: Forever data: don't edit by hand.")
print("-- Dungeon & Raid Progression (3.1.0): each classic dungeon's quest chains, and its other quests.")
print("-- How quests are chosen and ordered: see the tool. Every quest is checked against Questie and the")
print("-- game at run time, as in ProgressionData.lua.")
print("local _, ns = ...")
print("local Q = ns.PROG_QUESTS")
local ids = sorted(QUESTS)
for i = 1, #ids, 4 do
  local parts = {}
  for j = i, math.min(i + 3, #ids) do parts[#parts + 1] = string.format("Q[%d] = \"%s\"", ids[j], esc(Q[ids[j]][QK.name])) end
  print(table.concat(parts, "; "))
end
print("local function add(inst)")
print("  for _, x in ipairs(ns.PROGRESSION) do")
print("    if x.key == inst.key then for _, t in ipairs(inst.tracks) do table.insert(x.tracks, t) end return end")
print("  end")
print("  table.insert(ns.PROGRESSION, inst)")
print("end")
-- a chain through other dungeons is listed under them too (by its key)
local also = {}
for _, d in ipairs(out) do
  for _, t in ipairs(d.tracks) do
    for _, a in ipairs(t.also or {}) do
      for _, d2 in ipairs(out) do if d2.name == a then also[d2.key] = also[d2.key] or {}; table.insert(also[d2.key], t.key) end end
    end
  end
end
for _, d in ipairs(out) do
  print(string.format("add({ key = \"%s\", name = \"%s\", kind = \"dungeon\", area = %d, tracks = {", d.key, esc(d.name), d.area))
  for _, t in ipairs(d.tracks) do
    local st = {}
    for _, s in ipairs(t.steps) do st[#st + 1] = stepText(s) end
    local also = ""
    if t.also then
      local q = {} for _, a in ipairs(t.also) do q[#q + 1] = "\"" .. esc(a) .. "\"" end
      also = ", also = { " .. table.concat(q, ", ") .. " }"
    end
    print(string.format("  { key = \"%s\", kind = \"%s\", name = \"%s\"%s%s%s%s,\n    steps = { %s } },", t.key,
      t.loose and "optional" or "chain", esc(t.name), t.faction and (", faction = \"" .. t.faction .. "\"") or "",
      t.classes > 0 and (", classes = " .. t.classes) or "", t.loose and ", loose = true" or "", also, table.concat(st, ", ")))
  end
  print("} })")
end
local order = {}
for _, dg in ipairs(DUNGEONS) do order[#order + 1] = "\"" .. dg[2] .. "\"" end
print("-- the window's order (by level)")
print("ns.PROG_ORDER = { " .. table.concat(order, ", ") .. " }")
print("ns.PROG_ALSO = {")
for _, k in ipairs(sorted(also)) do
  local q = {} for _, x in ipairs(also[k]) do q[#q + 1] = "\"" .. x .. "\"" end
  print(string.format("  %s = { %s },", k, table.concat(q, ", ")))
end
print("}")
