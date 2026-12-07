-- Leveling session: XP per hour, time to level, XP and quests this session, rested XP.
-- Everything comes from your own XP, which the game always lets addons read.
local _, ns = ...
local S = {}
ns.Session = S

local start, gained, quests, questXP, earned = nil, 0, 0, 0, 0
-- approx: the XP total is short by some amount: you went up more than one level between two XP
-- readings (the levels in between can't be read afterwards), see S.OnXP
local approx = false
local startLevel -- your level when the session began (for "levels this session" and the history)
local lastMoney
local lastXP, lastMax, lastLevel

local function Now() return GetTime and GetTime() or 0 end
local function AtMax()
  if IsPlayerAtEffectiveMaxLevel then
    local ok, v = pcall(IsPlayerAtEffectiveMaxLevel)
    if ok and v ~= nil then return v and true or false end
  end
  local max = UnitXPMax("player")
  return not max or max == 0
end

-- Past sessions (1.11.0): HereaboutsCharDB.history, newest first, at most HISTORY_MAX. A session
-- goes there when it ends: at your next real login (not a /reload or a loading screen), or when
-- you reset it. Only sessions of a minute or more with something gained are kept.
S.HISTORY_MAX = 20
-- a session's summary, from its numbers (pure)
function S.Summary(t)
  return { at = t.at, dur = math.floor(t.elapsed or 0), xp = t.gained or 0, quests = t.quests or 0,
    questXP = t.questXP or 0, gold = t.earned or 0, from = t.startLevel, to = t.lastLevel, approx = t.approx or nil }
end
local function Worth(t) return (t.elapsed or 0) >= 60 and ((t.gained or 0) > 0 or (t.quests or 0) > 0 or (t.earned or 0) > 0) end
function S.Archive(t)
  if not Worth(t) then return false end
  HereaboutsCharDB = HereaboutsCharDB or {}
  local h = HereaboutsCharDB.history
  if type(h) ~= "table" then h = {}; HereaboutsCharDB.history = h end
  table.insert(h, 1, S.Summary(t))
  while #h > S.HISTORY_MAX do table.remove(h) end
  return true
end
function S.History()
  local h = HereaboutsCharDB and HereaboutsCharDB.history
  return type(h) == "table" and h or {}
end
-- the session saved at your last logout, at a real login: into the history
function S.ArchiveSaved()
  local s = HereaboutsCharDB and HereaboutsCharDB.session
  if S.Check(s) then
    s.at = s.savedAt
    S.Archive(s)
  end
  if HereaboutsCharDB then HereaboutsCharDB.session = nil end
end

function S.Reset()
  -- (the session so far goes into the history first, when it's worth keeping)
  if start then
    S.Archive({ at = time and time() or 0, elapsed = Now() - start, gained = gained, quests = quests, questXP = questXP,
      earned = earned, startLevel = startLevel, lastLevel = lastLevel, approx = approx })
  end
  start, gained, quests, questXP, earned, approx = Now(), 0, 0, 0, 0, false
  lastXP, lastMax, lastLevel = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
  startLevel = lastLevel
  lastMoney = GetMoney and GetMoney() or 0
  if S.Paint then S.Paint() end
end

-- A /reload keeps the session going: it's saved just before (PLAYER_LOGOUT fires on a reload too)
-- and restored after, when the game says the load is a UI reload. A real login starts afresh.
-- Saved per character (HereaboutsCharDB), so alts keep their own.
function S.Save()
  if not start then return end
  HereaboutsCharDB = HereaboutsCharDB or {}
  HereaboutsCharDB.session = {
    elapsed = Now() - start, savedAt = time and time() or 0,
    gained = gained, quests = quests, questXP = questXP, earned = earned, approx = approx or nil,
    lastXP = lastXP, lastMax = lastMax, lastLevel = lastLevel, lastMoney = lastMoney, startLevel = startLevel,
  }
end

-- a saved session that can be trusted (1.7.0): every number a real, non-negative number of a
-- sensible size; else why not (it's then started afresh, never half-restored)
local function Count(v, max) return type(v) == "number" and v == v and v >= 0 and v <= max end
function S.Check(s)
  if type(s) ~= "table" then return false, "none saved" end
  if not Count(s.elapsed, 30 * 86400) then return false, "its length" end
  for _, k in ipairs({ "gained", "quests", "questXP", "earned", "lastXP", "lastMax", "lastMoney" }) do
    if s[k] ~= nil and not Count(s[k], 1e12) then return false, k end
  end
  for _, k in ipairs({ "lastLevel", "startLevel" }) do
    if s[k] ~= nil and not (Count(s[k], 1000) and s[k] == math.floor(s[k])) then return false, k end
  end
  if s.savedAt ~= nil and not Count(s.savedAt, 1e11) then return false, "savedAt" end
  return true
end

-- after a /reload: carry on from the saved session (true), or false if there's none to carry on
function S.Restore()
  local s = HereaboutsCharDB and HereaboutsCharDB.session
  local ok, why = S.Check(s)
  S.restoreNote = (not ok and type(s) == "table") and ("saved session not used: bad " .. why) or nil
  if not ok then return false end
  local now = time and time() or 0
  local gap = math.max(0, now - (s.savedAt or now)) -- the loading screen's few seconds count too
  if gap > 15 * 60 then return false end -- not a reload: something left it behind long ago
  start = Now() - s.elapsed - gap
  gained, quests, questXP, earned = s.gained or 0, s.quests or 0, s.questXP or 0, s.earned or 0
  approx = s.approx and true or false
  lastXP, lastMax, lastLevel, lastMoney = s.lastXP, s.lastMax, s.lastLevel, s.lastMoney
  startLevel = s.startLevel or s.lastLevel
  S.OnXP(); S.OnMoney() -- anything gained while the UI reloaded
  if S.Paint then S.Paint() end
  return true
end

-- money changed: only what came in counts (loot, quest rewards, sales, mail, trades), not what
-- you spent: "gold gained", not your balance
function S.OnMoney()
  if not start then S.Reset(); return end
  local m = GetMoney and GetMoney() or 0
  if lastMoney and m > lastMoney then earned = earned + (m - lastMoney) end
  lastMoney = m
end

-- XP changed: count what was gained, including across a level-up.
-- One level up: the rest of the old level, then the new one so far (exact). More than one level
-- between two readings (a big turn-in, the XP of a /reload's loading screen): the levels in between
-- can't be read afterwards, so the total is short by them: counted as approximate (shown "~").
-- the XP gained between two readings, and whether it's short (more than one level up). Pure.
function S.Gain(fromXP, fromMax, fromLevel, xp, level)
  if level > fromLevel then return (fromMax - fromXP) + xp, level - fromLevel > 1 end
  if level < fromLevel then return 0, false end -- (can't happen: start again from here)
  return math.max(0, xp - fromXP), false
end
function S.OnXP()
  if not start then S.Reset(); return end
  local xp, max, level = UnitXP("player"), UnitXPMax("player"), UnitLevel("player")
  if not (xp and lastXP and level and lastLevel) then lastXP, lastMax, lastLevel = xp, max, level; return end
  local d, short = S.Gain(lastXP, lastMax or 0, lastLevel, xp, level)
  if d > 0 then gained = gained + d end
  if short then approx = true end
  lastXP, lastMax, lastLevel = xp, max, level
end

-- a quest was turned in, for "quests this session" and "about N quests to level"
function S.OnQuest(xpReward)
  if not start then S.Reset() end
  quests = quests + 1
  if type(xpReward) == "number" and xpReward > 0 then questXP = questXP + xpReward end
end

local function Short(n)
  if n >= 1e6 then return format("%.1fm", n / 1e6) end
  if n >= 1e4 then return format("%.1fk", n / 1e3) end
  return BreakUpLargeNumbers and BreakUpLargeNumbers(math.floor(n)) or tostring(math.floor(n))
end
local function Duration(sec)
  if sec >= 3600 * 99 then return "a long while" end
  local h, m = math.floor(sec / 3600), math.floor((sec % 3600) / 60)
  if h > 0 then return format("%dh %02dm", h, m) end
  return format("%dm", math.max(1, m))
end

local function Money(c)
  c = math.floor(c)
  local g, si, co = math.floor(c / 10000), math.floor((c % 10000) / 100), c % 100
  if g > 0 then return format("%dg %ds", g, si) end
  if si > 0 then return format("%ds %dc", si, co) end
  return format("%dc", co)
end

S.Short, S.Duration, S.Money = Short, Duration, Money -- (for /hab progress)

-- The bars the session can show (2.0.0: XP per hour and time to level are one bar, gold per hour
-- and gold gained another): key (in sessionStats), settings label, the values on the bar, and
-- which tooltip it shows (all there is on XP, or on gold)
S.STATS = {
  { "xph",    "XP: per hour and time to level", { "xph", "ttl" },   "xp" },
  { "gph",    "Gold: per hour and gained",      { "gph", "gold" },  "gold" },
  { "xp",     "XP and quests this session",     { "xp", "quests" }, "xp" },
  { "rested", "Rested XP",                       { "rested" },       "xp" },
}
-- before 2.0.0 each value was its own setting: folded into the bar that shows it (a missing key
-- means off, so this is safe to run on any saved table)
local FOLD = { ttl = "xph", gold = "gph", quests = "xp" }
function S.FoldStats(t)
  if type(t) ~= "table" then return end
  for old, new in pairs(FOLD) do
    if t[old] then t[new] = true end
    t[old] = nil
  end
end
-- Each stat's text, with its number(s) wrapped in `hl` ... "|r" (the bars show numbers in the
-- quest-title gold; the tooltip passes no colour). The labels keep the line colour.
function S.Values(hl)
  if not start then S.Reset() end
  local v = {}
  local function N(s) return hl and (hl .. s .. "|r") or s end
  local elapsed = math.max(1, Now() - start)
  local warm = elapsed >= 60 -- the first minute says little about a rate
  local maxed = AtMax()
  local left = math.max(0, (UnitXPMax("player") or 0) - (UnitXP("player") or 0))
  local rate = gained / elapsed * 3600
  if not maxed then
    v.xph = ((warm and gained > 0) and N(Short(rate)) or N("--")) .. " XP/h"
    v.ttl = "Level in " .. ((warm and gained > 0) and N(Duration(left / (rate / 3600))) or N("--"))
    v.xp = (approx and "~" or "") .. N(Short(gained)) .. " XP"
    if quests > 0 then
      v.quests = format("%s quest%s", N(quests), quests == 1 and "" or "s")
      if questXP > 0 then v.quests = v.quests .. format(" (~%s to level)", N(math.ceil(left / (questXP / quests)))) end
    else
      v.quests = N("0") .. " quests"
    end
    local rested = GetXPExhaustion and GetXPExhaustion()
    v.rested = (type(rested) == "number" and rested > 0) and ("Rested " .. N(Short(rested))) or nil
  end
  v.gph = (warm and N(Money(earned / elapsed * 3600)) or N("--")) .. "/h"
  v.gold = N("+" .. Money(earned))
  v.elapsed = Duration(elapsed)
  v.approx = approx
  return v
end

---------------------------------------------------------------------------
-- The bars under the tracker: one slim bar per stat turned on (S.STATS), stacked:
--   13.2k XP/h  ·  Level in 5h 32m      1g 20s/h  ·  +3g 40s
--   8,500 XP  ·  4 quests (~12 to level)      Rested 4,500
---------------------------------------------------------------------------
local bars = {}
S.bars = bars
local BAR_H, GAP = 22, 2
local DIALOG_BG = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"

local function Skin(bar)
  local th = ns.Theme()
  local a = math.max(ns.db.bgAlpha or 0, 0.55)
  local key = tostring(th.flare) .. tostring(th.eui) .. a .. th.accent[1] .. tostring(ns.framed)
  if bar.skinKey ~= key then
    bar.skinKey = key
    if ns.framed then -- inside the list's frame (attached, or the bronze frame: 3.0.0): plain rows, its background
      bar:SetBackdrop(nil)
    elseif th.eui then -- EllesmereUI: its flat panel, a thin grey border
      bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
        insets = { left = 1, right = 1, top = 1, bottom = 1 } })
      local okP, r, g, b = pcall(ns.euiSkin.GetPanelColor)
      if not (okP and r) then r, g, b = 0.07, 0.07, 0.08 end
      bar:SetBackdropColor(r, g, b, a)
      bar:SetBackdropBorderColor(0.28, 0.28, 0.28, 1)
    elseif th.flare then
      bar:SetBackdrop({ bgFile = DIALOG_BG, edgeFile = ns.FlareBorder(), edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
      bar:SetBackdropColor(1, 1, 1, a)
      bar:SetBackdropBorderColor(th.accent[1], th.accent[2], th.accent[3], 1)
    else -- the game's tooltip border, like the tracker
      bar:SetBackdrop({ bgFile = ns.BLIZZ_BG, edgeFile = ns.BLIZZ_EDGE, tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 } })
      bar:SetBackdropColor(0.03, 0.03, 0.03, a)
      local c = ns.BLIZZ_BORDER_COLOR
      bar:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    end
  end
  bar.text:SetFontObject(th.lineFont)
  bar.text:SetTextColor(th.line[1], th.line[2], th.line[3])
end

-- the gold to train what's available now (What's Training), and how it compares with your money
local function TrainingGold()
  local T = ns.Training
  if not (T and T.Installed() and T.Ready()) then return nil end
  local ok, _, n, total = pcall(T.List, 0, false)
  if not ok or not n or n == 0 then return ok and "nothing to train now" or nil end
  local have = GetMoney and GetMoney() or 0
  return Money(total) .. format(" (%d spell%s)", n, n == 1 and "" or "s"), total > have and ("short by " .. Money(total - have)) or "you have enough"
end

local W, G = { 0.8, 0.8, 0.8 }, { 0.6, 0.6, 0.6 }
local function Line(label, value) GameTooltip:AddDoubleLine(label, value, W[1], W[2], W[3], 1, 1, 1) end
local function Note(text, c) c = c or G; GameTooltip:AddLine(text, c[1], c[2], c[3], true) end
-- kind: "xp", "gold", or nil (both: the bar asking you to pick)
local function Tooltip(self)
  local kind = self.kind
  local v = S.Values()
  GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
  GameTooltip:SetText((kind == "gold" and "Gold" or kind == "xp" and "XP" or "Session") .. " this session (" .. v.elapsed .. ")", 1, 0.82, 0)
  if kind ~= "gold" then
    if v.xph then
      Line("XP per hour", v.xph)
      Line("Time to level", v.ttl)
      Line("XP this session", v.xp)
      Line("Quests this session", v.quests)
      Line("Rested XP", v.rested or "none")
      Note("Time to level: at this session's XP rate. Quests to level: at this session's average quest XP.")
      if v.approx then Note("~ XP: you went up more than one level at once; the levels in between aren't counted.", { 1, 0.82, 0 }) end
    else
      Line("XP", "max level")
    end
  end
  if kind ~= "xp" then
    Line("Gold per hour", v.gph)
    Line("Gold gained this session", v.gold)
    local train, enough = TrainingGold()
    if train then Line("Gold to train now", train .. (enough and (", " .. enough) or "")) end
    Note("Gold gained: money in (loot, sales, quest rewards, mail), spending not taken off." .. (train and " Gold to train: What's Training's prices for what you can learn now." or ""))
  end
  -- the last session in the history (1.11.0; /hab progress has more)
  local last = S.History()[1]
  if last then
    Line("Last session", kind == "gold" and format("%s, %s gained", Duration(last.dur), Money(last.gold))
      or format("%s, %s XP, %d quest%s", Duration(last.dur), Short(last.xp), last.quests, last.quests == 1 and "" or "s"))
  end
  Note("Right-click to reset (it asks first; the session goes into the history). Pick what shows in /hab, Session. /hab progress: your progress.")
  GameTooltip:Show()
end

local function Bar(i)
  if bars[i] then return bars[i] end
  -- (3.2.0: in the list's clip, so the attached list's fold reveals them at its edge)
  local bar = CreateFrame("Frame", "XPPlannerSessionBar" .. i, ns.TrackerClip or ns.TrackerFrame, "BackdropTemplate")
  bar:SetHeight(BAR_H)
  bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  bar.text:SetPoint("LEFT", 8, 0); bar.text:SetPoint("RIGHT", -8, 0)
  bar.text:SetJustifyH("CENTER"); bar.text:SetWordWrap(false)
  -- (3.0.0) in the list's frame: a bronze line over the first row, parting the stats from the list
  bar.rule = bar:CreateTexture(nil, "ARTWORK")
  bar.rule:SetTexture("Interface\\Buttons\\WHITE8X8")
  bar.rule:SetHeight(1)
  bar.rule:SetPoint("TOPLEFT", 20, 0); bar.rule:SetPoint("TOPRIGHT", -20, 0)   -- (3.1.0: even margins, as the bar's line)
  bar.rule:SetVertexColor(0.86, 0.66, 0.36, 0.55)
  bar.rule:Hide()
  bar:EnableMouse(true)
  bar:SetScript("OnEnter", Tooltip)
  bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
  bar:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then S.ConfirmReset() end
  end)
  bars[i] = bar
  if i == 1 then S.bar = bar end
  return bar
end

-- (3.2.0) how tall the rows inside the list's frame are (the attached list's fold eases to it)
function S.InsideHeight() return S.insideH or 0 end

function S.Paint()
  if not (ns.db and ns.TrackerFrame) then return end
  local used = 0
  if ns.db.showSession and not (ns.Collapsed and ns.Collapsed()) then   -- (collapsed: just the bar)
    local t = ns.Theme().title -- the quest names' gold, for the numbers
    local v, on = S.Values(format("|cff%02x%02x%02x", math.floor(t[1] * 255 + 0.5), math.floor(t[2] * 255 + 0.5), math.floor(t[3] * 255 + 0.5))), ns.db.sessionStats or {}
    local lines, kinds = {}, {}
    for _, st in ipairs(S.STATS) do
      local parts = {}
      if on[st[1]] then
        for _, key in ipairs(st[3]) do if v[key] then parts[#parts + 1] = v[key] end end
      end
      if #parts > 0 then lines[#lines + 1] = table.concat(parts, "  \194\183  "); kinds[#lines] = st[4] end
    end
    if #lines == 0 then lines[1] = "Session: pick what to show in /hab" end
    -- in the list's frame (attached under Siobi Minimap, or the bronze frame: 3.0.0): rows flush under
    -- the list, inside its frame, a bronze line over the first; else bars under the box
    local inside = ns.framed and ((ns.SessionAnchor and ns.SessionAnchor()) or ns.TrackerInner)
    local anchor = inside or ns.TrackerBox or ns.TrackerFrame
    for i, line in ipairs(lines) do
      local bar = Bar(i)
      bar.kind = kinds[i]
      bar:ClearAllPoints()
      local gap = inside and 0 or (i == 1 and -3 or -GAP)
      bar:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, gap)
      bar:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, gap)
      Skin(bar)
      if bar.rule then bar.rule:SetShown(inside and i == 1 and true or false) end
      bar.text:SetText(line)
      bar:Show()
      anchor, used = bar, i
    end
  end
  for i = used + 1, #bars do bars[i]:Hide() end
  S.insideH = (ns.framed and used > 0) and used * BAR_H or 0
  if ns.SetBoxBottom then ns.SetBoxBottom(ns.framed and used > 0 and bars[used] or nil) end
end

-- keep the numbers moving
C_Timer.NewTicker(2, function() if bars[1] and bars[1]:IsVisible() then S.Paint() end end)

-- (2.4.0) right-clicking a session bar asks before it resets (the game's own Yes / No dialog), so a
-- stray click doesn't wipe the session. Without the game's dialog it resets as before.
function S.ConfirmReset()
  local function reset() S.Reset(); ns.Print("session stats reset.") end
  if not (StaticPopupDialogs and StaticPopup_Show) then reset(); return end
  StaticPopupDialogs.HEREABOUTS_RESET_SESSION = StaticPopupDialogs.HEREABOUTS_RESET_SESSION or {
    text = "Do you want to reset your current session stats?",
    button1 = YES or "Yes", button2 = NO or "No",
    timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  }
  StaticPopupDialogs.HEREABOUTS_RESET_SESSION.OnAccept = reset
  StaticPopup_Show("HEREABOUTS_RESET_SESSION")
end
