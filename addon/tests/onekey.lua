-- Test of the OneKey addon outside the game: minimal WoW API stubs, the secure snippets run in a
-- strict stand-in for the restricted environment (only what the game allows there).
-- Run from the repository root: luajit addon/tests/onekey.lua
local checks = 0
local function check(cond, msg)
    checks = checks + 1
    if not cond then error("FAILED: " .. msg, 2) end
end

-- ---------------------------------------------------------------------------------------------
-- Game state
-- ---------------------------------------------------------------------------------------------
local game = {
    combat = false,
    target = "enemy", -- "enemy", "dead", "none", "friend"
    channeling = false,
    mods = {},
    spellbook = {},
    future = {},
    macros = {},
    timers = {},
    cursor = nil,
}
local function learn(...)
    for _, s in ipairs({ ... }) do
        game.spellbook[#game.spellbook + 1] = s
    end
end

-- ---------------------------------------------------------------------------------------------
-- Stubs
-- ---------------------------------------------------------------------------------------------
local function stub()
    local o = {}
    setmetatable(o, {
        __index = function()
            return function() return stub() end
        end,
    })
    return o
end

local frames, buttons, drivers, wraps = {}, {}, {}, {}

local function newFrame(kind, name, parent, template)
    local f = stub()
    f._kind, f._name, f._parent, f._template, f._shown = kind, name, parent, template, true
    f._attr, f._refs, f._scripts = {}, {}, {}
    function f:SetAttribute(k, v)
        if self._protected and game.combat and not game.secure then
            error("SetAttribute on a secure frame in combat from insecure code")
        end
        self._attr[k] = v
        local state = type(k) == "string" and k:match("^state%-(.+)$")
        if state and self._attr["_onstate-" .. state] then
            game.runSnippet(self._attr["_onstate-" .. state], self, { stateid = state, newstate = v })
        end
    end
    function f:GetAttribute(k) return self._attr[k] end
    function f:SetFrameRef(k, other) self._refs[k] = other end
    function f:GetFrameRef(k) return self._refs[k] end
    function f:SetScript(n, fn) self._scripts[n] = fn end
    function f:HookScript(n, fn)
        self._hooks = rawget(self, "_hooks") or {}
        self._hooks[n] = fn
    end
    function f:GetScript(n) return self._scripts[n] end
    function f:Show() self._shown = true end
    function f:Hide() self._shown = false end
    function f:IsShown() return self._shown end
    function f:SetShown(v)
        assert(type(v) == "boolean", "SetShown(" .. tostring(v) .. ")")
        self._shown = v
    end
    function f:SetText(t) self._text = t end
    function f:GetText() return self._text or "" end
    function f:SetChecked(v) self._checked = v end
    function f:GetChecked() return self._checked end
    function f:SetEnabled(v) self._enabled = v end
    function f:HasFocus() return false end
    function f:CreateFontString()
        local fs = stub()
        function fs:SetText(t) self._text = t end
        function fs:GetText() return self._text end
        function fs:SetShown(v) assert(type(v) == "boolean", "SetShown(" .. tostring(v) .. ")") end
        return fs
    end
    function f:RegisterEvent(e)
        game.events = game.events or {}
        game.events[e] = game.events[e] or {}
        table.insert(game.events[e], self)
    end
    if template and template:find("Secure") then f._protected = true end
    if name then _G[name] = f end
    table.insert(frames, f)
    if template == "SecureActionButtonTemplate" then table.insert(buttons, f) end
    return f
end
CreateFrame = newFrame
UIParent = newFrame("Frame", "UIParent")
GameTooltip = stub()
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
function UnitClass() return "Priest", "PRIEST" end
function InCombatLockdown() return game.combat end
C_Timer = {
    After = function(_, fn) table.insert(game.timers, fn) end,
}
local function runTimers()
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

Enum = {
    SpellBookSpellBank = { Player = 0 },
    SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2 },
}
C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function()
        return { itemIndexOffset = 0, numSpellBookItems = #game.spellbook + #game.future }
    end,
    GetSpellBookItemInfo = function(slot)
        local n = #game.spellbook
        if slot <= n then return { name = game.spellbook[slot], itemType = 1, isPassive = false } end
        return { name = game.future[slot - n], itemType = 2, isPassive = false }
    end,
}
C_Spell = {
    GetSpellTexture = function(name) return name and 1000 or nil end,
    GetSpellName = function(id) return ({ [589] = "Shadow Word: Pain" })[id] end,
}

-- Macros
MAX_CHARACTER_MACROS = 18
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
    m.name, m.icon, m.body = name, icon, body
end
function DeleteMacro(i) table.remove(game.macros, i) end
function PickupMacro(name) game.cursor = { "macro", name } end
function GetCursorInfo()
    if game.cursor then return unpack(game.cursor) end
end
function ClearCursor() game.cursor = nil end

