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
-- (not your buffs and debuffs: they grow and shrink as auras come and go, and the list would jump)
Edit.TARGETS = { "Minimap", "MinimapCluster", "ObjectiveTrackerFrame", "PlayerFrame", "TargetFrame", "FocusFrame",
  "PartyFrame", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft",
  "ChatFrame1", "BagsBar", "MicroMenuContainer" }
Edit.TARGET_NAMES = { Minimap = "the minimap", MinimapCluster = "the minimap", ObjectiveTrackerFrame = "the quest tracker",
  PlayerFrame = "your unit frame", TargetFrame = "the target frame", FocusFrame = "the focus frame", PartyFrame = "the party frames",
  MainActionBar = "the main action bar", MultiBarBottomLeft = "action bar 2", MultiBarBottomRight = "action bar 3",
  MultiBarRight = "action bar 4", MultiBarLeft = "action bar 5", ChatFrame1 = "the chat", BagsBar = "the bags",
  MicroMenuContainer = "the menu" }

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

-- What you see of the list: its border (or its backdrop without one), the list, and the session
-- bars under it. Edit Mode's box covers this, and snapping lines up its edges, not the list's.
function Edit.Bounds()
  local L, B, R, T = Edit.Rect(ns.TrackerFrame)
  if not L then return end
  local function add(f)
    if not (type(f) == "table" and f.IsShown and f:IsShown()) then return end
    local l, b, r, t = Edit.Rect(f)
    if not l then return end
    L, B, R, T = math.min(L, l), math.min(B, b), math.max(R, r), math.max(T, t)
  end
  if ns.TrackerBox and ns.TrackerBox:IsShown() then add(ns.TrackerBox) else add(ns.TrackerInner) end
  for i = 1, 10 do
    local bar = _G["XPPlannerSessionBar" .. i]
    if not bar then break end
    add(bar)
  end
  return L, B, R, T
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
-- (d: the list frame's lines minus the seen box's: { LEFT=, CENTER=, RIGHT=, TOP= }, so the saved
-- point is the frame's own)
function Edit.Anchor(l, t, w, h, cx, cy, d)
  d = d or { LEFT = 0, CENTER = 0, RIGHT = 0, TOP = 0 }
  -- attached only to a frame it sits next to (within NEAR on the other axis): lined up with one
  -- across the screen, it's placed on the screen, so moving that frame doesn't drag the list along
  local NEAR = 30
  local function near(c, vertical)
    local tg = c and c.target
    if not (tg and tg[1]) then return tg end -- (the screen: always)
    local gap
    if vertical then gap = math.max(0, tg[2] - (l + w), l - tg[4])  -- caught top/bottom: side by side?
    else gap = math.max(0, tg[3] - t, (t - h) - tg[5]) end          -- caught left/right: one above the other?
    return gap <= NEAR and tg or nil
  end
  local tg = near(cy, true) or near(cx, false) or { nil, 0, 0, UIParent:GetWidth(), UIParent:GetHeight() }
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
  return { point, relPoint, ox[ourH] + d[ourH] - tx[theirH], t + d.TOP - ty[theirV], rel = tg[1], v = 2,
    abs = { l + d.LEFT, t + d.TOP } }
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
local function Step()
  local f = ns.TrackerFrame
  local x, y = Cursor()
  local w, h, s = drag.w0, drag.h0, f:GetEffectiveScale() / U()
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
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (l + drag.d.LEFT) / s, (t + drag.d.TOP) / s)
  Guide(guides.x, cx, true); Guide(guides.y, cy, false)
  guides:Show()
  if Edit.box then Edit.box:Sync() end
