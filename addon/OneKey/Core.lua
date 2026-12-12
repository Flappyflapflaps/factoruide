-- OneKey: each rotation is a hidden secure button. Every press casts ONE spell (the game's rule)
-- and moves to the next line. A normal macro "/click" on that button goes on any action bar
-- (Dominos, Blizzard's) so the bar's own keybind presses it.
--
-- What the game lets a button check while you fight (Forever has no debuff reading): whether you
-- are channelling (so Mind Flay is never cut short), whether your target is a live enemy, and
-- whether a modifier key is held. A spell that is on cooldown falls back to the filler on the
-- same press, so the press is not wasted.
local ADDON, OK = ...
_G.OneKey = OK

local BUTTON_PREFIX = "OneKeyButton"
local MAX_SPELLS = 6
OK.MAX_SPELLS = MAX_SPELLS

local MODIFIERS = { "alt", "ctrl", "shift", "none" }
OK.MODIFIERS = MODIFIERS

-- ---------------------------------------------------------------------------------------------
-- Saved settings
-- ---------------------------------------------------------------------------------------------

local function PlayerClass()
    local _, class = UnitClass("player")
    return class or "UNKNOWN"
end

local function CopyList(list)
    local out = {}
    for i, v in ipairs(list or {}) do
        out[i] = v
    end
    return out
end

-- The ready-made rotations of the player's class that are not in the list yet (once each, by key:
-- a rotation the player deleted stays deleted).
local function AddReadyMade(db)
    local class = PlayerClass()
    db.seen = db.seen or {}
    for _, ready in ipairs(OK.READY[class] or {}) do
        if not db.seen[ready.key] then
            db.seen[ready.key] = true
            db.nextId = db.nextId + 1
            table.insert(db.rotations, {
                id = db.nextId,
                class = class,
                name = ready.name,
                note = ready.note,
                start = CopyList(ready.start),
                loop = CopyList(ready.loop),
                mod = ready.mod,
                autoTarget = true,
                autoAttack = false,
            })
        end
    end
end

function OK.InitDB()
    OneKeyDB = OneKeyDB or {}
    local db = OneKeyDB
    db.rotations = db.rotations or {}
    db.nextId = db.nextId or 0
    db.modifier = db.modifier or "alt"
    if db.quiet == nil then db.quiet = true end
    AddReadyMade(db)
    OK.db = db
    return db
end

--- The rotations of this character's class, in list order.
function OK.MyRotations()
    local class, out = PlayerClass(), {}
    for _, rot in ipairs(OK.db.rotations) do
        if rot.class == class then table.insert(out, rot) end
    end
    return out
end

function OK.NewRotation(copyOf)
    local db = OK.db
    db.nextId = db.nextId + 1
    local rot = {
        id = db.nextId,
        class = PlayerClass(),
        name = copyOf and (copyOf.name .. " copy") or "My rotation",
        start = copyOf and CopyList(copyOf.start) or {},
        loop = copyOf and CopyList(copyOf.loop) or {},
        mod = copyOf and copyOf.mod or nil,
        autoTarget = not copyOf and true or copyOf.autoTarget,
        autoAttack = copyOf and copyOf.autoAttack or false,
    }
    table.insert(db.rotations, rot)
    OK.Apply()
    return rot
end

function OK.DeleteRotation(rot)
    OK.DeleteMacro(rot)
    for i, r in ipairs(OK.db.rotations) do
        if r == rot then
            table.remove(OK.db.rotations, i)
            break
        end
    end
    OK.Apply()
end

-- ---------------------------------------------------------------------------------------------
-- Which spells the character knows (the spellbook, without spells still to learn)
-- ---------------------------------------------------------------------------------------------

local known = {}

local function ScanSpellbook()
    wipe(known)
    local found = 0
    if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetSpellBookItemInfo then
        local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
        local future = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
        for line = 1, C_SpellBook.GetNumSpellBookSkillLines() or 0 do
            local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
            if info then
                for slot = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
                    local item = C_SpellBook.GetSpellBookItemInfo(slot, bank)
                    if item and item.name and (future == nil or item.itemType ~= future) and not item.isPassive then
                        known[item.name:lower()] = item.name
                        found = found + 1
                    end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for slot = offset + 1, offset + count do
                local kind = GetSpellBookItemInfo and GetSpellBookItemInfo(slot, "spell")
                local name = GetSpellBookItemName(slot, "spell")
                if name and kind ~= "FUTURESPELL" then
                    known[name:lower()] = name
                    found = found + 1
                end
            end
        end
    end
    OK.spellbookRead = found > 0
end

local function SpellIcon(name)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, name)
        if ok and icon then return icon end
    end
    if GetSpellTexture then
        local ok, icon = pcall(GetSpellTexture, name)
        if ok and icon then return icon end
    end
    return nil
