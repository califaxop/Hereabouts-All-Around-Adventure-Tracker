-- Quest item buttons: a small button left of a quest's [level] in the list, for the usable item
-- of that quest (click to use it). They're Blizzard's secure item buttons, which the game only lets
-- addons set up, move or hide out of combat: so they're placed by screen position (NOT anchored to
-- the rows: anchoring secure buttons would lock the tracker's rows in combat), placed again after
-- every redraw and scroll out of combat, and in combat they stay where they are until it ends.
-- Combat focus only highlights quests (nothing moves), so they stay beside their quests in a fight.
--
-- Which quest a button is for (1.7.0): each shown button keeps its quest (questID) and the spot it
-- was placed at (b.at: the layout snapshot). When the list changes in combat (a quest done or
-- dropped, a section shown or hidden, a scroll), each button is checked against the new list: still
-- beside its own quest's row, at the same spot: as it is; else it's "stale": dimmed, and its
-- tooltip says it's still for its own quest. Nothing protected changes in combat (position,
-- attributes, shown or hidden: only its look); when combat ends every button is placed again.
local _, ns = ...
local Q = {}
ns.QuestItems = Q

-- The button sits in the list's left margin, centred on its quest's entry; 3.0.0: also centred across
-- the room between the frame's inside edge and the quest titles (Active Quests' titles move 8 to the
-- right while one of them has a button: Tracker.lua, ITEM_INDENT). Quests to Turn In get no button
-- (nothing left to use).
local MAX, SIZE, GAP = 12, 24, 3   -- (2.3.1: 22, for the border; 3.0.0: 24)
local buttons = {}
Q.buttons = buttons
local pending -- the list to show once combat ends

-- keybinding labels (Key Bindings > AddOns > Hereabouts): the first three buttons, top to bottom
_G.BINDING_HEADER_XPPLANNER = "Hereabouts"
_G["BINDING_NAME_CLICK XPPlannerQuestItem1:LeftButton"] = "Use quest item"
_G["BINDING_NAME_CLICK XPPlannerQuestItem2:LeftButton"] = "Use second quest item"
_G["BINDING_NAME_CLICK XPPlannerQuestItem3:LeftButton"] = "Use third quest item"

local function Count(itemID)
  if C_Item and C_Item.GetItemCount then
    local ok, n = pcall(C_Item.GetItemCount, itemID)
    if ok then return n end
  end
  return GetItemCount and GetItemCount(itemID) or 0
end

