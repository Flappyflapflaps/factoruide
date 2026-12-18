-- A stand-in for the game, for the OneKey tests: frames that remember where they are and what
-- they draw (so a picture of the window can be made), the restricted environment of secure
-- snippets (only what the game allows there), and a small model of how macro lines behave
-- (cooldowns, the global cooldown, channels, /castsequence as Blizzard's CastSequenceManager.lua
-- does it), so a rotation can be pressed many times and the casts checked.
local game = {
    combat = false,
    mods = {},
    spellbook = {},
    future = {},
    macros = {},
    timers = {},
    cursor = nil,
    cvars = { Sound_EnableErrorSpeech = "1" },
    over = {}, -- frames the mouse is over
    -- the fight model
    now = 0,
    gcdUntil = 0,
    castUntil = 0,
    channelUntil = 0,
    ready = {}, -- spell -> time its cooldown ends
    target = "enemy", -- "enemy", "dead", "none", "friend"
    mouseover = "none", -- the same, for what is under the mouse
    tickers = {},
    targetId = 1,
    log = {}, -- { t =, spell =, on = }
    clipped = 0, -- casts that cut a channel short
    sequences = {},
    spells = {}, -- lower name -> { cd =, cast =, channel =, aim = "harm" | "self" | "none" }
    apiAim = true, -- C_Spell.IsSpellHarmful / IsSpellHelpful answer
    -- WoW Forever (and the current game): a "/click" in macro text does not press a button that
    -- casts. false = an older game, where it does.
    forever = true,
    refused = 0, -- "/click" lines the game refused
    slots = {}, -- action slot -> macro name
    bindings = {}, -- binding command -> { key ... }
    overrides = {}, -- key -> { owner =, target =, priority = }
}

