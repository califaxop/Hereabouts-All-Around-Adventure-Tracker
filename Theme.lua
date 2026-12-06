-- Hereabouts' look (3.0.0): one bronze frame shared with Siobi Minimap, so the two read as one
-- set, and Hereabouts' own copy of it, so the look never needs Siobi Minimap installed.
--
-- The frame: the game's own player-frame border (the bronze band, clipped corners and soft inner
-- shadow round Forever's player frame, atlas "UI-HUD-UnitFrame-Player-PortraitOn"), cut live from
-- the game's files into nine pieces, the same pieces and sizes Siobi Minimap uses (its Border.lua).
-- No Blizzard art ships with the addon: the client is pointed at its own files. If the client lacks
-- that atlas, Hereabouts' drawn bronze border (media/Border.tga, made by tools/art/border.py, the
-- same drawing as Siobi Minimap's) is used.
local _, ns = ...
local UI = {}
ns.UI = UI

UI.BRONZE      = { 0.86, 0.66, 0.36 }   -- the accent: lines, focus bar, buttons' rims (Siobi Minimap's)
UI.BRONZE_DEEP = { 0.50, 0.38, 0.21 }   -- a lit button's fill
UI.BUTTON_BG   = { 0.12, 0.09, 0.05 }   -- a button's dark fill
UI.ZONE        = { 0.91, 0.77, 0.47 }   -- the zone name on the top bar
UI.COUNT       = { 0.54, 0.54, 0.54 }   -- a section's count beside its heading

-- The player frame's art at 2x (396 x 142 texels) and where its border's pieces are (x0, x1, y0,
-- y1): its right corners, a column of its top and bottom sides, a row of its right side.
UI.UNIT = {
  atlas = "UI-HUD-UnitFrame-Player-PortraitOn", w = 396, h = 142,
  TR = { 380, 392, 21, 33 }, BR = { 380, 392, 109, 121 },
  T = { 299.5, 300.5, 21, 33 }, B = { 299.5, 300.5, 109, 121 }, R = { 380, 392, 74.5, 75.5 },
  size = 6,      -- a piece, UI units
}
local DRAWN = "Interface\\AddOns\\" .. ns.name .. "\\media\\Border"
local DRAWN_TEX, DRAWN_BOX = 64, 16        -- the drawn file, texels; a corner's box (8 UI units)

local function AtlasBox(atlas)
  local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(atlas)
  if type(info) ~= "table" or not info.file then return nil end
  return info.file, info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
end

-- the nine pieces on their parent's edges; a side left open (no line, no corners, the sides
-- running on) for a frame joined there
local function Lay(P, C, openTop, openBottom)
  for _, k in ipairs({ "TL", "TR", "BL", "BR" }) do P[k]:ClearAllPoints(); P[k]:SetSize(C, C) end
  P.TL:SetPoint("TOPLEFT"); P.TR:SetPoint("TOPRIGHT"); P.BL:SetPoint("BOTTOMLEFT"); P.BR:SetPoint("BOTTOMRIGHT")
  P.TL:SetShown(not openTop); P.TR:SetShown(not openTop); P.T:SetShown(not openTop)
  P.BL:SetShown(not openBottom); P.BR:SetShown(not openBottom); P.B:SetShown(not openBottom)
  local top, bottom = openTop and 0 or C, openBottom and 0 or C
  P.T:ClearAllPoints(); P.T:SetPoint("TOPLEFT", C, 0); P.T:SetPoint("TOPRIGHT", -C, 0); P.T:SetHeight(C)
  P.B:ClearAllPoints(); P.B:SetPoint("BOTTOMLEFT", C, 0); P.B:SetPoint("BOTTOMRIGHT", -C, 0); P.B:SetHeight(C)
  P.L:ClearAllPoints(); P.L:SetPoint("TOPLEFT", 0, -top); P.L:SetPoint("BOTTOMLEFT", 0, bottom); P.L:SetWidth(C)
  P.R:ClearAllPoints(); P.R:SetPoint("TOPRIGHT", 0, -top); P.R:SetPoint("BOTTOMRIGHT", 0, bottom); P.R:SetWidth(C)
