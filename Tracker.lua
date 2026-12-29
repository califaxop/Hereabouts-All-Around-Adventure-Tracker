-- The list, drawn in the quest tracker's style: section headers, yellow titles,
-- "- objective" lines, using the tracker's own fonts where the client has them.
local _, ns = ...

local WIDTH = 235 -- the list's width: the setting (db.width), read at each redraw (ns.Render)

-- the first of these font objects that exists and is a readable size: another addon can shrink the
-- game's tracker fonts (EllesmereUI's quest tracker sets them to 1 px to hide the game's tracker)
local function FontObj(...)
  for i = 1, select("#", ...) do
    local f = _G[select(i, ...)]
    if f and f.GetFont then
      local ok, path, size = pcall(f.GetFont, f)
      if ok and type(path) == "string" and type(size) == "number" and size >= 8 then return f end
    end
  end
  return _G.GameFontNormal
end
-- the tracker's fonts to copy (looked up each time: another addon may have shrunk them since)
local function Bases()
  return FontObj("ObjectiveTrackerHeaderFont", "GameFontNormalMed2", "GameFontNormal"),
    FontObj("ObjectiveTrackerLineFont", "ObjectiveFont", "GameFontNormal"),
    FontObj("ObjectiveTrackerLineFont", "ObjectiveFont", "GameFontHighlightSmall")
end
-- our own font objects, copied from the tracker's (or set to EllesmereUI's font in its style), so a
-- style change re-fonts every line at once
local HEADER_FONT = CreateFont("HereaboutsHeaderFont")
local TITLE_FONT  = CreateFont("HereaboutsTitleFont")
local LINE_FONT   = CreateFont("HereaboutsLineFont")
-- (3.0.0 test 3) the top bar's: the headings' font, a step larger (the bar heads the whole list)
local BAR_FONT    = CreateFont("HereaboutsBarFont")
local BAR_STEP = 2
local function SizeBar()
  local path, size, flag = HEADER_FONT:GetFont()
  if path then BAR_FONT:SetFont(path, (size or 12) + BAR_STEP, flag or "") else BAR_FONT:CopyFontObject(HEADER_FONT) end
end
do
  local h, t, l = Bases()
  HEADER_FONT:CopyFontObject(h); TITLE_FONT:CopyFontObject(t); LINE_FONT:CopyFontObject(l)
  SizeBar()
end

-- EllesmereUI style: EllesmereUI's skinning API (EllesmereUI.RegisterSkin, its SKINNING_API.md) paints
-- the settings windows' shells in the player's theme; the tracker takes its accent, panel colour and font.
if type(EllesmereUI) == "table" and EllesmereUI.RegisterSkin then
  EllesmereUI.RegisterSkin("Hereabouts", function(S)
    ns.euiSkin = S
    local function again() if ns.db then ns.ApplyBackdrop(); ns.Refresh() end end
    if S.OnLooksChanged then S.OnLooksChanged(again) end
    again()
  end)
end
function ns.UsingEUI()
  local S = ns.euiSkin
  if S and (not S.IsEnabled or S.IsEnabled()) then return S end -- whenever it's installed and skinning us