function game.learn(...)
    for _, s in ipairs({ ... }) do
        game.spellbook[#game.spellbook + 1] = s
    end
end

-- ---------------------------------------------------------------------------------------------
-- Regions with geometry. Only the widget methods listed here exist (calling another one fails).
-- ---------------------------------------------------------------------------------------------
local Region = {}
Region.__index = Region

local function new(kind, parent)
    local r = setmetatable({}, Region)
    rawset(r, "_kind", kind)
    rawset(r, "_parent", parent or false)
    rawset(r, "_shown", true)
    rawset(r, "_points", {})
    rawset(r, "_attr", {})
    rawset(r, "_refs", {})
    rawset(r, "_scripts", {})
    rawset(r, "_regions", {})
    rawset(r, "_children", {})
    rawset(r, "_text", false)
    rawset(r, "_w", false)
    rawset(r, "_h", false)
    return r
end
local function opt(r, k) return rawget(r, k) end

function Region:SetSize(w, h)
    assert(type(w) == "number" and type(h) == "number", "SetSize needs two numbers")
    self._w, self._h = w, h
end
function Region:SetWidth(w)
    assert(type(w) == "number")
    self._w = w
end
function Region:SetHeight(h)
    assert(type(h) == "number")
    self._h = h
end
function Region:GetWidth() return self._w or 0 end
function Region:GetHeight() return self._h or 0 end
local POINTS =
    { TOPLEFT = 1, TOP = 1, TOPRIGHT = 1, LEFT = 1, CENTER = 1, RIGHT = 1, BOTTOMLEFT = 1, BOTTOM = 1, BOTTOMRIGHT = 1 }
function Region:SetPoint(point, rel, relPoint, x, y)
    assert(POINTS[point], "bad point " .. tostring(point))
    if type(rel) == "number" then
        rel, relPoint, x, y = nil, nil, rel, relPoint
    end
    assert(rel == nil or type(rel) == "table", "anchor must be a region")
    assert(relPoint == nil or POINTS[relPoint], "bad relative point " .. tostring(relPoint))
    assert(x == nil or type(x) == "number")
    assert(y == nil or type(y) == "number")
    for i, p in ipairs(self._points) do
        if p[1] == point then
            table.remove(self._points, i)
            break
        end
    end
    table.insert(self._points, { point, rel or self._parent, relPoint or point, x or 0, y or 0 })
end
function Region:ClearAllPoints() self._points = {} end
function Region:SetAllPoints(rel)
    rel = rel or self._parent
    self._points = { { "TOPLEFT", rel, "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0 } }
end
function Region:GetPoint(i)
    local p = self._points[i or 1]
    if p then return p[1], p[2], p[3], p[4], p[5] end
end
function Region:Show() self._shown = true end
function Region:Hide()
    local was = self._shown
    self._shown = false
    if was and self._scripts.OnHide then self._scripts.OnHide(self) end
end
function Region:IsShown() return self._shown end
function Region:SetShown(v)
    assert(type(v) == "boolean", "SetShown(" .. tostring(v) .. ")")
    if v then
        self:Show()
    else
        self:Hide()
    end
end
function Region:IsVisible()
    local r = self
    while r do
        if not r._shown then return false end
        r = r._parent
    end
    return true
end

-- Frames
function Region:SetScript(n, fn) self._scripts[n] = fn end
function Region:GetScript(n) return self._scripts[n] end
function Region:HookScript(n, fn)
    local old = self._scripts[n]
    self._scripts[n] = function(...)
        if old then old(...) end
        fn(...)
    end
end
function Region:CreateTexture(_, layer, _, sub)
    local t = new("Texture", self)
    rawset(t, "_layer", layer or "ARTWORK")
    rawset(t, "_sub", sub or 0)
    table.insert(self._regions, t)
    return t
end
function Region:CreateFontString(_, layer)
    local t = new("FontString", self)
    rawset(t, "_layer", layer or "ARTWORK")
    rawset(t, "_sub", 0)
    table.insert(self._regions, t)
    return t
end
function Region:EnableMouse() end
function Region:RegisterForClicks(...) rawset(self, "_clicks", { ... }) end
function Region:RegisterForDrag() end
function Region:SetAttribute(k, v)
    if opt(self, "_protected") and game.combat and not game.secure then
        error("SetAttribute on a secure frame in combat from insecure code")
    end
    self._attr[k] = v
    local state = type(k) == "string" and k:match("^state%-(.+)$")
    if state and self._attr["_onstate-" .. state] then
        game.runSnippet(self._attr["_onstate-" .. state], self, { stateid = state, newstate = v })
    end
end
function Region:GetAttribute(k) return self._attr[k] end
function Region:SetFrameRef(k, other) self._refs[k] = other end
-- A secure header runs a snippet (out of combat only, from ordinary code).
function Region:Execute(body)
    assert(opt(self, "_protected"), "Execute on a frame that is not a secure handler")
    assert(not game.combat, "Execute in combat from insecure code")
    game.runSnippet(body, self, {})
end
function Region:GetFrameRef(k) return self._refs[k] end
function Region:RegisterEvent(e)
    game.events = game.events or {}
    game.events[e] = game.events[e] or {}
    table.insert(game.events[e], self)
end
function Region:SetFrameStrata(s) rawset(self, "_strata", s) end
function Region:SetFrameLevel(n) rawset(self, "_level", n) end
function Region:GetFrameLevel() return opt(self, "_level") or 1 end
function Region:SetToplevel() end
function Region:SetClampedToScreen() end
function Region:SetMovable() end
function Region:StartMoving() end
function Region:StopMovingOrSizing() end
function Region:IsMouseOver() return game.over[self] == true end
function Region:GetEffectiveScale() return 1 end
-- Edit boxes
function Region:SetAutoFocus() end
function Region:SetTextInsets() end
function Region:SetMaxLetters(n) rawset(self, "_max", n) end
function Region:SetMultiLine() end
function Region:SetFocus()
    game.focus = self
    if self._scripts.OnEditFocusGained then self._scripts.OnEditFocusGained(self) end
end
function Region:ClearFocus()
    if game.focus == self then
        game.focus = nil
        if self._scripts.OnEditFocusLost then self._scripts.OnEditFocusLost(self) end
    end
end
function Region:HasFocus() return game.focus == self end
-- Text
function Region:SetText(t)
    assert(t == nil or type(t) == "string" or type(t) == "number", "SetText needs a string")
    if self._kind == "FontString" then assert(opt(self, "_font"), "SetText before a font is set") end
    self._text = tostring(t or "")
    if self._kind == "EditBox" and self._scripts.OnTextChanged then self._scripts.OnTextChanged(self) end
end
function Region:GetText() return self._text or "" end
function Region:SetFont(path, size, flags)
    assert(type(path) == "string" and type(size) == "number" and type(flags) == "string")
    if game.noHeavyFont and path:find("OneKeyHeavy") then return false end
    rawset(self, "_font", { path, size })
    return true
end
function Region:GetFont()
    local f = rawget(self, "_font")
    if f then return f[1], f[2], "" end
end
function Region:SetFontObject(o) rawset(self, "_font", { tostring(o), 12 }) end
function Region:SetShadowOffset() end
function Region:SetShadowColor() end
function Region:SetJustifyH(j) rawset(self, "_jh", j) end
function Region:SetJustifyV(j) rawset(self, "_jv", j) end
function Region:SetWordWrap(v) rawset(self, "_wrap", v) end
function Region:SetSpacing() end
function Region:SetTextColor(r, g, b, a)
    assert(type(r) == "number" and type(g) == "number" and type(b) == "number")
    rawset(self, "_colour", { r, g, b, a or 1 })
end
-- Textures
function Region:SetColorTexture(r, g, b, a)
    assert(type(r) == "number" and type(g) == "number" and type(b) == "number")
    rawset(self, "_fill", { r, g, b, a or 1 })
    rawset(self, "_file", nil)
end
function Region:SetTexture(file)
    rawset(self, "_file", file)
    rawset(self, "_fill", nil)
end
function Region:SetTexCoord() end
function Region:SetDesaturated(v)
    assert(type(v) == "boolean")
    rawset(self, "_grey", v)
end

local frames, buttons, drivers, wraps = {}, {}, {}, {}
game.frames, game.buttons, game.drivers, game.wraps = frames, buttons, drivers, wraps

function CreateFrame(kind, name, parent, template)
    local f = new(kind, parent)
    rawset(f, "_name", name)
    rawset(f, "_template", template)
    if template and (template:find("Secure") or template == "ActionBarButtonTemplate") then
        rawset(f, "_protected", true)
    end
    if name then _G[name] = f end
    if parent then table.insert(parent._children, f) end
    table.insert(frames, f)
    if template == "SecureActionButtonTemplate" then table.insert(buttons, f) end
    return f
end
UIParent = CreateFrame("Frame", "UIParent")
UIParent:SetSize(1366, 768)
GameTooltip = { lines = {} }
function GameTooltip:SetOwner() self.lines = {} end
function GameTooltip:SetText(t) self.lines = { t } end
function GameTooltip:AddLine(t) table.insert(self.lines, t) end
function GameTooltip:Show() self.shown = true end
function GameTooltip:Hide() self.shown = false end
UIErrorsFrame = { cleared = 0 }
function UIErrorsFrame:Clear() self.cleared = self.cleared + 1 end
UISpecialFrames = {}
SlashCmdList = {}
function wipe(t)
    for k in pairs(t) do
        t[k] = nil
    end
    return t
end
function tContains(t, v)
    for _, x in ipairs(t) do
        if x == v then return true end
    end
    return false
end
function print() end
function UnitClass() return "Priest", game.class or "PRIEST" end
function UnitName() return "Rottíng" end
function UnitLevel() return game.level or 10 end
function GetRealmName() return "Christ" end
date = os.date
-- The game's error handler, which an addon may wrap.
local errorHandler = function(msg) game.shownErrors = (game.shownErrors or 0) + 1 end
function geterrorhandler() return errorHandler end
function seterrorhandler(fn) errorHandler = fn end
function InCombatLockdown() return game.combat end
function GetTime() return game.now end

-- Action bars and key bindings: what sits in a slot, the keys of a binding command, and the
-- override bindings an addon lays over them (never in combat).
function GetActionInfo(slot)
    local name = game.slots[slot]
    if name then return "macro", GetMacroIndexByName(name) end
end
function GetActionText(slot) return game.slots[slot] end
function GetBindingKey(command) return unpack(game.bindings[command] or {}) end
function SetOverrideBindingClick(owner, priority, key, target, mouseButton)
    assert(not game.combat, "SetOverrideBindingClick in combat")
    assert(type(owner) == "table" and type(priority) == "boolean" and type(key) == "string")
    assert(type(target) == "string" and _G[target], "override binding to a missing button: " .. tostring(target))
    assert(mouseButton == nil or mouseButton == "LeftButton")
    game.overrides[key] = { owner = owner, target = target, priority = priority }
    game.bindingCalls = (game.bindingCalls or 0) + 1
end
function ClearOverrideBindings(owner)
    assert(not game.combat, "ClearOverrideBindings in combat")
    for key, o in pairs(game.overrides) do
        if o.owner == owner then game.overrides[key] = nil end
    end
    game.bindingCalls = (game.bindingCalls or 0) + 1
end
function GetCursorPosition() return 400, 300 end
C_Timer = {
    After = function(_, fn) table.insert(game.timers, fn) end,
    NewTicker = function(_, fn) table.insert(game.tickers, fn) end,
}
-- What the game does a few times a second: every ticker runs once.
function game.tick()
    for _, fn in ipairs(game.tickers) do
        fn()
    end
end
function game.runTimers()
    local t = game.timers
    game.timers = {}
    for _, fn in ipairs(t) do
        fn()
    end
end
function RegisterStateDriver(frame, state, cond) drivers[state] = { frame = frame, cond = cond } end
function SecureHandlerWrapScript(frame, script, header, pre)
    assert(script == "OnClick" and header and pre)
    wraps[frame] = pre
end
C_CVar = {
    GetCVar = function(k) return game.cvars[k] end,
    SetCVar = function(k, v) game.cvars[k] = tostring(v) end,
}

Enum = {
    SpellBookSpellBank = { Player = 0 },
    SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2 },
}
local function spellId(name)
    local n = 0
    for i = 1, #name do
        n = (n * 31 + name:byte(i)) % 100000
    end
    return n + 1000
end
game.spellId = spellId
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function()
        return { itemIndexOffset = 0, numSpellBookItems = #game.spellbook + #game.future }
    end,
    GetSpellBookItemInfo = function(slot)
        local n = #game.spellbook
        local name = slot <= n and game.spellbook[slot] or game.future[slot - n]
        return { name = name, itemType = slot <= n and 1 or 2, isPassive = false, spellID = spellId(name) }
    end,
}
local function byId(id)
    for _, list in ipairs({ game.spellbook, game.future }) do
        for _, name in ipairs(list) do
            if spellId(name) == id then return name end
        end
    end
end
local function aimOf(name)
    local s = game.spells[tostring(name):lower()]
    return s and s.aim or "harm"
end
C_Spell = {
    GetSpellTexture = function(name) return name and ("icon:" .. tostring(name)) or nil end,
    GetSpellName = function(id) return byId(id) end,
    IsSpellHarmful = function(name)
        if not game.apiAim then return nil end
        return aimOf(name) == "harm"
    end,
    IsSpellHelpful = function(name)
        if not game.apiAim then return nil end
        return aimOf(name) == "self"
    end,
}
function GetSpellBaseCooldown(id)
    local name = byId(id)
    local s = name and game.spells[name:lower()]
    if not s then return nil end
    return (s.cd or 0) * 1000, 1500
end

-- Macros
MAX_CHARACTER_MACROS = 18
MAX_ACCOUNT_MACROS = 120
function GetNumMacros()
    local g, c = 0, 0
    for _, m in ipairs(game.macros) do
        if m.perChar then
            c = c + 1
        else
            g = g + 1
        end
    end
    return g, c
end
function GetMacroIndexByName(name)
    for i, m in ipairs(game.macros) do
        if m.name == name then return i end
    end
    return 0
end
function GetMacroInfo(i)
    local m = game.macros[i]
    if m then return m.name, m.icon, m.body end
end
function CreateMacro(name, icon, body, perChar)
    assert(#name <= 16, "macro name too long: " .. name)
    assert(#body <= 255, "macro body too long")
    table.insert(game.macros, { name = name, icon = icon, body = body, perChar = perChar })
    return #game.macros
end
function EditMacro(i, name, icon, body)
    local m = game.macros[i]
    m.name, m.icon, m.body, m.shown = name, icon, body, nil
end
function DeleteMacro(i) table.remove(game.macros, i) end
function PickupMacro(name) game.cursor = { "macro", GetMacroIndexByName(name) } end
function GetCursorInfo()
    if game.cursor then return unpack(game.cursor) end
end
function ClearCursor() game.cursor = nil end
-- Drops what the cursor holds into an action slot; what was there comes onto the cursor.
function PlaceAction(slot)
    assert(not game.combat, "PlaceAction in combat")
    local c, old = game.cursor, game.slots[slot]
    if c and c[1] == "macro" then
        game.slots[slot] = (GetMacroInfo(c[2]))
        game.cursor = old and { "macro", GetMacroIndexByName(old) } or nil
        game.fire("ACTIONBAR_SLOT_CHANGED", slot)
    end
end

-- ---------------------------------------------------------------------------------------------
-- Macro conditions, as the game's SecureCmdOptionParse reads them (the few OneKey writes)
-- ---------------------------------------------------------------------------------------------
local function oneCond(c, unit)
    local state = unit == "mouseover" and game.mouseover or game.target
    local function targetIs(what)
        if what == "harm" then return state == "enemy" or state == "dead" end
        if what == "dead" then return state == "dead" end
        if what == "exists" then return state ~= "none" end
    end
    if c == "" then return true end
    if c == "harm" then return targetIs("harm") end
    if c == "noharm" then return not targetIs("harm") end
    if c == "dead" then return targetIs("dead") end
    if c == "nodead" then return not targetIs("dead") end
    if c == "exists" then return targetIs("exists") end
    if c == "@mouseover" then return true end
    if c == "channeling" then return game.now < game.channelUntil end
    if c == "nochanneling" then return game.now >= game.channelUntil end
    if c == "combat" then return game.combat end
    if c:match("^mod:") then return game.mods[c:sub(5)] == true end
    if c == "@target" then return true end
    if c == "@player" then return true end
    error("conditional not simulated: " .. c)
end
-- Returns the text after the first bracket group that holds, and its unit ("player" for @player).
local function choiceParse(msg)
    local rest, any = msg, false
    while true do
        local cond, after = rest:match("^%s*%[(.-)%]%s*(.*)$")
        if not cond then break end
        any = true
        local ok, unit = true, nil
        for c in (cond .. ","):gmatch("%s*(.-)%s*,") do
            if c == "@player" then unit = "player" end
            if c == "@mouseover" then unit = "mouseover" end
        end
        for c in (cond .. ","):gmatch("%s*(.-)%s*,") do
            if not oneCond(c, unit) then ok = false end
        end
        -- (every group OneKey writes sits before the same text)
        local tail = after
        while tail:match("^%s*%[") do
            tail = tail:match("^%s*%[.-%]%s*(.*)$")
        end
        if ok then return tail, unit end
        rest = after
    end
    if any then return nil end
    return (msg:match("^%s*(.-)%s*$")), nil
end
-- "[cond] A; [cond] B; C": the first choice whose conditions hold.
local function optionParse(msg)
    for choice in (msg .. ";"):gmatch("([^;]*);") do
        local text, unit = choiceParse(choice)
        if text then return text, unit end
    end
    return nil
end
game.optionParse = optionParse
function SecureCmdOptionParse(msg) return optionParse(msg) end

-- Frame handles: only attribute and frame-ref calls, as in the game.
local function handle(f)
    local h = {}
    function h:GetAttribute(k) return f._attr[k] end
    function h:SetAttribute(k, v) f._attr[k] = v end
    function h:GetFrameRef(k)
        local o = f._refs[k]
        return o and handle(o)
    end
    return h
end

function game.runSnippet(snippet, frame, args)
    local env = setmetatable({ SecureCmdOptionParse = function(m) return (optionParse(m)) end }, {
        __index = function(_, k) error("not in the restricted environment: " .. tostring(k)) end,
        __newindex = function(_, k) error("global write in a snippet: " .. tostring(k)) end,
    })
    local names, values = { "self" }, { handle(frame) }
    for k, v in pairs(args) do
        names[#names + 1] = k
        values[#values + 1] = v
    end
    local fn = assert(loadstring("local " .. table.concat(names, ", ") .. " = ...\n" .. snippet))
    setfenv(fn, env)
    game.secure = true
    local r = { fn(unpack(values, 1, #names)) }
    game.secure = false
    return unpack(r)
end

-- ---------------------------------------------------------------------------------------------
-- The fight model
-- ---------------------------------------------------------------------------------------------
function game.setTarget(kind)
    local changed = kind ~= game.target or kind == "enemy"
    game.target = kind
    if kind == "enemy" then game.targetId = game.targetId + 1 end
    if changed then
        for key, s in pairs(game.sequences) do
            if s.reset:find("target", 1, true) then game.sequences[key] = nil end
        end
    end
end
function game.leaveCombat()
    game.combat = false
    for key, s in pairs(game.sequences) do
        if s.reset:find("combat", 1, true) then game.sequences[key] = nil end
    end
end

-- game.on: spells switched on that repeat by themselves (Auto Shot). "/cast Auto Shot" switches
-- it off again when it is on; "/cast !Auto Shot" only ever switches it on. Such a spell (offGcd)
-- neither waits for nor starts the global cooldown.
local function tryCast(name, unit)
    local keep = name:match("^%s*!") ~= nil
    name = name:gsub("^%s*!%s*", "")
    local low = name:lower()
    local s = game.spells[low]
    local knows = false
    for _, k in ipairs(game.spellbook) do
        if k:lower() == low then knows = true end
    end
    if not s or not knows then return false end
    game.on = game.on or {}
    if s.toggle and game.on[low] then
        if keep then return false end
        game.on[low] = nil
        game.switchedOff = (game.switchedOff or 0) + 1
        return false
    end
    -- game.close: the target is in melee range, where ranged spells cannot go off and melee ones can.
    if (s.ranged and game.close) or (s.melee and not game.close) then return false end
    if not s.offGcd and (game.now < game.gcdUntil or game.now < game.castUntil) then return false end
    if (game.ready[low] or 0) > game.now then return false end
    local aimed = unit == "mouseover" and game.mouseover or game.target
    if s.aim == "harm" and unit ~= "player" and aimed ~= "enemy" then return false end
    if s.aim == "harm" and unit == "player" then return false end
    if game.now < game.channelUntil then
        game.clipped = game.clipped + 1
        game.channelUntil = 0
    end
    local on = (s.aim ~= "harm") and "me" or (unit == "mouseover") and "mouseover" or game.targetId
    table.insert(game.log, { t = game.now, spell = name, on = on })
    game.fire("UNIT_SPELLCAST_SENT", "player")
    game.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-guid", name)
    if s.toggle then game.on[low] = true end
    if not s.offGcd then game.gcdUntil = game.now + 1.5 end
    if s.cd then game.ready[low] = game.now + s.cd end
    if s.cast then game.castUntil = game.now + s.cast end
    if s.channel then game.channelUntil = game.now + s.channel end
    -- Blizzard's CastSequenceManager: every sequence waiting on this spell moves on; after its
    -- last entry a sequence starts again.
    for key, seq in pairs(game.sequences) do
        if seq.spells[seq.index] == low then
            if seq.index == #seq.spells then
                game.sequences[key] = nil
            else
                seq.index = seq.index + 1
            end
        end
    end
    return true
end

local function castSequence(sequence, unit)
    local seq = game.sequences[sequence]
    if not seq then
        local reset, spells = sequence:match("^reset=([^%s]+)%s*(.*)")
        if not reset then spells = sequence end
        seq = { reset = (reset or ""):lower(), spells = {}, index = 1 }
        for sname in (spells .. ","):gmatch("%s*(.-)%s*,") do
            if sname ~= "" then table.insert(seq.spells, sname:lower()) end
        end
        game.sequences[sequence] = seq
    end
    local low = seq.spells[seq.index]
    for _, k in ipairs(game.spellbook) do
        if k:lower() == low then return tryCast(k, unit) end
    end
    return false -- "null", or a spell not known: nothing happens
end

-- Where a "/castsequence" list stands, as Blizzard's QueryCastSequence answers.
function QueryCastSequence(sequence)
    local seq = game.sequences[sequence]
    if seq then return seq.index, nil, seq.spells[seq.index] end
    local _, spells = sequence:match("^reset=([^%s]+)%s*(.*)")
    return 1, nil, ((spells or sequence):match("^%s*([^,]*)") or ""):lower()
end

-- The picture of a macro. The game works it out from the macro's text ("#showtooltip Spell",
-- else its first cast line, with the conditions as they stand); SetMacroSpell overrides that
-- until the game works it out again (game.reshow: a key held, a new target...).
local function knownName(name)
    for _, k in ipairs(game.spellbook) do
        if k:lower() == tostring(name):lower() then return k end
    end
end
local function macroOf(which)
    if type(which) == "number" then return game.macros[which] end
    return game.macros[GetMacroIndexByName(which)]
end
function GetMacroSpell(which)
    local m = macroOf(which)
    if not m then return nil end
    if m.shown then return spellId(m.shown) end
    local named, cast
    for line in m.body:gmatch("[^\n]+") do
        local cmd, rest = line:match("^(%S+)%s*(.*)$")
        if (cmd == "#showtooltip" or cmd == "#show") and rest ~= "" and not named then
            named = optionParse(rest) or ""
        elseif (cmd == "/cast" or cmd == "/use") and not cast then
            cast = optionParse(rest) or ""
        end
    end
    local spell = knownName(named or cast or "")
    return spell and spellId(spell) or nil
end
function SetMacroSpell(which, spell)
    local m = macroOf(which)
    assert(m, "SetMacroSpell on a missing macro: " .. tostring(which))
    assert(knownName(spell), "SetMacroSpell with a spell the character does not know: " .. tostring(spell))
    m.shown = knownName(spell)
    game.iconSets = (game.iconSets or 0) + 1
end
function game.reshow()
    for _, m in ipairs(game.macros) do
        m.shown = nil
    end
end
-- The spell the bar shows on a macro right now, or nil (the question mark).
function game.icon(name)
    local id = GetMacroSpell(name)
    for _, k in ipairs(game.spellbook) do
        if spellId(k) == id then return k end
    end
end

local runText
function game.click(name)
    local b = _G[name]
    assert(b and b._kind == "Button", "/click on a missing button: " .. tostring(name))
    game.depth = (game.depth or 0) + 1
    assert(game.depth < 10, "a button that clicks itself")
    local pre, post = b._scripts.PreClick, b._scripts.PostClick
    if pre then pre(b, "LeftButton", false) end
    local go = true
    -- game.noSnippets: as if the snippet that picks each press never ran.
    if wraps[b] and not game.noSnippets then
        go = game.runSnippet(wraps[b], b, { button = "LeftButton", down = false }) ~= false
    end
    if go then
        -- The up click is the only one sent here: the button must act on it, whatever the game's
        -- "cast on key down" setting.
        assert(b._attr.type == "macro" and b._attr.useOnKeyDown == false)
        assert(#b._clicks == 1 and b._clicks[1] == "AnyUp", "one press must count once")
        if b._attr.macro then
            local i = GetMacroIndexByName(b._attr.macro)
            if i > 0 then runText(game.macros[i].body) end
        else
            runText(b._attr.macrotext or "")
        end
    end
    if post then post(b, "LeftButton", false) end
    game.depth = game.depth - 1
end

function runText(text)
    assert(#text <= 255, "macro text over 255 letters (" .. #text .. "):\n" .. text)
    for line in text:gmatch("[^\n]+") do
        local cmd, rest = line:match("^(%S+)%s*(.*)$")
        if cmd:sub(1, 1) == "#" then
            -- a comment line
        elseif cmd == "/cast" or cmd == "/use" then
            local spell, unit = optionParse(rest)
            if spell and spell ~= "" then tryCast((spell:gsub("%s*%(Rank %d+%)$", "")), unit) end
        elseif cmd == "/castsequence" then
            local seq, unit = optionParse(rest)
            if seq and seq ~= "" then castSequence(seq, unit) end
        elseif cmd == "/stopmacro" then
            if optionParse(rest) then return end
        elseif cmd == "/targetenemy" then
            if optionParse(rest) and game.nextEnemy then game.setTarget("enemy") end
        elseif cmd == "/startattack" then
            if optionParse(rest) then game.attacking = true end
        elseif cmd == "/click" then
            if game.forever then
                game.refused = game.refused + 1
            else
                game.click(rest)
            end
        else
            error("macro command not simulated: " .. line)
        end
    end
end
game.runText = runText

-- A press that reaches the rotation's button itself (a key pointed at it).
function game.press(b) game.click(b._name) end

-- An action bar button as Dominos makes them: its slot and its binding command in attributes.
function game.barButton(name, slot, command)
    local b = CreateFrame("CheckButton", name, UIParent, "ActionBarButtonTemplate")
    b:SetAttribute("type", "action")
    b:SetAttribute("action", slot)
    b:SetAttribute("commandName", command)
    function b.SetShowGridInsecure() end
    return b
end
-- What a bar button does when it is pressed: press the button it was told to (type "click"),
-- else run the macro in its slot.
function game.clickBar(name)
    local b = _G[name]
    if b._attr.type == "click" then
        game.click(b._attr.clickbutton._name)
    else
        assert(b._attr.type == "action")
        local macro = game.slots[b._attr.action]
        if macro then runText(game.macros[GetMacroIndexByName(macro)].body) end
    end
end
-- A key press: an override binding first, else the bar button whose command holds the key
-- (pressed through its slot's action, as Dominos' key handling does).
function game.pressKey(key)
    local o = game.overrides[key]
    if o then return game.click(o.target) end
    for command, keys in pairs(game.bindings) do
        for _, k in ipairs(keys) do
            if k == key then
                for _, f in ipairs(frames) do
                    if f._attr.commandName == command then
                        local macro = game.slots[f._attr.action]
                        if macro then runText(game.macros[GetMacroIndexByName(macro)].body) end
                    end
                end
            end
        end
    end
end

function game.fire(event, ...)
    for _, f in ipairs(game.events and game.events[event] or {}) do
        f._scripts.OnEvent(f, event, ...)
    end
end

-- The fight state as the game's state driver would report it.
function game.fightState()
    local d = drivers.okfight
    local newState = (game.combat and game.target == "enemy") and "fight" or "idle"
    if d.frame._attr["state-okfight"] ~= newState then
        game.secure = true -- the driver is the game's own code
        d.frame:SetAttribute("state-okfight", newState)
        game.secure = false
    end
end

function game.load()
    local ns = {}
    local dir = "addon/OneKey/"
    for line in io.lines(dir .. "OneKey.toc") do
        if line:match("%.lua$") then
            local chunk = assert(loadfile(dir .. line))
            chunk("OneKey", ns)
        end
    end
    return ns
end

return game