end

local function Wrap(P, C, kind)
  local o = { pieces = P, kind = kind }
  function o.Layout(_, openTop, openBottom) Lay(P, C, openTop, openBottom) end
  function o:SetShown(on) for _, t in pairs(P) do t:SetShown(on) end; if on then self:Layout(false, false) end end
  o:Layout(false, false)
  return o
end

local function UnitFrameBorder(parent)
  local U = UI.UNIT
  local file, L, R, T, Bt = AtlasBox(U.atlas)
  if not file then return nil end
  local P = {}
  local function piece(key, p, mirror)
    local x0, x1 = L + (R - L) * p[1] / U.w, L + (R - L) * p[2] / U.w
    local y0, y1 = T + (Bt - T) * p[3] / U.h, T + (Bt - T) * p[4] / U.h
    if mirror then x0, x1 = x1, x0 end
    local t = parent:CreateTexture(nil, "BORDER")
    t:SetTexture(file)
    t:SetTexCoord(x0, x1, y0, y1)
    P[key] = t
  end
  piece("TL", U.TR, true); piece("TR", U.TR); piece("BL", U.BR, true); piece("BR", U.BR)
  piece("T", U.T); piece("B", U.B); piece("L", U.R, true); piece("R", U.R)
  return Wrap(P, U.size, "unitframe")
end

local function DrawnBorder(parent)
  local k, e = DRAWN_BOX / DRAWN_TEX, 0.5 / DRAWN_TEX
  local function Piece(l, r, t, b)
    local tex = parent:CreateTexture(nil, "BORDER")
    tex:SetTexture(DRAWN); tex:SetTexCoord(l, r, t, b)
    return tex
  end
  local P = {}
  P.TL = Piece(0, k, 0, k); P.TR = Piece(1 - k, 1, 0, k); P.BL = Piece(0, k, 1 - k, 1); P.BR = Piece(1 - k, 1, 1 - k, 1)
  P.T = Piece(0.5 - e, 0.5 + e, 0, k); P.B = Piece(0.5 - e, 0.5 + e, 1 - k, 1)
  P.L = Piece(0, k, 0.5 - e, 0.5 + e); P.R = Piece(1 - k, 1, 0.5 - e, 0.5 + e)
  return Wrap(P, DRAWN_BOX / 2, "drawn")
end

