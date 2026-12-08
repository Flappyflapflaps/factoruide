-- Action bar style (`hudBars`, applied at login): the game's own action buttons, left where Edit
-- Mode (or Dominos) puts them, drawn as rounded smoked glass slots with an ember rim (`hudGlow`),
-- on a smoked glass panel behind the two bottom bars, with a thin amber XP bar under them
-- (`hudXp`, the game's own XP bar hidden while it shows). The game's buttons keep everything they
-- do (key bindings, pages, stances, cooldowns, macros, range): only textures are changed or added,
-- nothing is moved or reparented, so nothing secure is touched (no taint, works in combat).
--
-- Left alone when another add-on draws the bars (ElvUI's bars, Bartender4, ClassicUI); with Masque
-- the buttons keep Masque's look, the panel and the XP bar are still drawn. With Dominos its
-- buttons get the style too. Textures: Media/Hud (addon/tools/hud_media.py draws them).

local FG = Factoruide
local T = FG.T

local Hud = FG.Hud or {}
FG.Hud = Hud
Hud.MEDIA = "Interface\\AddOns\\Factoruide_Guide\\Media\\Hud\\"
local MEDIA = Hud.MEDIA

local HudBars = { status = {} }
FG.HudBars = HudBars

local L = {
    xp = T("Experience"),
    xpLine = T("%s / %s (%d%%)"),
    rested = T("Rested: %s (%d%% of the level)"),
    left = T("To the next level: %s"),
}

--- Whether add-on `name` is loaded.
function Hud.Loaded(name)
    local loaded = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    return loaded ~= nil and FG.Readable(loaded(name)) and true or false
end

--- The first loaded add-on whose name starts with `prefix`, nil for none.
function Hud.LoadedPrefix(prefix)
    local count = (C_AddOns and C_AddOns.GetNumAddOns) or GetNumAddOns
    local info = (C_AddOns and C_AddOns.GetAddOnInfo) or GetAddOnInfo
    if not count or not info then return nil end
    for i = 1, count() do
        local name = info(i)
        if type(name) == "string" and name:sub(1, #prefix) == prefix and Hud.Loaded(name) then return name end
    end
    return nil
end

--- A number the game gave, nil when it is not one or is secret.
function Hud.Num(v)
    if type(v) ~= "number" then return nil end
    return FG.Readable(v)
end

--- `v` when it is a frame or texture (a table), else nil.
function Hud.Region(v) return type(v) == "table" and v or nil end

--- Make a texture or frame invisible (kept, so that the game's code using it still works).
function Hud.Fade(region)
    if type(region) ~= "table" or not region.SetAlpha then return end
    region:SetAlpha(0)
end

--- Number with thousands separated, for the XP tooltip.
function Hud.Big(n)
    local s = tostring(math.floor(n + 0.5))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

--- On a client with the classic interface (no Edit Mode: Classic Era, TBC): what stops the style,
--- nil on WoW Forever and other clients with the current interface. Only drawn and tested there.
function Hud.Classic()
    if _G.EditModeManagerFrame then return nil end
    return T("the classic interface (made for WoW Forever's)")
end

-- Who draws the bars ------------------------------------------------------------------------------

--- The add-on that draws the action bars itself (then the style is not applied), nil for none.
function HudBars.Owner()
    local elv = _G.ElvUI and _G.ElvUI[1]
    if elv and Hud.Loaded("ElvUI") then
        local private = elv.private and elv.private.actionbar
        if not private or private.enable ~= false then return "ElvUI" end
    end
    if Hud.Loaded("Bartender4") then return "Bartender4" end
    return Hud.LoadedPrefix("ClassicUI")
end

-- The buttons styled: the game's bars (Classic names as well), Dominos', stance and pet buttons.
local PREFIXES = {
    "ActionButton",
    "MultiBarBottomLeftButton",
    "MultiBarBottomRightButton",
    "MultiBarRightButton",
    "MultiBarLeftButton",
    "MultiBar5Button",
    "MultiBar6Button",
    "MultiBar7Button",
    "StanceButton",
    "PetActionButton",
}
-- The two rows the panel goes behind: the main bar and the one above it.
local ROWS = { "ActionButton", "MultiBarBottomLeftButton" }

--- The action buttons there are, each once.
function HudBars.Buttons()
    local out, seen = {}, {}
    local function Add(b)
        if type(b) == "table" and b.CreateTexture and not seen[b] then
            seen[b] = true
            out[#out + 1] = b
        end
    end
    for _, prefix in ipairs(PREFIXES) do
        for i = 1, 12 do
            Add(_G[prefix .. i])
        end
    end
    for i = 1, 180 do
        Add(_G["DominosActionButton" .. i])
    end
    return out
end

-- Buttons ----------------------------------------------------------------------------------------

local styled = setmetatable({}, { __mode = "k" })
local RIM_SPREAD = 64 / 52 -- the rim's texture: 6 px of glow around a 52 px button on 64

local function Glow() return FG:Get("hudGlow") end

local function PaintRim(b)
    local rim = styled[b] and styled[b].rim
    if not rim then return end
    local g = Glow()
    rim:SetTexture(MEDIA .. (g > 1 and "RimHot" or "Rim"))
    rim:SetAlpha(math.min(1, g))
    rim:SetShown(g > 0)
end

local function SizeRim(b)
    local rim = styled[b] and styled[b].rim
    local w, h = Hud.Num(b:GetWidth()), Hud.Num(b:GetHeight())
    if not rim or not w or not h or w <= 0 then return end
    rim:SetSize(w * RIM_SPREAD, h * RIM_SPREAD)
end

--- The game's art of a button hidden, ours on: called again whenever the game redraws its art.
local function Restyle(b)
    local name = b.GetName and b:GetName()
    local function Named(suffix) return name and _G[name .. suffix] end
    Hud.Fade(b.GetNormalTexture and b:GetNormalTexture())
    Hud.Fade(b.NormalTexture)
    Hud.Fade(Named("NormalTexture"))
    Hud.Fade(Named("NormalTexture2"))
    Hud.Fade(b.SlotArt)
    Hud.Fade(b.SlotBackground)
    Hud.Fade(Named("FloatingBG"))
    Hud.Fade(b.RightDivider)
    Hud.Fade(b.BottomDivider)

    local icon = Hud.Region(b.icon) or Hud.Region(Named("Icon"))
    if icon and icon.SetTexCoord then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    -- The icon's corners rounded like the slot: the game's mask when the button has one.
    local mask = Hud.Region(b.IconMask)
    if mask and mask.SetTexture then
        mask:SetTexture(MEDIA .. "MaskSquare", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    end
    local cooldown = Hud.Region(b.cooldown)
    if cooldown and cooldown.SetSwipeTexture then pcall(cooldown.SetSwipeTexture, cooldown, MEDIA .. "MaskSquare") end
    -- The button's own highlight, pressed and checked textures get ours (their regions only: the
    -- game sets its art on them again, and setting a secure button's textures waits for no fight).
    local function Own(getter, setter, path, blend)
        local region = b[getter] and Hud.Region(b[getter](b))
        if region and region.SetTexture then
            region:SetTexture(path)
            if blend and region.SetBlendMode then region:SetBlendMode(blend) end
            return region
        end
        if b[setter] and not (InCombatLockdown and InCombatLockdown()) then b[setter](b, path) end
    end
    Own("GetHighlightTexture", "SetHighlightTexture", MEDIA .. "Highlight", "ADD")
    Own("GetPushedTexture", "SetPushedTexture", MEDIA .. "Pushed")
    local checked = Own("GetCheckedTexture", "SetCheckedTexture", MEDIA .. "Highlight", "ADD")
    if checked and checked.SetVertexColor then checked:SetVertexColor(1, 0.85, 0.5) end
end

--- Style one button (once; its art again each time the game redraws it).
function HudBars:Style(b, plain)
    if styled[b] then return end
    local s = {}
    styled[b] = s
    if plain then return end
    s.slot = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    s.slot:SetTexture(MEDIA .. "Slot")
    s.slot:SetAllPoints(b)
    s.rim = b:CreateTexture(nil, "OVERLAY", nil, -8)
    s.rim:SetPoint("CENTER", b, "CENTER", 0, 0)
    SizeRim(b)
    PaintRim(b)
    Restyle(b)
    -- The game sets its art again on page and bar changes: after it, ours again.
    if hooksecurefunc then
        for _, method in ipairs({ "UpdateButtonArt", "Update" }) do
            if type(b[method]) == "function" then hooksecurefunc(b, method, Restyle) end
        end
    end
    if b.HookScript then b:HookScript("OnSizeChanged", SizeRim) end
end

-- The panel and the XP bar ------------------------------------------------------------------------

local PAD = 9 -- around the buttons
local XP_ROOM = 12 -- under them, for the XP bar
local panel

--- The rectangle around rectangles { left, bottom, right, top }, nil for none.
function HudBars.Union(rects)
    local l, b, r, t
    for _, rect in ipairs(rects) do
        l = l and math.min(l, rect[1]) or rect[1]
        b = b and math.min(b, rect[2]) or rect[2]
        r = r and math.max(r, rect[3]) or rect[3]
        t = t and math.max(t, rect[4]) or rect[4]
    end
    if not l then return nil end
    return l, b, r, t
end

--- XP shown (0-1) and XP with rested (0-1) from the game's numbers; nil when there is no XP to show.
function HudBars.XpParts(xp, max, rested)
    if type(xp) ~= "number" or type(max) ~= "number" or max <= 0 then return nil end
    local done = math.max(0, math.min(1, xp / max))
    return done, math.max(done, math.min(1, (xp + (tonumber(rested) or 0)) / max))
end

-- A button's rectangle in UIParent's units, nil when it has none (hidden bar, secret values).
local function Rect(b)
    local parent = b:GetParent()
    if parent and parent.IsVisible and not parent:IsVisible() then return nil end
    local l, bottom, r, t = b:GetLeft(), b:GetBottom(), b:GetRight(), b:GetTop()
    l, bottom, r, t = Hud.Num(l), Hud.Num(bottom), Hud.Num(r), Hud.Num(t)
    local scale = Hud.Num(b:GetEffectiveScale())
    local ui = UIParent.GetEffectiveScale and Hud.Num(UIParent:GetEffectiveScale()) or 1
    if not l or not bottom or not r or not t or not scale or not ui or ui == 0 then return nil end
    local k = scale / ui
    return { l * k, bottom * k, r * k, t * k }
end

--- Whether the XP bar has something to show (not at the last level, XP not turned off).
local function XpWanted()
    if not FG:Get("hudXp") then return false end
    if IsXPUserDisabled and FG.Readable(IsXPUserDisabled()) then return false end
    if IsPlayerAtEffectiveMaxLevel and FG.Readable(IsPlayerAtEffectiveMaxLevel()) then return false end
    local level, max = UnitLevel("player"), GetMaxPlayerLevel and GetMaxPlayerLevel()
    if type(max) == "number" and type(level) == "number" and level >= max then return false end
    return true
end

-- The game's XP bar, hidden while ours shows (only its look: it is kept).
local function GameXpBars() return { _G.MainStatusTrackingBarContainer, _G.MainMenuExpBar } end

local hidGameXp = false
local function ShowGameXp(shown)
    if shown and not hidGameXp then return end
    hidGameXp = not shown
    for _, bar in ipairs(GameXpBars()) do
        if type(bar) == "table" and bar.SetAlpha then
            bar:SetAlpha(shown and 1 or 0)
            if bar.EnableMouse and not (bar.IsProtected and bar:IsProtected()) then bar:EnableMouse(shown) end
        end
    end
end

local function UpdateXp()
    if not panel then return end
    local xpBar = panel.xp
    local wanted = XpWanted()
    xpBar:SetShown(wanted)
    ShowGameXp(not wanted)
    if not wanted then return end
    local done, withRested = HudBars.XpParts(
        FG.Readable(UnitXP("player")),
        FG.Readable(UnitXPMax("player")),
        GetXPExhaustion and FG.Readable(GetXPExhaustion())
    )
    if not done then return end
    xpBar.fill:SetValue(done)
    xpBar.rested:SetValue(withRested)
    local w = Hud.Num(xpBar:GetWidth()) or 0
    xpBar.spark:ClearAllPoints()
    xpBar.spark:SetPoint("CENTER", xpBar, "LEFT", w * done, 0)
    xpBar.spark:SetShown(done > 0 and done < 1)
end

local function XpTooltip(self)
    local xp, max = FG.Readable(UnitXP("player")), FG.Readable(UnitXPMax("player"))
    if not xp or not max or max <= 0 then return end
    local rested = GetXPExhaustion and FG.Readable(GetXPExhaustion()) or 0
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine(L.xp, 1, 0.82, 0.5)
    GameTooltip:AddLine(string.format(L.xpLine, Hud.Big(xp), Hud.Big(max), math.floor(xp / max * 100)), 1, 1, 1)
    GameTooltip:AddLine(string.format(L.left, Hud.Big(max - xp)), 0.85, 0.8, 0.7)
    if rested > 0 then
        GameTooltip:AddLine(string.format(L.rested, Hud.Big(rested), math.floor(rested / max * 100)), 0.5, 0.75, 1)
    end
    GameTooltip:Show()
end

local function CreatePanel()
    panel = CreateFrame("Frame", "FactoruideHudPanel", UIParent)
    panel:SetFrameStrata("LOW")
    panel:SetFrameLevel(1)
    panel.glass = panel:CreateTexture(nil, "BACKGROUND")
    panel.glass:SetTexture(MEDIA .. "Panel")
    panel.glass:SetAllPoints(panel)
    -- Sliced (rounded corners at any size) where the client can.
    if panel.glass.SetTextureSliceMargins then
        pcall(panel.glass.SetTextureSliceMargins, panel.glass, 32, 32, 32, 32)
        if Enum and Enum.UITextureSliceMode and panel.glass.SetTextureSliceMode then
            pcall(panel.glass.SetTextureSliceMode, panel.glass, Enum.UITextureSliceMode.Stretched)
        end
    end

    local xp = CreateFrame("Frame", "FactoruideHudXp", panel)
    panel.xp = xp
    xp:SetHeight(6)
    xp:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", PAD + 3, 8)
    xp:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -PAD - 3, 8)
    xp.track = xp:CreateTexture(nil, "BACKGROUND")
    xp.track:SetTexture(MEDIA .. "XpTrack")
    xp.track:SetPoint("TOPLEFT", xp, "TOPLEFT", -2, 2)
    xp.track:SetPoint("BOTTOMRIGHT", xp, "BOTTOMRIGHT", 2, -2)
    if xp.track.SetTextureSliceMargins then pcall(xp.track.SetTextureSliceMargins, xp.track, 8, 8, 8, 8) end
    for _, key in ipairs({ "rested", "fill" }) do
        local bar = CreateFrame("StatusBar", nil, xp)
        bar:SetAllPoints(xp)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        bar:SetStatusBarTexture(MEDIA .. "XpFill")
        xp[key] = bar
    end
    xp.rested:SetStatusBarColor(0.55, 0.7, 1, 0.45)
    xp.fill:SetFrameLevel(xp.rested:GetFrameLevel() + 1)
    xp.spark = xp.fill:CreateTexture(nil, "OVERLAY")
    xp.spark:SetTexture(MEDIA .. "Spark")
    xp.spark:SetBlendMode("ADD")
    xp.spark:SetSize(20, 20)
    xp:EnableMouse(true)
    xp:SetScript("OnEnter", XpTooltip)
    xp:SetScript("OnLeave", function() GameTooltip:Hide() end)
    xp:HookScript("OnSizeChanged", UpdateXp)
end

local placed = {}

--- The glass panel behind the rows (nil before the style is applied).
function HudBars.Panel() return panel end

--- The panel behind the two rows where they are now (Edit Mode moves them), shown with them.
local function Place()
    if not panel then return end
    local rects = {}
    for _, prefix in ipairs(ROWS) do
        for i = 1, 12 do
            local b = _G[prefix .. i]
            if type(b) == "table" and b.GetLeft then
                local rect = Rect(b)
                if rect then rects[#rects + 1] = rect end
            end
        end
    end
    local l, b, r, t = HudBars.Union(rects)
    if not l then
        panel:Hide()
        return
    end
    local below = XpWanted() and XP_ROOM or 0
    local want = { l - PAD, b - PAD - below, r - l + 2 * PAD, t - b + 2 * PAD + below }
    local same = true
    for i = 1, 4 do
        if not placed[i] or math.abs(placed[i] - want[i]) > 0.5 then same = false end
    end
    panel:Show()
    if same then return end
    placed = want
    panel:ClearAllPoints()
    panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", want[1], want[2])
    panel:SetSize(want[3], want[4])
    UpdateXp()
end

-- Applying --------------------------------------------------------------------------------------

--- Style the buttons there are now (Dominos and the stance bar make theirs late).
function HudBars:StyleAll()
    local plain = Hud.Loaded("Masque")
    local n = 0
    for _, b in ipairs(self.Buttons()) do
        self:Style(b, plain)
        n = n + 1
    end
    self.status.buttons = n
    self.status.masque = plain
    return n
end

local function Repaint()
    for b in pairs(styled) do
        PaintRim(b)
    end
end

function HudBars:Apply()
    if self.status.applied or not CreateFrame or not UIParent then return end
    if not FG:Get("hudBars") then
        self.status.off = true
        return
    end
    local owner = self.Owner() or Hud.Classic()
    if owner then
        self.status.owner = owner
        return
    end
    self.status.applied = true
    -- The main bar's own art (border, gryphons): the panel replaces it.
    for _, bar in ipairs({ _G.MainActionBar, _G.MainMenuBar }) do
        if type(bar) == "table" then
            Hud.Fade(bar.BorderArt)
            Hud.Fade(bar.EndCaps)
            Hud.Fade(bar.Background)
        end
    end
    self:StyleAll()
    CreatePanel()
    Place()
    UpdateXp()
    FG:OnSetting("hudGlow", Repaint)
    FG:OnSetting("hudXp", function()
        placed = {}
        Place()
        UpdateXp()
    end)
    -- Edit Mode moves the bars and Dominos makes buttons late: looked at a few times a second.
    if C_Timer and C_Timer.NewTicker then
        local n = 0
        C_Timer.NewTicker(0.25, function()
            local ok, err = pcall(function()
                Place()
                n = n + 1
                if n % 20 == 0 then HudBars:StyleAll() end
            end)
            if not ok then FG:Error("hudBars", err) end
        end)
    end
end

for _, event in ipairs({
    "PLAYER_XP_UPDATE",
    "UPDATE_EXHAUSTION",
    "PLAYER_LEVEL_UP",
    "DISABLE_XP_GAIN",
    "ENABLE_XP_GAIN",
}) do
    FG:On(event, function()
        local ok, err = pcall(UpdateXp)
        if not ok then FG:Error("hudXp", err) end
    end)
end

FG:On("PLAYER_LOGIN", function()
    local ok, err = pcall(HudBars.Apply, HudBars)
    if not ok then FG:Error("hudBars", err) end
end)

--- Lines for /fg check: what the style did here.
function HudBars:Check(Add, OK, LOOK)
    local s = self.status
    if s.off then
        Add(OK, "Action bar style: off (Immersion, in /fg)")
    elseif s.owner then
        Add(OK, "Action bar style: left to %s, which draws the bars", s.owner)
    elseif s.applied then
        Add(
            (s.buttons or 0) >= 12 and OK or LOOK,
            "Action bar style: %d buttons found%s",
            s.buttons or 0,
            s.masque and T(" (Masque styles them)") or ""
        )
        Add(
            panel and panel:IsShown() and OK or LOOK,
            "Action bar panel: %s",
            panel and panel:IsShown() and T("shown") or T("no bar found to go behind")
        )
    end
end
