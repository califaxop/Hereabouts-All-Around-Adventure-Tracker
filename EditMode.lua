-- Moving Hereabouts in Blizzard's Edit Mode (2.3.0), and snapping when you drag it.
--
-- While Edit Mode is open, the list gets a highlighted box like Blizzard's own frames: drag it to
-- move the list, click it for a small panel (scale, snapping, reset). Dragging by a section heading
-- outside Edit Mode (when unlocked) moves it the same way.
--
-- Snapping: the list's edges and middle lines are pulled to the nearest line within reach on the
-- minimap, the screen (its edges and middle) and Blizzard's main frames, and to Edit Mode's grid
-- while the grid shows. Gold guide lines show what it's caught on. Hold Shift to place it freely.
-- Once placed against something, the list stays attached to it: put under the minimap, it follows
-- the minimap when the minimap moves.
--
-- Hereabouts never calls Edit Mode's own code (that can taint Blizzard's frames): it listens to Edit
-- Mode opening and closing (EventRegistry "EditMode.Enter" / "EditMode.Exit", used by Forever's own
-- TargetFrame.lua) and reads, never changes, whether its grid shows and how far apart its lines are.
local _, ns = ...
local Edit = {}
ns.EditMode = Edit

local REACH = 10          -- how close (UI units) a line must be to catch
-- an error here is reported (Blizzard's error frame), never left to break Edit Mode
local function Try(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok and geterrorhandler then geterrorhandler()(err) end
end
local MIN_W, MIN_H = 180, 60

-- what the list can snap to (global frame names). Missing or hidden ones are skipped.
Edit.TARGETS = { "Minimap", "MinimapCluster", "ObjectiveTrackerFrame", "PlayerFrame", "TargetFrame", "FocusFrame",
  "PartyFrame", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
  "BuffFrame", "DebuffFrame", "ChatFrame1", "BagsBar", "MicroMenuContainer", "PlayerCastingBarFrame" }
Edit.TARGET_NAMES = { Minimap = "the minimap", MinimapCluster = "the minimap", ObjectiveTrackerFrame = "the quest tracker",
  PlayerFrame = "your frame", TargetFrame = "the target frame", ChatFrame1 = "the chat" }

---------------------------------------------------------------------------
-- Geometry (all in UIParent units)
---------------------------------------------------------------------------
local function U() return UIParent:GetEffectiveScale() end
-- a frame's rectangle: left, bottom, right, top
function Edit.Rect(f)
  if not (f and f.GetLeft) then return end
  local l, b, r, t = f:GetLeft(), f:GetBottom(), f:GetRight(), f:GetTop()
  if not (l and b and r and t) then return end
  local k = f:GetEffectiveScale() / U()
  return l * k, b * k, r * k, t * k
end

-- the lines of a rectangle on each axis, keyed by the anchor-point word they stand for
local function Lines(l, b, r, t)
  return { LEFT = l, CENTER = (l + r) / 2, RIGHT = r }, { BOTTOM = b, CENTER = (b + t) / 2, TOP = t }
end

-- what's on screen to snap to: { { name, l, b, r, t }, ... } (the screen itself first, name nil)
function Edit.Targets(self)
  local list = { { nil, 0, 0, UIParent:GetWidth(), UIParent:GetHeight() } }
  for _, name in ipairs(Edit.TARGETS) do
    local f = _G[name]
    if type(f) == "table" and f ~= self and f.IsVisible and f:IsVisible() then
      local l, b, r, t = Edit.Rect(f)
      if l and r - l > 4 and t - b > 4 then list[#list + 1] = { name, l, b, r, t } end
    end
  end
  return list
end

-- Edit Mode's grid, read only: its spacing while it shows, else nil
function Edit.Grid()
  local emf = _G.EditModeManagerFrame
  local grid = type(emf) == "table" and emf.Grid
  if not (type(grid) == "table" and grid.IsShown and grid:IsShown()) then return nil end
  local sp = grid.gridSpacing
  if type(sp) ~= "number" and type(emf.GetGridSpacing) == "function" then
    local ok, v = pcall(emf.GetGridSpacing, emf)
    if ok then sp = v end
  end
  return type(sp) == "number" and sp > 2 and sp or nil
end

-- Snap a rectangle (left, top, width, height) to targets and the grid. Returns the new left and top,
-- and what caught on each axis: { target, ourLine, theirLine, value } (nil when free).
function Edit.Solve(l, t, w, h, targets, grid)
  local ours = { Lines(l, t - h, l + w, t) }
  local best = {}
  for axis = 1, 2 do
    local d0 = REACH + 0.001
    for _, tg in ipairs(targets) do
      local theirs = ({ Lines(tg[2], tg[3], tg[4], tg[5]) })[axis]
      for ok, ov in pairs(ours[axis]) do
        for tk, tv in pairs(theirs) do
          local d = math.abs(tv - ov)
          -- the screen's middle and its far edges only for the matching line (left edge to left...)
          if tg[1] == nil and tk ~= "CENTER" and ok ~= tk then d = math.huge end
          if d < d0 then d0 = d; best[axis] = { target = tg, ours = ok, theirs = tk, shift = tv - ov, value = tv } end
        end
      end
    end
  end
  local nl = l + (best[1] and best[1].shift or 0)
  local nt = t + (best[2] and best[2].shift or 0)
  -- the grid (centred on the screen like Edit Mode's) where nothing else caught
  if grid then
    local cx, cy = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
    if not best[1] then
      local g = cx + math.floor((nl - cx) / grid + 0.5) * grid
      if math.abs(g - nl) <= REACH then best[1] = { grid = true, ours = "LEFT", value = g }; nl = g end
    end
    if not best[2] then
      local g = cy + math.floor((nt - cy) / grid + 0.5) * grid
      if math.abs(g - nt) <= REACH then best[2] = { grid = true, ours = "TOP", value = g }; nt = g end
    end
  end
  return nl, nt, best[1], best[2]
end

-- Where to save it: attached to what it caught (the vertical catch first: "under the minimap"), else
-- to the screen. The list always hangs from its top (it grows downward); horizontally from the line
-- that caught, so it stays aligned when its width changes. Returns a position for db.pos.
function Edit.Anchor(l, t, w, h, cx, cy)
  local tg = (cy and cy.target) or (cx and cx.target) or { nil, 0, 0, UIParent:GetWidth(), UIParent:GetHeight() }
  local tx, ty = Lines(tg[2], tg[3], tg[4], tg[5])
  local ox, oy = Lines(l, t - h, l + w, t)
  -- our horizontal point: the line that caught on this target, else our left
  local ourH = (cx and cx.target == tg and cx.ours) or "LEFT"
  local theirH = (cx and cx.target == tg and cx.theirs) or nil
  if not theirH then -- the target's nearest vertical line to ours
    local d0
    for k, v in pairs(tx) do local d = math.abs(v - ox[ourH]); if not d0 or d < d0 then d0, theirH = d, k end end
  end
  local theirV = (cy and cy.target == tg and cy.ours == "TOP" and cy.theirs) or nil
  if not theirV then
    local d0
    for k, v in pairs(ty) do local d = math.abs(v - t); if not d0 or d < d0 then d0, theirV = d, k end end
  end
  local function word(v, hz) if v == "CENTER" and hz == "CENTER" then return "CENTER" end
    return (v == "CENTER" and "" or v) .. (hz == "CENTER" and "" or hz) end
  local point = "TOP" .. (ourH == "CENTER" and "" or ourH)
  local relPoint = word(theirV, theirH)
  return { point, relPoint, ox[ourH] - tx[theirH], t - ty[theirV], rel = tg[1], v = 2, abs = { l, t } }
end

---------------------------------------------------------------------------
-- Dragging (Edit Mode's box, or a section heading when unlocked)
---------------------------------------------------------------------------
local guides = CreateFrame("Frame", nil, UIParent)
guides:SetAllPoints(UIParent); guides:SetFrameStrata("TOOLTIP"); guides:Hide()
guides.x = guides:CreateTexture(nil, "OVERLAY"); guides.x:SetColorTexture(1, 0.82, 0.1, 0.85); guides.x:SetWidth(2)
guides.y = guides:CreateTexture(nil, "OVERLAY"); guides.y:SetColorTexture(1, 0.82, 0.1, 0.85); guides.y:SetHeight(2)
local function Guide(tex, catch, vertical)
  tex:SetShown(catch ~= nil)
  if not catch then return end
  tex:ClearAllPoints()
  if vertical then
    tex:SetPoint("TOP", UIParent, "TOPLEFT", catch.value, 0); tex:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", catch.value, 0)
  else
    tex:SetPoint("LEFT", UIParent, "BOTTOMLEFT", 0, catch.value); tex:SetPoint("RIGHT", UIParent, "BOTTOMRIGHT", 0, catch.value)
  end
end

local drag -- { dx, dy, l, t, w, h, cx, cy } while dragging
local driver = CreateFrame("Frame")
driver:Hide()
local function Cursor() local x, y = GetCursorPosition(); local u = U(); return x / u, y / u end
local function Size()
  local f = ns.TrackerFrame
  local s = f:GetEffectiveScale() / U()
  return math.max(f:GetWidth() * s, 1), math.max(f:GetHeight() * s, 1), s
end
local function Step()
  local f = ns.TrackerFrame
  local x, y = Cursor()
  local w, h, s = Size()
  local l, t = x - drag.dx, y - drag.dy
  local cx, cy
  if not (IsShiftKeyDown and IsShiftKeyDown()) then
    local snapFrames = ns.db.snapFrames ~= false
    local targets = snapFrames and Edit.Targets(f) or {}
    local grid = (ns.db.snapGrid ~= false) and Edit.Grid() or nil
    l, t, cx, cy = Edit.Solve(l, t, w, h, targets, grid)
  end
  drag.l, drag.t, drag.w, drag.h, drag.cx, drag.cy = l, t, w, h, cx, cy
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l / s, t / s)
  Guide(guides.x, cx, true); Guide(guides.y, cy, false)
  guides:Show()
  if Edit.box then Edit.box:Sync() end
end
driver:SetScript("OnUpdate", function() if drag then Try(Step) end end)
Edit._step = function() if drag then Step() end end -- (the offline tests' frame tick)

function Edit.BeginDrag()
  local f = ns.TrackerFrame
  local l, _, _, t = Edit.Rect(f)
  if not l then return end
  local x, y = Cursor()
  drag = { dx = x - l, dy = y - t }
  driver:Show()
end

function Edit.EndDrag()
  if not drag then return end
  driver:Hide(); guides:Hide()
  local d = drag
  drag = nil
  if not d.l then return end -- (a click, not a drag)
  ns.db.pos = Edit.Anchor(d.l, d.t, d.w, d.h, d.cx, d.cy)
  ns.PlaceFrame()
  ns.Refresh() -- the quest item buttons follow (they're placed by screen position)
  if Edit.box then Edit.box:Sync() end
  if Edit.panel and Edit.panel:IsShown() then Edit.panel:Refresh() end
end

-- where it's attached now, in words (the panel)
function Edit.Describe()
  local p = ns.db.pos
  if not p then return "In its default spot." end
  if not p.rel then return "Placed on the screen." end
  return "Attached to " .. (Edit.TARGET_NAMES[p.rel] or p.rel) .. "."
end

---------------------------------------------------------------------------
-- Edit Mode: the box and the panel
---------------------------------------------------------------------------
local function MakeBox()
  local b = CreateFrame("Frame", "HereaboutsEditBox", UIParent)
  b:SetFrameStrata("DIALOG")
  b:EnableMouse(true)
  b.fill = b:CreateTexture(nil, "BACKGROUND"); b.fill:SetAllPoints()
  b.edges = {}
  for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
    local e = b:CreateTexture(nil, "BORDER")
    e:SetPoint(pts[1]); e:SetPoint(pts[2])
    if i <= 2 then e:SetHeight(2) else e:SetWidth(2) end
    b.edges[i] = e
  end
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  b.label:SetPoint("CENTER"); b.label:SetText("Hereabouts")
  function b:Paint()
    local sel, hover = self.selected, self:IsMouseOver()
    local r, g, bl = 0.25, 0.6, 1
    if sel then r, g, bl = 1, 0.82, 0.1 end
    self.fill:SetColorTexture(r, g, bl, hover and 0.32 or 0.2)
    for _, e in ipairs(self.edges) do e:SetColorTexture(r, g, bl, 0.9) end
  end
  -- covers the list (at least a usable size, even when the list is empty or hidden)
  function b:Sync()
    local f = ns.TrackerFrame
    local l, bt, r, t = Edit.Rect(f)
    if not l then return end
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    self:SetSize(math.max(r - l, MIN_W), math.max(t - bt, MIN_H))
  end
  b:SetScript("OnEnter", function(self) self:Paint() end)
  b:SetScript("OnLeave", function(self) self:Paint() end)
  b:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    Edit.Select(true)
    Edit.BeginDrag()
  end)
  b:SetScript("OnMouseUp", function() Edit.EndDrag() end)
  b:SetScript("OnHide", function() Edit.EndDrag() end)
  b:Hide()
  return b
end

local function MakePanel()
  local p = CreateFrame("Frame", "HereaboutsEditPanel", UIParent, "BackdropTemplate")
  p:SetSize(270, 196)
  p:SetFrameStrata("DIALOG"); p:SetToplevel(true)
  p:EnableMouse(true); p:SetMovable(true); p:SetClampedToScreen(true)
  p:RegisterForDrag("LeftButton")
  p:SetScript("OnDragStart", p.StartMoving); p:SetScript("OnDragStop", p.StopMovingOrSizing)
  if p.SetBackdrop then
    p:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    p:SetBackdropColor(0.06, 0.06, 0.07, 0.95)
  end
  local title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOPLEFT", 12, -10); title:SetText("Hereabouts")
  local close = CreateFrame("Button", nil, p, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() Edit.Select(false) end)
  p.where = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.where:SetPoint("TOPLEFT", 12, -32); p.where:SetWidth(246); p.where:SetJustifyH("LEFT")
  -- scale
  local sl = CreateFrame("Slider", nil, p, "OptionsSliderTemplate")
  sl:SetPoint("TOPLEFT", 16, -64); sl:SetWidth(170)
  sl:SetMinMaxValues(0.6, 1.5); sl:SetValueStep(0.05)
  if sl.SetObeyStepOnDrag then sl:SetObeyStepOnDrag(true) end
  p.scaleText = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.scaleText:SetPoint("LEFT", sl, "RIGHT", 10, 0)
  local sll = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  sll:SetPoint("BOTTOMLEFT", sl, "TOPLEFT", 0, 2); sll:SetText("Scale")
  sl:SetScript("OnValueChanged", function(_, v, user)
    v = math.floor(v * 20 + 0.5) / 20
    p.scaleText:SetText(format("%d%%", v * 100 + 0.5))
    if not user or ns.db.scale == v then return end
    -- keep the list's attachment: scale it about where it hangs
    ns.db.scale = v
    ns.PlaceFrame()
    ns.Refresh()
    if Edit.box then Edit.box:Sync() end
  end)
  p.scale = sl
  -- snapping
  local function Check(y, label, key, tip)
    local c = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    c:SetSize(24, 24); c:SetPoint("TOPLEFT", 10, y)
    local t = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    t:SetPoint("LEFT", c, "RIGHT", 2, 0); t:SetText(label)
    c:SetScript("OnClick", function(self) ns.db[key] = self:GetChecked() and true or false end)
    c.key = key
    return c
  end
  p.snapFrames = Check(-92, "Snap to the minimap, the screen and other frames", "snapFrames")
  p.snapGrid = Check(-116, "Snap to Edit Mode's grid while it shows", "snapGrid")
  local hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 14, -144); hint:SetWidth(246); hint:SetJustifyH("LEFT")
  hint:SetText("Hold Shift while dragging to place it freely.")
  local reset = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  reset:SetSize(120, 22); reset:SetPoint("BOTTOMLEFT", 12, 10); reset:SetText("Reset position")
  reset:SetScript("OnClick", function()
    ns.db.pos = nil
    ns.PlaceFrame(); ns.Refresh()
    if Edit.box then Edit.box:Sync() end
    p:Refresh()
  end)
  local more = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  more:SetSize(120, 22); more:SetPoint("BOTTOMRIGHT", -12, 10); more:SetText("All settings")
  more:SetScript("OnClick", function() if ns.OpenOptions then ns.OpenOptions() end end)
  function p:Refresh()
    self.where:SetText(Edit.Describe())
    self.scale:SetValue(ns.db.scale or 1)
    self.scaleText:SetText(format("%d%%", (ns.db.scale or 1) * 100 + 0.5))
    self.snapFrames:SetChecked(ns.db.snapFrames ~= false)
    self.snapGrid:SetChecked(ns.db.snapGrid ~= false)
  end
  p:Hide()
  return p
end

function Edit.Select(on)
  if not Edit.box then return end
  Edit.box.selected = on and true or false
  Edit.box:Paint()
  if on then
    Edit.panel = Edit.panel or MakePanel()
    if not Edit.panel:IsShown() then
      Edit.panel:ClearAllPoints()
      Edit.panel:SetPoint("TOPRIGHT", Edit.box, "TOPLEFT", -12, 0)
    end
    Edit.panel:Refresh()
    Edit.panel:Show()
  elseif Edit.panel then
    Edit.panel:Hide()
  end
end

function Edit.Enter()
  Edit.active = true
  Edit.box = Edit.box or MakeBox()
  Edit.box:Sync()
  Edit.box.selected = false
  Edit.box:Paint()
  Edit.box:Show()
end

function Edit.Exit()
  Edit.active = false
  Edit.EndDrag()
  if Edit.box then Edit.box:Hide() end
  Edit.Select(false)
end

-- Edit Mode opening and closing (EventRegistry: Forever's own TargetFrame.lua listens the same way)
if type(EventRegistry) == "table" and type(EventRegistry.RegisterCallback) == "function" then
  pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Enter", function() Try(Edit.Enter) end, Edit)
  pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Exit", function() Try(Edit.Exit) end, Edit)
  Edit.hooked = true
end