end
-- (3.3.2 test 2) Which of EllesmereUI's looks it's on (its Appearance page): "eui" (EllesmereUI
-- Style: the flat panel, its accent), "forever" (WoW Forever: our own bronze frame, which is Forever's),
-- "blizzard" (Blizzard Style: its slim bronze line, Blizzard's gold) or "classic" (Classic WoW UI: the
-- tooltip's border, Blizzard's gold). nil without EllesmereUI. Attached under Siobi Minimap, its look
-- (SiobiMinimap.GetStyle, API 6), so the two match; else read as Siobi Minimap reads it (EllesmereUI
-- 10.1.3: RenderedLook(), then the profile's whole-UI look, then ForeverLookMajority()).
do
  local EUI_LOOKS = { eui = true, blizzard = true, classic = true, forever = true }
  local function SiobiStyle()
    if not (ns.db and ns.db.attachMinimap ~= false) then return nil end
    local api = _G.SiobiMinimap
    if type(api) ~= "table" or type(api.GetStyle) ~= "function" or type(api.IsActive) ~= "function" then return nil end
    local ok, on = pcall(api.IsActive)
    if not (ok and on) then return nil end
    local ok2, st = pcall(api.GetStyle)
    return ok2 and st or nil
  end
  ns.SiobiStyle = SiobiStyle
  local function Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    return ok and v or nil
  end
  local euiLookKept
  function ns.EUILook()
    if not ns.UsingEUI() then return nil end
    local st = SiobiStyle()
    if EUI_LOOKS[st] then return st end
    if st == "siobi" then return "forever" end      -- (Siobi Minimap in its own bronze: ours to match)
    if euiLookKept then return euiLookKept end
    local E, look = rawget(_G, "EllesmereUI"), nil
    if type(E) == "table" then
      look = Call(E.RenderedLook)
      if not EUI_LOOKS[look] then
        local prof = Call(E.GetActiveProfileData)
        look = type(prof) == "table" and (Call(E.ProfileWindowSkinLook, prof) or prof.windowSkinLook) or nil
        if not EUI_LOOKS[look] then look = Call(E.ForeverLookMajority) and "forever" or "eui" end
      end
    end
    look = look or "eui"
    if IsLoggedIn and IsLoggedIn() then euiLookKept = look end   -- (its modules have all loaded by then)
    return look
  end
  -- EllesmereUI's skin in its own look (EllesmereUI Style), nil otherwise
  function ns.EUIFlat()
    local S = ns.UsingEUI()
    if S and ns.EUILook() == "eui" then return S end
  end
end
local EUIFlat = ns.EUIFlat
local function EUIAccent(S)
  local ok, r, g, b = pcall(S.GetAccentColor)
  return ok and r and { r, g, b } or { 0.047, 0.824, 0.616 }
end

-- Colours. These tables are filled from one of the two palettes below (ns.ApplyStyle),
-- so switching style recolours everything on the next draw.
local TITLE_COLOR, TITLE_HOVER_COLOR, LINE_COLOR, DONE_COLOR = {}, {}, {}, {}
local FOCUS_COLOR, DIM_TITLE, DIM_LINE, HEADER_COLOR = {}, {}, {}, {}
local COMBAT_COLOR = { 0.45, 0.85, 1 } -- the quest (and objective) of what you're fighting
local MARK_COLOR = {} -- the focused quest's bar (3.0.0: bronze in the bronze frame; the focus colour otherwise)
local DASH = "- "     -- before each line under a title (3.0.0: none in the bronze frame, the lines indented instead)
local framedLook = false -- drawing in the bronze frame (3.0.0), as of the last ApplyStyle
-- low-level (grey) quests: the game's own colour for them
local GRAY_TITLE = (QuestDifficultyColors and QuestDifficultyColors.trivial
  and { QuestDifficultyColors.trivial.r, QuestDifficultyColors.trivial.g, QuestDifficultyColors.trivial.b }) or { 0.5, 0.5, 0.5 }
-- (3.0.1) a dungeon above your level: the game's colour for a quest far above you (red)
local HIGH_TITLE = (QuestDifficultyColors and QuestDifficultyColors.impossible
  and { QuestDifficultyColors.impossible.r, QuestDifficultyColors.impossible.g, QuestDifficultyColors.impossible.b }) or { 1, 0.1, 0.1 }
local CHAIN_TITLE = { 0.82, 0.82, 0.86 } -- (3.1.0) a Progression chain's name: light grey, apart from its quests' gold
local DONE_TITLE = { 0.3, 1, 0.3 } -- ready to turn in: the same green as its "Ready to turn in" line
local BEST_COLOR = { 0.25, 1, 0.25 } -- cheapest city price (green, like What's Training)

local PALETTES = {
  -- Blizzard's quest tracker
  blizzard = {
    title = { 0.75, 0.61, 0 }, hover = { 1, 0.82, 0 }, line = { 0.8, 0.8, 0.8 }, done = { 0.6, 0.6, 0.6 },
    focus = { 1, 0.9, 0.35 }, dimTitle = { 0.5, 0.45, 0.3 }, dimLine = { 0.5, 0.5, 0.5 }, header = { 1, 0.82, 0 },
  },
  -- the bronze frame (3.0.0, Theme.lua): Blizzard gold headings, soft gold titles, light grey lines
  bronze = {
    title = { 0.90, 0.75, 0.36 }, hover = { 1, 0.88, 0.55 }, line = { 0.82, 0.82, 0.82 }, done = { 0.55, 0.55, 0.55 },
    focus = { 1, 0.89, 0.55 }, dimTitle = { 0.55, 0.48, 0.32 }, dimLine = { 0.5, 0.5, 0.5 }, header = { 1, 0.82, 0 },
  },
  -- FlareUI's quest tracker (Modules/ObjectiveTracker.lua): Blizzard gold titles, blue focus,
  -- bronze headings, light-grey objectives, untracked text at 55% brightness
  flare = {
    title = { 1, 0.82, 0 }, hover = { 1, 0.92, 0.55 }, line = { 0.85, 0.85, 0.85 }, done = { 0.55, 0.55, 0.55 },
    focus = { 0.40, 0.80, 1 }, dimTitle = { 0.55, 0.45, 0 }, dimLine = { 0.47, 0.47, 0.47 }, header = { 0.80, 0.60, 0.34 },
  },
}
local FLARE_BRONZE   = { 0.65, 0.49, 0.27 }  -- FlareUI's frame-border bronze (#A67D45)
local FLARE_BOX      = { 0.50, 0.38, 0.21 }  -- FlareUI's darker bronze (buttons, scroll thumb)
local FLARE_DIVIDER  = "Interface\\Common\\UI-TooltipDivider-Transparent"
local DIALOG_BG      = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
-- the plain style's border: the game's own tooltip border, so the tracker looks native
local BLIZZ_EDGE     = "Interface\\Tooltips\\UI-Tooltip-Border"
local BLIZZ_BG       = "Interface\\Tooltips\\UI-Tooltip-Background"
ns.BLIZZ_EDGE, ns.BLIZZ_BG = BLIZZ_EDGE, BLIZZ_BG
ns.BLIZZ_BORDER_COLOR = { 0.86, 0.66, 0.36 } -- bronze, like the default frames' borders (the artwork is light grey, so tinted a bit brighter)

local function Fill(dst, src) dst[1], dst[2], dst[3] = src[1], src[2], src[3] end
do -- start on the Blizzard palette until settings are loaded
  local p = PALETTES.blizzard
  Fill(TITLE_COLOR, p.title); Fill(TITLE_HOVER_COLOR, p.hover); Fill(LINE_COLOR, p.line); Fill(DONE_COLOR, p.done)
  Fill(FOCUS_COLOR, p.focus); Fill(DIM_TITLE, p.dimTitle); Fill(DIM_LINE, p.dimLine); Fill(HEADER_COLOR, p.header)
  Fill(MARK_COLOR, p.focus)
end

-- FlareUI's own border texture, read from the installed FlareUI (nil if it isn't loaded).
function ns.FlareBorder()
  local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("FlareUI"))
    or (IsAddOnLoaded and IsAddOnLoaded("FlareUI"))
  if not loaded then return nil end
  local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
  local path = LSM and LSM:Fetch("border", "FlareUI Frames", true)
  return path or "Interface/AddOns/FlareUI/Media/Borders/FlareUI-Frames.tga"
end

function ns.UsingFlare() return ns.FlareBorder() ~= nil and not ns.UsingEUI() end

local frame = CreateFrame("Frame", "XPPlannerFrame", UIParent)
ns.TrackerFrame = frame
frame:SetSize(WIDTH, 30)
frame:SetMovable(true)
frame:SetClampedToScreen(true)
frame:SetFrameLevel(5) -- leaves room for the border frame to sit underneath the text
-- Don't let the game remember this frame's position itself: it would restore it after a reload
-- with its own (centre-based) anchor and override our top-left anchor.
if frame.SetDontSavePosition then frame:SetDontSavePosition(true) end

-- Backdrop: a soft dark panel behind the list so text stays readable.
-- Drawn from a small soft-edged texture (media/SoftBackdrop.tga) cut into nine pieces:
-- rounded, feathered corners, fading edges and a solid middle, so it fades naturally
-- into the world instead of ending in a hard box edge.
local TEX = "Interface\\AddOns\\" .. ns.name .. "\\media\\SoftBackdrop"
local FEATHER = 22                   -- px of soft fade around the edges
-- Solid area around the list. Left/top are wider so the section-header art
-- (which reaches 15px left and 4px up past the list) sits fully on the backdrop.
local PAD_LEFT, PAD_RIGHT, PAD_TOP, PAD_BOTTOM = 18, 6, 7, 4
local MID = { 31.5 / 64, 32.5 / 64 } -- the texture's solid centre column/row
local pieces = {}

local function Piece(l, r, t, b)
  local tex = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
  tex:SetTexture(TEX)
  tex:SetTexCoord(l, r, t, b)
  pieces[#pieces + 1] = tex
  return tex
end

-- inner area = the list plus a little padding; everything else hangs off it
local inner = CreateFrame("Frame", nil, frame)
inner:SetPoint("TOPLEFT", -PAD_LEFT, PAD_TOP)
inner:SetPoint("BOTTOMRIGHT", PAD_RIGHT, -PAD_BOTTOM)

local tl = Piece(0, 0.5, 0, 0.5);         tl:SetSize(FEATHER, FEATHER); tl:SetPoint("BOTTOMRIGHT", inner, "TOPLEFT")
local tr = Piece(0.5, 1, 0, 0.5);         tr:SetSize(FEATHER, FEATHER); tr:SetPoint("BOTTOMLEFT", inner, "TOPRIGHT")
local bl = Piece(0, 0.5, 0.5, 1);         bl:SetSize(FEATHER, FEATHER); bl:SetPoint("TOPRIGHT", inner, "BOTTOMLEFT")
local br = Piece(0.5, 1, 0.5, 1);         br:SetSize(FEATHER, FEATHER); br:SetPoint("TOPLEFT", inner, "BOTTOMRIGHT")
local top = Piece(MID[1], MID[2], 0, 0.5);    top:SetPoint("BOTTOMLEFT", inner, "TOPLEFT");    top:SetPoint("TOPRIGHT", tr, "TOPLEFT")
local bottom = Piece(MID[1], MID[2], 0.5, 1); bottom:SetPoint("TOPLEFT", inner, "BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT", br, "BOTTOMLEFT")
local left = Piece(0, 0.5, MID[1], MID[2]);   left:SetPoint("TOPRIGHT", inner, "TOPLEFT");     left:SetPoint("BOTTOMLEFT", bl, "TOPLEFT")
local right = Piece(0.5, 1, MID[1], MID[2]);  right:SetPoint("TOPLEFT", inner, "TOPRIGHT");    right:SetPoint("BOTTOMRIGHT", br, "TOPRIGHT")
local center = Piece(MID[1], MID[2], MID[1], MID[2]); center:SetAllPoints(inner)

-- Bordered style: a thin brown border around the whole list (FlareUI-style), with the
-- dark background filling it right up to the border, so nothing bleeds past the edge.
local boxed = CreateFrame("Frame", nil, frame, "BackdropTemplate")
ns.TrackerBox = boxed -- the session bar hangs under it
ns.TrackerInner = inner -- the backdrop's solid area (Edit Mode's box covers it when there's no border)
boxed:SetFrameLevel(frame:GetFrameLevel() - 1)
boxed:SetPoint("TOPLEFT", inner, "TOPLEFT", -1, 1)
boxed:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", 1, -1)
boxed:SetBackdrop({
  bgFile = "Interface\\Buttons\\WHITE8X8",
  edgeFile = "Interface\\Buttons\\WHITE8X8",
  edgeSize = 1,
  insets = { left = 1, right = 1, top = 1, bottom = 1 },
})

---------------------------------------------------------------------------
-- Attached under Siobi Minimap (2.3.0, Settings, Tracker: "Attach under Siobi Minimap", on by
-- default with it): the list sits flush under the minimap at its width, in the minimap's own border
-- (the game's player-frame border, made by Siobi Minimap) as one frame: four corners in all (the
-- minimap's top two, the list's bottom two), no line between them (the list starts right at the
-- map's bottom edge), the sides running straight through. While attached the list moves with the minimap (move the minimap in
-- Edit Mode); untick the setting to place it on its own.
---------------------------------------------------------------------------
function ns.AttachTarget()
  -- (3.3.2) with FlareUI or EllesmereUI installed too: whenever Siobi Minimap's map is the one in use
  -- (Siobi Minimap 1.3.0 stands aside while their minimap is on: then there's nothing to attach to)
  if ns.db.attachMinimap == false or not (ns.SiobiLoaded and ns.SiobiLoaded()) then return nil end
  local api = _G.SiobiMinimap
  if type(api) ~= "table" or type(api.GetFrame) ~= "function" then return nil end
  if type(api.IsActive) == "function" then
    local ok, on = pcall(api.IsActive)
    if not (ok and on) then return nil end
  elseif not ns.OwnLook() then return nil end   -- (before 1.3.0: it ran alongside their minimaps)
  if type(api.GetBorder) ~= "function" and type(api.Border) ~= "table" then return nil end
  local f = api.GetFrame()
  if type(f) ~= "table" or not f.GetEffectiveScale then return nil end
  return f, api
end
-- the minimap's units in the list's (they can have different scales)
local function AttachRatio(sf)
  local a, b = sf:GetEffectiveScale(), frame:GetEffectiveScale()
  if not (a and b) or b <= 0 then return 1 end
  return a / b
end
local BOX_L, BOX_T = PAD_LEFT + 3, PAD_TOP + 3     -- the bordered box reaches this far left / up past the list
local BOX_W = PAD_LEFT + PAD_RIGHT + 6              -- ...and this much wider than it
-- (3.2.0 test 2) under Siobi Minimap's frame look (its API 5) the minimap is a map window: no bar of
-- ours under it. The box's top is the map's bottom edge (its divider), only PLATE_TOP above the list,
-- so the first section starts right under it; folded, the box goes and Siobi Minimap's own frame
-- closes (just the map window); the gear and the fold sit on its top border's right, small.
local PLATE_TOP, PLATE_BTN, PLATE_RIGHT = 6, 0.85, 5
-- the minimap's border, as Siobi Minimap describes it: "dialog" (the Game Menu's) or "drawn"
local function SiobiBorder(api)
  local b = type(api.GetBorder) == "function" and api.GetBorder() or api.Border
  if type(b) ~= "table" then return nil end
  if not b.kind then b.kind = "drawn" end   -- (API 1)
  return b
end
local attachPieces, attachNine, attachHolder, attachShared
local function AttachBorder(show, api, r)
  if not show then
    if attachPieces then for _, t in pairs(attachPieces) do t:Hide() end end
    if attachNine then attachNine:Hide() end
    if attachHolder then attachHolder:Hide() end
    return
  end
  -- Siobi Minimap's own border (API 3: the player frame's), made on our box in its units, its top
  -- open (the minimap above is the top; four corners in all)
  if type(api.NewBorder) == "function" then
    if attachPieces then for _, t in pairs(attachPieces) do t:Hide() end end
    if attachNine then attachNine:Hide() end
    if not attachHolder then
      attachHolder = CreateFrame("Frame", "HereaboutsAttachedBorder", boxed)
      local ok, o = pcall(api.NewBorder, attachHolder)
      attachShared = ok and o or nil
    end
    if attachShared then
      attachHolder:SetScale(r)
      attachHolder:ClearAllPoints()
      attachHolder:SetPoint("TOPLEFT", boxed, "TOPLEFT", 0, 0)
      attachHolder:SetPoint("BOTTOMRIGHT", boxed, "BOTTOMRIGHT", 0, 0)
      pcall(attachShared.Layout, attachShared, true, false)
      attachHolder:Show()
      return
    end
  end
  if attachHolder then attachHolder:Hide() end
  local b = SiobiBorder(api)
  if b and b.kind == "dialog" and NineSliceUtil and NineSliceUtil.ApplyLayoutByName then
    if attachPieces then for _, t in pairs(attachPieces) do t:Hide() end end
    if not attachNine then
      attachNine = CreateFrame("Frame", "HereaboutsAttachedBorder", boxed)
      if not pcall(NineSliceUtil.ApplyLayoutByName, attachNine, b.layout or "Dialog") or not attachNine.TopEdge then
        attachNine:Hide(); attachNine = false
      end
    end
    if attachNine then
      local n, o = attachNine, b.outset or 12
      n:SetScale(r)                       -- in the minimap's units, so the art matches it exactly
      n:ClearAllPoints()
      n:SetPoint("TOPLEFT", boxed, "TOPLEFT", -o, o)
      n:SetPoint("BOTTOMRIGHT", boxed, "BOTTOMRIGHT", o, -o)
      -- no top line or top corners (four studs in all; nothing between the map and the list);
      -- the sides run up into the minimap's
      n.TopEdge:Hide(); n.TopLeftCorner:Hide(); n.TopRightCorner:Hide()
      n.LeftEdge:ClearAllPoints(); n.LeftEdge:SetPoint("TOPLEFT", n, "TOPLEFT"); n.LeftEdge:SetPoint("BOTTOMLEFT", n.BottomLeftCorner, "TOPLEFT")
      n.RightEdge:ClearAllPoints(); n.RightEdge:SetPoint("TOPRIGHT", n, "TOPRIGHT"); n.RightEdge:SetPoint("BOTTOMRIGHT", n.BottomRightCorner, "TOPRIGHT")
      n:Show()
      return
    end
  end
  if attachNine then attachNine:Hide() end
  if not b or not b.file then return end
  if not attachPieces then
    attachPieces = {}
    for _, key in ipairs({ "top", "left", "right", "bottom", "bl", "br" }) do
      attachPieces[key] = boxed:CreateTexture(nil, "BORDER")
    end
  end
  local P, C, k, e = attachPieces, b.corner * r, b.k, b.e
  for _, t in pairs(P) do t:SetTexture(b.file); t:ClearAllPoints(); t:Show() end
  -- the top: the minimap's bottom line (drawn over it, the same art in the same place), square ends
  P.top:SetTexCoord(0.5 - e, 0.5 + e, 0, k)
  P.top:SetPoint("TOPLEFT", 0, 0); P.top:SetPoint("TOPRIGHT", 0, 0); P.top:SetHeight(C)
  P.left:SetTexCoord(0, k, 0.5 - e, 0.5 + e)
  P.left:SetPoint("TOPLEFT", 0, 0); P.left:SetPoint("BOTTOMLEFT", 0, C); P.left:SetWidth(C)
  P.right:SetTexCoord(1 - k, 1, 0.5 - e, 0.5 + e)
  P.right:SetPoint("TOPRIGHT", 0, 0); P.right:SetPoint("BOTTOMRIGHT", 0, C); P.right:SetWidth(C)
  P.bl:SetTexCoord(0, k, 1 - k, 1); P.bl:SetSize(C, C); P.bl:SetPoint("BOTTOMLEFT")
  P.br:SetTexCoord(1 - k, 1, 1 - k, 1); P.br:SetSize(C, C); P.br:SetPoint("BOTTOMRIGHT")
  P.bottom:SetTexCoord(0.5 - e, 0.5 + e, 1 - k, 1)
  P.bottom:SetPoint("BOTTOMLEFT", C, 0); P.bottom:SetPoint("BOTTOMRIGHT", -C, 0); P.bottom:SetHeight(C)
end
ns.attached = false
ns.framed = false -- (3.0.0) the list, the top bar and the session rows in one frame (attached, or the bronze frame)
-- attached, the session bars sit inside the frame, under the list: the box's bottom wraps the last
local boxBottom
local boxNudge = 0
-- (3.2.0) the attached list easing open or shut (FoldClick, below): nil, or its move; (test 2) one
-- section easing open or shut (SectionClick): nil, or its move
local fold, sec
local FOLD_TIME = 0.2
local function Ease(t) return 1 - (1 - t) ^ 3 end
-- (3.2.0 test 2) the map window (above): plateOn, the map's bottom edge above our frame's bottom
-- (plateOverlap), whether the list is folded away (shut: no box, Siobi Minimap's frame closed), and
-- how far the box's bottom is lifted while it eases shut past where the frame can't be shorter
local plateOn, plateOverlap, shut, boxLift = false, 0, false, 0
-- (3.1.0) boxNudge: how far the box's bottom is moved down to sit on a whole screen pixel
local function AnchorBox(d)
  boxed:ClearAllPoints()
  boxed:SetPoint("TOPLEFT", inner, "TOPLEFT", -d, d - (plateOn and (BOX_T - PLATE_TOP) or 0))
  if boxBottom and ns.framed and not fold then   -- (3.2.0: while it folds, the box ends with the frame)
    boxed:SetPoint("BOTTOMRIGHT", boxBottom, "BOTTOMRIGHT", d, -(d + PAD_BOTTOM) - boxNudge)
  else
    boxed:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", d, -d - boxNudge + boxLift)
  end
end
-- (3.1.0) the framed box's bottom on a whole screen pixel: between two, its corners' art (a small
-- chamfer, 6 units) was smeared into a bright knot. Called once the list is laid out.
local function SnapBox()
  if fold or sec or not ns.framed or type(GetPhysicalScreenSize) ~= "function" then return end
  local _, ph = GetPhysicalScreenSize()
  local okS, eff = pcall(boxed.GetEffectiveScale, boxed)
  local okB, b = pcall(boxed.GetBottom, boxed)
  if not (ph and ph > 0 and okS and eff and eff > 0 and okB and b) then return end
  local px = 768 / ph / eff                  -- one screen pixel, in the box's units
  local base = b + boxNudge                  -- where the bottom is without our nudge
  local nudge = base - math.floor(base / px + 0.5) * px
  if math.abs(nudge - boxNudge) < 0.001 then return end
  boxNudge = nudge
  AnchorBox(3)
end
ns.SnapBox = SnapBox
function ns.SetBoxBottom(f)
  if boxBottom == f then return end
  boxBottom = f
  if ns.framed then AnchorBox(3) end
end
-- the minimap's Edit Mode size changes its frame's scale: follow it
if type(MinimapCluster) == "table" and type(MinimapCluster.SetEditModeScale) == "function" and hooksecurefunc then
  hooksecurefunc(MinimapCluster, "SetEditModeScale", function()
    if ns.attached and ns.db then ns.PlaceFrame(); ns.Refresh() end
  end)
end

-- The bronze look (3.0.0, Theme.lua): our own look (FlareUI and EllesmereUI draw theirs). (3.0.0
-- test 9: the classic look is gone: the bronze one is Forever's and Classic's both.)
function ns.Framed()
  return ns.db ~= nil and ns.OwnLook() and true or false
end

local function ApplyStyle()
  framedLook = ns.Framed() and true or false
  local p = ns.UsingFlare() and PALETTES.flare or (framedLook and PALETTES.bronze) or PALETTES.blizzard
  local S = ns.UsingEUI()
  if EUIFlat() then -- EllesmereUI Style: white titles, its accent for headings, focus and hover
    local acc = EUIAccent(S)
    p = { title = { 0.95, 0.95, 0.95 }, hover = acc, line = { 0.80, 0.80, 0.80 }, done = { 0.55, 0.55, 0.55 },
      focus = acc, dimTitle = { 0.6, 0.6, 0.6 }, dimLine = { 0.5, 0.5, 0.5 }, header = acc }
  end
  -- fonts: EllesmereUI's in its style (at the tracker's sizes), else the tracker's own
  local ok, path, flag = false
  if S then ok, path, flag = pcall(S.GetFont) end
  local hb, tb, lb = Bases()
  for _, pair in ipairs({ { HEADER_FONT, hb }, { TITLE_FONT, tb }, { LINE_FONT, lb } }) do
    if ok and type(path) == "string" then
      local _, size = pair[2]:GetFont()
      pair[1]:SetFont(path, size or 12, flag or "")
    else
      pair[1]:CopyFontObject(pair[2])
    end
  end
  SizeBar()
  Fill(TITLE_COLOR, p.title); Fill(TITLE_HOVER_COLOR, p.hover); Fill(LINE_COLOR, p.line); Fill(DONE_COLOR, p.done)
  Fill(FOCUS_COLOR, p.focus); Fill(DIM_TITLE, p.dimTitle); Fill(DIM_LINE, p.dimLine); Fill(HEADER_COLOR, p.header)
  Fill(MARK_COLOR, framedLook and ns.UI.BRONZE or p.focus)
  DASH = framedLook and "" or "- "
end

-- the bronze frame round the list standing on its own (3.0.0; attached, AttachBorder draws it)
local ownBorder
local function OwnBorder(show)
  if not show then if ownBorder then ownBorder:SetShown(false) end; return end
  if ownBorder == nil then ownBorder = ns.UI.NewBorder(boxed) or false end
  ns._ownBorder = ownBorder -- (for checks)
  if ownBorder then ownBorder:SetShown(true) end
end

-- (3.3.2 test 2) EllesmereUI's slim bronze line round the list standing on its own (Blizzard Style)
local LookBorder
do
local lookRing
function LookBorder(show)
  if not show then
    if lookRing and lookRing.ring then pcall(EllesmereUI.ForeverBorderShown, lookRing.ring, false) end
    return false
  end
  local E = rawget(_G, "EllesmereUI")
  if type(E) ~= "table" or type(E.ForeverBorder) ~= "function" or type(E.ForeverBorderOK) ~= "function" then return false end
  local okR, can = pcall(E.ForeverBorderOK)
  if not (okR and can) then return false end
  if not lookRing then
    local holder = CreateFrame("Frame", nil, boxed)
    holder:SetAllPoints(boxed)
    local ok, ring = pcall(E.ForeverBorder, holder, "BORDER")
    lookRing = { holder = holder, ring = ok and ring or nil }
    if lookRing.ring then pcall(E.ForeverBorderSeat, lookRing.ring, boxed) end
  end
  if not lookRing.ring then return false end
  pcall(E.ForeverBorderShown, lookRing.ring, true)
  ns._lookRing = lookRing -- (for checks)
  return true
end
end

function ns.ApplyBackdrop()
  ApplyStyle()
  local a = ns.db.bgAlpha or 0
  -- (3.3.2 test 2) under Siobi Minimap first, whatever UI is installed: in its border (your UI's
  -- look, Siobi Minimap 1.3.0) as one frame. (Before, FlareUI's and EllesmereUI's boxes were drawn
  -- first and the list never joined the map.)
  local sf, api = ns.AttachTarget()
  ns.attached = sf ~= nil
  if sf then
    ns.framed = true
    AnchorBox(3)
    local r = AttachRatio(sf)
    -- its background: the look's (Siobi Minimap's GetBorder bg: the Game Menu's dark, EllesmereUI's
    -- dark fill or the tooltip's tile), else the Game Menu's
    local b = SiobiBorder(api)
    local bgd = b and type(b.bg) == "table" and b.bg or nil
    local file = bgd and (bgd.file or (bgd.color and "Interface\\Buttons\\WHITE8X8")) or DIALOG_BG
    boxed:SetBackdrop({ bgFile = file, tile = true, tileSize = 32, insets = { left = 1, right = 1, top = 0, bottom = 1 } })
    for _, t in ipairs(pieces) do t:Hide() end
    local c = bgd and bgd.color or { 1, 1, 1 }
    boxed:SetBackdropColor(c[1], c[2], c[3], a)
    OwnBorder(false); LookBorder(false)
    AttachBorder(true, api, r)
    boxed:SetShown(not shut)
    return
  end
  AttachBorder(false)
  local S = EUIFlat()
  if S then
    -- EllesmereUI Style: its flat panel colour, a thin grey border
    OwnBorder(false); LookBorder(false); ns.framed = false
    for _, t in ipairs(pieces) do t:Hide() end
    boxed:ClearAllPoints()
    boxed:SetPoint("TOPLEFT", inner, "TOPLEFT", -1, 1)
    boxed:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", 1, -1)
    boxed:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1,
      insets = { left = 1, right = 1, top = 1, bottom = 1 } })
    local okP, r, g, b = pcall(S.GetPanelColor)
    if not (okP and r) then r, g, b = 0.07, 0.07, 0.08 end
    boxed:SetBackdropColor(r, g, b, a)
    boxed:SetBackdropBorderColor(0.28, 0.28, 0.28, 1)
    boxed:Show()
    return
  end
  if ns.UsingFlare() then
    -- FlareUI's window: dark dialog background, FlareUI Frames border tinted bronze (16 px edge, 3 px inset)
    OwnBorder(false); LookBorder(false); ns.framed = false
    for _, t in ipairs(pieces) do t:Hide() end
    local edge = ns.FlareBorder()
    boxed:ClearAllPoints()
    boxed:SetPoint("TOPLEFT", inner, "TOPLEFT", -3, 3)
    boxed:SetPoint("BOTTOMRIGHT", inner, "BOTTOMRIGHT", 3, -3)
    boxed:SetBackdrop({ bgFile = DIALOG_BG, edgeFile = edge, tile = false, tileSize = 0, edgeSize = 16,
      insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    boxed:SetBackdropColor(1, 1, 1, a)
    boxed:SetBackdropBorderColor(FLARE_BRONZE[1], FLARE_BRONZE[2], FLARE_BRONZE[3], 1)
    boxed:Show()
    return
  end
  local look = ns.EUILook()
  if look == "blizzard" or look == "classic" then
    -- (3.3.2 test 2) EllesmereUI's Blizzard Style: its slim bronze line (its own ForeverBorder) round
    -- the Game Menu's dark; Classic WoW UI: the tooltip's border and tile
    OwnBorder(false); ns.framed = false
    for _, t in ipairs(pieces) do t:Hide() end
    AnchorBox(3)
    if look == "blizzard" and LookBorder(true) then
      boxed:SetBackdrop({ bgFile = DIALOG_BG, tile = true, tileSize = 32, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
      boxed:SetBackdropColor(1, 1, 1, a)
    else
      LookBorder(false)
      boxed:SetBackdrop({ bgFile = BLIZZ_BG, edgeFile = BLIZZ_EDGE, tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 } })
      boxed:SetBackdropColor(0.09, 0.09, 0.19, a)
      boxed:SetBackdropBorderColor(1, 1, 1, 1)
    end
    boxed:Show()
    return
  end
  LookBorder(false)
  -- (3.0.0) in one frame: the list, the top bar and the session rows (the bronze frame)
  ns.framed = framedLook
  AnchorBox(3)
  -- (3.0.0) the bronze frame: the player frame's border round the Game Menu's dark background (as
  -- under the minimap), no fade
  boxed:SetBackdrop({ bgFile = DIALOG_BG, tile = true, tileSize = 32, insets = { left = 1, right = 1, top = 1, bottom = 1 } })
  for _, t in ipairs(pieces) do t:Hide() end
  boxed:SetBackdropColor(1, 1, 1, a)
  OwnBorder(true)
  boxed:Show()
end

-- The tracker's look, for the session bars under it: which style, its accent, the line font and
-- colours.
function ns.Theme()
  ApplyStyle()
  local S, flare = EUIFlat(), ns.UsingFlare()
  return { flare = flare, eui = S and true or false, framed = ns.framed, title = TITLE_COLOR, line = LINE_COLOR, lineFont = LINE_FONT,
    accent = (S and EUIAccent(S)) or (flare and FLARE_BRONZE) or ns.BLIZZ_BORDER_COLOR }
end

---------------------------------------------------------------------------
-- Scrolling viewport: the list never grows past the max height; extra content scrolls.
-- The viewport reaches a little left/up past the list so the header art isn't clipped.
---------------------------------------------------------------------------
local VIEW_L, VIEW_T = 16, 6
-- (3.2.0) the list's sections and the session rows sit in this frame, the box's size: while the
-- attached list eases open or shut it clips them at the box's moving bottom edge
local clip = CreateFrame("Frame", nil, frame)
clip:SetPoint("TOPLEFT", boxed, "TOPLEFT", 0, 0)
clip:SetPoint("BOTTOMRIGHT", boxed, "BOTTOMRIGHT", 0, 3)
ns.TrackerClip = clip
-- (3.2.0) while it eases, the session rows hang from here: where the open list ends
local sessionAnchor = CreateFrame("Frame", nil, frame)
sessionAnchor:SetHeight(1)
function ns.SessionAnchor() return (fold and sessionAnchor) or inner end
local scroll = CreateFrame("ScrollFrame", nil, clip)
scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", -VIEW_L, VIEW_T)
scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
local content = CreateFrame("Frame", nil, scroll)
content:SetSize(WIDTH + VIEW_L, 1)
scroll:SetScrollChild(content)
-- (3.2.0 test 2) a section's +/- while attached: its rows sit in secClip, whose height eases from
-- their open height to 0 (or back); what follows it (later sections) hangs from rider, which moves
-- with the clip's bottom edge. Outside such a move nothing is in either.
local secClip = CreateFrame("Frame", nil, content)
secClip:SetHeight(1)
secClip:Hide()
local rider = CreateFrame("Frame", nil, content)
rider:SetSize(1, 1)
rider:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)

-- thin scroll indicator on the right edge (only when there's more to see)
local track = frame:CreateTexture(nil, "ARTWORK")
track:SetTexture("Interface\\Buttons\\WHITE8X8")
track:SetWidth(1)
track:Hide()
local thumb = frame:CreateTexture(nil, "OVERLAY")
thumb:SetTexture("Interface\\Buttons\\WHITE8X8")
thumb:Hide()

local maxScroll = 0
local function UpdateThumb()
  if maxScroll <= 0 then thumb:Hide(); track:Hide(); return end
  local viewH = frame:GetHeight()
  if ns.UsingFlare() then
    -- FlareUI's scroll bar: a faint bronze track and a 3 px bronze thumb
    thumb:SetVertexColor(FLARE_BOX[1], FLARE_BOX[2], FLARE_BOX[3], 1); thumb:SetWidth(3)
    track:SetVertexColor(FLARE_BOX[1], FLARE_BOX[2], FLARE_BOX[3], 0.25)
    track:ClearAllPoints(); track:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 3, 0); track:SetHeight(viewH)
    track:Show()
  else
    local c = framedLook and ns.UI.BRONZE or { 0.55, 0.45, 0.3 }
    thumb:SetVertexColor(c[1], c[2], c[3], 0.8); thumb:SetWidth(2)
    track:Hide()
  end
  local h = math.max(12, viewH * viewH / (viewH + maxScroll))
  thumb:SetHeight(h)
  thumb:ClearAllPoints()
  thumb:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 4, -(scroll:GetVerticalScroll() / maxScroll) * (viewH - h))
  thumb:Show()
end

local function ScrollTo(v)
  scroll:SetVerticalScroll(math.max(0, math.min(maxScroll, v)))
  UpdateThumb()
end
scroll:EnableMouseWheel(true)
scroll:SetScript("OnMouseWheel", function(self, delta)
  ScrollTo(self:GetVerticalScroll() - delta * 40)
  if ns.QuestItems and ns.lastItems then ns.QuestItems.Update(ns.lastItems) end -- (the buttons follow their rows)
end)
-- the quest item buttons follow their rows on any scroll, and once more on the next frame (the rows'
-- places on screen can settle a frame after the scroll); one check per frame however much it scrolls
local itemsDue = false
local function ItemsNextFrame()
  if itemsDue then return end
  itemsDue = true
  local function run()
    itemsDue = false
    if ns.QuestItems and ns.lastItems then ns.QuestItems.Update(ns.lastItems) end
  end
  if C_Timer and C_Timer.After then C_Timer.After(0, run) else run() end
end
scroll:SetScript("OnVerticalScroll", function() ItemsNextFrame() end)

---------------------------------------------------------------------------
-- Pools
---------------------------------------------------------------------------
local headers, titles, lines = {}, {}, {}
ns._headers, ns._titles, ns._lines = headers, titles, lines -- (for checks)
ns._focusColor = FOCUS_COLOR
local used = { h = 0, t = 0, l = 0 }

-- a Zone / All button on a heading: the game's red button, sharing the small box's actions
local function ZoneButton(h)
  local z = CreateFrame("Button", nil, h, "UIPanelButtonTemplate")
  z:SetSize(42, 18); z:SetPoint("RIGHT", h.plus, "LEFT", -6, 0)
  z:SetNormalFontObject("GameFontNormalSmall"); z:SetHighlightFontObject("GameFontHighlightSmall")
  for _, s in ipairs({ "OnClick", "OnEnter", "OnLeave" }) do z:SetScript(s, h.zone:GetScript(s)) end
  z.Paint = function() z:SetText((z.key and ns.db[z.key]) and "Zone" or "All") end
  return z
end

local function GetHeader()
  used.h = used.h + 1
  local h = headers[used.h]
  if not h then
    h = CreateFrame("Button", nil, content)
    h:SetSize(WIDTH, 25)
    h.bg = h:CreateTexture(nil, "BACKGROUND")
    h.bg:SetPoint("TOPLEFT", -15, 4); h.bg:SetPoint("BOTTOMRIGHT", 0, -4)
    -- Use the tracker's header art if the client has it; otherwise a soft gradient bar.
    local hasArt = false
    for _, atlas in ipairs({ "UI-QuestTracker-Primary-Objective-Header", "Objective-Header" }) do
      if pcall(h.bg.SetAtlas, h.bg, atlas, false) and h.bg:GetAtlas() then hasArt = true; break end
    end
    if not hasArt then
      h.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
      h.bg:SetGradient("HORIZONTAL", CreateColor(0.2, 0.15, 0, 0.8), CreateColor(0.2, 0.15, 0, 0))
      h.bg:ClearAllPoints(); h.bg:SetPoint("TOPLEFT", -4, 2); h.bg:SetPoint("BOTTOMRIGHT", 0, -2)
    end
    h.text = h:CreateFontString(nil, "OVERLAY")
    h.text:SetFontObject(HEADER_FONT)
    h.text:SetPoint("LEFT", 4, 0)
    h.text:SetTextColor(1, 0.82, 0)
    h.toggle = h:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    h.toggle:SetPoint("RIGHT", -4, 0)
    -- "Zone" / "All": the section's current-zone filter, one click away: h.zone (the damage meter's
    -- box in the bronze look, FlareUI's small bronze box with FlareUI) or EllesmereUI's flat button
    -- (h.euiBtn, made the first time it's needed). (3.0.0 test 9: the classic look's red button is gone.)
    h.zone = CreateFrame("Button", nil, h, "BackdropTemplate")
    h.zone:SetSize(34, 14); h.zone:SetPoint("RIGHT", h.toggle, "LEFT", -8, 0)
    h.zone:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    h.zone.text = h.zone:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h.zone.text:SetPoint("CENTER", 0, 0)
    h.zone:SetScript("OnClick", function(self)
      ns.db[self.key] = not ns.db[self.key]
      if ns.RefreshOptions then ns.RefreshOptions() end
      ns.Refresh()
      if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
    end)
    h.zone:SetScript("OnEnter", function(self)
      self.hover = true; self.Paint()
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      local what = self.key == "dungeonZoneOnly" and "dungeons" or "quests"
      GameTooltip:SetText(ns.db[self.key] and ("Showing " .. what .. " in your zone") or ("Showing " .. what .. " in all zones"), 1, 1, 1)
      GameTooltip:AddLine(ns.db[self.key] and "Click to show all zones." or "Click to show only your current zone.", 0.8, 0.8, 0.8)
      GameTooltip:Show()
    end)
    h.zone:SetScript("OnLeave", function(self) self.hover = false; self.down = false; self.Paint(); GameTooltip:Hide() end)
    h.zone:SetScript("OnMouseDown", function(self) self.down = true; self.Paint() end)
    h.zone:SetScript("OnMouseUp", function(self) self.down = false; self.Paint() end)
    h.zone.Paint = function()
      local z = h.zone
      local on = z.key and ns.db[z.key]
      z.text:SetText(on and "Zone" or "All")
      if framedLook then
        -- (3.0.0 test 8) the bronze look: the damage meter's session box round the gold word (test 6:
        -- the +/-'s drawn look, where the client lacks that art)
        local w = math.ceil(z.text:GetStringWidth() or 22)
        if ns.UI.PaintBox(z, z.text, z.hover, z.down) then
          z:SetBackdropColor(0, 0, 0, 0); z:SetBackdropBorderColor(0, 0, 0, 0)
          z:SetSize(math.max(28, w + 14), 14)
        else
          ns.UI.PaintTextButton(z, z.text, z.hover)
          z:SetSize(math.max(26, w + 10), 13)
        end
        return
      end
      if z.box then z.box:Hide() end
      z:SetSize(34, 14)
      local rim, box = FLARE_BRONZE, FLARE_BOX
      if framedLook then rim, box = ns.UI.BRONZE, ns.UI.BRONZE_DEEP end
      z:SetBackdropColor(box[1], box[2], box[3], on and (z.hover and 0.75 or 0.55) or (z.hover and 0.35 or 0.15))
      z:SetBackdropBorderColor(rim[1], rim[2], rim[3], z.hover and 1 or 0.7)
      if on then z.text:SetTextColor(TITLE_COLOR[1], TITLE_COLOR[2], TITLE_COLOR[3])
      else z.text:SetTextColor(LINE_COLOR[1], LINE_COLOR[2], LINE_COLOR[3]) end
    end
    -- the clean look (default): one bronze line under the heading, fading out to the right
    h.line = h:CreateTexture(nil, "ARTWORK")
    h.line:SetTexture("Interface\\Buttons\\WHITE8X8")
    h.line:SetHeight(1); ns.UI.Crisp(h.line)
    h.line:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 2, 0); h.line:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, 0)
    if h.line.SetGradient and CreateColor then
      h.line:SetGradient("HORIZONTAL", CreateColor(0.86, 0.66, 0.36, 0.9), CreateColor(0.86, 0.66, 0.36, 0))
    else
      h.line:SetVertexColor(0.86, 0.66, 0.36, 0.6)
    end
    -- ...the game's own round +/- for collapsing (lit while the heading is hovered)
    h.plus = h:CreateTexture(nil, "OVERLAY")
    h.plus:SetSize(14, 14); h.plus:SetPoint("RIGHT", -2, 0)
    h.plusHi = h:CreateTexture(nil, "HIGHLIGHT")
    h.plusHi:SetAllPoints(h.plus); h.plusHi:SetBlendMode("ADD")
    -- the bronze frame (3.0.0): a small bronze +/- instead (Theme.lua), lit with the heading
    h.fold = ns.UI.FoldButton(h, 13)
    h.fold:SetPoint("RIGHT", -2, 0)
    h.fold:SetScript("OnClick", function() local f = h:GetScript("OnClick"); if f then f(h) end end)
    -- FlareUI style: a divider line under the heading instead of Blizzard's header art
    h.divider = h:CreateTexture(nil, "ARTWORK")
    h.divider:SetTexture(FLARE_DIVIDER)
    h.divider:SetHeight(8)
    h.divider:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 0, -4)
    h.divider:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", 0, -4)
    h:SetScript("OnEnter", function(self)
      if ns.UsingFlare() then self.toggle:SetTextColor(FLARE_BRONZE[1], FLARE_BRONZE[2], FLARE_BRONZE[3]) end
    end)
    h:SetScript("OnLeave", function(self)
      if ns.UsingFlare() then self.toggle:SetTextColor(FLARE_BOX[1], FLARE_BOX[2], FLARE_BOX[3]) end
    end)
    h:RegisterForDrag("LeftButton")
    -- dragged like Edit Mode's box: snapping, guide lines, attached to what it snaps to (EditMode.lua)
    h:SetScript("OnDragStart", function()
      if ns.db.locked and not (ns.EditMode and ns.EditMode.active) then return end -- locked: no accidental moves
      ns.EditMode.BeginDrag()
    end)
    h:SetScript("OnDragStop", function() ns.EditMode.EndDrag() end)
    headers[used.h] = h
  end
  h:SetWidth(WIDTH)
  -- (the Hereabouts bar shows a button instead of a heading: a reused header gets its heading back)
  h.text:ClearAllPoints(); h.text:SetPoint("LEFT", 4, 0); h.text:Show()
  local flare = ns.UsingFlare()
  local framed = framedLook
  local clean = not flare
  h.bg:SetShown(not flare and not clean)
  h.divider:SetShown(flare)
  h.line:SetShown(clean)
  h.plus:SetShown(clean and not framed); h.plusHi:SetShown(clean and not framed)
  h.fold:SetShown(framed)
  h.toggle:SetShown(not clean)
  h.text:SetTextColor(HEADER_COLOR[1], HEADER_COLOR[2], HEADER_COLOR[3])
  if flare then h.toggle:SetTextColor(FLARE_BOX[1], FLARE_BOX[2], FLARE_BOX[3])
  else h.toggle:SetTextColor(1, 0.82, 0) end
  h:Show()
  return h