end
OK.SpellIcon = SpellIcon

--- True when the character can cast this spell now. When the spellbook cannot be read at all,
--- every spell counts as known (the game then simply refuses what is not learnt).
function OK.Knows(name)
    if not name or name == "" then return false end
    if not OK.spellbookRead then return true end
    return known[name:lower()] ~= nil
end

--- The spell's name as the spellbook writes it ("mind flay" -> "Mind Flay"), or the name as typed.
function OK.ProperName(name) return known[name:lower()] or name end

-- ---------------------------------------------------------------------------------------------
-- Building the macro text of each press
-- ---------------------------------------------------------------------------------------------

local function CastLine(spell)
    if OK.SELF[spell:lower()] then return "/cast [nochanneling,@player] " .. spell end
    return "/cast [nochanneling,harm,nodead] " .. spell
end

local function Wrap(rot, lines)
    local out = {}
    if OK.db.quiet then table.insert(out, "/console Sound_EnableErrorSpeech 0") end
    if rot.autoTarget then table.insert(out, "/targetenemy [noharm][dead]") end
    if rot.autoAttack then table.insert(out, "/startattack [harm,nodead]") end
    for _, l in ipairs(lines) do
        table.insert(out, l)
    end
    if OK.db.quiet then table.insert(out, "/console Sound_EnableErrorSpeech 1") end
    return table.concat(out, "\n")
end

local function KnownOnly(list)
    local out = {}
    for _, spell in ipairs(list or {}) do
        if OK.Knows(spell) then table.insert(out, spell) end
    end
    return out
end

--- What each press of a rotation does, from what the character knows now.
--- Returns { steps = { macro text... }, loop = index where repeating starts, modText = text or nil,
---           spells = { spell per step }, main = spell shown on the bar }.
function OK.Build(rot)
    local start, loop = KnownOnly(rot.start), KnownOnly(rot.loop)
    local filler = loop[#loop]
    local plan = { steps = {}, spells = {} }
    local function add(spell)
        local lines = { CastLine(spell) }
        if filler and filler ~= spell then table.insert(lines, CastLine(filler)) end
        table.insert(plan.steps, Wrap(rot, lines))
        table.insert(plan.spells, spell)
    end
    for _, spell in ipairs(start) do
        add(spell)
    end
    plan.loop = #plan.steps + 1
    for _, spell in ipairs(loop) do
        add(spell)
    end
    if #loop == 0 then plan.loop = 1 end
    if rot.mod and rot.mod ~= "" and OK.db.modifier ~= "none" and OK.Knows(rot.mod) then
        plan.modText = Wrap(rot, { "/cast [harm,nodead] " .. rot.mod })
    end
    plan.main = filler or start[1] or rot.loop[1] or rot.start[1]
    return plan
end

-- ---------------------------------------------------------------------------------------------
-- Secure buttons
-- ---------------------------------------------------------------------------------------------

-- Runs in the game's restricted environment before each click. One spell per press: pick this
-- press's macro text, then move on, except while channelling (the press then does nothing, so the
-- channel is not cut short). No live enemy targeted: the fight starts again from the top.
OK.PRESS_SNIPPET = [=[
    if down then return false end
    local mod = self:GetAttribute("okmod")
    local modText = self:GetAttribute("okmodtext")
    if mod and modText and SecureCmdOptionParse("[mod:" .. mod .. "] 1") then
        self:SetAttribute("macrotext", modText)
        return
    end
    local n = self:GetAttribute("okcount") or 0
    if n < 1 then
        self:SetAttribute("macrotext", "")
        return
    end
    local loop = self:GetAttribute("okloop") or 1
    local step = self:GetAttribute("step") or 1
    if not SecureCmdOptionParse("[@target,harm,nodead] 1") then step = 1 end
    if step > n then step = loop end
    self:SetAttribute("macrotext", self:GetAttribute("okm" .. step) or "")
    if not SecureCmdOptionParse("[channeling] 1") then
        step = step + 1
        if step > n then step = loop end
    end
    self:SetAttribute("step", step)
]=]

