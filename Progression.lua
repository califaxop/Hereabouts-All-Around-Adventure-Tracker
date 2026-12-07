-- Dungeon & Raid Progression (3.1.0): where you are in each attunement, key and quest chain
-- (ProgressionData.lua says which quests make up each one).
--
-- What's read, and from where:
--   done           C_QuestLog.IsQuestFlaggedCompleted (the game)
--   in your log    the quest log's own entries (C_QuestLog.GetInfo, as Active Quests reads them; test 2:
--                  not GetLogIndexForQuestID, which answered for a quest that wasn't there), .IsComplete,
--                  .GetQuestObjectives (the game)
--   the key/amulet C_Item.GetItemCount, bank included (the game)
--   names, who starts and ends each quest, levels, prerequisites   Questie (QuestieSource: Q.QuestInfo)
-- When the game can't answer (a function missing), a quest's state is "unknown": never shown as
-- done or not done. You can then mark steps by hand, or have a whole track followed by hand.
--
-- Saved (account-wide, HereaboutsDB.progression, kept by Reset):
--   enabled[track]  true = followed in the tracker; false = you unticked it; nil = never set (off).
--                   Accepting a quest of a chain follows it (3.1.0 test 5), unless you unticked it.
--   open[instance]  expanded in the window
-- And per character (HereaboutsCharDB.progression):
--   manual[track]   true = followed by hand: only your marks count
--   marks[questID]  true = you marked it done
local _, ns = ...
local PR = {}
ns.Progression = PR

PR.STATUS = {
  done = "Completed", active = "In Progress", ready = "Ready to Continue", notstarted = "Not Started",
  prereq = "Prerequisites Required", manual = "Manually Tracked", unknown = "Unknown",
}

-- each status's colour (the window and the tracker)
PR.COLOR = {
  done = { 0.3, 1, 0.3 }, active = { 1, 0.82, 0 }, ready = { 0.4, 0.9, 1 }, notstarted = { 0.8, 0.8, 0.8 },
  prereq = { 1, 0.5, 0.35 }, manual = { 0.75, 0.6, 1 }, unknown = { 0.6, 0.6, 0.6 },
}

function PR.Saved()
  local db = ns.db or {}
  db.progression = type(db.progression) == "table" and db.progression or {}
  local p = db.progression
  p.enabled = type(p.enabled) == "table" and p.enabled or {}
  p.open = type(p.open) == "table" and p.open or {}
  if not p.moved321 and ns.PROGRESSION then p.moved321 = true; PR.MoveRenamed(p.enabled) end
  return p
end
function PR.Char()
  HereaboutsCharDB = HereaboutsCharDB or {}
  local c = type(HereaboutsCharDB.progression) == "table" and HereaboutsCharDB.progression or {}
  HereaboutsCharDB.progression = c
  c.manual = type(c.manual) == "table" and c.manual or {}
  c.marks = type(c.marks) == "table" and c.marks or {}
  if not c.moved321 and ns.PROGRESSION then c.moved321 = true; PR.MoveRenamed(c.manual) end
  return c
end

local function Faction()
  if type(UnitFactionGroup) ~= "function" then return nil end
  local ok, f = pcall(UnitFactionGroup, "player")
  return ok and (f == "Alliance" or f == "Horde") and f or nil
end
-- your class as Questie's class bit (requiredClasses), or nil when the game doesn't say
local CLASS_ID = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }
local function ClassBit()
  if type(UnitClass) ~= "function" then return nil end
  local ok, _, token = pcall(UnitClass, "player")
  local id = ok and CLASS_ID[token]
  return id and 2 ^ (id - 1) or nil