end

local function GetTitle()
  used.t = used.t + 1
  local b = titles[used.t]
  if not b then
    b = CreateFrame("Button", nil, content)
    b:SetSize(WIDTH - 10, 16)
    -- right end: a dimmed tag (Quests Nearby's distance), the name shortened to make room
    b.dist = b:CreateFontString(nil, "OVERLAY")
    b.dist:SetFontObject(LINE_FONT)
    b.dist:SetPoint("RIGHT", -2, 0); b.dist:SetJustifyH("RIGHT")
    b.text = b:CreateFontString(nil, "OVERLAY")
    b.text:SetFontObject(TITLE_FONT)
    b.text:SetPoint("LEFT"); b.text:SetPoint("RIGHT", b.dist, "LEFT", -6, 0)
    b.text:SetJustifyH("LEFT"); b.text:SetWordWrap(false)
    b:SetScript("OnEnter", function(self)
      self.text:SetTextColor(unpack(TITLE_HOVER_COLOR))
      if self.spellID and GameTooltip then -- spell tooltip, like What's Training
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        pcall(GameTooltip.SetSpellByID, GameTooltip, self.spellID)
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function(self)
      self.text:SetTextColor(unpack(self.baseColor))
      if self.spellID and GameTooltip then GameTooltip:Hide() end
    end)
    titles[used.t] = b
  end
  b.baseColor = TITLE_COLOR
  b.spellID = nil
  b.dist:SetText("")
  b.dist:SetFontObject(LINE_FONT); b.dist:SetTextColor(unpack(DIM_LINE))
  b.text:SetTextColor(unpack(TITLE_COLOR))
  b:Show()
  return b
end

local lineGlow = {} -- line -> its flash glow (see Soft animations)
local function GetLine()
  used.l = used.l + 1
  local l = lines[used.l]
  if not l then
    l = content:CreateFontString(nil, "OVERLAY")
    l:SetFontObject(LINE_FONT)
    l:SetJustifyH("LEFT")
    lines[used.l] = l
  end
  l:SetWidth(WIDTH - 20) -- (every time: a quest line can be narrower, see AddEntry)
  if lineGlow[l] then lineGlow[l]:Hide() end
  l:Show()
  return l
end

-- Focus mark: a gold bar down the left of the focused quest, with a soft gold glow behind it
-- (light blue for the quest of what you're fighting, in combat).
local marks, usedMarks = {}, 0
local function GetMark(color)
  usedMarks = usedMarks + 1
  local m = marks[usedMarks]
  if not m then
    m = {}
    m.bg = content:CreateTexture(nil, "BACKGROUND", nil, 1)
    m.bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    m.bg:SetGradient("HORIZONTAL", CreateColor(1, 0.82, 0, 0.18), CreateColor(1, 0.82, 0, 0))
    m.bar = content:CreateTexture(nil, "ARTWORK")
    m.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
    m.bar:SetVertexColor(1, 0.82, 0, 0.9)
    m.bar:SetWidth(2)
    marks[usedMarks] = m
  end
  local c = color or MARK_COLOR
  m.bar:SetVertexColor(c[1], c[2], c[3], 0.9)
  m.bg:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], 0.2), CreateColor(c[1], c[2], c[3], 0))
  m.bg:SetAlpha(1); m.bar:SetAlpha(1); m.bar:SetWidth(2); m.bg:SetBlendMode("BLEND")
  m.bg:Show(); m.bar:Show()
  return m
end