end
driver:SetScript("OnUpdate", function() if drag then Try(Step) end end)
Edit._step = function() if drag then Step() end end -- (the offline tests' frame tick)

-- attached under Siobi Minimap, the list moves with the minimap: no dragging or nudging it alone
local warned = false
local function Attached()
  if not ns.attached then return false end
  if not warned then
    warned = true
    ns.Print("attached under Siobi Minimap: move the minimap in Edit Mode and the list comes with it. To place the list on its own, untick Attach under Siobi Minimap (/hab, Tracker).")
  end
  return true
end

function Edit.BeginDrag()
  if Attached() then return end
  local fl, fb, fr, ft = Edit.Rect(ns.TrackerFrame)
  local l, b, r, t = Edit.Bounds()
  if not (fl and l) then return end
  local x, y = Cursor()
  drag = { dx = x - l, dy = y - t, w0 = r - l, h0 = t - b,
    d = { LEFT = fl - l, RIGHT = fr - r, CENTER = (fl + fr) / 2 - (l + r) / 2, TOP = ft - t } }
  driver:Show()
end

function Edit.EndDrag()
  if not drag then return end
  driver:Hide(); guides:Hide()
  local d = drag
  drag = nil
  if not d.l then return end -- (a click, not a drag)
  ns.db.pos = Edit.Anchor(d.l, d.t, d.w, d.h, d.cx, d.cy, d.d)
  ns.PlaceFrame()
  ns.Refresh() -- the quest item buttons follow (they're placed by screen position)
  if Edit.box then Edit.box:Sync() end
  if Edit.panel and Edit.panel:IsShown() then Edit.panel:Refresh() end
end

-- where it's attached now, in words (the panel)
function Edit.Describe()
  if ns.attached then return "Attached under Siobi Minimap: it moves with the minimap." end
  local p = ns.db.pos
  if not p then return "In its default spot." end
  if not p.rel then return "Placed on the screen." end
  local name = Edit.TARGET_NAMES[p.rel]
  if not name then return "Placed on the screen." end -- (an older target, e.g. your debuffs: it says where it is)
  return "Attached to " .. name .. "."
end

---------------------------------------------------------------------------
-- Nudging (arrow keys while selected, like Edit Mode's own frames): 1 unit, 10 with Shift
---------------------------------------------------------------------------
function Edit.Nudge(dx, dy, quick)
  if (dx ~= 0 or dy ~= 0) and Attached() then return end
  local p = ns.db.pos
  if not (p and p.v) then
    local l, b, r, t = Edit.Rect(ns.TrackerFrame)
    if not l then return end
    p = Edit.Anchor(l, t, r - l, t - b, nil, nil)  -- (the frame's own lines: where it is now, on the screen)
  end
  p[3], p[4] = p[3] + dx, p[4] + dy
  if p.abs then p.abs[1], p.abs[2] = p.abs[1] + dx, p.abs[2] + dy end
  ns.db.pos = p
  ns.PlaceFrame()
  if not quick then ns.Refresh() end -- (while a key is held: once, when it's let go)
  if Edit.box then Edit.box:Sync() end
  if Edit.panel and Edit.panel:IsShown() and not quick then Edit.panel:Refresh() end
end
local ARROWS = { UP = { 0, 1 }, DOWN = { 0, -1 }, LEFT = { -1, 0 }, RIGHT = { 1, 0 } }
-- held down, it keeps moving: after a short pause, about 30 steps a second, until it's let go
local HOLD, EVERY = 0.35, 0.03
local held = CreateFrame("Frame")
held:Hide()
held:SetScript("OnUpdate", function(self, dt)
  self.wait = self.wait - dt
  if self.wait > 0 then return end
  self.wait = EVERY
  local d = ARROWS[self.key]
  if not d then self:Hide(); return end
  local n = (IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1
  Try(Edit.Nudge, d[1] * n, d[2] * n, true)
end)
function Edit.StopKey(key)
  if not held:IsShown() or (key and key ~= held.key) then return end
  held:Hide()
  held.key = nil
  Edit.Nudge(0, 0) -- (the quest item buttons follow, the panel catches up)
end
function Edit.OnKey(frame, key)
  local d = ARROWS[key]
  if frame.SetPropagateKeyboardInput then pcall(frame.SetPropagateKeyboardInput, frame, not d) end
  if not d then return end
  local n = (IsShiftKeyDown and IsShiftKeyDown()) and 10 or 1
  Edit.Nudge(d[1] * n, d[2] * n, true)
  held.key, held.wait = key, HOLD
  held:Show()
end
Edit._held = held -- (the offline tests' frame tick)

---------------------------------------------------------------------------
-- Edit Mode: the box and the panel, in Edit Mode's own look
---------------------------------------------------------------------------
-- Blizzard's templates, when this client has them (checked, never assumed); otherwise a close
-- imitation. Using a template only styles our own frame; Blizzard's frames are never touched.
local function HasTemplate(name)
  if not (C_XMLUtil and C_XMLUtil.GetTemplateInfo) then return false end
  local ok, info = pcall(C_XMLUtil.GetTemplateInfo, name)
  return ok and info ~= nil
end
Edit.look = {}

local SCRIPTS = { "OnShow", "OnHide", "OnUpdate", "OnEnter", "OnLeave", "OnMouseDown", "OnMouseUp", "OnDragStart", "OnDragStop", "OnKeyDown" }
local function MakeBox()
  local b = CreateFrame("Frame", "HereaboutsEditBox", UIParent)
  b:SetFrameStrata("DIALOG")
  b:EnableMouse(true)
  -- Blizzard's selection box (the blue highlight, yellow when selected, the name on it)
  if HasTemplate("EditModeSystemSelectionTemplate") then
    local ok, sel = pcall(CreateFrame, "Frame", nil, b, "EditModeSystemSelectionTemplate")
    if ok and sel then
      for _, sc in ipairs(SCRIPTS) do pcall(sel.SetScript, sel, sc, nil) end  -- ours handle the mouse
      sel:SetAllPoints(b)
      sel:EnableMouse(false)
      if sel.SetLabelText then pcall(sel.SetLabelText, sel, "Hereabouts")
      elseif sel.Label and sel.Label.SetText then sel.Label:SetText("Hereabouts") end
      if pcall(sel.ShowHighlighted, sel) then b.blizz = sel; Edit.look.box = "Edit Mode's own" end
      if not b.blizz then sel:Hide() end
    end
  end
  if not b.blizz then
    -- the imitation: Edit Mode's light blue box, gold when selected; the name only when pointed at
    Edit.look.box = "imitation"
    b.fill = b:CreateTexture(nil, "BACKGROUND"); b.fill:SetAllPoints()
    b.edges = {}
    for i, pts in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
      local e = b:CreateTexture(nil, "BORDER")
      e:SetPoint(pts[1]); e:SetPoint(pts[2])
      if i <= 2 then e:SetHeight(1) else e:SetWidth(1) end
      b.edges[i] = e
    end
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    b.label:SetPoint("CENTER"); b.label:SetText("Hereabouts")
    b.label:SetShadowOffset(1, -1)
  end
  function b:Paint()
    local sel, hover = self.selected, self:IsMouseOver()
    if self.blizz then
      pcall(sel and self.blizz.ShowSelected or self.blizz.ShowHighlighted, self.blizz)
      return
    end
    local r, g, bl = 0.45, 0.78, 1
    if sel then r, g, bl = 1, 0.82, 0.25 end
    self.fill:SetColorTexture(r, g, bl, sel and 0.12 or (hover and 0.24 or 0.16))
    for _, e in ipairs(self.edges) do e:SetColorTexture(r, g, bl, 0.95) end
    self.label:SetShown(sel or hover)
  end
  -- covers the list (at least a usable size, even when the list is empty or hidden)
  function b:Sync()
    local l, bt, r, t = Edit.Bounds()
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
  b:SetScript("OnKeyDown", function(self, key) Try(Edit.OnKey, self, key) end)
  b:SetScript("OnKeyUp", function(_, key) Try(Edit.StopKey, key) end)
  b:Hide()
  return b
end

-- the panel: Edit Mode's settings dialog (its translucent dialog border, white title, the settings'
-- sliders and checkboxes, the buttons stacked at the bottom)
local function MakePanel()
  local p = CreateFrame("Frame", "HereaboutsEditPanel", UIParent, "BackdropTemplate")
  p:SetSize(350, 318)
  p:SetFrameStrata("DIALOG"); p:SetToplevel(true)
  p:EnableMouse(true); p:SetMovable(true); p:SetClampedToScreen(true)
  p:RegisterForDrag("LeftButton")
  p:SetScript("OnDragStart", p.StartMoving); p:SetScript("OnDragStop", p.StopMovingOrSizing)
  if HasTemplate("DialogBorderTranslucentTemplate") then
    local ok, border = pcall(CreateFrame, "Frame", nil, p, "DialogBorderTranslucentTemplate")
    if ok and border then border:SetAllPoints(); border:SetFrameLevel(p:GetFrameLevel()); p.border = border; Edit.look.panel = "Edit Mode's dialog border" end
  end
  if not p.border and p.SetBackdrop then
    Edit.look.panel = "imitation"
    p:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
      tile = true, tileSize = 32, edgeSize = 24, insets = { left = 6, right = 6, top = 6, bottom = 6 } })
  end
  local title = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
  title:SetPoint("TOP", 0, -16); title:SetText("Hereabouts")
  local close = CreateFrame("Button", nil, p, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", -2, -2)
  close:SetScript("OnClick", function() Edit.Select(false) end)
  p.where = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  p.where:SetPoint("TOP", 0, -40); p.where:SetWidth(300)
  -- Scale: the settings' slider with arrows (Blizzard's MinimalSliderWithSteppersTemplate)
  local sll = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  sll:SetPoint("TOPLEFT", 20, -70); sll:SetText("Scale")
  p.scale = ns.BSlider(p, 0.6, 1.5, 0.01, { function() return ns.db.scale or 1 end, function(v)
    ns.db.scale = v
    ns.PlaceFrame(); ns.Refresh()
    if Edit.box then Edit.box:Sync() end
  end }, function(v) return format("%d%%", v * 100 + 0.5) end, 170)
  p.scale:SetPoint("TOPLEFT", 100, -64)
  -- Width and the height it grows to (more than that scrolls)
  local function Size(y, label, key, lo, hi, step, def)
    local t = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("TOPLEFT", 20, y); t:SetText(label)
    local sl = ns.BSlider(p, lo, hi, step, { function() return ns.db[key] or def end, function(v)
      ns.db[key] = v
      ns.Refresh()
      -- (the box follows once the list has redrawn: OnSizeChanged)
    end }, function(v) return v .. " px" end, 170)
    sl:SetPoint("TOPLEFT", 100, y + 6)
    return sl
  end
  p.width = Size(-100, "Width", "width", 180, 400, 1, 235)
  p.height = Size(-130, "Max height", "maxHeight", 120, 900, 1, 400)
  -- snapping
  local function Check(y, label, key)
    local c = CreateFrame("CheckButton", nil, p, "UICheckButtonTemplate")
    c:SetSize(26, 26); c:SetPoint("TOPLEFT", 16, y)
    local t = p:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    t:SetPoint("LEFT", c, "RIGHT", 4, 0); t:SetText(label)
    c:SetScript("OnClick", function(self) ns.db[key] = self:GetChecked() and true or false end)
    return c
  end
  p.snapFrames = Check(-162, "Snap to the minimap and other frames", "snapFrames")
  p.snapGrid = Check(-188, "Snap to the grid", "snapGrid")
  local hint = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", 22, -220); hint:SetWidth(290); hint:SetJustifyH("LEFT")
  hint:SetText("Arrow keys move it (hold to keep going; Shift: faster). Hold Shift while dragging to place it freely. Max height: taller lists scroll.")
  local function Btn(y, text, fn)
    local b = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
    b:SetSize(240, 24); b:SetPoint("BOTTOM", 0, y); b:SetText(text)
    b:SetScript("OnClick", fn)
    return b
  end
  Btn(44, "Reset To Default Position", function()
    ns.db.pos = nil
    ns.PlaceFrame(); ns.Refresh()
    if Edit.box then Edit.box:Sync() end
    p:Refresh()
  end)
  Btn(16, "All Hereabouts Settings", function() if ns.OpenOptions then ns.OpenOptions() end end)
  function p:Refresh()
    self.where:SetText(Edit.Describe())
    for _, sl in ipairs({ self.scale, self.width, self.height }) do if sl.Refresh then sl.Refresh() end end
    self.snapFrames:SetChecked(ns.db.snapFrames ~= false)
    self.snapGrid:SetChecked(ns.db.snapGrid ~= false)
  end
  p:Hide()
  return p
end

function Edit.Select(on)
  if not Edit.box then return end
  if not on then Edit.StopKey() end
  Edit.box.selected = on and true or false
  Edit.box:Paint()
  -- arrow keys while selected (other keys go on to the game: Escape still closes Edit Mode)
  if Edit.box.EnableKeyboard then pcall(Edit.box.EnableKeyboard, Edit.box, on and true or false) end
  if on then
    Edit.panel = Edit.panel or MakePanel()
    if not Edit.panel:IsShown() then
      Edit.panel:ClearAllPoints()
      local l = Edit.Rect(Edit.box)
      if l and l > 330 then Edit.panel:SetPoint("TOPRIGHT", Edit.box, "TOPLEFT", -12, 0)
      else Edit.panel:SetPoint("TOPLEFT", Edit.box, "TOPRIGHT", 12, 0) end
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
  if Edit.box then Edit.Select(false); Edit.box:Hide() end
  if ns.attached then ns.PlaceFrame(); ns.Refresh() end -- (the minimap may have changed size)
end

-- Edit Mode opening and closing (EventRegistry: Forever's own TargetFrame.lua listens the same way)
if type(EventRegistry) == "table" and type(EventRegistry.RegisterCallback) == "function" then
  pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Enter", function() Try(Edit.Enter) end, Edit)
  pcall(EventRegistry.RegisterCallback, EventRegistry, "EditMode.Exit", function() Try(Edit.Exit) end, Edit)
  Edit.hooked = true
end
-- the box follows the list when it grows or shrinks while Edit Mode is open
local function Resync() if Edit.active and Edit.box and not drag then Edit.box:Sync() end end
for _, f in ipairs({ ns.TrackerFrame, ns.TrackerBox }) do
  if f and f.HookScript then f:HookScript("OnSizeChanged", Resync) end
end

-- selecting one of Blizzard's frames, or clicking off, deselects ours (a hook runs after Edit
-- Mode's own code and changes nothing of it)
local emf = _G.EditModeManagerFrame
for _, m in ipairs({ "SelectSystem", "ClearSelectedSystem" }) do
  if type(emf) == "table" and type(emf[m]) == "function" then
    hooksecurefunc(emf, m, function() if Edit.box and Edit.box.selected then Try(Edit.Select, false) end end)
    Edit.look[m] = true
  end
end

-- /hab editmode: what this client offers (for checking in game)
function Edit.Report()
  local L = {}
  L[#L + 1] = "Edit Mode callbacks: " .. (Edit.hooked and "listening" or "EventRegistry missing")
  L[#L + 1] = "box: " .. tostring(Edit.look.box or "not made yet (open Edit Mode)") .. ", panel: " .. tostring(Edit.look.panel or "not made yet (click the box)")
  L[#L + 1] = "templates: selection " .. tostring(HasTemplate("EditModeSystemSelectionTemplate")) .. ", dialog border "
    .. tostring(HasTemplate("DialogBorderTranslucentTemplate"))
  local g = Edit.Grid()
  L[#L + 1] = "grid: " .. (g and ("spacing " .. g) or "not showing (or its spacing can't be read)")
  L[#L + 1] = "deselect on Blizzard's selection: " .. tostring(Edit.look.SelectSystem and true or false)
  L[#L + 1] = "position: " .. Edit.Describe()
  return L
end