end
-- tracks for your faction and class (all of them when the game doesn't say)
function PR.Mine(track)
  local f = Faction()
  if track.faction and f and track.faction ~= f then return false end
  local mask = track.classes
  if mask and mask > 0 then
    local bit = ClassBit()
    if bit and math.floor(mask / bit) % 2 ~= 1 then return false end
  end
  return true
end

local byKey
function PR.Track(key)
  if not byKey then
    byKey = {}
    for _, inst in ipairs(ns.PROGRESSION or {}) do
      for _, t in ipairs(inst.tracks) do byKey[t.key] = { track = t, instance = inst } end
    end
  end
  local e = byKey[key]
  return e and e.track, e and e.instance
end

-- (3.2.1) a dungeon's "Other quests" split by faction where they differ (dq-<dungeon>-other ->
-- -other-a / -other-h): what was ticked or set by hand moves to the faction tracks
function PR.MoveRenamed(map)
  local moves = {}
  for key, v in pairs(map) do
    if type(key) == "string" and key:match("^dq%-.+%-other$") and not PR.Track(key) then moves[key] = v end
  end
  for key, v in pairs(moves) do
    map[key] = nil
    for _, side in ipairs({ "-a", "-h" }) do
      if PR.Track(key .. side) and map[key .. side] == nil then map[key .. side] = v end
    end
  end
end