---------------------------------------------------------------------------
-- Distance to a quest giver, in yards (the game's distance unit)
---------------------------------------------------------------------------
-- yards from you to a location (Locations.lua), or nil
local Yards = ns.Locations.Yards
local function YardsText(yd)
  if not yd then return nil end
  if yd >= 1000 then return format("%.1fk yd", yd / 1000) end
  return format("%d yd", math.floor(yd / 5 + 0.5) * 5) -- to the nearest 5 yards
end

-- lines showing a distance: refreshed every second while shown, without rebuilding the list
local distLines = {}
local function DistText(d) local t = YardsText(Yards(d.loc)); return d.base .. (t and (" - " .. t) or "") end
local function PaintDist(d)
  if d.tag then d.line:SetText(YardsText(Yards(d.loc)) or "")
  else d.line:SetText(DASH .. DistText(d)) end
end
C_Timer.NewTicker(1, function()
  for _, d in ipairs(distLines) do
    if d.line:IsShown() then PaintDist(d) end
  end
end)

local function ResetPools()
  wipe(distLines)
  -- (3.3.6) every flash glow off: one whose line isn't drawn again stayed lit, frozen, where the line
  -- had been (a gold bar across a heading, seen at login, as objectives' counts come in). A line that
  -- is still flashing gets it back as it's drawn (FlashLine).
  for _, g in pairs(lineGlow) do g:Hide() end
  for _, m in ipairs(marks) do m.bg:Hide(); m.bar:Hide() end
  usedMarks = 0
  for _, h in ipairs(headers) do h:Hide() end
  for _, t in ipairs(titles) do t:Hide() end
  for _, l in ipairs(lines) do l:Hide() end
  used.h, used.t, used.l = 0, 0, 0
end

---------------------------------------------------------------------------
-- Click actions
---------------------------------------------------------------------------
local function OpenQuest(questID)
  if QuestMapFrame_OpenToQuestDetails and pcall(QuestMapFrame_OpenToQuestDetails, questID) then return end
  local idx = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(questID)
  if idx and ShowQuestLog then pcall(ShowQuestLog); if QuestLog_SetSelection then pcall(QuestLog_SetSelection, idx) end end
end

local function Call(fn, ...) if fn then pcall(fn, ...) end end
local function S(name, fallback) return _G[name] or fallback end -- Blizzard's own (localized) menu text

-- Right-click menu: the same entries, text and actions as Blizzard's quest tracker
-- (QuestObjectiveTrackerMixin:OnBlockHeaderClick). Because this list can also show quests
-- you aren't tracking, "Stop Tracking" becomes "Track Quest" for those.
local function ShowQuestMenu(owner, questID)
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    OpenQuest(questID); return
  end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(questID) or "")

    if C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID then
      if C_SuperTrack.GetSuperTrackedQuestID() ~= questID then
        root:CreateButton(S("SUPER_TRACK_QUEST", "Focus Quest"), function() C_SuperTrack.SetSuperTrackedQuestID(questID) end)
      else
        root:CreateButton(S("STOP_SUPER_TRACK_QUEST", "Stop Focusing"), function() C_SuperTrack.SetSuperTrackedQuestID(0) end)
      end
    end

    if QuestUtil and QuestUtil.OpenQuestDetails then
      local showing = QuestUtil.IsShowingQuestDetails and QuestUtil.IsShowingQuestDetails(questID)
      root:CreateButton(showing and S("OBJECTIVES_HIDE_VIEW_IN_QUESTLOG", "Hide Quest Details")
        or S("OBJECTIVES_VIEW_IN_QUESTLOG", "View in Quest Log"), function() QuestUtil.OpenQuestDetails(questID) end)
    end

    root:CreateButton(S("OBJECTIVES_SHOW_QUEST_MAP", "Open Quest Map"), function() OpenQuest(questID) end)
    -- (with Questie: a waypoint to the nearest place left to do, or the turn-in once it's done)
    if ns.Questie.Available() then
      local done = C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID)
      root:CreateButton(done and "Waypoint to the turn-in" or "Waypoint to the nearest objective", function() ns.QuestWaypoint(questID) end)
    end

    local watched = C_QuestLog.GetQuestWatchType and C_QuestLog.GetQuestWatchType(questID) ~= nil
    if watched then
      if not QuestUtil or not QuestUtil.CanRemoveQuestWatch or QuestUtil.CanRemoveQuestWatch() then
        root:CreateButton(S("OBJECTIVES_STOP_TRACKING", "Stop Tracking"), function() C_QuestLog.RemoveQuestWatch(questID) end)
      end
    elseif C_QuestLog.AddQuestWatch then
      root:CreateButton(S("TRACK_QUEST", "Track Quest"), function() C_QuestLog.AddQuestWatch(questID) end)
    end

    if C_QuestLog.IsPushableQuest and C_QuestLog.IsPushableQuest(questID) and IsInGroup() then
      root:CreateButton(S("SHARE_QUEST", "Share Quest"), function()
        if QuestUtil and QuestUtil.ShareQuest then QuestUtil.ShareQuest(questID)
        else Call(C_QuestLog.SetSelectedQuest, questID); Call(QuestLogPushQuest) end
      end)
    end

    root:CreateButton(S("ABANDON_QUEST_ABBREV", "Abandon"), function()
      if QuestMapQuestOptions_AbandonQuest then QuestMapQuestOptions_AbandonQuest(questID)
      else
        Call(C_QuestLog.SetSelectedQuest, questID); Call(C_QuestLog.SetAbandonQuest)
        Call(StaticPopup_Show, "ABANDON_QUEST", C_QuestLog.GetTitleForQuestID(questID))
      end
    end)
  end)
end