local function MakeButton(i)
  local b = CreateFrame("Button", "XPPlannerQuestItem" .. i, UIParent, "SecureActionButtonTemplate, BackdropTemplate")
  b:SetSize(SIZE, SIZE)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type", "item")
  -- (2.3.1) a bordered icon: a dark outline, a bronze line (the list's border colour), then the icon
  b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
    insets = { left = 1, right = 1, top = 1, bottom = 1 } })
  b:SetBackdropColor(0, 0, 0, 0.6)
  b:SetBackdropBorderColor(0, 0, 0, 1)
  b.ring = CreateFrame("Frame", nil, b, "BackdropTemplate")
  b.ring:SetPoint("TOPLEFT", 1, -1); b.ring:SetPoint("BOTTOMRIGHT", -1, 1)
  b.ring:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  local c = ns.BLIZZ_BORDER_COLOR or { 0.86, 0.66, 0.36 }
  b.ring:SetBackdropBorderColor(c[1], c[2], c[3], 1)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.count:SetPoint("BOTTOMRIGHT", 2, -2)
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints(b.icon)
  b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  b:SetScript("OnEnter", function(self)
    if not self.itemID then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    pcall(GameTooltip.SetItemByID, GameTooltip, self.itemID)
    if self.quest then GameTooltip:AddLine("For: " .. self.quest, 0.6, 0.8, 1) end
    if self.stale then
      GameTooltip:AddLine("The list changed in combat: this button is still for the quest above, and moves back beside it when combat ends.", 1, 0.5, 0.25, true)
    end
    local key = GetBindingKey and GetBindingKey("CLICK " .. self:GetName() .. ":LeftButton")
    if key then GameTooltip:AddLine("Key: " .. (GetBindingText and GetBindingText(key, true) or key), 0.6, 0.6, 0.6) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function Paint(b)
  if not b.itemID then return end
  local n = Count(b.itemID)
  b.count:SetText((n and n > 1) and n or "")
  b.icon:SetDesaturated(not n or n == 0 or b.stale)
  pcall(b.SetAlpha, b, Q.veiled and 0 or (b.stale and 0.3 or 1)) -- (a look, not a protected change)
  if C_Container and C_Container.GetItemCooldown then
    local ok, s, d = pcall(C_Container.GetItemCooldown, b.itemID)
    if ok and type(s) == "number" and type(d) == "number" then b.cd:SetCooldown(s, d) end
  end
end

-- where a row's left edge and top are on screen, in UIParent's units; nil if any of the row is
-- scrolled out of the list's visible area (a button never shows past the list's edges: over the
-- pinned bar, the minimap above it, or below the list)
-- (2.3.1: the whole entry, its title to its last line: the button is centred on it, and shows only
-- while all of it is in view; `last` nil: the title alone)
local function Spot(row, last)
  if not (row and row:IsVisible()) then return nil end
  local left, top = row:GetLeft(), row:GetTop()
  local bottom = (last and last ~= row and last:IsVisible() and last:GetBottom()) or row:GetBottom()
  if not (left and top and bottom) then return nil end
  local vTop, vBottom
  if ns.TrackerView then vTop, vBottom = ns.TrackerView() end   -- (both: "a and f()" keeps only f's first)
  if vTop and vBottom and (top > vTop + 1 or bottom < vBottom - 1) then return nil end
  local k = row:GetEffectiveScale() / UIParent:GetEffectiveScale()
  return left * k, (top + bottom) / 2 * k, k   -- the left edge, and the entry's middle
end

local function Apply(list)
  local strata = ns.TrackerFrame and ns.TrackerFrame:GetFrameStrata() or "MEDIUM"
  local level = (ns.TrackerFrame and ns.TrackerFrame:GetFrameLevel() or 5) + 20

  for i = 1, MAX do
    local it = list[i]
    local b = buttons[i]
    local x, y, k
    if it then x, y, k = Spot(it.row, it.last) end
    if x and not b then b = MakeButton(i); buttons[i] = b end
    if b then
      if x then
        b.itemID, b.quest, b.questID = it.itemID, it.title, it.questID
        b.at, b.stale = { x = x, y = y, k = k or 1 }, nil
        b:SetAttribute("item", "item:" .. it.itemID)
        b.icon:SetTexture(it.icon or (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(it.itemID)))
        b:SetFrameStrata(strata); b:SetFrameLevel(level)
        b:SetScale(math.max(0.5, k or 1)) -- (the list's scale)
        b:ClearAllPoints()
        -- centred on its entry, and across the margin (from the frame's inside edge to the title)
        local inner = ns.TrackerInner
        local edge = inner and inner:GetLeft()
        if edge and edge < x / (k or 1) then
          local cx = (edge * (k or 1) + x) / 2
          b:SetPoint("CENTER", UIParent, "BOTTOMLEFT", cx / b:GetScale(), y / b:GetScale())
        else
          b:SetPoint("RIGHT", UIParent, "BOTTOMLEFT", (x - GAP) / b:GetScale(), y / b:GetScale())
        end
        b:Show()
        Paint(b)

      else
        b.itemID, b.quest, b.questID, b.at, b.stale = nil, nil, nil, nil, nil
        b:SetAttribute("item", nil)
        b:Hide()
      end
    end
  end
end

-- (3.2.0) While the attached list eases open or shut the buttons are see-through (they're placed in
-- screen space, so they'd float outside its moving edge); alpha only, so it works in combat too.
Q.veiled = false
function Q.SetVeiled(on)
  Q.veiled = on and true or false
  for _, b in pairs(buttons) do if b:IsShown() then if b.itemID then Paint(b) else pcall(b.SetAlpha, b, Q.veiled and 0 or 1) end end end
end

-- Is a shown button no longer beside its own quest in this list? (its quest gone from the list, or
-- its row somewhere else now, or scrolled out of view)
function Q.IsStale(b, list)
  for _, it in ipairs(list) do
    if it.questID == b.questID and it.itemID == b.itemID then
      local x, y, k = Spot(it.row, it.last)
      local at = b.at
      return not (x and at and math.abs(x - at.x) < 0.5 and math.abs(y - at.y) < 0.5 and math.abs((k or 1) - at.k) < 0.001)
    end
  end
  return true
end

-- list: { { itemID, icon, title, questID, row }, ... } in list order, or {} to hide them
function Q.Update(list)
  list = (ns.db and ns.db.showQuestItems and not ns.db.hidden) and (list or {}) or {}
  if InCombatLockdown and InCombatLockdown() then
    -- in combat: placed when it ends; until then, mark the buttons that no longer fit
    pending = list
    for _, b in pairs(buttons) do
      if b:IsShown() and b.questID then
        local stale = Q.IsStale(b, list) or nil
        if stale ~= b.stale then b.stale = stale; Paint(b) end
      end
    end
    return
  end
  pending = nil
  Apply(list)
end

-- counts and cooldowns can change any time (not protected); the buttons themselves wait for combat to end
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_REGEN_ENABLED", "BAG_UPDATE_DELAYED", "BAG_UPDATE_COOLDOWN" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_ENABLED" and pending then
    local l = pending; pending = nil; Apply(l)
  end
  for _, b in pairs(buttons) do if b:IsShown() then Paint(b) end end
end)
