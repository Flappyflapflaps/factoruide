-- Clean chat (`hudChat`): the game's chat windows show only their text. The tabs, the buttons
-- beside them (friends, voice, channels, the chat menu, text to speech), the background and the
-- scroll bar fade out, and fade back in while the mouse is over the chat, while you type, and in
-- Edit Mode. A tab flashing for a new whisper stays visible. Messages show and fade as the game's
-- chat settings say: the text is not touched.
--
-- Only the alpha of the game's chat parts is changed: nothing is moved, hidden, reparented or
-- protected. The game sets their alpha as it fades them (FloatingChatFrame.lua); a hook after each
-- of its SetAlpha keeps what the game wanted and scales it by our fade, so its own look under the
-- mouse is kept (the background at the window's opacity, the tabs at their alphas).
--
-- Left alone when another add-on draws the chat (Prat, Chattynator, Glass, Chatter, ElvUI's chat).

local FG = Factoruide
local Hud = FG.Hud

local HudChat = { status = {} }
FG.HudChat = HudChat

HudChat.FADE_IN = 0.15 -- seconds from hidden to shown
HudChat.FADE_OUT = 0.6 -- and back
HudChat.LINGER = 0.5 -- seconds shown after the mouse leaves (the game's own fade waits 1 more)
HudChat.LOOK = 0.1 -- seconds between looks at the mouse and the edit box

-- The chat frame's textures (the game's CHAT_FRAME_TEXTURES, Mainline 12), for a client without it.
local TEXTURES = {
    "Background",
    "TopLeftTexture",
    "BottomLeftTexture",
    "TopRightTexture",
    "BottomRightTexture",
    "LeftTexture",
    "RightTexture",
    "BottomTexture",
    "TopTexture",
    "ButtonFrameBackground",
    "ButtonFrameTopLeftTexture",
    "ButtonFrameBottomLeftTexture",
    "ButtonFrameTopRightTexture",
    "ButtonFrameBottomRightTexture",
    "ButtonFrameLeftTexture",
    "ButtonFrameRightTexture",
    "ButtonFrameBottomTexture",
    "ButtonFrameTopTexture",
}

-- The buttons around the chat, by their global names (the first three are on every current client).
HudChat.BUTTONS = {
    "QuickJoinToastButton",
    "ChatFrameChannelButton",
    "ChatFrameMenuButton",
    "ChatFrameToggleVoiceDeafenButton",
    "ChatFrameToggleVoiceMuteButton",
    "TextToSpeechButtonFrame",
    "TextToSpeechButton",
    "FriendsMicroButton",
    "GeneralDockManagerOverflowButton",
    "CombatLogQuickButtonFrame_Custom",
}
local EXPECTED = 3

--- The add-on that draws the chat itself (then nothing is done), nil for none.
function HudChat.Owner()
    for _, name in ipairs({ "Prat-3.0", "Chattynator", "Glass", "Chatter" }) do
        if Hud.Loaded(name) then return name end
    end
    local elv = _G.ElvUI and _G.ElvUI[1]
    if elv and Hud.Loaded("ElvUI") then
        local chat = elv.private and elv.private.chat
        if not chat or chat.enable ~= false then return "ElvUI" end
    end
    return nil
end

--- The fade a step of `elapsed` seconds later, going to `target` (0 or 1).
function HudChat.Step(fade, target, elapsed)
    if target > fade then return math.min(target, fade + elapsed / HudChat.FADE_IN) end
    return math.max(target, fade - elapsed / HudChat.FADE_OUT)
end

-- The parts faded ---------------------------------------------------------------------------------

local parts = setmetatable({}, { __mode = "k" }) -- object -> { raw = its SetAlpha, wanted, keep }
local hoverable = setmetatable({}, { __mode = "k" }) -- the parts that are frames (not textures)
local fade = 1 -- 0: chat text only, 1: the game's look
local count = { windows = 0, buttons = 0, found = {} }

local function Shown(obj) return obj.IsShown == nil or FG.Readable(obj:IsShown()) end

--- The alpha the part gets now: what the game wanted, scaled by the fade (not for a kept one).
local function Paint(obj, p)
    local k = (p.keep and p.keep(obj)) and 1 or fade
    p.busy = true
    p.raw(obj, p.wanted * k)
    p.busy = false
end

--- Fade `obj` with the chat from now on (once; `keep(obj)` true keeps it at the game's alpha).
local function Track(obj, keep)
    if type(obj) ~= "table" or parts[obj] or type(obj.SetAlpha) ~= "function" then return obj ~= nil end
    local p = { raw = obj.SetAlpha, wanted = Hud.Num(obj.GetAlpha and obj:GetAlpha()) or 1, keep = keep }
    parts[obj] = p
    if obj.GetObjectType and obj:GetObjectType() ~= "Texture" then hoverable[obj] = true end
    if hooksecurefunc then
        hooksecurefunc(obj, "SetAlpha", function(self, alpha)
            if p.busy then return end
            p.wanted = Hud.Num(alpha) or p.wanted
            if fade < 1 then Paint(self, p) end
        end)
    end
    Paint(obj, p)
    return true
end

local function Alerting(tab)
    local util = _G.ChatFrameUtil
    if util and util.IsTabAlerting then
        local ok, alerting = pcall(util.IsTabAlerting, tab)
        if ok then return FG.Readable(alerting) and true or false end
    end
    return tab.alerting == true
end

--- The chat windows' names (the game's list, with the temporary whisper windows).
local function Windows()
    if type(_G.CHAT_FRAMES) == "table" and #_G.CHAT_FRAMES > 0 then return _G.CHAT_FRAMES end
    local out = {}
    for i = 1, (tonumber(_G.NUM_CHAT_WINDOWS) or 10) do
        out[i] = "ChatFrame" .. i
    end
    return out
end

--- Look for chat parts not faded yet (new whisper windows, the combat log's filter bar).
function HudChat:Scan()
    local windows = 0
    local textures = type(_G.CHAT_FRAME_TEXTURES) == "table" and _G.CHAT_FRAME_TEXTURES or TEXTURES
    for _, name in ipairs(Windows()) do
        local frame = _G[name]
        if type(frame) == "table" then
            windows = windows + 1
            for _, suffix in ipairs(textures) do
                Track(_G[name .. suffix])
            end
            Track(_G[name .. "Tab"], Alerting)
            Track(Hud.Region(frame.buttonFrame) or _G[name .. "ButtonFrame"])
            Track(Hud.Region(frame.ScrollBar))
            Track(Hud.Region(frame.ScrollToBottomButton))
            Track(Hud.Region(frame.ResizeButton) or _G[name .. "ResizeButton"])
        end
    end
    local dock = _G.GENERAL_CHAT_DOCK or _G.GeneralDockManager
    if type(dock) == "table" then Track(Hud.Region(dock.overflowButton)) end
    local buttons = 0
    for i, name in ipairs(self.BUTTONS) do
        if Track(_G[name]) then
            buttons = buttons + 1
            if i <= EXPECTED then count.found[name] = true end
        end
    end
    count.windows, count.buttons = windows, buttons
end

-- When the chat shows ------------------------------------------------------------------------------

local function Over(obj) return type(obj) == "table" and obj.IsMouseOver and FG.Readable(obj:IsMouseOver()) end

--- Whether you are typing in the chat.
function HudChat.Typing()
    local util = _G.ChatFrameUtil
    local active = (util and util.GetActiveWindow and util.GetActiveWindow())
        or (_G.ChatEdit_GetActiveWindow and _G.ChatEdit_GetActiveWindow())
        or _G.ACTIVE_CHAT_EDIT_BOX
    if type(active) == "table" and Shown(active) then return true end
    for _, name in ipairs(Windows()) do
        local box = _G[name .. "EditBox"]
        if type(box) == "table" and box.HasFocus and FG.Readable(box:HasFocus()) then return true end
    end
    return false
end

--- Whether the mouse is over a chat window (with its tabs above), one of its parts or buttons, or
--- the game has faded a window in itself (it waits for the mouse to stop).
function HudChat.Hovered()
    for _, name in ipairs(Windows()) do
        local frame = _G[name]
        if type(frame) == "table" and Shown(frame) then
            if frame.hasBeenFaded == true then return true end
            -- Tabs above, the buttons' column on the left, the scroll bar on the right.
            if frame.IsMouseOver and FG.Readable(frame:IsMouseOver(32, -4, -36, 24)) then return true end
        end
    end
    for obj in pairs(hoverable) do
        if Shown(obj) and Over(obj) then return true end
    end
    return false
end

local function EditMode()
    local edit = _G.EditModeManagerFrame
    return type(edit) == "table" and edit.IsEditModeActive and FG.Readable(edit:IsEditModeActive()) and true or false
end

--- Whether the chat's parts should show now.
function HudChat.Wanted() return HudChat.Typing() or EditMode() or HudChat.Hovered() end

--- Set the fade and repaint the parts.
function HudChat.SetFade(v)
    if v == fade then return end
    fade = v
    for obj, p in pairs(parts) do
        Paint(obj, p)
    end
end

--- The fade now (for /fg check and the tests).
function HudChat.Fade() return fade end

-- Applying --------------------------------------------------------------------------------------

local driver
local since, scanned, looked = 0, 0, 0
local wanted = false

local function Tick(_, elapsed)
    elapsed = tonumber(elapsed) or 0
    scanned, looked = scanned + elapsed, looked + elapsed
    if scanned >= 1 then
        scanned = 0
        HudChat:Scan()
    end
    if not FG:Get("hudChat") then
        HudChat.SetFade(1)
        return
    end
    if looked >= HudChat.LOOK then
        looked = 0
        wanted = HudChat.Wanted()
    end
    if wanted then
        since = 0
    else
        since = since + elapsed
    end
    local target = since < HudChat.LINGER and 1 or 0
    if fade ~= target then HudChat.SetFade(HudChat.Step(fade, target, elapsed)) end
end

--- Run the fade (`elapsed` seconds later; the driver frame calls it every frame).
function HudChat.Tick(elapsed)
    local ok, err = pcall(Tick, driver, elapsed)
    if not ok then FG:Error("hudChat", err) end
end

function HudChat:Apply()
    if self.status.applied or not CreateFrame then return end
    if not FG:Get("hudChat") then
        self.status.off = true
        return
    end
    local owner = self.Owner() or Hud.Classic()
    if owner then
        self.status.owner = owner
        return
    end
    self.status.applied, self.status.off = true, nil
    since, looked, wanted = HudChat.LINGER, HudChat.LOOK, false -- hidden from the start
    self:Scan()
    driver = CreateFrame("Frame", "FactoruideHudChat")
    driver:SetScript("OnUpdate", function(_, elapsed) HudChat.Tick(elapsed) end)
end

FG:OnSetting("hudChat", function(on)
    if on and not HudChat.status.applied then
        HudChat.status.off = nil
        local ok, err = pcall(HudChat.Apply, HudChat)
        if not ok then FG:Error("hudChat", err) end
    elseif not on and HudChat.status.applied then
        HudChat.SetFade(1)
    end
end)

FG:On("PLAYER_LOGIN", function()
    local ok, err = pcall(HudChat.Apply, HudChat)
    if not ok then FG:Error("hudChat", err) end
end)

--- Lines for /fg check: what the clean chat did here, the game's buttons it did not find.
function HudChat:Check(Add, OK, LOOK)
    local s = self.status
    if s.off then
        Add(OK, "Clean chat: off (Immersion, in /fg)")
    elseif s.owner then
        Add(OK, "Clean chat: left to %s, which draws the chat", s.owner)
    elseif s.applied then
        Add(
            count.windows > 0 and OK or LOOK,
            "Clean chat: on, %d chat windows, %d buttons fade with them",
            count.windows,
            count.buttons
        )
        local missing = {}
        for i = 1, EXPECTED do
            if not count.found[self.BUTTONS[i]] then missing[#missing + 1] = self.BUTTONS[i] end
        end
        if #missing > 0 then Add(LOOK, "Chat buttons not found (may still show): %s", table.concat(missing, ", ")) end
    end
end