-- An active quest's places still to visit (1.10.0): its objectives not yet done (by name, against
-- the quest log's finished lines), or its turn-in once it's complete; as locations
function ns.QuestPlaces(questID)
  local done = C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID)
  local list = ns.Locations.Filter(ns.Questie.QuestLocations(questID), done and { turnin = true } or { objective = true })
  if done then return list, true end
  local finished = {}
  local objs = C_QuestLog.GetQuestObjectives and C_QuestLog.GetQuestObjectives(questID)
  for _, o in ipairs(type(objs) == "table" and objs or {}) do
    if o.finished and type(o.text) == "string" then finished[ns.ObjectiveKey(o.text)] = true end
  end
  local todo = {}
  for _, l in ipairs(list) do if not ns.ObjectiveMatches(l.name, finished) then todo[#todo + 1] = l end end
  return todo, false
end
function ns.QuestWaypoint(questID)
  local list, done = ns.QuestPlaces(questID)
  local loc = ns.Locations.Nearest(list, nil, C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player"))
  if not loc then ns.Print(done and "the turn-in's place isn't known." or "no place known for what's left to do."); return end
  if ns.SetWaypoint(loc, loc.label) then ns.Print(format("waypoint set: %s (%.1f, %.1f)", loc.label, loc.x * 100, loc.y * 100)) end
end

-- Left/right click on an active quest, like Blizzard's tracker:
-- shift-click links it in chat, left-click opens it, right-click shows the menu.
---------------------------------------------------------------------------
-- Quests to Pick Up: right-click menu (Show on Map / Ignore Quest)
---------------------------------------------------------------------------
-- Put a waypoint on the quest giver: the game's own map pin (and TomTom's arrow if installed),
-- then open the world map there.
function ns.SetWaypoint(loc, title)
  if not loc then return false end
  local placed = false
  if C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
    local can = not C_Map.CanSetUserWaypointOnMap or C_Map.CanSetUserWaypointOnMap(loc.map)
    if can and pcall(C_Map.SetUserWaypoint, UiMapPoint.CreateFromCoordinates(loc.map, loc.x, loc.y)) then
      placed = true
      if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
        pcall(C_SuperTrack.SetSuperTrackedUserWaypoint, true)
      end
    end
  end
  -- TomTom: one arrow at a time from Hereabouts (1.9.0: the previous one is taken off first; before,
  -- every Show on Map added another)
  if type(TomTom) == "table" and type(TomTom.AddWaypoint) == "function" then
    if ns.tomtomWaypoint and type(TomTom.RemoveWaypoint) == "function" then pcall(TomTom.RemoveWaypoint, TomTom, ns.tomtomWaypoint) end
    local ok, uid = pcall(TomTom.AddWaypoint, TomTom, loc.map, loc.x, loc.y, { title = title, from = "Hereabouts" })
    if ok then placed = true; ns.tomtomWaypoint = uid end
  end
  if OpenWorldMap then pcall(OpenWorldMap, loc.map)
  elseif WorldMapFrame and WorldMapFrame.SetMapID then
    if not WorldMapFrame:IsShown() and ToggleWorldMap then pcall(ToggleWorldMap) end
    pcall(WorldMapFrame.SetMapID, WorldMapFrame, loc.map)
  end
  return placed
end

-- open the map on a quest giver and put a waypoint there (and TomTom's arrow if installed)
-- low level (grey) for you? the game's own flag for the quest when it has one, else its level rule
local function IsLowLevel(q)
  local id = q.id or q.questID
  if C_QuestLog and C_QuestLog.IsQuestTrivial and id then
    local ok, v = pcall(C_QuestLog.IsQuestTrivial, id)
    if ok and type(v) == "boolean" then return v end
  end
  return ns.IsTrivial(q.level)
end

local function ShowPickupOnMap(q)
  local loc = q.loc or ns.Questie.Location(q.id)
  -- (an item-started quest: the waypoint names the item and who drops it)
  local who = (loc and loc.kind == "itemsource" and loc.label) or q.starter or q.name
  if not loc then ns.Print("no location known for " .. (q.name or "this quest") .. ".")
  elseif ns.SetWaypoint(loc, who) then ns.Print(format("waypoint set: %s (%.1f, %.1f)", who, loc.x * 100, loc.y * 100))
  else ns.Print("couldn't place a waypoint on that map.") end
end

local function ShowPickupMenu(owner, q)
  local function showOnMap() ShowPickupOnMap(q) end
  local function ignore()
    ns.IgnoreQuest(q.id, q.name, q.level)
    ns.Print((q.name or "Quest") .. " ignored. Manage ignored quests in /hab.")
  end
  if not (MenuUtil and MenuUtil.CreateContextMenu) then showOnMap(); return end
  MenuUtil.CreateContextMenu(owner, function(_, root)
    root:CreateTitle(q.name or "")
    root:CreateButton("Show on Map", showOnMap)
    root:CreateButton("Ignore Quest", ignore)
  end)
end

local function ActiveQuestClick(self, button, questID)
  if ChatFrameUtil and ChatFrameUtil.TryInsertQuestLinkForQuestID
    and ChatFrameUtil.TryInsertQuestLinkForQuestID(questID) then return end
  if button == "RightButton" then ShowQuestMenu(self, questID) else OpenQuest(questID) end
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------
local y
-- (3.2.0 test 2) where rows go: content, or while a section moves, its rows in secClip and what
-- follows on rider (offsets as on content: rider is where the open layout's top would be)
local placeParent, placeBase = content, content
local function Parent(r, p) if r.SetParent and r:GetParent() ~= p then r:SetParent(p) end end
local function Place(region, x, gap)
  Parent(region, placeParent)
  region:ClearAllPoints()
  region:SetPoint("TOPLEFT", placeBase, "TOPLEFT", x + VIEW_L, -(y + VIEW_T))
  y = y + region:GetHeight() + (gap or 0)
end


-- style: nil, or { focused = true } / { dim = true }
---------------------------------------------------------------------------
-- Soft animations: an objective that progressed flashes (its count lights up, a soft gold glow behind
-- it), and a quest that becomes your combat quest fades its light blue mark in (and out after).
-- Keyed by quest, not by line: lines are pooled and re-dealt on every render, so each render tells
-- the running animations which line or mark is theirs now.
---------------------------------------------------------------------------
local FLASH_TIME, FADE_TIME, ALERT_TIME = 0.9, 0.35, 1.4 -- (alert: the combat mark arriving, made to be noticed)
local ALERT_COLOR = { 0.8, 0.97, 1 }
local FLASH_COLOR = { 1, 0.95, 0.55 }
local anims = {}      -- key -> start time (flash: "f:quest:objective", fade in: "c:quest", fade out: "u:quest")
local targets = {}    -- key -> what this render drew for it
local prevObj, prevCombat = {}, {}
local animDriver = CreateFrame("Frame")
animDriver:Hide()

local function Mix(a, b, t) return a + (b - a) * t end
local function Hex(c) return format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5)) end

-- the soft glow behind a line (gold for progress, light blue for combat)
local function Glow(l, r, g, b)
  local t = lineGlow[l]
  if not t then
    t = content:CreateTexture(nil, "BACKGROUND", nil, 2)
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    lineGlow[l] = t
  end
  t:SetGradient("HORIZONTAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))
  Parent(t, l.GetParent and l:GetParent() or content)   -- (3.2.0 test 2: clipped with its line)
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", l, "TOPLEFT", -6, 1)
  t:SetPoint("BOTTOMRIGHT", l, "BOTTOMRIGHT", 0, -1)
  return t
end

local function Paint(key, p)
  local tg = targets[key]
  if not tg then return end
  if tg.line then -- objective flash: up quickly, then eases back
    local k = p < 0.15 and p / 0.15 or (1 - (p - 0.15) / 0.85) ^ 2
    if p >= 1 then k = 0 end
    local b, c = tg.base, {}
    for i = 1, 3 do c[i] = Mix(b[i], FLASH_COLOR[i], k) end
    if tg.num then -- just the count lights up
      tg.line:SetText(k > 0 and (DASH .. tg.pre .. "|cff" .. Hex(c) .. tg.num .. "|r" .. tg.post) or (DASH .. tg.text))
    else
      tg.line:SetTextColor(c[1], c[2], c[3])
    end
    local g = Glow(tg.line, 1, 0.85, 0.3)
    g:SetBlendMode("BLEND")
    if k > 0 then g:SetAlpha(0.35 * k); g:Show() else g:Hide() end
  elseif tg.mark then -- combat mark: arrives with a bright pulse (twice, settling), fades out after
    p = math.min(p, 1)
    local m, k = tg.mark, 0
    local e
    if tg.out then
      e = (1 - p) ^ 2
    else
      e = 1 - (1 - math.min(p / 0.15, 1)) ^ 2 -- (in quickly)
      local q
      -- (flare, held a moment at full, then a second pulse and settle)
      if p < 0.06 then k = p / 0.06
      elseif p < 0.2 then k = 1
      else q = (p - 0.2) / 0.8; k = (1 - q) ^ 1.5 * (0.55 + 0.45 * math.cos(q * 4 * math.pi)) end
      if p >= 1 then k = 0 end
    end
    local c = {}
    for i = 1, 3 do c[i] = Mix(tg.from and tg.from[i] or COMBAT_COLOR[i], COMBAT_COLOR[i], tg.from and e or 1) end
    m.bar:SetVertexColor(Mix(c[1], 1, k), Mix(c[2], 1, k), Mix(c[3], 1, k), Mix(0.9, 1, k)) -- (white at the peak)
    m.bar:SetWidth(2 + 4 * k)
    m.bg:SetBlendMode(k > 0 and "ADD" or "BLEND") -- (added light: it glows, rather than tints)
    m.bg:SetGradient("HORIZONTAL", CreateColor(c[1], c[2], c[3], 0.2 + 0.8 * k), CreateColor(c[1], c[2], c[3], 0.35 * k))
    if not tg.from then -- (the focused quest: gold to light blue and back, rather than a fade)
      m.bar:SetAlpha(e); m.bg:SetAlpha(e)
      if tg.out and p >= 1 then m.bar:Hide(); m.bg:Hide() end
    end
    for _, l in ipairs(tg.lines or {}) do -- the lit objective lights up bright, then settles to its light blue
      local lc = {}
      for i = 1, 3 do lc[i] = Mix(Mix(LINE_COLOR[i], COMBAT_COLOR[i], e), ALERT_COLOR[i], k * 0.6) end -- (softer than the mark)
      l:SetTextColor(lc[1], lc[2], lc[3])
      local g = Glow(l, COMBAT_COLOR[1], COMBAT_COLOR[2], COMBAT_COLOR[3])
      g:SetBlendMode(k > 0 and "ADD" or "BLEND")
      if k > 0 then g:SetAlpha(0.5 * k); g:Show() else g:Hide() end
    end
    if tg.title then -- the quest's name flashes too
      local b = tg.title.baseColor
      tg.title.text:SetTextColor(Mix(b[1], ALERT_COLOR[1], k), Mix(b[2], ALERT_COLOR[2], k), Mix(b[3], ALERT_COLOR[3], k))
    end
  end
end

animDriver:SetScript("OnUpdate", function(self)
  local now, any = GetTime(), false
  for key, start in pairs(anims) do
    local kind = key:sub(1, 1)
    local p = (now - start) / (kind == "f" and FLASH_TIME or kind == "c" and ALERT_TIME or FADE_TIME)
    Paint(key, math.min(p, 1))
    if p >= 1 then anims[key] = nil; targets[key] = nil else any = true end
  end
  if not any then self:Hide() end
end)

local function Animate(key)
  if not ns.db.animations then return end
  anims[key] = GetTime()
  animDriver:Show()
end

-- Before a render: what changed since the last one starts its animation.
local function DiffQuests(quests)
  wipe(targets)
  local combat = {}
  for _, q in ipairs(quests or {}) do
    local id = q.questID
    for i, o in ipairs(q.objectives or {}) do
      local k = id .. ":" .. i
      if prevObj[k] and o.text and prevObj[k] ~= o.text then Animate("f:" .. k) end
      prevObj[k] = o.text
    end
    local done = q.complete and true or false
    if prevObj[id .. ":c"] == false and done then Animate("f:" .. id .. ":c") end
    prevObj[id .. ":c"] = done
    if q.combat then
      combat[id] = true
      if not prevCombat[id] then anims["u:" .. id] = nil; Animate("c:" .. id) end
    end
  end
  for id in pairs(prevCombat) do
    if not combat[id] then anims["c:" .. id] = nil; Animate("u:" .. id) end
  end
  prevCombat = combat
end

-- During a render: this line is the objective `key`; if it's flashing, take the line over.
local function FlashLine(key, l, text, base)
  if not anims[key] then return end
  local pre, num, post = text:match("^(.-)(%d+%s*/%s*%d+)(.*)$")
  if not num then pre, num, post = text:match("^(.-)(%d+%%)(.*)$") end
  targets[key] = { line = l, text = text, base = base, pre = pre, num = num, post = post }
  Paint(key, (GetTime() - anims[key]) / FLASH_TIME)
end

local function AddEntry(title, level, sub, onClick, style)
  local startY = y
  local lit -- (objectives lit for combat: they ease in with the mark)
  local t = GetTitle()
  local indent = style and style.indent or 0 -- (room for a quest item button, see QuestItems.lua)
  t:SetWidth(WIDTH - 10 - indent) -- (as wide as before less the room, so long titles still end at the edge)
  local lvl = level and format("[%d] ", level) or ""
  if framedLook and level then
    -- (3.0.0) the bronze frame: the level without brackets, in the game's colour for a quest of that
    -- level (a spell's level: dimmed, it isn't a quest's difficulty)
    local hex = not (style and style.spellID) and ns.UI.LevelHex(level)
    if not hex then local c = DIM_LINE; hex = format("%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255)) end
    lvl = format("|cff%s%d|r  ", hex, level)
  end
  t.text:SetText(lvl .. (title or "?"))
  t.spellID = style and style.spellID or nil
  if style and style.loc then -- distance to the quest giver, at the right end of the name row
    local d = { line = t.dist, loc = style.loc, tag = true }
    distLines[#distLines + 1] = d
    PaintDist(d)
  end
  if style and style.focused then t.baseColor = FOCUS_COLOR
  elseif style and style.gray then t.baseColor = GRAY_TITLE   -- (3.0.1: before dim: a dungeon you're past is both)
  elseif style and style.dim then t.baseColor = DIM_TITLE
  elseif style and style.done then t.baseColor = DONE_TITLE
  elseif style and style.high then t.baseColor = HIGH_TITLE
  elseif style and style.color then t.baseColor = style.color end -- (3.1.0: a Progression chain's own colour)
  t.text:SetTextColor(unpack(t.baseColor))
  t:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  t:SetScript("OnClick", onClick)
  Place(t, 10 + indent, 0)
  t.last = t   -- the entry's last row (its title, or its last line): a quest item button centres on the whole entry
  for _, s in ipairs(sub) do
    local l = GetLine()
    l:SetWidth(WIDTH - (framedLook and 24 or 20) - indent)
    if s.loc then -- this line also shows how far away the quest giver is
      local d = { line = l, base = s.text, loc = s.loc }
      distLines[#distLines + 1] = d
      l:SetText(DASH .. DistText(d))
    else
      l:SetText(DASH .. s.text)
    end
    local c = s.done and DONE_COLOR or (s.color or LINE_COLOR)
    if style and style.dim and not s.color then c = DIM_LINE end
    l:SetTextColor(unpack(c))
    l:SetHeight(l:GetStringHeight())
    Place(l, (framedLook and 24 or 20) + indent + (s.indent or 0) * 10, 1)
    t.last = l
    if s.flashKey and not s.loc then FlashLine(s.flashKey, l, s.text, c) end
    if s.lit then lit = lit or {}; lit[#lit + 1] = l end
  end
  local fadeKey = style and style.fadeKey
  local out = fadeKey and fadeKey:sub(1, 1) == "u"
  if style and (style.focused or style.combat or out) then
    local m = GetMark((style.combat or out) and COMBAT_COLOR or nil) -- (what you're fighting: light blue, over the focus gold)
    local top, h = startY + VIEW_T - 2, (y - startY) + 4
    Parent(m.bar, placeParent); Parent(m.bg, placeParent)
    m.bar:ClearAllPoints(); m.bar:SetPoint("TOPLEFT", placeBase, "TOPLEFT", VIEW_L + 4, -top); m.bar:SetHeight(h)
    m.bg:ClearAllPoints(); m.bg:SetPoint("TOPLEFT", placeBase, "TOPLEFT", VIEW_L + 4, -top)
    m.bg:SetSize(WIDTH - 8, h)
    if fadeKey then
      targets[fadeKey] = { mark = m, out = out, from = style.focused and MARK_COLOR or nil, lines = not out and lit or nil,
        title = not out and t or nil }
      Paint(fadeKey, (GetTime() - anims[fadeKey]) / (out and FADE_TIME or ALERT_TIME))
    end
  end
  y = y + 6
  return t
end

local function AddNote(text)
  local l = GetLine()
  l:SetText(text); l:SetTextColor(unpack(DIM_LINE))
  l:SetHeight(l:GetStringHeight())
  Place(l, 10, 6)
end

local shownSomething = false
-- zoneKey: the setting for this section's current-zone filter (adds the Zone / All switch)
-- a section the settings hide right now (in a dungeon / in combat)
local function SectionHidden(key)
  local db = ns.db
  if db.hideInInstance and db.hideInInstance[key] and IsInInstance and IsInInstance() then return true end
  if db.hideInCombat and db.hideInCombat[key] and UnitAffectingCombat and UnitAffectingCombat("player") then return true end
  return false
end
ns.SectionHidden = SectionHidden

-- With Siobi Minimap (2.3.0): a "Hereabouts" bar as the list's top row, its -/+ collapsing the
-- whole list to just that bar: a slim strip, under the minimap when the list sits there. Settings,
-- Tracker: "Collapsible bar with Siobi Minimap" (on by default) turns it off.
function ns.SiobiLoaded()
  local f = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  local ok, v = pcall(f or function() return false end, "SiobiMinimap")
  return ok and v and true or false
end
-- only between our own addons: FlareUI and EllesmereUI bring their own minimaps, so neither the bar
-- nor attaching applies while one of them is styling the list
-- (3.3.2 test 2) also EllesmereUI's WoW Forever look: our bronze is Forever's
function ns.OwnLook() return not ns.UsingFlare() and (not ns.UsingEUI() or ns.EUILook() == "forever") end
-- the bar shows in the bronze look and under Siobi Minimap (3.0.0; before: only under Siobi Minimap)
function ns.SiobiBar() return ns.db.siobiBar ~= false and (ns.Framed() or ns.AttachTarget() ~= nil) end
function ns.Collapsed() return ns.SiobiBar() and ns.db.collapsed and true or false end
function ns.HeaderCount() return used.h end

-- our addons (each one's settings tab: CalifaxOPAddons, Suite.lua), in the tabs' order: named in the
-- settings button's tooltip (not the Changelogs tab)
local function SuiteEntries()
  local reg = _G.CalifaxOPAddons
  local list = {}
  if type(reg) ~= "table" then return list end
  for _, e in ipairs(reg) do if type(e) == "table" and e.icon and e.window then list[#list + 1] = e end end
  table.sort(list, function(a, b) return (a.order or 99) < (b.order or 99) end)
  return list
end

-- the row reaches 14 into the list's left padding (headings' art reaches 15)
local BAR_L, BAR_GAP = 14, 8
-- The bar's row is pinned at the list's top (2.3.1): a frame on the list itself, not in its scrolling
-- part, which starts below it; so the buttons stay put while the quests scroll under them.
local PIN_H, PIN_GAP = 25, 4
-- (3.1.0) open, the line under the bar sits where the folded box's bottom border is (the box reaches
-- FOLD_PAD under the row, then PAD_BOTTOM, then 3 to its edge, whose line is 2 inside), so the list
-- starts just where the folded box ends instead of jumping up into the row
local FOLD_PAD = 4
local RULE_DROP = FOLD_PAD + PAD_BOTTOM + 3 - 2
-- (3.2.0 test 2) under Siobi Minimap's frame look the bar takes no room: the zone is the map's title
-- and the gear and the fold sit on its top border (PlateButtons)
local pinH, foldPad, ruleDrop, pinGap = PIN_H, FOLD_PAD, RULE_DROP, PIN_GAP
local function BarMetrics(plate)
  if plate then pinH, foldPad, ruleDrop, pinGap = 0, 0, 0, 0
  else pinH, foldPad, pinGap = PIN_H, FOLD_PAD, PIN_GAP; ruleDrop = foldPad + PAD_BOTTOM + 3 - 2 end
end
-- Siobi Minimap's look: "frame" or "header" (before its API 5: "header")
function ns.SiobiLook()
  local api = _G.SiobiMinimap
  if type(api) ~= "table" or type(api.GetLook) ~= "function" then return "header" end
  local ok, v = pcall(api.GetLook)
  return (ok and v == "frame") and "frame" or "header"
end
local pin
local function Pin()
  if pin then return pin end
  pin = CreateFrame("Button", "HereaboutsBar", frame)
  pin:SetHeight(PIN_H)
  pin:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
  pin:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
  pin:SetFrameLevel(frame:GetFrameLevel() + 10)
  return pin
end

-- (3.0.0) the zone you're in, for the bar: the minimap's zone text (a subzone where you are in one).
-- Under Siobi Minimap (1.1.0+) the bar names it instead of the minimap (ns.SiobiZone).
local function ZoneLabel()
  local z = (GetMinimapZoneText and GetMinimapZoneText()) or (GetRealZoneText and GetRealZoneText()) or ""
  return z
end

-- (3.2.0 test 2) the gear and the fold: on the bar's right. Under Siobi Minimap's frame look (test 3)
-- the fold sits in the minimap's bottom row (after its clock and calendar), on the slot it gives us
-- (SetFoldSlot), scaled to it; the gear small on its top border's right, as the Zone Map's close
-- button sits on its frame. Without the slot (an older Siobi Minimap) the fold sits beside the gear.
-- (test 4) the gear likewise on a slot inside the minimap's top-right corner (SetGearSlot). (One
-- table: the file's main chunk is near Lua 5.1's 200 locals.)
local Slot = {}
function Slot.Release(h)
  local api = _G.SiobiMinimap
  local ok = type(api) == "table"
  if Slot.fold and ok and type(api.SetFoldSlot) == "function" then pcall(api.SetFoldSlot, false) end
  if Slot.gear and ok and type(api.SetGearSlot) == "function" then pcall(api.SetGearSlot, false) end
  Slot.fold, Slot.gear = nil, nil
  Slot.Home(h)
end
-- off the slots: its own look, strata and level again
function Slot.Home(h)
  h = h or ns.topBar
  if not h then return end
  for _, b in ipairs({ h.fold, h.gear }) do
    if b and b.homeStrata ~= nil then
      if b.homeStrata then b:SetFrameStrata(b.homeStrata) end
      if b.homeLevel then b:SetFrameLevel(b.homeLevel) end
      b.homeStrata, b.homeLevel = nil, nil
    end
  end
  if h.fold and h.fold.bare then ns.UI.FoldBare(h.fold, false) end
end
-- a button on a slot of the minimap's: its height the slot's on screen, on its middle
function Slot.Put(b, slot, fold)
  -- (test 5) in the slot's strata, over it (Siobi Minimap lifts its chrome above the map's icons)
  if b.homeStrata == nil then b.homeStrata, b.homeLevel = b:GetFrameStrata() or false, b:GetFrameLevel() end
  if slot.GetFrameStrata and slot:GetFrameStrata() then b:SetFrameStrata(slot:GetFrameStrata()) end
  b:SetFrameLevel((slot:GetFrameLevel() or 0) + 2)
  if fold then ns.UI.FoldBare(b, slot.siobiBezel) end
  b:SetScale(1)
  local h = b:GetHeight() or 18
  local pe = b:GetEffectiveScale()
  local want = (slot:GetHeight() or 18) * slot:GetEffectiveScale()
  if h > 0 and pe and pe > 0 then b:SetScale(want / (h * pe)) end
  b:ClearAllPoints()
  b:SetPoint("CENTER", slot, "CENTER", 0, 0)
end
function Slot.Ask(api, fn)
  if type(api[fn]) ~= "function" then return nil end
  local ok, v = pcall(api[fn], true)
  return ok and type(v) == "table" and v.GetEffectiveScale and v or nil
end
local function PlateButtons(h, plate)
  local sf = plate and ns.AttachTarget()
  if not sf then
    Slot.Release(h)
    h.fold:SetScale(1); h.gear:SetScale(1)
    h.fold:ClearAllPoints(); h.fold:SetPoint("RIGHT", h, "RIGHT", -2, 0)
    h.gear:ClearAllPoints(); h.gear:SetPoint("RIGHT", h.fold, "LEFT", -6, h.gear.yNudge or 0)
    h.onBorder = nil
    return
  end
  local api = _G.SiobiMinimap
  Slot.fold = Slot.Ask(api, "SetFoldSlot")
  Slot.gear = Slot.Ask(api, "SetGearSlot")
  local foldSlot, gearSlot = Slot.fold, Slot.gear
  if gearSlot then Slot.Put(h.gear, gearSlot) end
  if foldSlot then Slot.Put(h.fold, foldSlot, true) end
  if not foldSlot and h.fold.bare then ns.UI.FoldBare(h.fold, false) end
  if not (gearSlot and foldSlot) then
    -- (an older Siobi Minimap, no slots: small on its top border's right, the fold at the corner)
    local b = SiobiBorder(api)
    local line = (b and b.line) or 3.5
    local se = sf:GetEffectiveScale()
    local function k(btn)
      local e = btn:GetEffectiveScale()
      return (se and e and e > 0) and se / e or 1                     -- the minimap's units in the button's
    end
    local corner = h.gear
    if not foldSlot then
      corner = h.fold
      h.fold:SetScale(PLATE_BTN)
      local kf = k(h.fold)
      h.fold:ClearAllPoints()
      h.fold:SetPoint("CENTER", sf, "TOPRIGHT", -(PLATE_RIGHT + (h.fold:GetWidth() or 17) / kf / 2) * kf, -(line / 2) * kf)
    end
    if not gearSlot then
      h.gear:SetScale(PLATE_BTN)
      h.gear:ClearAllPoints()
      if corner == h.fold then
        h.gear:SetPoint("RIGHT", h.fold, "LEFT", -3, h.gear.yNudge or 0)
      else
        local kg = k(h.gear)
        h.gear:SetPoint("CENTER", sf, "TOPRIGHT", -(PLATE_RIGHT + (h.gear:GetWidth() or 16) / kg / 2) * kg, -(line / 2) * kg)
      end
    end
  end
  h.onBorder = true
end

local function TopBar(plate)
  local h = Pin()
  local collapsed = ns.db.collapsed and true or false
  -- (3.2.0) while the attached list eases, the bar shows where it's going
  local open = not collapsed
  if fold then open = not fold.closing end
  h.plate = plate and true or false
  -- the row (3.0.0): your zone on the left (a step larger than the headings), one settings button
  -- on the right, then a bronze +/- folding the whole list into the bar; a bronze
  -- line under it. Clicking the bar folds it too.
  if not h.zoneText then
    h.zoneText = h:CreateFontString(nil, "OVERLAY")
    h.zoneText:SetFontObject(BAR_FONT)
    h.zoneText:SetJustifyH("LEFT"); h.zoneText:SetWordWrap(false)
    h.fold = ns.UI.FoldButton(h, 13)
    h.fold:SetPoint("RIGHT", h, "RIGHT", -2, 0)
    h.rule = h:CreateTexture(nil, "ARTWORK")
    h.rule:SetTexture("Interface\\Buttons\\WHITE8X8")
    h.rule:SetHeight(1)
    -- (3.1.0) as far in from the box's right edge as from its left: the box reaches PAD_LEFT past
    -- the list on the left but only PAD_RIGHT on the right
    h.rule:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 2, -RULE_DROP)
    h.rule:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -(PAD_LEFT + 2 - PAD_RIGHT), -RULE_DROP)
    local function tip(self)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText("Hereabouts", 1, 1, 1)
      local folded = ns.db.collapsed
      if fold then folded = fold.closing end
      GameTooltip:AddLine(folded and "Click to open the list."
        or (h.plate and "Click to fold the list away under the minimap." or "Click to fold the list into this bar."), 0.8, 0.8, 0.8)
      GameTooltip:Show()
    end
    h:SetScript("OnEnter", tip)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    h.fold.OnHover = function(self, on) if on then tip(self) else GameTooltip:Hide() end end
    h.gear = ns.UI.GearButton(h, 16)   -- (22 with the damage meter's settings art)
    h.gear:SetPoint("RIGHT", h.fold, "LEFT", -6, h.gear.yNudge or 0)
    h.gear:SetScript("OnClick", function() GameTooltip:Hide(); if ns.OpenOptions then ns.OpenOptions() end end)
    h.gear:SetScript("OnEnter", function(self)
      self.Paint(true)
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetText("Settings", 1, 1, 1)
      local names = {}
      for _, e in ipairs(SuiteEntries()) do names[#names + 1] = e.name end
      GameTooltip:AddLine(#names > 1 and ("Hereabouts and our other addons, as tabs at the top: " .. table.concat(names, ", ") .. ".")
        or "Hereabouts' settings.", 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    h.gear:SetScript("OnLeave", function(self) self.Paint(false); GameTooltip:Hide() end)
    ns.UI.Crisp(h.rule)
  end
  local B = ns.UI.BRONZE
  h:SetHeight(math.max(pinH, 1))
  h:EnableMouse(not plate)
  h.zoneText:SetShown(not plate)
  h.rule:ClearAllPoints()
  h.rule:SetPoint("BOTTOMLEFT", h, "BOTTOMLEFT", 2, -ruleDrop)
  h.rule:SetPoint("BOTTOMRIGHT", h, "BOTTOMRIGHT", -(PAD_LEFT + 2 - PAD_RIGHT), -ruleDrop)
  h.rule:SetVertexColor(B[1], B[2], B[3], 0.55)
  -- (folding, it stays until the box's edge reaches it; 3.2.0 test 7: attached, never: the minimap's band is the one seam)
  h.rule:SetShown(not collapsed and not plate and not ns.attached)
  local Z = ns.UI.ZONE
  h.zoneText:SetFontObject(BAR_FONT)
  h.zoneText:SetTextColor(Z[1], Z[2], Z[3])
  h.zoneText:SetText(ZoneLabel())
  h.fold.SetOpen(open)
  -- one settings button (3.0.0 test 2: the round button per addon crowded the zone name out): the
  -- settings window, whose tabs are all our addons; the zone name takes the rest of the row
  local rowW = WIDTH + BAR_L - 2                       -- from 14 into the padding to 2 short of the right
  local foldW = (h.fold.kind == "atlas" and 17 or 13) + 6
  local gearW = (h.gear.art == "settings" and 22 or 16) + BAR_GAP
  h.labelW = rowW - foldW - gearW
  h.zoneText:ClearAllPoints()
  h.zoneText:SetPoint("LEFT", h, "LEFT", 4, 0)   -- (in line with the headings)
  h.zoneText:SetWidth(math.max(40, h.labelW - BAR_L - 4))
  local function Toggle()
    GameTooltip:Hide()
    if ns.FoldClick and ns.FoldClick() then return end   -- (3.2.0: attached, it eases)
    ns.db.collapsed = not ns.db.collapsed
    ns.Refresh("redraw")
  end
  h.fold:SetScript("OnClick", Toggle)
  h:SetScript("OnClick", Toggle)
  PlateButtons(h, plate)
  h:Show()
  shownSomething = true
  ns.topBar = h
  return h
end

local BeginSec
-- (3.2.0 test 2) a section easing open or shut. sec = { key, closing, open (its rows' height, laid
-- out open), cur (how much of it shows), from, to, t0, dur, y / barH (the layout, for the frame's
-- height each step), drawn (this layout had it) }
local secDriver = CreateFrame("Frame")
local function SecCur()
  if not sec.t0 then return sec.cur or 0 end
  local p = math.min(1, math.max(0, (GetTime() - sec.t0) / sec.dur))
  return sec.from + (sec.to - sec.from) * Ease(p)
end
-- on toward `to` from where it is now, in a time scaled to how far that is
local function SecAim(to)
  local now = SecCur()
  sec.from, sec.to, sec.t0 = now, to, GetTime()
  local span = sec.open or 0
  sec.dur = math.max(0.06, FOLD_TIME * ((span > 0) and math.min(1, math.abs(to - now) / span) or 1))
end
-- the clip `cur` tall, what follows riding its bottom
local function SecPlace(cur)
  sec.cur = cur
  secClip:SetHeight(math.max(cur, 0.01))
  secClip:SetShown(cur >= 0.5)
  rider:ClearAllPoints()
  rider:SetPoint("TOPLEFT", content, "TOPLEFT", 0, (sec.open or 0) - cur)
end
-- the frame as tall as the list with `cur` of the section showing (the bronze bottom follows)
local function SecSize(cur)
  if not sec.y then return end
  local yEff = sec.y - (sec.open - cur)
  local viewH = math.min(yEff, (ns.db.maxHeight or 400) - sec.barH)
  frame:SetHeight(math.max(viewH + sec.barH, 1))
  content:SetHeight(yEff + VIEW_T)
  maxScroll = math.max(0, yEff - viewH)
  ScrollTo(scroll:GetVerticalScroll())
end
-- the move dropped (done, detached, or its section gone): the section left where it was going
local function SecDrop()
  local s = sec
  if not s then return end
  sec = nil
  secDriver:SetScript("OnUpdate", nil)
  pcall(secClip.SetClipsChildren, secClip, false)
  secClip:Hide()
  rider:ClearAllPoints(); rider:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
  ns.db.collapsedSections = ns.db.collapsedSections or {}
  ns.db.collapsedSections[s.key] = s.closing and true or false
  if ns.QuestItems and ns.QuestItems.SetVeiled and not fold then ns.QuestItems.SetVeiled(false) end
end
-- (in the layout) the moving section's rows start here, in the clip
BeginSec = function()
  secClip:ClearAllPoints()
  secClip:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + VIEW_T))
  secClip:SetWidth(WIDTH + VIEW_L)
  placeParent, sec.y0 = secClip, y
end
-- ...and end here (after its section is drawn): measured, and what follows on rider
local function EndSec()
  if not (sec and sec.y0) then return end
  local open = y - sec.y0
  sec.y0, sec.drawn = nil, true
  if not sec.t0 then
    -- the move starts: folding from the open rows, opening from none
    sec.open = open
    sec.from, sec.to = sec.closing and open or 0, sec.closing and 0 or open
    sec.t0, sec.dur, sec.cur = GetTime(), FOLD_TIME, sec.closing and open or 0
  else
    sec.cur = SecCur()
    sec.open = open
    -- (a redraw mid-way: opening toward the new height, never a jump)
    if not sec.closing and math.abs(sec.to - open) > 0.01 then SecAim(open) end
    if sec.cur > open then sec.cur = open end
  end
  placeParent, placeBase = content, rider
  SecPlace(sec.cur)
end

local function Section(name, count, key, zoneKey)
  local h = GetHeader()
  -- (3.0.0, the bronze frame: how many it lists, dimmed, beside the heading)
  if framedLook and count > 0 then
    local c = ns.UI.COUNT
    h.text:SetText(format("%s  |cff%02x%02x%02x%d|r", name, math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255), count))
  else
    h.text:SetText(name)
  end
  -- the Zone / All switch in the style's look
  local eui = EUIFlat()
  if eui and not h.euiBtn then
    -- EllesmereUI's flat button (its skinning API: S.Button, label white while enabled)
    h.euiBtn = ZoneButton(h)
    pcall(eui.Button, h.euiBtn); pcall(eui.StateButtonLabel, h.euiBtn); pcall(eui.Font, h.euiBtn:GetFontString())
  end
  local z = (eui and h.euiBtn) or h.zone
  -- (the small bronze box: left of the bronze +/- in the bronze frame, of FlareUI's +/- text otherwise)
  h.zone:ClearAllPoints()
  if framedLook then h.zone:SetPoint("RIGHT", h.fold, "LEFT", -6, 0) else h.zone:SetPoint("RIGHT", h.toggle, "LEFT", -8, 0) end
  if h.zone ~= z then h.zone:Hide() end
  if h.euiBtn and h.euiBtn ~= z then h.euiBtn:Hide() end
  z.key = zoneKey
  z:SetShown(zoneKey ~= nil)
  if zoneKey then z.Paint() end
  local collapsed = ns.db.collapsedSections and ns.db.collapsedSections[key]
  -- (3.2.0 test 2) while it eases, laid out open; its sign shows where it's going
  local moving = sec ~= nil and sec.key == key
  local goingShut = collapsed
  if moving then goingShut = sec.closing end
  h.toggle:SetText(goingShut and "+" or "-")
  local sign = goingShut and "Plus" or "Minus"
  h.plus:SetTexture("Interface\\Buttons\\UI-" .. sign .. "Button-Up")
  h.plusHi:SetTexture("Interface\\Buttons\\UI-PlusButton-Hilight")
  h.fold.SetOpen(not goingShut)
  h:SetScript("OnClick", function()
    if ns.SectionClick and ns.SectionClick(key) then return end   -- (3.2.0 test 2: attached, it eases)
    ns.db.collapsedSections = ns.db.collapsedSections or {}
    ns.db.collapsedSections[key] = not collapsed
    ns.Refresh()
  end)
  Place(h, 0, 4)
  if moving then BeginSec() end
  shownSomething = true -- a header alone still counts, so you can always expand it again
  return not collapsed and count > 0
end

function ns.Render(s)
  WIDTH = math.max(160, math.min(500, ns.db.width or 235))
  local sf = ns.AttachTarget()
  if sf then
    -- attached: the box as wide as the minimap's frame
    WIDTH = math.max(160, sf:GetWidth() * AttachRatio(sf) - BOX_W)
  end
  if (sf ~= nil) ~= ns.attached then ns.PlaceFrame() end   -- (the minimap's frame is made after we are)
  if fold and not ns.attached then ns.FoldStop() end         -- (3.2.0: detached mid-move: it snaps)
  if sec and (not ns.attached or fold) then SecDrop() end      -- (test 2: likewise a section's)
  placeParent, placeBase = content, content
  if sec then sec.drawn, sec.y0 = false, nil end
  frame:SetWidth(WIDTH); content:SetWidth(WIDTH + VIEW_L)
  ResetPools()
  y = 0
  shownSomething = false

  local items = {} -- quests with a usable item: { itemID, icon, title, questID, row } (buttons in the left margin,
  -- beside their titles: the rows themselves never move for them, see QuestItems.lua)
  local qIndent = 0
  local ITEM_INDENT = 8
  if ns.Session then ns.Session.Paint() end
  local bar = ns.SiobiBar()
  ns.topBar = nil
  local barH = 0
  -- (3.2.0 test 2) attached under Siobi Minimap's frame look: the map window (PLATE_TOP)
  local plate = sf ~= nil and ns.SiobiLook() == "frame"
  if plate ~= plateOn then ns.PlaceFrame() end
  BarMetrics(plate)
  if bar then TopBar(plate); barH = pinH + ruleDrop + pinGap elseif pin then pin:Hide() end
  scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", -VIEW_L, VIEW_T - barH)   -- (the list scrolls below the bar)

  -- each section is a module (1.12.0): drawn in the order of the settings (Layout)
  local DRAW = {}
  DRAW.quests = function()
    -- with the zone filter on, the heading stays even when nothing's here, so the switch is reachable
    local qElse = ns.db.activeZoneOnly and (s.questsElsewhere or 0) or 0
    -- in combat with a quest's creature: its quests are marked light blue (and still show when the section
    -- is hidden in combat: then only they do)
    local onlyCombat = s.combatFocus and SectionHidden("quests")
    DiffQuests(s.quests)
    -- (3.0.0) room for the quest item buttons: the titles 8 to the right while one has a button
    qIndent = 0
    if ns.db.showQuestItems then
      for _, q in ipairs(s.quests) do if q.item then qIndent = ITEM_INDENT; break end end
    end
    if (s.combatFocus or not SectionHidden("quests")) and (#s.quests > 0 or qElse > 0)
      and Section("Active Quests", #s.quests, "quests", "activeZoneOnly") then
      for _, q in ipairs(s.quests) do
       if q.combat or not onlyCombat then
        local sub = {}
        if q.complete then
          sub[#sub + 1] = { text = "Ready to turn in", color = { 0.3, 1, 0.3 }, flashKey = "f:" .. q.questID .. ":c" }
        else
          if ns.db.showObjectives then
            for i, o in ipairs(q.objectives) do
              if #sub >= 3 then break end
              if not (ns.db.hideDoneObjectives and o.done) then
                local lit = q.combatObjectives and q.combatObjectives[ns.ObjectiveKey(o.text)] and not o.done
                -- (a copy: the objective what you're fighting counts for is lit up, and a progressed one flashes)
                o = { text = o.text, done = o.done, color = lit and COMBAT_COLOR or o.color,
                  flashKey = "f:" .. q.questID .. ":" .. i, lit = lit and anims["c:" .. q.questID] and true or nil }
                sub[#sub + 1] = o
              end
            end
          end
        end
        if ns.db.showXP and q.xp > 0 then sub[#sub + 1] = { text = BreakUpLargeNumbers and (BreakUpLargeNumbers(q.xp) .. " XP") or (q.xp .. " XP") } end
        -- gold: worth doing; grey: low level; green: ready to turn in (the focused quest keeps its highlight)
        local row = AddEntry(q.title, q.level, sub, function(self, button) ActiveQuestClick(self, button, q.questID) end,
          { focused = q.focused, done = q.complete, gray = IsLowLevel(q), combat = q.combat, indent = qIndent,
            fadeKey = (anims["c:" .. q.questID] and "c:" .. q.questID) or (anims["u:" .. q.questID] and "u:" .. q.questID) or nil })
        if q.item then items[#items + 1] = { itemID = q.item.itemID, icon = q.item.icon, title = q.title, questID = q.questID, row = row, last = row.last } end
       end
      end
    end

    if not SectionHidden("quests") and #s.quests == 0 and qElse > 0 and not (ns.db.collapsedSections and ns.db.collapsedSections.quests) then
      AddNote(format("None in this zone (%d elsewhere)", qElse))
    end
  end
  DRAW.turnin = function()
    local tElse = ns.db.turninZoneOnly and (s.turninElsewhere or 0) or 0
    local turnin = s.turnin or {}
    if not SectionHidden("turnin") and (#turnin > 0 or tElse > 0) and Section("Quests to Turn In", #turnin, "turnin", "turninZoneOnly") then
      for _, q in ipairs(turnin) do
        local sub = {}
        -- with All zones: where to turn it in
        if not ns.db.turninZoneOnly and ns.Questie.TurnInZone then
          local where, here = ns.Questie.TurnInZone(q.questID)
          if where then sub[#sub + 1] = { text = "Turn in: " .. where .. (here and " (here)" or "") } end
        end
        if ns.db.showXP and q.xp > 0 then sub[#sub + 1] = { text = BreakUpLargeNumbers and (BreakUpLargeNumbers(q.xp) .. " XP") or (q.xp .. " XP") } end
        AddEntry(q.title, q.level, sub, function(self, button) ActiveQuestClick(self, button, q.questID) end,
          { focused = q.focused, done = true }) -- green: ready to turn in
      end
    end
    if not SectionHidden("turnin") and #turnin == 0 and tElse > 0 and not (ns.db.collapsedSections and ns.db.collapsedSections.turnin) then
      AddNote(format("None in this zone (%d elsewhere)", tElse))
    end
  end
  DRAW.pickup = function()
    local pElse = ns.db.pickupZoneOnly and (s.pickupElsewhere or 0) or 0
    if not SectionHidden("pickup") and (#s.pickup > 0 or pElse > 0) and Section("Quests Nearby", #s.pickup, "pickup") then
      -- (3.0.0 test 7: no Zone / All on the heading: the section is the quests around you; Settings,
      -- Quests Nearby still has "Only quests from my current zone")
      for _, q in ipairs(s.pickup) do
        local sub = {}
        if ns.db.showXP then
          local xpText = q.xp > 0 and ((BreakUpLargeNumbers and BreakUpLargeNumbers(q.xp) or q.xp) .. " XP") or "No XP"
          sub[1] = { text = xpText .. (q.repeatable and " - repeatable" or "") }
        elseif q.repeatable then
          sub[1] = { text = "Repeatable" }
        end
        -- distance to the quest giver: shown at the right end of the quest's name row
        local loc = q.loc or (ns.Questie.Location and ns.Questie.Location(q.id))
        if not ns.db.showStarter then
          -- no giver line
        elseif q.starter then
          sub[#sub + 1] = { text = q.starter .. (q.zone and (" - " .. q.zone) or ""),
            color = (not q.here) and DIM_LINE or nil }
        elseif q.zone then
          sub[#sub + 1] = { text = q.zone, color = (not q.here) and DIM_LINE or nil }
        end
        AddEntry(q.name, q.level, sub, function(self, button)
          if button == "RightButton" then ShowPickupMenu(self, q); return end
          -- shift-click: the quest's details in chat; click: map + waypoint on the quest giver
          if IsShiftKeyDown and IsShiftKeyDown() then
            ns.Print(format("[%d] %s - %s XP - %s", q.level or 0, q.name or "?", q.xp,
              (q.starter or "?") .. (q.zone and (", " .. q.zone) or "")))
            return
          end
          ShowPickupOnMap(q)
        end, { gray = IsLowLevel(q), loc = loc }) -- low-level quests in the game's grey
      end
    end

    if not SectionHidden("pickup") and #s.pickup == 0 and pElse > 0 and not (ns.db.collapsedSections and ns.db.collapsedSections.pickup) then
      AddNote(format("None in this zone (%d elsewhere)", pElse))
    end
  end
  DRAW.training = function()
    if not SectionHidden("training") and s.training and #s.training > 0 and Section("Training", #s.training, "training") then
      local money = function(c)
        return (GetCoinTextureString and GetCoinTextureString(c)) or (GetMoneyString and GetMoneyString(c)) or (c .. "c")
      end
      if (s.trainCount or 0) > 0 then
        local note = GetLine()
        -- (1.11.0: and whether your money covers it)
        local have, cost = GetMoney and GetMoney() or nil, s.trainCost or 0
        local afford = (have and cost > 0 and have < cost) and (" (" .. money(cost - have) .. " short)") or ""
        note:SetText(format("%d to train - %s%s", s.trainCount, money(cost), afford))
        note:SetTextColor(unpack(LINE_COLOR))
        note:SetHeight(note:GetStringHeight())
        Place(note, 10, 6)
      end
      for _, sp in ipairs(s.training) do
        local name = (sp.name or "?") .. (sp.rank and sp.rank ~= "" and (" (" .. sp.rank .. ")") or "")
        local sub
        local cities = {}
        if ns.db.showCityPrices then cities = ns.Training.CityPrices(sp) end
        if #cities > 0 then
          -- what each city charges with your reputation (green: the cheapest)
          sub = {}
          for _, c in ipairs(cities) do
            sub[#sub + 1] = { text = money(c.price) .. " in " .. c.name, color = c.best and BEST_COLOR or nil }
          end
        else
          sub = { { text = sp.cost > 0 and money(sp.cost) or "Free" } }
        end
        -- next-level spells: shown dimmed, with their level in the title (no extra line)
        AddEntry(name, sp.level, sub, function()
          -- shift-click links the spell in chat, like everywhere else
          if IsModifiedClick and IsModifiedClick("CHATLINK") and sp.link and ChatEdit_InsertLink then
            ChatEdit_InsertLink(sp.link)
          end
        end, { spellID = type(sp.id) == "number" and sp.id or nil, dim = sp.nextLevel })
      end
    end
  end
  DRAW.dungeons = function()
    local dElse = ns.db.dungeonZoneOnly and (s.dungeonsElsewhere or 0) or 0
    if not SectionHidden("dungeons") and (#s.dungeons > 0 or dElse > 0) and Section("Instances", #s.dungeons, "dungeons", "dungeonZoneOnly") then
      for _, d in ipairs(s.dungeons) do
        -- (3.3.0) dungeons and raids: "(Dungeon)" / "(Raid)" after the name; a raid is level 60
        local raid = d.kind == "raid"
        local lv = raid and format("Level %d", d.min) or format("Levels %d-%d", d.min, d.max)
        if d.toGo then lv = lv .. format(" (%d level%s to go)", d.toGo, d.toGo == 1 and "" or "s") end
        local sub = { { text = lv }, { text = d.zone } }
        if (d.quests or 0) > 0 then sub[#sub + 1] = { text = format("%d of your quests", d.quests), color = { 0.4, 0.8, 1 } } end
        local title = d.name .. (raid and " (Raid)" or " (Dungeon)")
        AddEntry(title, nil, sub, function()
          ns.Print(title .. ": " .. d.zone .. (raid and format(" (level %d)", d.min) or format(" (levels %d-%d)", d.min, d.max)))
        end, (d.fit == "high" and { high = true }) or (d.fit == "low" and { gray = true, dim = true }) or nil)
      end
    end
    if not SectionHidden("dungeons") and #s.dungeons == 0 and dElse > 0 and not (ns.db.collapsedSections and ns.db.collapsedSections.dungeons) then
      AddNote(format("None in this zone (%d elsewhere)", dElse))
    end
  end
  -- Progression (3.1.0): each track you follow and what to do next; click: the Progression window
  DRAW.progress = function()
    local list = s.progress or {}
    if not SectionHidden("progress") and #list > 0 and Section("Progression", #list, "progress") then
      local PR = ns.Progression
      local focus = C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID()
      -- (3.1.0 test 8) each chain a group: its name in a colour of its own (not a quest's), its
      -- quests right under it and further in, and more room between one chain and the next
      for gi, e in ipairs(list) do
        if gi > 1 then y = y + 6 end
        local r = e.r
        local st = PR.STATUS[r.status] or r.status
        if r.total > 1 then st = st .. format(" (%d/%d)", r.done, r.total) end
        local current = PR.Current(e.track, r)
        local sub = { { text = st, color = PR.COLOR[r.status] } }
        if #current == 0 then sub[2] = { text = PR.NextLine(e.track, r) } end
        AddEntry(e.instance.name .. ": " .. e.track.name, nil, sub, function() ns.OpenProgression(e.instance.key) end,
          { color = CHAIN_TITLE })
        if #current > 0 then y = y - 4 end -- (its quest close under it)
        -- (3.1.0 test 6) the quest itself, under it: in your log, its name only (its objectives are in
        -- Active Quests; click opens it, right-click: Focus Quest and the rest; test 7); not yet,
        -- where to pick it up (click: a waypoint)
        for _, q in ipairs(current) do
          local info = PR.Info(q.id)
          local qsub = {}
          if q.state == "log" then
            AddEntry(PR.Name(q.id), info and info.level, qsub, function(self, button) ActiveQuestClick(self, button, q.id) end,
              { focused = focus == q.id, done = q.extra and q.extra.complete, indent = 16 })
          else
            if r.status == "prereq" then
              qsub[1] = { text = r.level and format("Needs level %d", r.level) or ("First: " .. PR.Name(r.missing[1] or q.id)) }
            elseif info and info.starter then
              qsub[1] = { text = (info.starter:find("^Starts from") and "" or "Pick up: ") .. info.starter .. (info.starterZone and (" (" .. info.starterZone .. ")") or "") }
            end
            AddEntry(PR.Name(q.id), info and info.level, qsub, function(_, button)
              if button == "RightButton" then ns.OpenProgression(e.instance.key) else PR.ShowOnMap(q.id, e.instance) end
            end, { dim = true, indent = 16 })
          end
        end
      end
    end
  end
  if not (bar and ns.db.collapsed) then
    for _, key in ipairs(ns.SectionOrder()) do DRAW[key](); EndSec() end
  end
  if sec and not sec.drawn then SecDrop() end   -- (its section went mid-way: left as it was going)
  placeParent, placeBase = content, content

  -- Size: grow with the content up to the max height, then scroll (the pinned bar's row on top of it;
  -- folded: just that row)
  -- (3.2.0 test 2: a section easing: the height with only `cur` of its rows)
  local yEff = y
  if sec then yEff = y - (sec.open - sec.cur); sec.y, sec.barH = y, barH end
  local viewH = math.min(yEff, (ns.db.maxHeight or 400) - barH)
  if bar and ns.db.collapsed then viewH = 0; barH = pinH + foldPad end
  if fold then
    -- (3.2.0) easing: laid out open, the frame's height left to the move (toward the new open height
    -- if this redraw changed it); the scroll area at its open size, clipped by the moving edge
    ns.FoldTarget(math.max(viewH + barH, 1))
    scroll:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", 0, -math.max(viewH + barH, 1))
  else
    scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
    frame:SetHeight(math.max(viewH + barH, 1))
    SnapBox()
  end
  content:SetHeight(yEff + VIEW_T)
  maxScroll = math.max(0, yEff - viewH)
  ScrollTo(scroll:GetVerticalScroll()) -- keep your place, clamped to the new size
  if fold then thumb:Hide(); track:Hide() end
  if ns.db.pos and ns.db.pos[1] ~= "TOPLEFT" and not ns.db.pos.v then ns.LockTopLeft() end
  frame:SetShown(shownSomething and not ns.db.hidden)
  ns.SiobiZone(ns.topBar ~= nil and ns.attached and frame:IsShown())
  -- (3.2.0 test 2) folded under the map window: no box; Siobi Minimap's own frame closes
  ns.SetShut(plate and bar and ns.db.collapsed and not fold)
  -- (test 3) the minimap's row gives the fold's slot back when the fold isn't showing
  if not (plate and bar and ns.topBar and frame:IsShown()) then Slot.Release() end
  -- quest item buttons, each left of its quest's [level] (placed now the list is laid out; while the
  -- list eases, once it's done)
  ns.lastItems = items
  if ns.QuestItems and not fold and not sec then ns.QuestItems.Update(items) end
end

-- where the list's visible area is on screen (for the item buttons: rows scrolled out of view get none)
function ns.TrackerView()
  local top, bottom = scroll:GetTop(), scroll:GetBottom()
  -- (never above the pinned bar: the list shows only below it)
  if top and pin and pin:IsShown() and not plateOn then
    local pb = pin:GetBottom()
    if pb and pb < top then top = pb end
  end
  return top, bottom
end

-- Save and anchor by the top-left corner, so the list only ever grows downward.
function ns.LockTopLeft()
  local left, top = frame:GetLeft(), frame:GetTop()
  if not (left and top) then return end
  if frame.SetUserPlaced then pcall(frame.SetUserPlaced, frame, false) end
  -- Saved in screen (UIParent) units so it stays put when the list's scale changes.
  local s = frame:GetScale()
  local x, y = left * s, top * s - UIParent:GetHeight()
  ns.db.pos = { "TOPLEFT", "TOPLEFT", x, y }
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x / s, y / s)
end

-- (3.0.0 test 4) Under Siobi Minimap, with our bar showing the zone: the minimap's header drops its
-- own zone name (Siobi Minimap 1.1.0, API 4: SetZoneShown) so it isn't said twice; back whenever
-- our bar isn't there (detached, the bar off, the list hidden). Told only on a change.
local siobiZoneOff = false
function ns.SiobiZone(off)
  off = off and true or false
  if off == siobiZoneOff then return end
  local siobi = _G.SiobiMinimap
  if type(siobi) == "table" and type(siobi.SetZoneShown) == "function" and ns.SiobiLoaded() then
    if pcall(siobi.SetZoneShown, not off) then siobiZoneOff = off end
  else
    siobiZoneOff = false
  end
end
ns._siobiZoneOff = function() return siobiZoneOff end

-- (3.2.0 test 2) folded under Siobi Minimap's map window: our box hidden and the minimap told it's
-- no longer joined (its own bottom line and corners back), so it's just the map window; open (or
-- easing), joined again. Told only on a change.
function ns.SetShut(on)
  on = on and true or false
  if on == shut then return end
  shut = on
  if ns.attached then boxed:SetShown(not on) end
  local siobi = _G.SiobiMinimap
  if type(siobi) == "table" and type(siobi.SetJoinedBelow) == "function" and ns.SiobiLoaded() then
    pcall(siobi.SetJoinedBelow, ns.attached and not on)
  end
end
ns._plate = function() return plateOn, boxLift, shut end

function ns.PlaceFrame()
  -- clears a position the game may have remembered from older versions (layout cache)
  if frame.SetUserPlaced then pcall(frame.SetUserPlaced, frame, false) end
  frame:SetScale(ns.db.scale or 1)
  local sf, api = ns.AttachTarget()
  plateOn = sf ~= nil and ns.SiobiLook() == "frame"
  if not (sf and plateOn) then shut = false end
  ns.ApplyBackdrop()
  frame:ClearAllPoints()
  local p = ns.db.pos
  local siobi = _G.SiobiMinimap   -- (squares its bottom corners while we're joined below; back when not)
  if type(siobi) == "table" and type(siobi.SetJoinedBelow) == "function" and ns.SiobiLoaded() then
    pcall(siobi.SetJoinedBelow, sf ~= nil and not shut)
  end
  ns.attached = sf ~= nil
  if sf then
    -- the box's left on the minimap's left; its top at the map's bottom edge (the Game Menu border:
    -- flush, no line between) or on the minimap's bottom line (the drawn one: sharing it)
    local r = AttachRatio(sf)
    local b = SiobiBorder(api)
    local overlap = 0
    if b and b.kind == "drawn" then overlap = (b.line or 0) * r
    elseif b then overlap = (b.inset or 0) * r end
    plateOverlap = overlap
    frame:SetPoint("TOPLEFT", sf, "BOTTOMLEFT", BOX_L, overlap - (plateOn and PLATE_TOP or BOX_T))
  elseif p then
    local s = frame:GetScale()
    if p.v then
      -- 2.3.0: placed in Edit Mode or by dragging: attached to what it snapped to (p.rel, a frame's
      -- global name; the screen when nil), offsets in screen units. If that frame is gone (another
      -- addon replaced it), the last spot on screen it had.
      local rel = p.rel and _G[p.rel]
      local ok = false
      if p.rel == nil or (type(rel) == "table" and rel.GetLeft) then
        ok = pcall(frame.SetPoint, frame, p[1], rel or UIParent, p[2], p[3] / s, p[4] / s)
      end
      if not ok and p.abs then
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.abs[1] / s, p.abs[2] / s)
      end
    elseif p[1] == "TOPLEFT" then frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", p[3] / s, p[4] / s)
    else frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) end
  else
    local tracker = _G.ObjectiveTrackerFrame or _G.QuestWatchFrame or _G.WatchFrame
    if tracker and ns.db.replaceTracker then
      frame:SetPoint("TOPLEFT", tracker, "TOPLEFT", 0, 0) -- take Blizzard's tracker's spot
    elseif tracker then
      frame:SetPoint("TOPLEFT", tracker, "BOTTOMLEFT", 0, -10)
    else
      frame:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -80, -300)
    end
  end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
-- Updates are gathered for 0.2 s, then done once, as lightly as they allow:
--   "redraw": only how the list is shown changed (e.g. combat hides sections): draw the last list again
--   "log":    the quest log may have changed: rebuild only if what we show from it really did
--   (none):   anything else: rebuild
local LEVEL = { redraw = 1, log = 2, full = 3 }
local pending, need, lastStamp, lastList = false, 0, nil, nil
-- (each step timed for /hab perf: "build" the lists, "draw" them, "skip" a log change that changed
-- nothing shown)
local function Draw(list)
  local t = ns.Clock()
  local ok, e = pcall(ns.Render, list)
  ns.Measure("draw", ns.Clock() - t)
  if not ok then ns.NoteError("drawing the list", e) end
end
local function Run()
  pending = false
  local level = need; need = 0
  if level == LEVEL.redraw and lastList then return Draw(lastList) end
  local t = ns.Clock()
  local ok, stamp, quests = pcall(ns.QuestLogStamp)
  if not ok then ns.NoteError("reading the quest log", stamp); stamp, quests = nil, nil end
  if level == LEVEL.log and stamp and stamp == lastStamp and lastList then -- nothing we show changed
    ns.Measure("skip", ns.Clock() - t)
    return
  end
  local ok2, s = pcall(ns.BuildSuggestions, quests)
  ns.Measure("build", ns.Clock() - t)
  if not ok2 then ns.NoteError("building the list", s); return end
  lastStamp, lastList = stamp, s
  Draw(s)
end
function ns.Refresh(kind)
  local level = LEVEL[kind or "full"] or LEVEL.full
  if level > need then need = level end
  if pending then return end
  pending = true
  C_Timer.After(0.2, Run)
end

---------------------------------------------------------------------------
-- (3.2.0) Folding the list attached under Siobi Minimap eases the frame's height (about a fifth of
-- a second, ease-out) instead of snapping. The sections and the session rows are laid out open and
-- clipped at the box's bottom edge, which travels with the height (the border is on the box's
-- edges, so its bottom chamfer moves with it). Only a click on the fold does this (and, test 2, a
-- section's +/-: SectionClick, below): a quest update, a list on its own, a /reload or a zone change
-- still snap. A click mid-way turns
-- it round from where it is; a redraw mid-way (a quest update) changes where it's going, never jumps.
---------------------------------------------------------------------------
-- the frame's height while it eases; below 1 (under the map window, folding to Siobi Minimap's own
-- bottom edge) the rest lifts the box's bottom
local function SetFoldH(v)
  frame:SetHeight(math.max(v, 1))
  local lift = v < 1 and (1 - v) or 0
  if math.abs(lift - boxLift) > 1e-6 then boxLift = lift; AnchorBox(3) end
end
local function FoldHeight()
  local p = math.min(1, math.max(0, (GetTime() - fold.t0) / fold.dur))
  return fold.from + (fold.to - fold.from) * Ease(p)
end
-- on toward `to` from where it is now, in a time scaled to how far that is
local function Aim(to)
  local now = FoldHeight()
  local span = math.abs((fold.openVis or now) - fold.closedH)
  fold.from, fold.to, fold.t0 = now, to, GetTime()
  fold.dur = math.max(0.06, FOLD_TIME * ((span > 0) and math.min(1, math.abs(to - now) / span) or 1))
end
-- the move done (or stopped): folded, the list is drawn folded once, so its rows and the quest item
-- buttons are really let go; opened, drawn open as usual (the same height: nothing moves)
local function Finish(redraw)
  local closing = fold.closing
  fold = nil
  boxLift = 0
  frame:SetScript("OnUpdate", nil)
  pcall(clip.SetClipsChildren, clip, false)
  if closing then ns.db.collapsed = true end
  AnchorBox(3)
  if redraw then
    if lastList then Draw(lastList) else ns.Refresh("redraw") end
  end
  if ns.QuestItems and ns.QuestItems.SetVeiled then ns.QuestItems.SetVeiled(false) end
end
function ns.FoldStop() if fold then Finish(false) end end
function ns.Folding() return fold ~= nil, fold and fold.closing end
local function Step()
  if not fold then frame:SetScript("OnUpdate", nil); return end
  local p = (GetTime() - fold.t0) / fold.dur
  if p >= 1 then
    SetFoldH(fold.to)
    Finish(true)
    return
  end
  SetFoldH(FoldHeight())
end
-- (from the redraw, while easing) the open list's height: the frame's, and with the session rows
-- under it (they hang where the open list ends, inside the clip)
function ns.FoldTarget(openH)
  if not fold then return end
  local hs = (ns.Session and ns.Session.InsideHeight and ns.Session.InsideHeight()) or 0
  local vis = openH + ((hs > 0) and (hs + PAD_BOTTOM) or 0)
  local y = -(PAD_TOP + openH + PAD_BOTTOM)
  sessionAnchor:ClearAllPoints()
  sessionAnchor:SetPoint("BOTTOMLEFT", inner, "TOPLEFT", 0, y)
  sessionAnchor:SetPoint("BOTTOMRIGHT", inner, "TOPRIGHT", 0, y)
  local first = fold.openVis == nil
  fold.openVis = vis
  if first then
    -- the move starts: opening from the folded row, folding from the open list and its rows
    local from = fold.closing and vis or fold.closedH
    fold.from, fold.to, fold.t0, fold.dur = from, fold.closing and fold.closedH or vis, GetTime(), FOLD_TIME
    AnchorBox(3)
    SetFoldH(from)
    pcall(clip.SetClipsChildren, clip, true)
    frame:SetScript("OnUpdate", Step)
  elseif not fold.closing and math.abs(fold.to - vis) > 0.01 then
    Aim(vis)
  end
end
-- (3.2.0 test 2) a section's move done: left where it was going, drawn so
local function SecFinish()
  SecDrop()
  if lastList then Draw(lastList) else ns.Refresh("redraw") end
end
function ns.SecStop() if sec then SecFinish() end end
function ns.SectionMoving() return sec ~= nil, sec and sec.key, sec and sec.closing end
ns._sec = function() return sec, secClip, rider, secDriver end
local function SecStep()
  if not sec then secDriver:SetScript("OnUpdate", nil); return end
  if not (sec.t0 and sec.open) then return end
  if (GetTime() - sec.t0) / sec.dur >= 1 then
    SecFinish()
    return
  end
  local cur = SecCur()
  SecPlace(cur)
  SecSize(cur)
end
-- a section's +/- clicked: attached, its rows ease shut or open and what's under them follows
-- (true); otherwise the caller snaps it as before (false). The same section mid-way: turned round
-- where it is; another: this one finished first.
function ns.SectionClick(key)
  if sec then
    if sec.key == key then
      sec.closing = not sec.closing
      SecAim(sec.closing and 0 or (sec.open or 0))
      if lastList then Draw(lastList) end   -- (its sign)
      return true
    end
    SecFinish()
  end
  if fold or not (ns.attached and lastList and ns.db.animations ~= false and secClip.SetClipsChildren) then return false end
  ns.db.collapsedSections = ns.db.collapsedSections or {}
  sec = { key = key, closing = not ns.db.collapsedSections[key] }
  ns.db.collapsedSections[key] = false   -- (laid out open while it moves)
  if ns.QuestItems and ns.QuestItems.SetVeiled then ns.QuestItems.SetVeiled(true) end   -- (they float in screen space)
  pcall(secClip.SetClipsChildren, secClip, true)
  Draw(lastList)
  if not sec then return true end
  if not sec.drawn or (sec.open or 0) < 0.5 then SecFinish(); return true end   -- (nothing to move)
  secDriver:SetScript("OnUpdate", SecStep)
  return true
end

-- the fold clicked: attached, it eases (true); otherwise the caller snaps it as before (false)
function ns.FoldClick()
  if sec then SecFinish() end   -- (test 2: a section mid-way: finished first)
  if fold then
    fold.closing = not fold.closing
    Aim(fold.closing and fold.closedH or fold.openVis)
    if ns.topBar then ns.topBar.fold.SetOpen(not fold.closing) end
    return true
  end
  if not (ns.attached and ns.SiobiBar() and lastList and ns.db.animations ~= false and clip.SetClipsChildren) then return false end
  -- (closed: the bar's row; under the map window, the box only its bottom edge, on the minimap's)
  local closedH = plateOn and (plateOverlap - PLATE_TOP - PAD_BOTTOM - 3) or (pinH + foldPad)
  fold = { closing = not ns.db.collapsed, closedH = closedH }
  ns.db.collapsed = false
  if ns.QuestItems and ns.QuestItems.SetVeiled then ns.QuestItems.SetVeiled(true) end   -- (they float in screen space)
  Draw(lastList)   -- laid out open now; FoldTarget starts the move
  if fold and not fold.openVis then Finish(false); ns.Refresh("redraw") end   -- (nothing was drawn: no move)
  return true
end

-- Combat focus: what you're fighting changes often (threat events fire a lot), so check at most
-- twice a second, and rebuild the list only when the quests to show change.
local focusKey, focusPending = "", false
function ns.CheckCombatFocus()
  if focusPending then return end
  focusPending = true
  C_Timer.After(0.5, function()
    focusPending = false
    local ok, key = pcall(ns.CombatFocusKey)
    if ok and key ~= focusKey then focusKey = key; ns.Refresh("full") end
  end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, event, arg1, ...)
  if event == "ADDON_LOADED" then
    if arg1 ~= ns.name then return end
    ns.LoadDB(); ns.PlaceFrame(); ns.CreateOptions()
    ns.Questie.onUpdate = ns.Refresh
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LOGOUT", "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN",
      "PLAYER_LEVEL_UP", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED", "QUESTLINE_UPDATE", "PLAYER_LOGIN",
      "SUPER_TRACKING_CHANGED", "QUEST_WATCH_LIST_CHANGED", "QUEST_REMOVED",
      "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_TARGET_CHANGED", "UNIT_THREAT_LIST_UPDATE",
      "NAME_PLATE_UNIT_ADDED", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION", "PLAYER_MONEY" }) do
      pcall(ev.RegisterEvent, ev, e)
    end
    return
  end
  if event == "PLAYER_LOGOUT" then
    ns.Session.Save(); return -- (also fires on /reload: the session carries over)
  end
  if event == "PLAYER_ENTERING_WORLD" then
    -- re-apply our top-left anchor after the game has finished placing frames
    ns.PlaceFrame()
    -- (isInitialLogin, isReloadingUi): after a /reload, carry the session on
    local isReload = select(1, ...)
    if isReload and not arg1 then ns.Session.Restore()
    elseif arg1 then ns.Session.ArchiveSaved() end -- (a real login: the last session goes into the history)
  end
  if event == "PLAYER_LOGIN" then
    ns.perf.since = GetTime()
    ns.ApplyBackdrop() -- FlareUI's media is registered by now
    ns.Print("loaded. Type |cffffff00/hab|r to set up Hereabouts.")
    if ns.Questie.Init() then ns.Print("using Questie's quest database.") end
    if ns.Training.Init() then ns.Print("using What's Training for spells to train.") end
    ns.Session.Reset()
    -- (3.1.0) chains you're already on: followed once the quest log has loaded
    C_Timer.After(3, function() ns.Progression.FollowLog(); ns.Refresh() end)
  elseif event == "PLAYER_XP_UPDATE" then
    ns.Session.OnXP(); return
  elseif event == "PLAYER_MONEY" then
    ns.Session.OnMoney(); return
  elseif event == "UPDATE_EXHAUSTION" then
    return
  elseif event == "QUEST_ACCEPTED" then
    ns.Questie.Remove((...) or arg1) -- modern: (questID); older clients: (logIndex, questID)
    ns.Progression.FollowFor((...) or arg1) -- (3.1.0) a chain's quest: follow the chain
  elseif event == "QUEST_REMOVED" then
    -- e.g. abandoned: it can be picked up again, so let Questie list it again.
    ns.Questie.RescanSoon()
  elseif event == "QUEST_TURNED_IN" or event == "PLAYER_LEVEL_UP" then
    -- QUEST_TURNED_IN: questID (arg1 here), xpReward, moneyReward. (Before 1.7.0 the second of the
    -- rest was taken: the money reward counted as XP, so "~N quests to level" was off.)
    if event == "QUEST_TURNED_IN" then ns.Session.OnQuest((...)) end
    -- New quests may have unlocked (follow-ups, level requirements).
    C_Timer.After(1, ns.Questie.Scan)
  elseif event == "QUEST_LOG_UPDATE" then
    ns.Refresh("log"); return     -- fires often, often for nothing we show
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    -- combat changes which sections show, and (with combat focus) which quests
    if event == "PLAYER_REGEN_ENABLED" then focusKey = "" end
    ns.Refresh(ns.db.combatFocus and "full" or "redraw")
    if event == "PLAYER_REGEN_DISABLED" and ns.db.combatFocus then
      C_Timer.After(1, ns.CheckCombatFocus) -- (a mob that pulled you: its threat line shows a moment later)
    end
    return
  elseif event == "PLAYER_TARGET_CHANGED" or event == "UNIT_THREAT_LIST_UPDATE" or event == "NAME_PLATE_UNIT_ADDED" then
    -- in combat: rebuild only when what you're fighting changes the quests to show
    if ns.db.combatFocus and UnitAffectingCombat("player") then ns.CheckCombatFocus() end
    return
  end
  ns.Refresh()
end)

-- /hab where: a quest's places, from the location model (1.10.0)
function ns.WhereReport(id)
  local L = ns.Locations
  if not ns.Questie.Available() then return { "needs Questie (its database knows where things are)." } end
  local all = ns.Questie.QuestLocations(id)
  local out = { format("quest %d: %d places known", id, #all) }
  local from = L.PlayerPos()
  local here = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  for _, kind in ipairs({ "giver", "itemsource", "objective", "turnin" }) do
    local list = L.Filter(all, { [kind] = true })
    if #list > 0 then
      local loc, yd = L.Nearest(list, from, here)
      local info = loc and C_Map.GetMapInfo and C_Map.GetMapInfo(loc.map)
      out[#out + 1] = format("  %s: %d; nearest %s%s%s", L.KINDS[kind], #list, loc and loc.label or "?",
        info and info.name and (" in " .. info.name) or "", loc and loc.x and format(" (%.1f, %.1f)", loc.x * 100, loc.y * 100) or "")
        .. (yd and format(", %d yd", yd) or "")
    end
  end
  if C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(id) then
    local todo, done = ns.QuestPlaces(id)
    -- one point per thing (its nearest), then nearest-next
    local best = {}
    for _, l in ipairs(todo) do
      local k = l.label or "?"
      local yd = L.Yards(l, from)
      if l.x and (not best[k] or (yd and (not best[k].yd or yd < best[k].yd))) then best[k] = { loc = l, yd = yd } end
    end
    local pts = {}
    for _, b in pairs(best) do pts[#pts + 1] = b.loc end
    local names = {}
    for i, l in ipairs(L.Route(pts, from)) do if i <= 6 then names[#names + 1] = l.label end end
    out[#out + 1] = format("  %s: %s", done and "to turn in" or "left to do, nearest first", #names > 0 and table.concat(names, " > ") or "no place known")
  end
  return out
end

-- /hab perf (2.0.0): what the list's work costs since the last /hab perf (then it counts afresh),
-- and the last Questie scan
function ns.PerfReport()
  local P = ns.perf
  local secs = math.max(1, GetTime() - (P.since or 0))
  local L = { format("in the last %d s:", secs) }
  for _, k in ipairs({ { "build", "list builds" }, { "draw", "redraws" }, { "skip", "quest log changes with nothing to rebuild" } }) do
    local p = P[k[1]]
    if p and p.n > 0 then
      L[#L + 1] = format("  %d %s, %.2f ms each on average, %.2f ms at most", p.n, k[2], p.ms / p.n, p.max)
    else
      L[#L + 1] = format("  no %s", k[2])
    end
  end
  local q = ns.Questie.lastScan
  L[#L + 1] = q and format("last Questie scan: %d quests (%s) over %d frames, %.1f ms of work, %.2f ms at most in a frame",
    q.ids, q.from, q.slices, q.ms, q.max) or "no Questie scan yet"
  ns.perf = { since = GetTime() }
  return L
end

-- /hab report (2.0.0): what a bug report needs, as one text to copy; and the counters shown under it
function ns.Report()
  local L = {}
  local function add(...) L[#L + 1] = format(...) end
  local get = C_AddOns and C_AddOns.GetAddOnMetadata
  local okB, build, number, _, toc = pcall(function() return GetBuildInfo() end)
  local _, class = UnitClass("player")
  add("Hereabouts %s; client %s (%s), interface %s; %s %d", tostring(get and get(ns.name, "Version") or "?"),
    okB and tostring(build) or "?", okB and tostring(number) or "?", okB and tostring(toc) or "?", tostring(class), UnitLevel("player"))
  -- (the counters under the report: the bug report window's)
  local info = { addons = 0, ofAddons = 0 }
  for _, it in ipairs(ns.Integrations()) do
    add("%s (%s): %s", it[1], it[2], it[3])
    if it[2] ~= "off" then info.ofAddons = info.ofAddons + 1 end
    if it[2] == "on" then info.addons = info.addons + 1 end
  end
  local miss = {}
  for _, c in ipairs(ns.Questie.Capabilities()) do if not c[2] then miss[#miss + 1] = c[1] end end
  if ns.Questie.Available() then add("Questie parts not there: %s", #miss > 0 and table.concat(miss, ", ") or "none") end
  -- where your quests count (/hab zone in short)
  local n, by = { here = 0, elsewhere = 0, unknown = 0 }, {}
  for _, q in ipairs(ns.LogQuests()) do
    local inZone, _, source = ns.QuestInZone(q)
    local k = inZone and "here" or (inZone == nil and "unknown" or "elsewhere")
    n[k] = n[k] + 1
    source = source or "none"
    by[source] = (by[source] or 0) + 1
  end
  local src = {}
  for k, v in pairs(by) do src[#src + 1] = format("%s %d", ns.LOCATION_CONFIDENCE[k] or k, v) end
  table.sort(src)
  add("your quests: %d here, %d elsewhere, %d can't tell (decided by: %s)", n.here, n.elsewhere, n.unknown, table.concat(src, ", "))
  info.quests = n
  local shown, stale = 0, 0
  for _, b in pairs(ns.QuestItems.buttons) do if b:IsShown() then shown = shown + 1; if b.stale then stale = stale + 1 end end end
  add("quest item buttons: %d shown, %d waiting for combat to end; in combat: %s", shown, stale, InCombatLockdown() and "yes" or "no")
  local v = ns.Session.Values()
  info.session, info.xp = v.elapsed, v.xp
  add("session: %s, %s%s%s; %d past sessions", v.elapsed, v.xp or "max level", v.approx and " (approximate)" or "",
    ns.Session.restoreNote and ("; " .. ns.Session.restoreNote) or "", #ns.Session.History())
  local order = {}
  for _, key in ipairs(ns.SectionOrder()) do
    for _, m in ipairs(ns.MODULES) do if m.key == key then order[#order + 1] = m.name .. (ns.db[m.show] and "" or " (off)") end end
  end
  add("sections: %s; replacing the tracker: %s", table.concat(order, ", "), ns.db.replaceTracker and "yes" or "no")
  local q = ns.Questie.lastScan
  if q then add("last Questie scan: %d quests over %d frames, %.0f ms", q.ids, q.slices, q.ms) end
  if #ns.errors == 0 then add("errors caught: none") end
  for _, e in ipairs(ns.errors) do add("error (%s, x%d): %s", e.where, e.n, e.msg) end
  info.errors = #ns.errors
  -- one line for the box; a | doubled (the box's way of showing one)
  return (table.concat(L, " // "):gsub("|", "||")), info
end

-- /hab status (1.7.0): the version, what's bound of Questie and What's Training, the session,
-- the quest item buttons and the errors caught: what a bug report needs
function ns.Status()
  local L = {}
  local get = C_AddOns and C_AddOns.GetAddOnMetadata
  L[#L + 1] = format("version %s; in combat: %s", tostring(get and get(ns.name, "Version") or "?"), InCombatLockdown() and "yes" or "no")
  for _, it in ipairs(ns.Integrations()) do L[#L + 1] = format("%s (%s): %s", it[1], it[2], it[3]) end
  local v = ns.Session.Values()
  L[#L + 1] = format("session: %s, %s%s%s", v.elapsed, v.xp or "max level", v.approx and " (approximate)" or "",
    ns.Session.restoreNote and ("; " .. ns.Session.restoreNote) or "")
  local shown, stale = 0, 0
  for _, b in pairs(ns.QuestItems.buttons) do
    if b:IsShown() then shown = shown + 1; if b.stale then stale = stale + 1 end end
  end
  L[#L + 1] = format("quest item buttons: %d shown, %d waiting for combat to end", shown, stale)
  L[#L + 1] = format("errors caught: %d", #ns.errors)
  return L
end

---------------------------------------------------------------------------
-- Slash
---------------------------------------------------------------------------
SLASH_XPPLANNER1 = "/hab"
SLASH_XPPLANNER2 = "/hereabouts"
SLASH_XPPLANNER3 = "/xpp" -- the old command, still works
SlashCmdList.XPPLANNER = function(msg)
  local cmd, arg = (msg or ""):lower():match("^(%S*)%s*(.-)$")
  local db = ns.db
  if cmd == "" or cmd == "config" or cmd == "options" then
    local ok, e = pcall(ns.OpenOptions)
    if not ok then ns.Print("settings error: " .. tostring(e)) end
    return
  elseif cmd == "lock" or cmd == "unlock" then
    db.locked = (cmd == "lock")
    ns.Print(db.locked and "locked in place." or "unlocked: drag a section header to move it.")
    if ns.RefreshOptions then ns.RefreshOptions() end
    return
  elseif cmd == "replace" then
    db.replaceTracker = not db.replaceTracker
    ns.ApplyReplace()
    ns.Print(db.replaceTracker and "replacing the quest tracker." or "the quest tracker is back.")
    if InCombatLockdown() then ns.Print("(takes effect when you leave combat)") end
    if ns.RefreshOptions then ns.RefreshOptions() end
  elseif cmd == "toggle" or cmd == "hide" or cmd == "show" then
    db.hidden = (cmd == "hide") or (cmd == "toggle" and not db.hidden)
  elseif cmd == "reset" then
    db.pos = nil; ns.PlaceFrame(); ns.Print("moved back under the quest tracker.")
  elseif cmd == "editmode" then
    for _, l in ipairs(ns.EditMode.Report()) do ns.Print(l) end
    return
  elseif cmd == "instances" or cmd == "dungeons" then -- (3.3.0: "dungeons" kept)
    db.showDungeons = not db.showDungeons; ns.Print("instances " .. (db.showDungeons and "on" or "off"))
  elseif cmd == "qinfo" and tonumber(arg) then
    -- what each Questie source holds for one quest (to see why the zone filter decided as it did)
    local id = tonumber(arg)
    ns.Print("Questie sources for quest " .. id .. ":")
    for _, l in ipairs(ns.Questie.Inspect(id)) do print("  " .. l) end
    return
  elseif cmd == "session" then
    ns.Session.Reset(); ns.Print("session stats reset.")
  elseif cmd == "status" then
    for _, l in ipairs(ns.Status()) do ns.Print(l) end
    return
  elseif cmd == "perf" then
    for _, l in ipairs(ns.PerfReport()) do ns.Print(l) end
    return
  elseif cmd == "report" then
    ns.ShowReport()
    return
  elseif cmd == "errors" then
    if #ns.errors == 0 then ns.Print("no errors caught this session.") end
    for _, e in ipairs(ns.errors) do ns.Print(format("%s (x%d): %s", e.where, e.n, e.msg)) end
    return
  elseif cmd == "questie" then
    ns.Questie.Diagnose(ns.Print)
  elseif cmd == "zone" then
    -- why each active quest counts as in your zone or not (for "only quests in my current zone")
    local raw = C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
    local rawInfo = raw and C_Map.GetMapInfo and C_Map.GetMapInfo(raw)
    ns.Print(format("version %s, your zone: %s (map %s; Blizzard's map for you: %s, %s, type %s%s)",
      tostring(C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(ns.name, "Version") or "?"),
      GetRealZoneText() or "?", tostring(ns.Questie.CurrentZoneMap()), tostring(raw), tostring(rawInfo and rawInfo.name),
      tostring(rawInfo and rawInfo.mapType), ns.ZoneOrSmaller(raw) and "" or ": bigger than a zone, not used"))
    -- each: here / elsewhere / can't tell (still listed), why, and which source decided (LOCATION_SOURCES.md)
    for _, q in ipairs(ns.LogQuests()) do
      local inZone, why, source = ns.QuestInZone(q)
      local color, state = "|cff999999", "elsewhere"
      if inZone then color, state = "|cff60ff60", "here" elseif inZone == nil then color, state = "|cffffd200", "can't tell (listed)" end
      local leftOut = ns.MarkerLeftOut and ns.MarkerLeftOut(q.questID)
      print(format("  %s[%s] %s|r - %s: %s [%s] (quest %s)%s", color, tostring(q.level), q.title,
        state, why, ns.LOCATION_CONFIDENCE[source] or tostring(source), tostring(q.questID),
        leftOut and (" |cff999999(on this zone's map, not counted: " .. leftOut .. ")|r") or ""))
    end
    return
  elseif cmd == "where" then
    -- every place known for a quest (Questie's data), by kind, the nearest of each, and a visiting
    -- order of what's left (/hab where <questID>; blank: the focused quest)
    local id = tonumber(arg) or (C_SuperTrack and C_SuperTrack.GetSuperTrackedQuestID and C_SuperTrack.GetSuperTrackedQuestID())
    if not id or id == 0 then ns.Print("/hab where <questID> (or focus a quest)"); return end
    for _, l in ipairs(ns.WhereReport(id)) do ns.Print(l) end
    return
  elseif cmd == "progress" then
    for _, l in ipairs(ns.Progress.Report()) do ns.Print(l) end
    return
  elseif cmd == "progression" or cmd == "attune" or cmd == "attunements" then
    if arg == "probe" then for _, l in ipairs(ns.Progression.Probe()) do ns.Print(l) end return end
    ns.OpenProgression()
    return
  elseif cmd == "focus" then
    -- what combat focus sees right now: who you're fighting, how it was found, and their quests
    for _, l in ipairs(ns.CombatFocusReport()) do ns.Print(l) end
    return
  else
    ns.Print("/hab (settings)  -  /hab lock | unlock  -  /hab replace  -  /hab toggle  -  /hab reset (position)  -  /hab session (reset)  -  /hab instances  -  /hab zone  -  /hab where <quest>  -  /hab progress  -  /hab progression  -  /hab focus  -  /hab questie  -  /hab status  -  /hab errors  -  /hab perf  -  /hab report")
    return
  end
  ns.Refresh()
end
