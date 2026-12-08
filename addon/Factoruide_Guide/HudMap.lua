-- Minimap style (`hudMap`, applied at login): the game's round minimap, where Edit Mode puts it,
-- drawn as a translucent parchment globe: a warm sepia tint and a sandy veil over the map
-- (`hudMapTint`), a soft vignette and sheen, a thin gold ring with an arrow notch at the top, the
-- time above it (`hudClock`: left click the game's clock and stopwatch, right click the calendar),
-- the zone's name below, and the game's minimap buttons (tracking, mail, calendar...) as small
-- gold coins on a halo arc on the left. Mouse wheel zooms. The game's frames are only made
-- invisible or moved next to the map, none is secure.
--
-- Left alone when another add-on draws the minimap (SexyMap, BasicMinimap, ElvUI's minimap,
-- ClassicUI, Leatrix Plus's minimap changes). The game's frame names differ between clients (WoW
-- Forever's minimap header was redone): each is looked for under its known names, what is not
-- found is listed by /fg check.

local FG = Factoruide
local T = FG.T
local Hud = FG.Hud
local MEDIA = Hud.MEDIA

local HudMap = { status = { found = {}, missing = {} } }
FG.HudMap = HudMap

local L = {
    clock = T("Time"),
    clockLeft = T("Left click: the game's clock and stopwatch"),
    clockRight = T("Right click: the calendar"),
}

-- The textures are drawn for a map of radius 200 on 512 px (hud_media.py MAP_R, MAP_N).
local SPREAD = 512 / 400
local RING = 201.5 / 200 -- the ring's radius, in the map's radii
local HALO = 226 / 200 -- the halo arc's (the coins sit on it)

--- The point at `angle` degrees (0: right, counter-clockwise) on a circle of `radius`.
function HudMap.ArcPoint(angle, radius)
    local a = math.rad(angle)
    return math.cos(a) * radius, math.sin(a) * radius
end

--- The add-on that draws the minimap itself (then the style is not applied), nil for none.
function HudMap.Owner()
    for _, name in ipairs({ "SexyMap", "BasicMinimap" }) do
        if Hud.Loaded(name) then return name end
    end
    local elv = _G.ElvUI and _G.ElvUI[1]
    if elv and Hud.Loaded("ElvUI") then
        local general = elv.private and elv.private.general
        local minimap = general and general.minimap
        if not minimap or minimap.enable ~= false then return "ElvUI" end
    end
    local leatrix = _G.LeaPlusDB
    if Hud.Loaded("Leatrix_Plus") and type(leatrix) == "table" and leatrix.MinimapModder == "On" then
        return "Leatrix Plus"
    end
    return Hud.LoadedPrefix("ClassicUI")
end

local function Cluster() return _G.MinimapCluster end
local function Field(frame, ...)
    for _, key in ipairs({ ... }) do
        if type(frame) ~= "table" then return nil end
        frame = frame[key]
    end
    return Hud.Region(frame)
end

-- The game's minimap art, made invisible: Mainline names first, then Classic's.
local ART = {
    { "compass", function() return _G.MinimapCompassTexture end },
    { "north", function() return _G.MinimapNorthTag end },
    { "border", function() return _G.MinimapBorder end },
    { "borderTop", function() return _G.MinimapBorderTop end },
}
-- Frames whose own textures are made invisible (their children kept: the header may hold buttons).
local ART_OF = {
    { "header", function() return Field(Cluster(), "BorderTop") end },
    { "cluster", Cluster },
    { "backdrop", function() return _G.MinimapBackdrop end },
}
-- Frames made invisible and not clickable: zoom buttons (the wheel zooms), the zone text (ours
-- below the map), the world map button.
local HIDDEN = {
    { "zoomIn", note = true, function() return Field(_G.Minimap, "ZoomIn") or _G.MinimapZoomIn end },
    { "zoomOut", note = true, function() return Field(_G.Minimap, "ZoomOut") or _G.MinimapZoomOut end },
    { "zoomArea", function() return Field(_G.Minimap, "ZoomHitArea") end },
    { "zoneText", note = true, function() return Field(Cluster(), "ZoneTextButton") or _G.MinimapZoneTextButton end },
    { "worldMap", function() return _G.MiniMapWorldMapButton end },
    { "toggle", function() return _G.MinimapToggleButton end },
}

-- The buttons around the map: where they go (degrees), the frame moved (`holder`), their own
-- borders made invisible, whether they get a coin.
HudMap.BUTTONS = {
    {
        key = "tracking",
        angle = 168,
        find = function() return Field(Cluster(), "Tracking") or _G.MiniMapTrackingFrame or _G.MiniMapTracking end,
        art = function(f) return { f.Background, _G.MiniMapTrackingBorder, _G.MiniMapTrackingBackground } end,
    },
    {
        key = "mail",
        angle = 196,
        find = function() return Field(Cluster(), "IndicatorFrame", "MailFrame") or _G.MiniMapMailFrame end,
        holder = function() return Field(Cluster(), "IndicatorFrame") end,
        art = function() return { _G.MiniMapMailBorder } end,
    },
    {
        key = "calendar",
        angle = 224,
        find = function() return _G.GameTimeFrame end,
    },
    {
        key = "lfg",
        angle = 140,
        find = function() return _G.MiniMapLFGFrame or _G.LFGMinimapFrame end,
        art = function() return { _G.MiniMapLFGFrameBorder, _G.LFGMinimapFrameBorder } end,
    },
    {
        key = "battlefield",
        angle = 250,
        find = function() return _G.MiniMapBattlefieldFrame end,
        art = function() return { _G.MiniMapBattlefieldBorder } end,
    },
    {
        key = "landing",
        angle = 116,
        find = function() return _G.ExpansionLandingPageMinimapButton end,
    },
    { key = "addons", angle = 32, find = function() return _G.AddonCompartmentFrame end },
    {
        key = "difficulty",
        angle = 56,
        coin = false,
        find = function() return Field(Cluster(), "InstanceDifficulty") or _G.MiniMapInstanceDifficulty end,
    },
}

local map, overlay, ring
local coins = {}
local size -- the minimap's width when last laid out

local function FadeArt(frame)
    if type(frame) ~= "table" or not frame.GetRegions then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.GetObjectType and region:GetObjectType() == "Texture" then region:SetAlpha(0) end
    end
end

local function Note(key, found)
    local list = HudMap.status[found and "found" or "missing"]
    list[#list + 1] = key
end

local function HideArt()
    for _, entry in ipairs(ART) do
        local f = entry[2]()
        if f then
            Hud.Fade(f)
            if f.Hide then f:Hide() end
        end
    end
    for _, entry in ipairs(ART_OF) do
        FadeArt(entry[2]())
    end
    for _, entry in ipairs(HIDDEN) do
        local f = entry[2]()
        if entry.note then Note(entry[1], f ~= nil) end
        if f then
            Hud.Fade(f)
            if f.EnableMouse then f:EnableMouse(false) end
        end
    end
end

--- The game's clock hidden while ours shows (it is loaded late on some clients).
local function GameClock()
    local clock = _G.TimeManagerClockButton
    if type(clock) ~= "table" then return end
    local ours = FG:Get("hudClock")
    clock:SetAlpha(ours and 0 or 1)
    if clock.EnableMouse then clock:EnableMouse(not ours) end
end

-- Coins ------------------------------------------------------------------------------------------

--- Put a button on its place on the arc (in its own scale), its coin behind it.
local function PlaceButton(entry, w)
    local f = entry.find()
    if not f or not f.SetPoint then return false end
    local mover = entry.holder and entry.holder() or f
    local coinSize = w * 0.17
    local mapScale = Hud.Num(map:GetEffectiveScale()) or 1
    local own = Hud.Num(mover:GetEffectiveScale()) or 1
    local k = mapScale / own
    local x, y = HudMap.ArcPoint(entry.angle, w / 2 * HALO)
    local point, relative, _, px, py = mover:GetPoint(1)
    px, py = Hud.Num(px), Hud.Num(py)
    if
        point ~= "CENTER"
        or relative ~= map
        or math.abs((px or 0) - x * k) > 0.5
        or math.abs((py or 0) - y * k) > 0.5
    then
        mover:ClearAllPoints()
        mover:SetPoint("CENTER", map, "CENTER", x * k, y * k)
    end
    if ring and mover.SetFrameLevel then
        local level = Hud.Num(ring:GetFrameLevel()) or 1
        if (Hud.Num(mover:GetFrameLevel()) or 0) <= level then mover:SetFrameLevel(level + 2) end
    end
    if entry.coin ~= false then
        local coin = coins[f]
        if not coin then
            coin = f:CreateTexture(nil, "BACKGROUND", nil, -8)
            coin:SetTexture(MEDIA .. "Coin")
            coin:SetPoint("CENTER", f, "CENTER", 0, 0)
            coins[f] = coin
            for _, region in ipairs(entry.art and entry.art(f) or {}) do
                Hud.Fade(region)
            end
        end
        local fk = mapScale / (Hud.Num(f:GetEffectiveScale()) or 1)
        coin:SetSize(coinSize * 64 / 50 * fk, coinSize * 64 / 50 * fk)
    end
    return true
end

local function PlaceButtons(w)
    for _, entry in ipairs(HudMap.BUTTONS) do
        local ok, placed = pcall(PlaceButton, entry, w)
        if not ok then FG:Error("hudMap " .. entry.key, placed) end
        entry.found = ok and placed
    end
end

-- The globe --------------------------------------------------------------------------------------

local function Tint()
    if not overlay then return end
    local v = FG:Get("hudMapTint")
    overlay.tint:SetShown(v > 0)
    overlay.wash:SetAlpha(0.5 * v)
end

local function UpdateClock()
    if not ring then return end
    local shown = FG:Get("hudClock")
    ring.clock:SetShown(shown)
    if not shown then return end
    local text
    if GameTime_GetTime then
        local ok, t = pcall(GameTime_GetTime, true)
        text = ok and FG.Readable(t)
    end
    ring.clock.text:SetText(text or (date and date("%H:%M")) or "")
end

local function UpdateZone()
    if not ring then return end
    local zone = GetMinimapZoneText and FG.Readable(GetMinimapZoneText()) or ""
    ring.zone:SetText(zone)
end

--- Size and place everything for the map's width now.
local function Layout()
    local w = Hud.Num(map:GetWidth())
    if not w or w <= 0 then return end
    if size and math.abs(size - w) < 0.5 then
        PlaceButtons(w)
        return
    end
    size = w
    local cover = w * SPREAD
    for _, tex in ipairs({ overlay.tint, overlay.wash, overlay.glass, ring.ring }) do
        tex:SetSize(cover, cover)
    end
    local r = w / 2 * RING
    local notch = w * 0.12
    ring.notch:SetSize(notch, notch)
    ring.notch:ClearAllPoints()
    ring.notch:SetPoint("CENTER", map, "CENTER", 0, r + notch * 0.12)
    ring.clock:ClearAllPoints()
    ring.clock:SetPoint("BOTTOM", map, "CENTER", 0, r + notch * 0.55)
    ring.zone:ClearAllPoints()
    ring.zone:SetPoint("TOP", map, "CENTER", 0, -r - 5)
    ring.zone:SetWidth(w * 1.1)
    PlaceButtons(w)
end

local function ClockTooltip(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine(L.clock, 1, 0.82, 0.5)
    GameTooltip:AddLine(L.clockLeft, 0.85, 0.8, 0.7)
    GameTooltip:AddLine(L.clockRight, 0.85, 0.8, 0.7)
    GameTooltip:Show()
end

local function ClockClick(_, button)
    if button == "RightButton" then
        if ToggleCalendar then pcall(ToggleCalendar) end
        return
    end
    if TimeManager_Toggle then
        pcall(TimeManager_Toggle)
    elseif _G.TimeManagerClockButton and _G.TimeManagerClockButton.Click then
        _G.TimeManagerClockButton:Click()
    end
end

local function Create()
    local level = Hud.Num(map:GetFrameLevel()) or 1
    -- Over the map, under the guide's path dots on it (level + 2, PathLines.lua).
    overlay = CreateFrame("Frame", "FactoruideHudMapGlass", map)
    overlay:SetAllPoints(map)
    overlay:SetFrameLevel(level + 1)
    overlay.tint = overlay:CreateTexture(nil, "BACKGROUND")
    overlay.tint:SetTexture(MEDIA .. "MapTint")
    overlay.tint:SetBlendMode("MOD")
    overlay.wash = overlay:CreateTexture(nil, "BORDER")
    overlay.wash:SetTexture(MEDIA .. "MapWash")
    overlay.glass = overlay:CreateTexture(nil, "ARTWORK")
    overlay.glass:SetTexture(MEDIA .. "MapGlass")
    for _, tex in ipairs({ overlay.tint, overlay.wash, overlay.glass }) do
        tex:SetPoint("CENTER", map, "CENTER", 0, 0)
    end

    ring = CreateFrame("Frame", "FactoruideHudMapRing", map)
    ring:SetAllPoints(map)
    ring:SetFrameLevel(level + 8)
    ring.ring = ring:CreateTexture(nil, "ARTWORK")
    ring.ring:SetTexture(MEDIA .. "MapRing")
    ring.ring:SetPoint("CENTER", map, "CENTER", 0, 0)
    ring.notch = ring:CreateTexture(nil, "OVERLAY")
    ring.notch:SetTexture(MEDIA .. "MapNotch")

    local clock = CreateFrame("Button", "FactoruideHudClock", ring)
    ring.clock = clock
    clock:SetSize(90, 18)
    clock.text = clock:CreateFontString(nil, "OVERLAY")
    clock.text:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 13, "")
    clock.text:SetShadowOffset(1, -1)
    clock.text:SetTextColor(1, 0.92, 0.76)
    clock.text:SetPoint("CENTER", clock, "CENTER", 4, 0)
    clock.sun = clock:CreateTexture(nil, "OVERLAY")
    clock.sun:SetTexture(MEDIA .. "Spark")
    clock.sun:SetBlendMode("ADD")
    clock.sun:SetSize(18, 18)
    clock.sun:SetPoint("RIGHT", clock.text, "LEFT", -2, 0)
    clock:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    clock:SetScript("OnClick", ClockClick)
    clock:SetScript("OnEnter", ClockTooltip)
    clock:SetScript("OnLeave", function() GameTooltip:Hide() end)

    ring.zone = ring:CreateFontString(nil, "OVERLAY")
    ring.zone:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 11, "")
    ring.zone:SetShadowOffset(1, -1)
    ring.zone:SetTextColor(1, 0.86, 0.6)
    ring.zone:SetJustifyH("CENTER")
    ring.zone:SetWordWrap(false)
end

function HudMap:Apply()
    if self.status.applied or not CreateFrame then return end
    map = _G.Minimap
    if type(map) ~= "table" or not map.GetWidth then return end
    if not FG:Get("hudMap") then
        self.status.off = true
        return
    end
    local owner = self.Owner() or Hud.Classic()
    if owner then
        self.status.owner = owner
        return
    end
    self.status.applied = true
    HideArt()
    GameClock()
    Create()
    Tint()
    Layout()
    UpdateClock()
    UpdateZone()
    -- The wheel zooms, where the client does not already.
    if map.GetScript and not map:GetScript("OnMouseWheel") and map.SetZoom then
        map:EnableMouseWheel(true)
        map:SetScript("OnMouseWheel", function(self, delta)
            local zoom, levels = self:GetZoom(), self:GetZoomLevels()
            self:SetZoom(math.max(0, math.min(levels - 1, zoom + (delta > 0 and 1 or -1))))
        end)
    end
    FG:OnSetting("hudMapTint", Tint)
    FG:OnSetting("hudClock", function()
        GameClock()
        UpdateClock()
    end)
    if map.HookScript then map:HookScript("OnSizeChanged", function() Layout() end) end
    -- Edit Mode and the game move the buttons back now and then: put again where they go.
    if C_Timer and C_Timer.NewTicker then
        C_Timer.NewTicker(1, function()
            local ok, err = pcall(function()
                Layout()
                UpdateClock()
            end)
            if not ok then FG:Error("hudMap", err) end
        end)
    end
end

for _, event in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA", "PLAYER_ENTERING_WORLD" }) do
    FG:On(event, function() pcall(UpdateZone) end)
end

FG:On("ADDON_LOADED", function(name)
    if name == "Blizzard_TimeManager" and HudMap.status.applied then pcall(GameClock) end
end)

FG:On("PLAYER_LOGIN", function()
    local ok, err = pcall(HudMap.Apply, HudMap)
    if not ok then FG:Error("hudMap", err) end
end)

--- Lines for /fg check: what the style did here, the game's frames it did not find.
function HudMap:Check(Add, OK, LOOK)
    local s = self.status
    if s.off then
        Add(OK, "Minimap style: off (Immersion, in /fg)")
    elseif s.owner then
        Add(OK, "Minimap style: left to %s, which draws the minimap", s.owner)
    elseif s.applied then
        local missing = {}
        for _, entry in ipairs(self.BUTTONS) do
            if not entry.found then missing[#missing + 1] = entry.key end
        end
        Add(
            OK,
            "Minimap style: on; buttons not on this client: %s",
            #missing > 0 and table.concat(missing, ", ") or T("none")
        )
        local frames = s.missing
        if #frames > 0 then Add(LOOK, "Minimap frames not found (may still show): %s", table.concat(frames, ", ")) end
    end
end