-- Runs in the restricted environment when the fight state changes: target dead, dropped or
-- friendly, or combat over -> every rotation starts again from its first spell.
OK.RESET_SNIPPET = [=[
    if newstate == "idle" then
        for i = 1, self:GetAttribute("oknum") or 0 do
            local b = self:GetFrameRef("ok" .. i)
            if b then b:SetAttribute("step", 1) end
        end
    end
]=]

local header
local buttons = {} -- by rotation id
local refCount = 0

local function Header()
    if header then return header end
    header = CreateFrame("Frame", "OneKeyHeader", UIParent, "SecureHandlerStateTemplate")
    header:SetAttribute("_onstate-okfight", OK.RESET_SNIPPET)
    RegisterStateDriver(header, "okfight", "[combat,@target,harm,nodead] fight; idle")
    return header
end

function OK.ButtonName(rot) return BUTTON_PREFIX .. rot.id end

local function Button(rot)
    local b = buttons[rot.id]
    if b then return b end
    local h = Header()
    b = CreateFrame("Button", OK.ButtonName(rot), UIParent, "SecureActionButtonTemplate")
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
    b:EnableMouse(false)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false) -- act on the click "/click" sends, whatever the key-down setting
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "")
    b:SetAttribute("step", 1)
    SecureHandlerWrapScript(b, "OnClick", h, OK.PRESS_SNIPPET)
    -- After the press (ordinary code, nothing secure): clear the red "not ready yet" text that the
    -- fallback line causes after an instant spell.
    b:HookScript("OnClick", function()
        if OK.db and OK.db.quiet and UIErrorsFrame and UIErrorsFrame.Clear then
            pcall(UIErrorsFrame.Clear, UIErrorsFrame)
        end
    end)
    refCount = refCount + 1
    h:SetFrameRef("ok" .. refCount, b)
    h:SetAttribute("oknum", refCount)
    b:Show()
    buttons[rot.id] = b
    return b
end

local function ResetSteps()
    if InCombatLockdown() then return end
    for _, b in pairs(buttons) do
        b:SetAttribute("step", 1)
    end
end
OK.ResetSteps = ResetSteps