function PR.IsEnabled(key) return PR.Saved().enabled[key] == true end
-- (unticking is remembered as false: a chain you stopped following isn't followed again by itself)
function PR.SetEnabled(key, on) PR.Saved().enabled[key] = on and true or false end
function PR.IsManual(key) return PR.Char().manual[key] == true end
function PR.SetManual(key, on) PR.Char().manual[key] = on and true or nil end
function PR.IsMarked(id) return PR.Char().marks[id] == true end
function PR.SetMarked(id, on) PR.Char().marks[id] = on and true or nil end

---------------------------------------------------------------------------
-- One quest: Questie's view of it, and the game's.
---------------------------------------------------------------------------
local infos = {} -- (Questie's data doesn't change while you play: each quest asked once)
function PR.Info(id)
  if infos[id] then return infos[id] end
  local Q = ns.Questie
  local info = Q and Q.QuestInfo and Q.QuestInfo(id)
  if info then infos[id] = info end
  return info
end
-- the name to show: Questie's, else ours
function PR.Name(id)
  local info = PR.Info(id)
  return (info and info.name) or (ns.PROG_QUESTS and ns.PROG_QUESTS[id]) or ("Quest " .. tostring(id))
end

local function Call(f, ...)
  if type(f) ~= "function" then return false end
  local ok, v = pcall(f, ...)
  return ok, v
end

-- The quest IDs in your quest log, read from its entries: a set, or nil when the game can't list
-- them. Read once for a whole evaluation (depth > 0), afresh otherwise.
local logSet, depth = nil, 0
local function LogSet()
  if logSet and depth > 0 then return logSet end
  if not (C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo) then return nil end
  local okN, num = pcall(C_QuestLog.GetNumQuestLogEntries)
  if not okN then return nil end
  local set = {}
  for i = 1, tonumber(num) or 0 do
    local ok, info = pcall(C_QuestLog.GetInfo, i)
    if ok and type(info) == "table" and not info.isHeader and info.questID then set[info.questID] = true end
  end
  logSet = set
  return set
end
PR.LogSet = LogSet

-- The game's state of one quest: "done" | "log" | "none" | "unknown"; for "log", whether it's
-- ready to turn in and its objectives ({ text, finished }).
function PR.QuestState(id, manualOnly)
  if manualOnly then return PR.IsMarked(id) and "done" or "none", nil end
  if PR.IsMarked(id) then return "done", { marked = true } end
  local okD, done = Call(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted, id)
  if not okD then return "unknown" end
  if done then return "done" end
  local log = LogSet()
  if log and log[id] then
    local okC, complete = Call(C_QuestLog.IsComplete, id)
    local okO, objectives = Call(C_QuestLog.GetQuestObjectives, id)
    return "log", { complete = okC and complete == true, objectives = okO and type(objectives) == "table" and objectives or {} }
  end
  if not log then return "unknown" end
  return "none"
end

-- whether Questie's prerequisites of a quest are done: true | false | nil (can't tell); and the
-- ones missing (quest IDs)
function PR.PrereqsDone(id, manualOnly)
  local info = PR.Info(id)
  if not info then return nil, {} end
  local missing, unknown = {}, false
  for _, p in ipairs(info.preAll) do
    local s = PR.QuestState(p, manualOnly)
    if s == "unknown" then unknown = true elseif s ~= "done" then missing[#missing + 1] = p end
  end
  if #info.preOne > 0 then
    local any = false
    for _, p in ipairs(info.preOne) do
      local s = PR.QuestState(p, manualOnly)
      if s == "done" then any = true elseif s == "unknown" then unknown = true end
    end
    if not any then for _, p in ipairs(info.preOne) do missing[#missing + 1] = p end end
  end
  if #missing > 0 then return false, missing end
  if unknown then return nil, {} end
  return true, {}
end

---------------------------------------------------------------------------
-- Steps: a quest ID | { all = {...} } | { any = {...} } | { quest = id, optional = true }
---------------------------------------------------------------------------
function PR.StepQuests(step)
  if type(step) == "number" then return { step }, "one" end
  if step.all then return step.all, "all" end
  if step.any then return step.any, "any" end
  return { step.quest }, "one"
end
local function Optional(step) return type(step) == "table" and step.optional == true end

-- a step's state: "done" | "log" | "partial" (some of an `all` done) | "none" | "unknown",
-- and each of its quests' states ({ id, state, extra })
function PR.StepState(step, manualOnly)
  local ids, how = PR.StepQuests(step)
  local quests, nDone, nLog, nUnknown = {}, 0, 0, 0
  for _, id in ipairs(ids) do
    local s, extra = PR.QuestState(id, manualOnly)
    quests[#quests + 1] = { id = id, state = s, extra = extra }
    if s == "done" then nDone = nDone + 1 elseif s == "log" then nLog = nLog + 1 elseif s == "unknown" then nUnknown = nUnknown + 1 end
  end
  local state
  if (how == "all" and nDone == #ids) or (how ~= "all" and nDone > 0) then state = "done"
  elseif nLog > 0 then state = "log"
  elseif nUnknown > 0 then state = "unknown"
  elseif nDone > 0 then state = "partial"
  else state = "none" end
  return state, quests
end

-- The key or amulet: true (in your bags or bank) | false | nil (the game can't tell)
function PR.HasItem(track)
  if not track.item then return nil end
  local ok, n = Call(C_Item and C_Item.GetItemCount, track.item, true)
  if not ok then return nil end
  return (tonumber(n) or 0) > 0
end

-- Where a track stands:
-- {
--   status   a PR.STATUS key
--   steps    { { step, state, quests } } in order
--   next     the index of the step to do next (nil when completed)
--   done, total   required steps done / required steps
--   level    the level the next step needs, when it's above yours
--   missing  prerequisites of the next step that aren't done (quest IDs)
--   hasItem  true/false/nil
-- }
-- several evaluations at once (the window, the tracker): the quest log read once for all of them
function PR.Batch(fn, ...)
  if depth == 0 then logSet = nil end
  depth = depth + 1
  local ok, a, b = pcall(fn, ...)
  depth = depth - 1
  if not ok then error(a, 0) end
  return a, b
end
local Evaluate
function PR.Evaluate(track)
  if depth == 0 then logSet = nil end
  depth = depth + 1
  local ok, r = pcall(Evaluate, track)
  depth = depth - 1
  if not ok then error(r, 0) end
  return r
end
-- whether a step can be taken now: blocked?, the level it needs, its missing prerequisites, and
-- whether Questie could tell
local function Blocked(n)
  local me = UnitLevel and UnitLevel("player")
  local _, how = PR.StepQuests(n.step)
  local canTell, nOpen, nBlocked = true, 0, 0
  local level, missing = nil, {}
  for _, q in ipairs(n.quests) do
    if q.state ~= "done" then
      nOpen = nOpen + 1
      local info = PR.Info(q.id)
      local qBlocked = false
      if info and info.reqLevel and me and info.reqLevel > me then
        level = math.min(level or info.reqLevel, info.reqLevel); qBlocked = true
      end
      local ok, miss = PR.PrereqsDone(q.id)
      if ok == false then
        qBlocked = true
        for _, m in ipairs(miss) do missing[#missing + 1] = m end
      elseif ok == nil then canTell = false end
      if qBlocked then nBlocked = nBlocked + 1 end
    end
  end
  -- alternatives: blocked only when none of them can be taken; otherwise when any can't
  local blocked = (how == "any" and nBlocked == nOpen and nOpen > 0) or (how ~= "any" and nBlocked > 0)
  return blocked, level, missing, canTell
end

function Evaluate(track)
  local manualOnly = PR.IsManual(track.key)
  local loose = track.loose == true -- (quests on their own: each counts, in any order)
  local r = { steps = {}, done = 0, total = 0, missing = {} }
  local last, anyUnknown = 0, false
  for i, step in ipairs(track.steps) do
    local state, quests = PR.StepState(step, manualOnly)
    r.steps[i] = { step = step, state = state, quests = quests, optional = Optional(step) }
    if loose or not Optional(step) then
      r.total = r.total + 1
      if state == "done" then r.done = r.done + 1 end
    end
    if state == "done" then last = i end
    if state == "unknown" then anyUnknown = true end
  end
  if loose then
    -- the next: one in your log, else the first you can take, else the first not done
    local firstOpen, firstFree
    for i, s in ipairs(r.steps) do
      if s.state == "log" then r.next = i; break end
      if s.state ~= "done" then
        firstOpen = firstOpen or i
        if not firstFree and s.state ~= "unknown" and not Blocked(s) then firstFree = i end
      end
    end
    r.next = r.next or firstFree or firstOpen
  else
    -- the next step: the first one not done after the furthest one done (a breadcrumb you skipped
    -- doesn't hold you back)
    for i = last + 1, #track.steps do
      if not r.steps[i].optional and r.steps[i].state ~= "done" then r.next = i; break end
    end
  end
  r.hasItem = (not manualOnly) and PR.HasItem(track) or nil
  local finalDone = r.next == nil and last > 0
  if finalDone or r.hasItem then
    r.status = "done"
    r.complete = true
    r.next = nil
    return r
  end
  if manualOnly then r.status = "manual"; return r end
  if anyUnknown and r.next and r.steps[r.next].state == "unknown" then r.status = "unknown"; return r end
  local n = r.next and r.steps[r.next]
  if not n then r.status = "unknown"; return r end
  if n.state == "log" then r.status = "active"; return r end
  -- not in your log: can you take it?
  local blocked, level, missing, canTell = Blocked(n)
  if blocked then r.level, r.missing = level, missing end
  if blocked then r.status = "prereq"
  elseif r.done > 0 or n.state == "partial" then r.status = "ready"
  else r.status = "notstarted" end
  r.unsure = not canTell or nil
  return r
end

-- The line under a track in the tracker: what to do next.
function PR.NextLine(track, r)
  if r.complete then
    if r.hasItem then return (ns.PROG_ITEMS[track.item] or "The key") .. " in your bags" end
    return "Done"
  end
  if r.status == "manual" then return string.format("%d/%d steps marked done", r.done, r.total) end
  if r.status == "unknown" then return "The game can't say: mark steps in /hab progression" end
  local n = r.steps[r.next]
  if r.status == "active" then
    for _, q in ipairs(n.quests) do
      if q.state == "log" then
        local info = PR.Info(q.id)
        if q.extra and q.extra.complete then
          return "Turn in " .. PR.Name(q.id) .. ((info and info.ender) and (": " .. info.ender) or "")
            .. ((info and info.enderZone) and (" (" .. info.enderZone .. ")") or "")
        end
        for _, o in ipairs(q.extra and q.extra.objectives or {}) do
          if type(o) == "table" and not o.finished and o.text and o.text ~= "" then return PR.Name(q.id) .. ": " .. o.text end
        end
        return PR.Name(q.id) .. ((info and info.text) and (": " .. info.text) or "")
      end
    end
  end
  if r.status == "prereq" then
    if r.level then return string.format("Needs level %d: %s", r.level, PR.Name(n.quests[1].id)) end
    return "First: " .. PR.Name(r.missing[1]) .. (#r.missing > 1 and string.format(" (+%d more)", #r.missing - 1) or "")
  end
  -- ready / not started: the next quest to pick up, and from whom
  local pick
  for _, q in ipairs(n.quests) do if q.state ~= "done" then pick = q.id; break end end
  local info = pick and PR.Info(pick)
  local who = info and info.starter and (" from " .. info.starter .. (info.starterZone and (" (" .. info.starterZone .. ")") or "")) or ""
  local _, how = PR.StepQuests(n.step)
  local name = pick and PR.Name(pick) or "?"
  if how == "all" then
    local left = 0
    for _, q in ipairs(n.quests) do if q.state ~= "done" then left = left + 1 end end
    if left > 1 then name = name .. string.format(" (+%d more)", left - 1) end
  elseif how == "any" then
    name = name .. " (or another)"
  end
  return "Next: " .. name .. who
end

-- The quests to show under a track in the tracker (3.1.0 test 6): the next step's quests in your log
-- (each can be focused like any quest), else the one to pick up next. { { id, state, extra } }
function PR.Current(_track, r)
  local out = {}
  if r.complete or not r.next or r.status == "manual" or r.status == "unknown" then return out end
  local n = r.steps[r.next]
  for _, q in ipairs(n.quests) do if q.state == "log" then out[#out + 1] = q end end
  if #out > 0 then return out end
  for _, q in ipairs(n.quests) do if q.state ~= "done" then out[#out + 1] = q; break end end
  return out
end

-- The tracks followed in the tracker, in data order: { track, instance, r }; completed ones only
-- in the window.
local function Followed()
  local out = {}
  for _, inst in ipairs(ns.PROGRESSION or {}) do
    for _, t in ipairs(inst.tracks) do
      if PR.Mine(t) and PR.IsEnabled(t.key) then
        local ok, r = pcall(PR.Evaluate, t)
        if not ok then
          if ns.NoteError then ns.NoteError("Progression " .. t.key, r) end
        elseif not r.complete then
          out[#out + 1] = { track = t, instance = inst, r = r }
        end
      end
    end
  end
  return out
end
function PR.Followed() return (PR.Batch(Followed)) end

---------------------------------------------------------------------------
-- Checks: each quest against Questie (and the game, when it gives a title); each item against the
-- game. A mismatch is flagged in the window, never fixed on a guess.
-- Returns { [questID] = "why" }, { [itemID] = "why" }
---------------------------------------------------------------------------
local verified
function PR.Verify()
  if verified then return verified[1], verified[2] end
  local quests, items = {}, {}
  local Q = ns.Questie
  local haveQuestie = Q and Q.QuestInfo and Q.Available and Q.Available()
  for id, name in pairs(ns.PROG_QUESTS or {}) do
    if haveQuestie then
      local info = Q.QuestInfo(id)
      if not info then quests[id] = "Questie doesn't know this quest"
      elseif info.name ~= name then quests[id] = "Questie calls it \"" .. info.name .. "\"" end
    end
    local ok, title = Call(C_QuestLog and C_QuestLog.GetTitleForQuestID, id)
    if ok and type(title) == "string" and title ~= "" and title ~= name then
      quests[id] = "the game calls it \"" .. title .. "\""
    end
  end
  for id, name in pairs(ns.PROG_ITEMS or {}) do
    local ok, n = Call(C_Item and C_Item.GetItemNameByID, id)
    if ok and type(n) == "string" and n ~= "" and n ~= name then items[id] = "the game calls it \"" .. n .. "\"" end
  end
  -- (kept once Questie has answered: the names don't change while you play)
  if haveQuestie then verified = { quests, items } end
  return quests, items
end

-- /hab progression probe: what the game answers for each quest of your faction's tracks, raw, for
-- the ones it says anything about (done, in the log by either way of asking, a title)
function PR.Probe()
  local out, seen, quiet = {}, {}, 0
  local log = LogSet() or {}
  for _, inst in ipairs(ns.PROGRESSION or {}) do
    for _, t in ipairs(inst.tracks) do
      if PR.Mine(t) then
        for _, step in ipairs(t.steps) do
          for _, id in ipairs((PR.StepQuests(step))) do
            if not seen[id] then
              seen[id] = true
              local okD, done = Call(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted, id)
              local okI, idx = Call(C_QuestLog and C_QuestLog.GetLogIndexForQuestID, id)
              local okT, title = Call(C_QuestLog and C_QuestLog.GetTitleForQuestID, id)
              local atIdx
              if okI and idx then
                local ok, info = Call(C_QuestLog.GetInfo, idx)
                atIdx = ok and type(info) == "table" and (tostring(info.questID) .. " " .. tostring(info.title)) or "nothing"
              end
              if (okD and done) or (okI and idx) or log[id] or PR.IsMarked(id) then
                out[#out + 1] = string.format("%d %s: flagged %s, log index %s%s, in log %s, title %s%s", id, PR.Name(id),
                  okD and tostring(done) or "n/a", okI and tostring(idx) or "n/a", atIdx and (" (" .. atIdx .. ")") or "",
                  log[id] and "yes" or "no", okT and tostring(title) or "n/a", PR.IsMarked(id) and ", marked" or "")
              else quiet = quiet + 1 end
            end
          end
        end
      end
    end
  end
  table.insert(out, 1, string.format("progression probe: level %s, %s; %d quests with nothing to say", tostring(UnitLevel and UnitLevel("player")),
    tostring(Faction() or "faction n/a"), quiet))
  return out
end

---------------------------------------------------------------------------
-- Show on map (3.1.0 test 4): a click on a quest in the window puts a waypoint where to go for it.
--   not taken yet  its quest giver (or where its item drops; a giver inside a dungeon: the entrance)
--   in your log    what's left of it, or its turn-in (as Active Quests' waypoints), else the
--                  dungeon's entrance
--   done           nothing (it says so)
-- inst: the dungeon or raid it's listed under (for its entrance)
---------------------------------------------------------------------------
function PR.ShowOnMap(id, inst)
  local Q, L = ns.Questie, ns.Locations
  local name = PR.Name(id)
  local state = PR.QuestState(id)
  if state == "done" then ns.Print(name .. ": already done."); return false end
  local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local loc, what
  if state == "log" then
    local list, complete = ns.QuestPlaces(id)
    loc = L.Nearest(list, nil, here)
    what = complete and "turn in " or ""
  else
    loc = L.Nearest(Q.PickupPlaces and Q.PickupPlaces(id) or {}, nil, here)
    what = "pick up "
    local blocked = {}
    local info = PR.Info(id)
    local me = UnitLevel and UnitLevel("player")
    if info and info.reqLevel and me and info.reqLevel > me then blocked[#blocked + 1] = "needs level " .. info.reqLevel end
    local ok, missing = PR.PrereqsDone(id)
    if ok == false and missing[1] then blocked[#blocked + 1] = "first: " .. PR.Name(missing[1]) end
    if #blocked > 0 then ns.Print(name .. ": " .. table.concat(blocked, "; ") .. ".") end
  end
  if not loc and inst and inst.area and Q.Entrances then
    loc = L.Nearest(Q.Entrances(inst.area, inst.name .. " entrance"), nil, here)
    what = ""
  end
  if not loc then
    ns.Print(name .. ": " .. ((Q.Available and Q.Available()) and "no place known for it." or "needs Questie to know where."))
    return false
  end
  local label = what .. name .. (loc.label and (": " .. loc.label) or "")
  if ns.SetWaypoint(loc, label) then
    ns.Print(string.format("waypoint set: %s (%.1f, %.1f)", label, loc.x * 100, loc.y * 100))
    return true
  end
  ns.Print("couldn't place a waypoint on that map.")
  return false
end

---------------------------------------------------------------------------
-- Following chains you start (3.1.0 test 5): a quest you accept that's part of a chain, key or
-- attunement of yours follows it in the tracker, unless you unticked it before ("Other quests"
-- lists aren't chains: not followed this way). At login, the same for the quests in your log.
-- Setting: progressionAutoFollow.
---------------------------------------------------------------------------
local function Contains(track, id)
  for _, step in ipairs(track.steps) do
    for _, q in ipairs((PR.StepQuests(step))) do if q == id then return true end end
  end
  return false
end
-- follows the chains a quest is part of; returns the tracks newly followed
function PR.FollowFor(id)
  local out = {}
  if not (ns.db and ns.db.progressionAutoFollow) or type(id) ~= "number" then return out end
  local enabled = PR.Saved().enabled
  for _, inst in ipairs(ns.PROGRESSION or {}) do
    for _, t in ipairs(inst.tracks) do
      if not t.loose and enabled[t.key] == nil and PR.Mine(t) and Contains(t, id) then
        enabled[t.key] = true
        out[#out + 1] = t
        ns.Print("following " .. inst.name .. ": " .. t.name .. " in Progression (untick it in /hab progression to stop).")
      end
    end
  end
  return out
end
function PR.FollowLog()
  local log = LogSet() or {}
  local ids = {}
  for id in pairs(log) do ids[#ids + 1] = id end
  table.sort(ids)
  local n = 0
  for _, id in ipairs(ids) do n = n + #PR.FollowFor(id) end
  return n
end
