-- The Progression window (3.1.0): every dungeon and raid in ProgressionData.lua, each opening onto
-- its tracks (attunement, key, quest chain) and their steps. Per track: follow it in the tracker,
-- or track it by hand. Per quest: mark it done when the game can't tell; click it for a waypoint
-- (where to pick it up, what's left of it, or its turn-in). /hab progression, the
-- settings' Lists page, or a click on the tracker's Progression section.
local _, ns = ...
local PR = ns.Progression

local win, rows = nil, {}
local ROW_H, WIDTH = 20, 470
local ICON = {
  done = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t",
  log = "|TInterface\\COMMON\\Indicator-Yellow:14|t",
  unknown = "|cff999999?|r",
}
local function Hex(c) return format("%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end
local function Colored(text, c) return c and ("|cff" .. Hex(c) .. text .. "|r") or text end
local DIM, WARN = { 0.62, 0.62, 0.62 }, { 1, 0.35, 0.3 }

local function Row(i)
  local r = rows[i]
  if r then return r end
  local K = ns.Kit
  r = CreateFrame("Frame", nil, win.content)
  r:SetSize(WIDTH, ROW_H)
  -- expand / collapse (an instance)
  r.fold = CreateFrame("Button", nil, r)
  r.fold:SetSize(16, 16); r.fold:SetPoint("LEFT", 0, 0)
  r.fold.tex = r.fold:CreateTexture(nil, "ARTWORK"); r.fold.tex:SetAllPoints()
  r.fold:SetHighlightTexture("Interface\\Buttons\\UI-PlusButton-Hilight")
  -- follow in the tracker (a track)
  r.check = CreateFrame("CheckButton", nil, r, "UICheckButtonTemplate")
  r.check:SetSize(22, 22)
  r.text = K.Font(r, "GameFontHighlight")
  r.text:SetWordWrap(false)
  r.mark = K.Font(r, "GameFontHighlightSmall") -- (">" for the next step, in the margin: the line itself stays put)
  r.right = K.Font(r, "GameFontHighlightSmall")
  r.right:SetJustifyH("RIGHT")
  r.btn = K.BButton(r, "", 90, nil)
  r.btn:SetHeight(18)
  r.btn:SetPoint("RIGHT", 0, 0)
  -- (3.1.0 test 4) a quest's line: click for a waypoint
  r.click = CreateFrame("Button", nil, r)
  r.click:SetHeight(ROW_H)
  local hl = r.click:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(); hl:SetColorTexture(1, 0.82, 0, 0.12)
  r.click:SetScript("OnEnter", function(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.tip[1], 1, 0.82, 0)
    GameTooltip:AddLine(self.tip[2], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  r.click:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end

-- one row: indent (px), text, and what's on it ({ fold, check, right, button })
local n
local function Add(indent, text, opts)
  n = n + 1
  local r = Row(n)
  opts = opts or {}
  r:ClearAllPoints(); r:SetPoint("TOPLEFT", 0, -(n - 1) * ROW_H)
  local x = indent
  r.fold:SetShown(opts.fold ~= nil)
  if opts.fold ~= nil then
    r.fold:ClearAllPoints(); r.fold:SetPoint("LEFT", x, 0)
    r.fold.tex:SetTexture("Interface\\Buttons\\UI-" .. (opts.fold and "Minus" or "Plus") .. "Button-Up")
    r.fold:SetScript("OnClick", opts.onFold)
    x = x + 20
  end
  r.check:SetShown(opts.check ~= nil)
  if opts.check ~= nil then
    r.check:ClearAllPoints(); r.check:SetPoint("LEFT", x - 3, 0)
    r.check:SetChecked(opts.check)
    r.check:SetScript("OnClick", opts.onCheck)
    x = x + 22
  end
  r.btn:SetShown(opts.button ~= nil)
  if opts.button then r.btn:SetText(opts.button); r.btn:SetScript("OnClick", opts.onButton) end
  local rightEdge = opts.button and -96 or 0
  r.right:SetShown(opts.right ~= nil)
  r.right:ClearAllPoints(); r.right:SetPoint("RIGHT", rightEdge, 0)
  r.right:SetText(opts.right or "")
  r.mark:SetShown(opts.mark ~= nil)
  r.mark:ClearAllPoints(); r.mark:SetPoint("RIGHT", r, "LEFT", x - 2, 0)
  r.mark:SetText(opts.mark or "")
  r.text:ClearAllPoints(); r.text:SetPoint("LEFT", x, 0)
  r.text:SetPoint("RIGHT", opts.right and (rightEdge - (r.right:GetStringWidth() or 0) - 8) or rightEdge - 4, 0)
  r.text:SetFontObject(opts.font or "GameFontHighlight")
  r.text:SetText(text)
  r.click:SetShown(opts.onClick ~= nil)
  if opts.onClick then
    r.click:ClearAllPoints()
    r.click:SetPoint("LEFT", x - 2, 0)
    r.click:SetPoint("RIGHT", opts.button and -94 or 0, 0)
    r.click:SetScript("OnClick", opts.onClick)
    r.click.tip = opts.tip
  end
  r:Show()
  return r
end

local function Where(name, zone) return name and (name .. (zone and (" (" .. zone .. ")") or "")) or nil end

-- one quest of a step: its line, then (dimmed) who gives it or what's left of it
local function Quest(q, indent, manualOnly, flags, prefix, inst, mark)
  local info = PR.Info(q.id)
  local icon = ICON[q.state] or "|cff666666-|r"
  local name = PR.Name(q.id)
  local txt = (prefix or "") .. icon .. " " .. name
  if q.state == "log" then txt = txt .. Colored(q.extra and q.extra.complete and "  ready to turn in" or "  in your log", PR.COLOR.active) end
  if q.extra and q.extra.marked then txt = txt .. Colored("  (marked)", PR.COLOR.manual) end
  -- marks: always when tracking by hand; otherwise only where the game doesn't say it's done
  local button, onButton
  if manualOnly or q.state ~= "done" or PR.IsMarked(q.id) then
    local marked = PR.IsMarked(q.id)
    button = marked and "Unmark" or "Mark done"
    onButton = function() PR.SetMarked(q.id, not marked); ns.Refresh(); ns.RefreshProgression() end
  end
  -- click: where to go for it (not for one that's done)
  local onClick, tip
  if q.state ~= "done" then
    onClick = function() PR.ShowOnMap(q.id, inst) end
    tip = { PR.Name(q.id), q.state == "log" and "Click: a waypoint to what's left of it, or its turn-in."
      or "Click: a waypoint to where you pick it up." }
  end
  Add(indent, txt, { button = button, onButton = onButton, font = "GameFontHighlightSmall", onClick = onClick, tip = tip, mark = mark })
  local detail = {}
  if q.state == "log" and q.extra then
    if q.extra.complete then
      local w = info and Where(info.ender, info.enderZone)
      if w then detail[#detail + 1] = "turn in: " .. w end
    else
      for _, o in ipairs(q.extra.objectives) do
        if type(o) == "table" and o.text and o.text ~= "" and not o.finished then detail[#detail + 1] = o.text end
      end
    end
  elseif q.state ~= "done" and info then
    local w = Where(info.starter, info.starterZone)
    if w then detail[#detail + 1] = (w:find("^Starts from") and w or ("from " .. w)) end
    if info.reqLevel then detail[#detail + 1] = "level " .. info.reqLevel end
  end
  indent = prefix and indent + 18 or indent
  if #detail > 0 then Add(indent + 18, Colored(table.concat(detail, "  ·  "), DIM), { font = "GameFontHighlightSmall", onClick = onClick, tip = tip }) end
  if flags and flags[q.id] then Add(indent + 18, Colored("! " .. flags[q.id], WARN), { font = "GameFontHighlightSmall" }) end
  if not info then Add(indent + 18, Colored("Questie doesn't answer for this quest: no giver or level shown", DIM), { font = "GameFontHighlightSmall" }) end
end

local Refresh
function ns.RefreshProgression()
  if not (win and win:IsShown()) then return end
  PR.Batch(Refresh)
end
function Refresh()
  n = 0
  local saved = PR.Saved()
  local flags, itemFlags = PR.Verify()
  -- dungeons by level (PROG_ORDER), then raids
  local list, rank = {}, {}
  for i, k in ipairs(ns.PROG_ORDER or {}) do rank[k] = i end
  for i, inst in ipairs(ns.PROGRESSION or {}) do list[#list + 1] = { inst = inst, i = i } end
  table.sort(list, function(a, b)
    local ra = (a.inst.kind == "raid" and 1000 or 0) + (rank[a.inst.key] or 500)
    local rb = (b.inst.kind == "raid" and 1000 or 0) + (rank[b.inst.key] or 500)
    if ra ~= rb then return ra < rb end
    return a.i < b.i
  end)
  for _, e in ipairs(list) do
    local inst = e.inst
    local mine, elsewhere = {}, {}
    for _, t in ipairs(inst.tracks) do if PR.Mine(t) then mine[#mine + 1] = t end end
    -- chains that also run through here, listed where they end (DungeonChainsData: PROG_ALSO)
    for _, key in ipairs(ns.PROG_ALSO and ns.PROG_ALSO[inst.key] or {}) do
      local t, home = PR.Track(key)
      if t and PR.Mine(t) then mine[#mine + 1] = t; elsewhere[t.key] = home and home.name end
    end
    if #mine > 0 then
      local open = saved.open[inst.key] == true
      local results = {}
      local summary = {}
      for _, t in ipairs(mine) do
        local ok, r = pcall(PR.Evaluate, t)
        results[t.key] = ok and r or nil
        if not ok and ns.NoteError then ns.NoteError("Progression " .. t.key, r) end
        if ok then summary[#summary + 1] = r.status end
      end
      -- a few: each one's status; more: how many are done, and in progress
      local right
      if #summary <= 2 then
        local t = {}
        for _, st in ipairs(summary) do t[#t + 1] = Colored(PR.STATUS[st], PR.COLOR[st]) end
        right = table.concat(t, ", ")
      else
        local done, active = 0, 0
        for _, st in ipairs(summary) do
          if st == "done" then done = done + 1 elseif st == "active" then active = active + 1 end
        end
        right = Colored(format("%d/%d done", done, #summary), done == #summary and PR.COLOR.done or DIM)
          .. (active > 0 and Colored(format(", %d in progress", active), PR.COLOR.active) or "")
      end
      Add(0, inst.name .. Colored(inst.kind == "raid" and "  Raid" or "  Dungeon", DIM),
        { fold = open, onFold = function() saved.open[inst.key] = not open or nil; ns.RefreshProgression() end,
          right = right, font = "GameFontNormal" })
      if open then
        for _, t in ipairs(mine) do
          local r = results[t.key]
          local manualOnly = PR.IsManual(t.key)
          local kind = ns.PROG_KINDS[t.kind] or t.kind
          local st = r and Colored(PR.STATUS[r.status] .. ((r.total > 1) and format(" %d/%d", r.done, r.total) or ""), PR.COLOR[r.status]) or Colored("error", WARN)
          Add(18, t.name .. Colored("  " .. kind, DIM), {
            check = PR.IsEnabled(t.key), onCheck = function(self) PR.SetEnabled(t.key, self:GetChecked()); ns.Refresh() end,
            button = manualOnly and "Detect" or "By hand",
            onButton = function() PR.SetManual(t.key, not manualOnly); ns.Refresh(); ns.RefreshProgression() end,
            right = st })
          if r then
            if elsewhere[t.key] then Add(58, Colored("Listed under " .. elsewhere[t.key] .. ", where it ends", DIM), { font = "GameFontHighlightSmall" })
            elseif t.also then Add(58, Colored("Also goes through " .. table.concat(t.also, ", "), DIM), { font = "GameFontHighlightSmall" }) end
            Add(58, Colored(PR.NextLine(t, r), DIM), { font = "GameFontHighlightSmall" })
            if t.item then
              local have = PR.HasItem(t)
              local itemLine = (ns.PROG_ITEMS[t.item] or ("item " .. t.item)) .. ": "
                .. (have == true and "in your bags or bank" or have == false and "not in your bags or bank" or "the game can't say")
              if itemFlags[t.item] then itemLine = itemLine .. Colored("  ! " .. itemFlags[t.item], WARN) end
              Add(58, Colored(itemLine, DIM), { font = "GameFontHighlightSmall" })
            end
            for i, s in ipairs(r.steps) do
              local _, how = PR.StepQuests(s.step)
              local mark = (r.next == i) and Colored(">", PR.COLOR.active) or nil
              if how == "one" then
                Quest(s.quests[1], 40, manualOnly, flags,
                  Colored(format("%d.", i), DIM) .. ((s.optional and not t.loose) and Colored(" (optional)", DIM) or "") .. " ", inst, mark)
              else
                Add(40, Colored(format("%d.", i), DIM) .. " " .. (how == "all" and "All of these, in any order:" or "One of these:"),
                  { font = "GameFontHighlightSmall", mark = mark })
                for _, q in ipairs(s.quests) do Quest(q, 58, manualOnly, flags, nil, inst) end
              end
            end
          end
        end
      end
    end
  end
  if n == 0 then Add(0, Colored("Nothing for your faction here yet.", DIM)) end
  for i = n + 1, #rows do rows[i]:Hide() end
  win.content:SetHeight(math.max(1, n * ROW_H))
  local Q = ns.Questie
  win.status:SetText(Q and Q.Available and Q.Available() and "Quest givers, levels and names: Questie."
    or "Questie isn't loaded: names from Hereabouts, no givers or levels.")
end

local function Build()
  local K = ns.Kit
  win = K.Window("HereaboutsProgressionWindow", WIDTH + 70, 560, "Dungeon & Raid Progression")
  win:SetPoint("CENTER", 0, 20)
  local note = K.Font(win, "GameFontHighlightSmall",
    "Ticked: followed in the tracker. " .. ICON.done .. " done   " .. ICON.log .. " in your quest log   |cff999999?|r the game can't say. \"By hand\": only your marks count.")
  note:SetPoint("TOPLEFT", 22, -36); note:SetWidth(WIDTH + 20)
  K.Divider(win, -62, 18, 18)
  local scroll = CreateFrame("ScrollFrame", nil, win, "ScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", 22, -72)
  scroll:SetPoint("BOTTOMRIGHT", -34, 50)
  local content = CreateFrame("Frame", nil, scroll)
  content:SetSize(WIDTH, 1)
  scroll:SetScrollChild(content)
  win.content = content
  win.status = K.Font(win, "GameFontDisableSmall", "")
  win.status:SetPoint("BOTTOMLEFT", 22, 22)
  local close = K.BButton(win, CLOSE or "Close", 96, function() win:Hide() end)
  close:SetPoint("BOTTOMRIGHT", -16, 16)
  win:HookScript("OnShow", function() ns.RefreshProgression() end)
end

-- open the window; instanceKey: that dungeon or raid opened and the rest as they were
function ns.OpenProgression(instanceKey)
  if not win then Build() end
  if instanceKey then PR.Saved().open[instanceKey] = true end
  win:Show()
  ns.RefreshProgression()
end

-- open: follows the quest log and your bags (at most twice a second)
local pending = false
local watch = CreateFrame("Frame")
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP" }) do
  pcall(watch.RegisterEvent, watch, e)
end
watch:SetScript("OnEvent", function()
  if pending or not (win and win:IsShown()) then return end
  pending = true
  C_Timer.After(0.5, function() pending = false; ns.RefreshProgression() end)
end)