local function ApplyButton(rot, plan)
    local b = Button(rot)
    local old = b:GetAttribute("okcount") or 0
    for i = 1, math.max(old, #plan.steps) do
        b:SetAttribute("okm" .. i, plan.steps[i])
    end
    b:SetAttribute("okcount", #plan.steps)
    b:SetAttribute("okloop", plan.loop)
    local mod = OK.db.modifier
    b:SetAttribute("okmod", (plan.modText and mod ~= "none") and mod or nil)
    b:SetAttribute("okmodtext", plan.modText)
    b:SetAttribute("step", 1)
end

-- Buttons of deleted rotations do nothing any more (a button cannot be destroyed).
local function EmptyButton(b)
    b:SetAttribute("okcount", 0)
    b:SetAttribute("okmod", nil)
    b:SetAttribute("okmodtext", nil)
end

-- ---------------------------------------------------------------------------------------------
-- Macros: one per rotation, to drag onto any bar
-- ---------------------------------------------------------------------------------------------

local MACRO_ICON = "INV_MISC_QUESTIONMARK" -- with #showtooltip the bar shows the main spell's icon

--- The macro's name: "1K " and the rotation's name, at most 16 letters (the game's limit). When
--- another rotation already uses that name (a copy), the rotation's number makes it unique.
function OK.MacroName(rot)
    local name = ("1K " .. rot.name):sub(1, 16)
    for _, other in ipairs(OK.db.rotations) do
        if other ~= rot and other.macro == name then return ("1K" .. rot.id .. " " .. rot.name):sub(1, 16) end
    end
    return name
end

local function MacroBody(rot, plan)
    local show = plan.main and ("#showtooltip " .. plan.main) or "#showtooltip"
    return show .. "\n/click " .. OK.ButtonName(rot)
end

--- Creates or updates the rotation's macro. Returns its name, or nil and why.
function OK.EnsureMacro(rot, plan)
    if InCombatLockdown() then return nil, "after combat" end
    plan = plan or OK.Build(rot)
    local name, body = OK.MacroName(rot), MacroBody(rot, plan)
    local index = rot.macro and GetMacroIndexByName(rot.macro) or 0
    if index == 0 then index = GetMacroIndexByName(name) end
    if index and index > 0 then
        local oldName, _, oldBody = GetMacroInfo(index)
        if oldName ~= name or oldBody ~= body then EditMacro(index, name, MACRO_ICON, body) end
    else
        local _, perChar = GetNumMacros()
        local charMax = MAX_CHARACTER_MACROS or 18
        local ok = pcall(CreateMacro, name, MACRO_ICON, body, (perChar or 0) < charMax)
        if not ok or GetMacroIndexByName(name) == 0 then
            return nil, "your macro list is full: delete one macro and try again"
        end
    end
    rot.macro = name
    return name
end

-- Removes the macro of a deleted rotation.
function OK.DeleteMacro(rot)
    if InCombatLockdown() or not rot.macro then return end
    local index = GetMacroIndexByName(rot.macro)
    if index and index > 0 then DeleteMacro(index) end
end

-- ---------------------------------------------------------------------------------------------
-- Applying everything (only out of combat: the game locks secure buttons in combat)
-- ---------------------------------------------------------------------------------------------

local pending = false

function OK.Apply()
    if InCombatLockdown() then
        pending = true
        return false
    end
    pending = false
    ScanSpellbook()
    local live = {}
    for _, rot in ipairs(OK.MyRotations()) do
        local plan = OK.Build(rot)
        ApplyButton(rot, plan)
        if rot.macro then OK.EnsureMacro(rot, plan) end
        live[rot.id] = true
    end
    for id, b in pairs(buttons) do
        if not live[id] then EmptyButton(b) end
    end
    if OK.RefreshEditor then OK.RefreshEditor() end
    return true
end

function OK.IsPending() return pending end

-- ---------------------------------------------------------------------------------------------
-- Events and slash command
-- ---------------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
local applyQueued = false

local function QueueApply()
    if applyQueued then return end
    applyQueued = true
    C_Timer.After(0.5, function()
        applyQueued = false
        OK.Apply()
    end)
end

events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_TARGET_CHANGED")
events:RegisterEvent("SPELLS_CHANGED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        OK.InitDB()
        OK.Apply()
    elseif not OK.db then
        return
    elseif event == "PLAYER_TARGET_CHANGED" then
        ResetSteps()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pending then OK.Apply() end
    else
        QueueApply()
    end
end)

function OK.Print(msg) print("|cff66ccffOneKey|r: " .. msg) end

SLASH_ONEKEY1 = "/onekey"
SLASH_ONEKEY2 = "/1k"
SlashCmdList.ONEKEY = function(msg)
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "reset" then
        ResetSteps()
        OK.Print("every rotation starts again from its first spell.")
    else
        OK.ToggleEditor()
    end
end