-- ---------------------------------------------------------------------------------------------
-- The restricted environment stand-in: only SecureCmdOptionParse and safe basics. Any other
-- global read errors, as the game's environment would not have it.
-- ---------------------------------------------------------------------------------------------
local function optionParse(msg)
    local cond, value = msg:match("^%[(.-)%]%s*(.*)$")
    assert(cond, "unexpected conditional: " .. msg)
    local ok
    if cond:match("^mod:") then
        ok = game.mods[cond:sub(5)] == true
    elseif cond == "@target,harm,nodead" then
        ok = game.target == "enemy"
    elseif cond == "channeling" then
        ok = game.channeling
    else
        error("conditional not simulated: " .. cond)
    end
    if ok then return value end
    return nil
end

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
    local env = setmetatable({ SecureCmdOptionParse = optionParse }, {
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

-- A key press through the macro: "/click OneKeyButtonN" sends an up click (down = false).
local function press(b, down)
    local r = game.runSnippet(wraps[b], b, { button = "LeftButton", down = down or false })
    if r == false then return nil end
    if rawget(b, "_hooks") and b._hooks.OnClick then b._hooks.OnClick(b, "LeftButton", down or false) end
    return b._attr.macrotext
end
-- The spell the first matching /cast line names.
local function firstCast(text)
    for line in (text or ""):gmatch("[^\n]+") do
        local spell = line:match("^/cast %[.-%] (.+)$")
        if spell then return spell end
    end
end

local function fire(event, ...)
    for _, f in ipairs(game.events[event] or {}) do
        f._scripts.OnEvent(f, event, ...)
    end
end

-- Fight state as the game's state driver would report it.
local function fightState()
    local d = drivers.okfight
    local new = (game.combat and game.target == "enemy") and "fight" or "idle"
    if d.frame._attr["state-okfight"] ~= new then
        game.secure = true -- the driver is the game's own code
        d.frame:SetAttribute("state-okfight", new)
        game.secure = false
    end
end

-- ---------------------------------------------------------------------------------------------
-- Load the addon in TOC order
-- ---------------------------------------------------------------------------------------------
local ns = {}
local dir = "addon/OneKey/"
for line in io.lines(dir .. "OneKey.toc") do
    if line:match("%.lua$") then
        local chunk = assert(loadfile(dir .. line))
        chunk("OneKey", ns)
    end
end
check(SlashCmdList.ONEKEY, "slash command registered")

-- A level 10 priest: no Mind Flay, no Devouring Plague yet.
learn("Shadow Word: Pain", "Mind Blast", "Smite", "Shoot", "Power Word: Shield", "Lesser Heal")
game.future = { "Mind Flay", "Devouring Plague" } -- shown in the spellbook, not learnt
fire("PLAYER_LOGIN")
local OK = ns
check(#OneKeyDB.rotations == 3, "three ready-made priest rotations")
local shadow = OneKeyDB.rotations[1]
check(shadow.name == "Shadow levelling", "first is Shadow levelling")
check(#buttons == 3, "one secure button per rotation")
check(drivers.okfight and drivers.okfight.cond == "[combat,@target,harm,nodead] fight; idle", "reset driver")
local b = _G[OK.ButtonName(shadow)]
check(b and b._attr.type == "macro" and b._attr.useOnKeyDown == false, "button acts on /click's up click")
check(b._attr.okcount == 2 and b._attr.okloop == 1, "only learnt spells: Pain, Mind Blast, looping")
check(not OK.Knows("Mind Flay"), "a spell still to learn is not known")

-- Presses: Pain, Mind Blast, Pain...
check(press(b, true) == nil, "the down half of a click does nothing")
check(firstCast(press(b)) == "Shadow Word: Pain", "press 1 = Pain")
check(firstCast(press(b)) == "Mind Blast", "press 2 = Mind Blast")
check(firstCast(press(b)) == "Shadow Word: Pain", "no Mind Flay yet: loops to Pain")

-- Learns Mind Flay at 20: rebuilt after the spell change.
learn("Mind Flay")
game.future = { "Devouring Plague" }
fire("SPELLS_CHANGED")
runTimers()
check(b._attr.okcount == 3 and b._attr.okloop == 3, "Pain, Mind Blast then Mind Flay repeating")
fire("PLAYER_TARGET_CHANGED") -- new target out of combat: from the top
check(b._attr.step == 1, "target change out of combat resets")
local t1 = press(b)
check(firstCast(t1) == "Shadow Word: Pain", "opener Pain")
check(t1:find("/cast [nochanneling,harm,nodead] Mind Flay", 1, true), "fallback to Mind Flay on the same press")
check(t1:find("/targetenemy [noharm][dead]", 1, true), "picks the nearest enemy")
check(t1:find("Sound_EnableErrorSpeech 0", 1, true), "quiet errors on by default")
check(UIErrorsFrame.cleared > 0, "red error text cleared after a press")
check(not t1:find("/run", 1, true), "no script lines in the macro text")
check(firstCast(press(b)) == "Mind Blast", "then Mind Blast")
check(firstCast(press(b)) == "Mind Flay", "then Mind Flay")
game.channeling = true
check(firstCast(press(b)) == "Mind Flay", "while channelling: same step")
check(b._attr.step == 3, "channelling does not move on")
game.channeling = false
check(firstCast(press(b)) == "Mind Flay", "Mind Flay repeats")

-- Alt: the wand, without moving on.
game.mods.alt = true
local wand = press(b)
check(firstCast(wand) == "Shoot", "Alt = wand")
check(b._attr.step == 3, "Alt does not move on")
game.mods.alt = false

-- Combat: target dies -> reset by the state driver (secure, in combat).
game.combat = true
fightState()
press(b)
game.target = "dead"
fightState()
check(b._attr.step == 1, "target dead: back to the first spell")
game.target = "enemy"
fightState()
check(firstCast(press(b)) == "Shadow Word: Pain", "next mob starts with Pain")
-- No target at all: from the top.
press(b)
game.target = "none"
check(firstCast(press(b)) == "Shadow Word: Pain", "no target: first spell (auto target picks one)")

-- Changes in combat wait for the end of combat.
check(not pcall(function() b:SetAttribute("x", 1) end), "the stub refuses insecure SetAttribute in combat")
shadow.loop = { "Mind Flay", "Smite" }
check(OK.Apply() == false and OK.IsPending(), "apply waits for the end of combat")
game.combat = false
game.target = "enemy"
fightState()
fire("PLAYER_REGEN_ENABLED")
check(not OK.IsPending() and b._attr.okcount == 4, "applied after combat")
shadow.loop = { "Mind Flay" }
OK.Apply()

-- Undead: Devouring Plague joins the opener.
learn("Devouring Plague")
game.future = {}
OK.Apply()
check(b._attr.okcount == 4, "Pain, Plague, Mind Blast, Mind Flay")
fire("PLAYER_TARGET_CHANGED")
press(b)
check(firstCast(press(b)) == "Devouring Plague", "Plague second")

-- Shield pull: the shield goes on yourself.
local shield = OneKeyDB.rotations[2]
local sb = _G[OK.ButtonName(shield)]
check(press(sb):find("/cast [nochanneling,@player] Power Word: Shield", 1, true), "shield cast on me")

-- The macro for the bar.
local name = OK.EnsureMacro(shadow)
check(name == "1K Shadow levell", "macro name fits 16 letters: " .. tostring(name))
local _, _, body = GetMacroInfo(GetMacroIndexByName(name))
check(body == "#showtooltip Mind Flay\n/click " .. OK.ButtonName(shadow), "macro body: " .. body)
check(game.macros[1].perChar == true, "character macro")
shadow.name = "Shadow"
OK.Apply()
check(GetMacroIndexByName("1K Shadow") == 1 and #game.macros == 1, "rename edits the same macro")
local copy = OK.NewRotation(shadow)
copy.name = "Shadow"
check(OK.EnsureMacro(copy) == "1K" .. copy.id .. " Shadow", "a copy gets its own macro")
check(#game.macros == 2 and GetMacroIndexByName("1K Shadow") == 1, "the original macro is untouched")
OK.DeleteRotation(copy)
check(#game.macros == 1, "deleting a rotation removes its macro")
check(OK.ProperName("mind flay") == "Mind Flay", "typed names take the spellbook's spelling")
game.combat = true
check(OK.EnsureMacro(shadow) == nil, "no macro changes in combat")
game.combat = false

-- Modifier off: no wand override.
OneKeyDB.modifier = "none"
OK.Apply()
check(b._attr.okmod == nil, "modifier off")
OneKeyDB.modifier = "alt"
OK.Apply()

-- Every macro text stays within the game's macro limit.
for _, btn in ipairs(buttons) do
    for i = 1, btn._attr.okcount or 0 do
        check(#btn._attr["okm" .. i] <= 1023, "macro text within 1023 letters")
    end
end

-- The editor opens, adds a spell by name and by drag, deletes with a second press.
SlashCmdList.ONEKEY("")
check(OneKeyEditor and OneKeyEditor:IsShown(), "editor opens")
OK.RefreshEditor()
local newRot = OK.NewRotation()
check(newRot.class == "PRIEST" and #newRot.start == 0, "new empty rotation")
OK.RefreshEditor()
local nb = _G[OK.ButtonName(newRot)]
check(press(nb) == "", "an empty rotation does nothing")
OK.DeleteRotation(newRot)
check(nb._attr.okcount == 0, "a deleted rotation's button does nothing")
SlashCmdList.ONEKEY("reset")
SlashCmdList.ONEKEY("")
check(not OneKeyEditor:IsShown(), "editor toggles closed")

-- Ready-made rotations are added once: a deleted one stays deleted after a reload.
OK.DeleteRotation(OneKeyDB.rotations[3])
OK.InitDB()
check(#OneKeyDB.rotations == 2, "deleted ready-made rotation not added back")

print = _G.io.write
io.write("OneKey: " .. checks .. " checks passed\n")