-- A bronze frame on `parent` (its edges on the parent's): :Layout(openTop, openBottom), :SetShown(on).
-- The player frame's pieces, else the drawn one; nil only if neither can be made.
function UI.NewBorder(parent)
  local ok, o = pcall(UnitFrameBorder, parent)
  if ok and o then return o end
  local ok2, d = pcall(DrawnBorder, parent)
  return ok2 and d or nil
end

-- A one-pixel line kept whole at any scale (3.0.0: snapped to the screen's pixels, a 1 px line could
-- vanish at some scales and spots: the +/- showed only its upright)
function UI.Crisp(t)
  if t.SetSnapToPixelGrid then pcall(t.SetSnapToPixelGrid, t, false) end
  if t.SetTexelSnappingBias then pcall(t.SetTexelSnappingBias, t, 0) end
end

-- A small square button (the headings' +/-, the top bar's fold): a dark fill in a bronze rim, a
-- bronze minus, the plus's upright shown while folded; brighter while the mouse is over it.
function UI.FoldButton(parent, size)
  local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
  b:SetSize(size or 13, size or 13)
  b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  local function bar(w, h)
    local t = b:CreateTexture(nil, "ARTWORK")
    t:SetTexture("Interface\\Buttons\\WHITE8X8")
    t:SetSize(w, h); t:SetPoint("CENTER")
    UI.Crisp(t)
    return t
  end
  local s = size or 13
  b.h = bar(math.floor(s * 0.55), 1)
  b.v = bar(1, math.floor(s * 0.55))
  function b.Paint(open, hover)
    local c, d = UI.BRONZE, UI.BUTTON_BG
    b:SetBackdropColor(d[1], d[2], d[3], hover and 1 or 0.85)
    b:SetBackdropBorderColor(c[1], c[2], c[3], hover and 1 or 0.7)
    local g = hover and { 1, 0.86, 0.5 } or { 1, 0.82, 0 }
    b.h:SetVertexColor(g[1], g[2], g[3], 1); b.v:SetVertexColor(g[1], g[2], g[3], 1)
    b.v:SetShown(not open)
  end
  b.open = true
  b:SetScript("OnEnter", function(self) self.hover = true; self.Paint(self.open, true); if self.OnHover then self.OnHover(self, true) end end)
  b:SetScript("OnLeave", function(self) self.hover = false; self.Paint(self.open, false); if self.OnHover then self.OnHover(self, false) end end)
  function b.SetOpen(open) b.open = open and true or false; b.Paint(b.open, b.hover) end
  b.Paint(true, false)
  return b
end

-- The game's colour for a quest of this level (red: far above you ... grey: low level), as a hex
-- string; nil when the client can't tell (the caller keeps its own colour).
function UI.LevelHex(level)
  if type(level) ~= "number" or level <= 0 or not GetQuestDifficultyColor then return nil end
  local ok, c = pcall(GetQuestDifficultyColor, level)
  if not ok or type(c) ~= "table" or type(c.r) ~= "number" then return nil end
  return format("%02x%02x%02x", math.floor(c.r * 255 + 0.5), math.floor(c.g * 255 + 0.5), math.floor(c.b * 255 + 0.5))
end

-- (3.0.0) The top bar's settings button: a gear alone, no box. The gear of the game's cursor for
-- things you can use (atlas "cursor_interact_128"), cut to the gear: its art is the gear (21..121 of
-- 128) with the cursor's pointer in the top left corner; a round mask takes the pointer's tip (test 7).
-- Else the game's "gear" atlas, else its old options button. Dim bronze, bright on hover.
UI.GEAR = { atlas = "cursor_interact_128", size = 128, x0 = 21, x1 = 122 }
UI.GEAR_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
function UI.GearButton(parent, size)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(size or 16, size or 16)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  local G = UI.GEAR
  local file, L, R, T, Bt = AtlasBox(G.atlas)
  if file then
    local u0, u1 = G.x0 / G.size, G.x1 / G.size
    b.icon:SetTexture(file)
    b.icon:SetTexCoord(L + (R - L) * u0, L + (R - L) * u1, T + (Bt - T) * u0, T + (Bt - T) * u1)
    b.art = "cursor"
    local ok, m = pcall(b.CreateMaskTexture, b)
    if ok and m and m.SetTexture then
      m:SetAllPoints(b.icon)
      m:SetTexture(UI.GEAR_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
      if pcall(b.icon.AddMaskTexture, b.icon, m) then b.mask = m end
    end
  elseif pcall(b.icon.SetAtlas, b.icon, "gear", false) and b.icon.GetAtlas and b.icon:GetAtlas() then
    b.art = "gear"
  else
    b.icon:SetTexture("Interface\\Buttons\\UI-OptionsButton"); b.art = "texture"
  end
  function b.Paint(hover)
    if hover then b.icon:SetVertexColor(1, 1, 1) else b.icon:SetVertexColor(0.85, 0.78, 0.62) end
    b.icon:SetAlpha(hover and 1 or 0.9)
  end
  b.Paint(false)
  return b
end

-- (3.0.0 test 6) A small text button in the +/-'s look (the headings' Zone / All): the same dark fill
-- and bronze rim, the same height, the word in the +/-'s gold; brighter while the mouse is over it.
function UI.PaintTextButton(b, text, hover)
  local c, d = UI.BRONZE, UI.BUTTON_BG
  b:SetBackdropColor(d[1], d[2], d[3], hover and 1 or 0.85)
  b:SetBackdropBorderColor(c[1], c[2], c[3], hover and 1 or 0.7)
  if hover then text:SetTextColor(1, 0.86, 0.5) else text:SetTextColor(1, 0.82, 0) end
end
