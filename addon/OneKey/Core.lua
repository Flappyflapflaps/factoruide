-- OneKey: each rotation is a hidden secure button. A normal macro "/click" on that button goes on
-- any action bar (Dominos, Blizzard's) so the bar's own keybind presses it. Every press casts ONE
-- spell (the game's rule).
--
-- What the game lets a button check while you fight: whether you are channelling (so Mind Flay is
-- never cut short), whether your target is a live enemy, and whether a modifier key is held. It
-- cannot read cooldowns, debuffs or health there. So the work is done by the game's own macro
-- commands, written once out of combat:
--   * "once per target" tiles are "/castsequence reset=target Spell, null": the game moves on
--     only when the spell really went off, and starts again on a new target;
--   * "Best available" is one "/cast" line per tile: a line whose spell is on cooldown, out of
--     range or unknown fails and the next line gets its turn on the same press;
--   * "In order" is one "/castsequence" (it also moves on only when a spell really went off).
--     With a macro tile in the row the game cannot tell whether it cast, so each press then moves
--     to the next tile.
-- One press's text stays within 255 letters (the game's macro limit): longer lists carry on in
-- helper buttons, pressed with "/click" from the text.
local ADDON, OK = ...
_G.OneKey = OK

OK.VERSION = "0.2.0"

local BUTTON_PREFIX = "OneKeyButton"
local HELPER_PREFIX = "OneKeyH"
local MAX_TILES = 8
local MACRO_LIMIT = 255
OK.MAX_TILES = MAX_TILES
OK.MACRO_LIMIT = MACRO_LIMIT

local MODIFIERS = { "alt", "ctrl", "shift", "none" }
OK.MODIFIERS = MODIFIERS

-- ---------------------------------------------------------------------------------------------
-- Tiles: what one square of a rotation holds
--   { spell = "Mind Blast", id = 8092 }      a spell (the id only helps the icon and tooltip)
--   { macro = "My macro" }                    one of the player's own macros, by name (always
--                                             its current text)
--   { text = "/use 13", title = "Trinket" }   macro lines typed in the OneKey window
-- ---------------------------------------------------------------------------------------------

local function Tile(v)
    if type(v) == "string" then return { spell = v } end
    return v
end
OK.Tile = Tile

function OK.TileKind(tile)
    if type(tile) ~= "table" then return nil end
    if tile.spell then return "spell" end
    if tile.macro then return "macro" end
    if tile.text then return "text" end
    return nil
end

function OK.TileName(tile)
    if type(tile) == "string" then return tile end
    return tile.spell or tile.macro or tile.title or "Macro lines"
end

local function CopyTiles(list)
    local out = {}
    for i, v in ipairs(list or {}) do
        local t, c = Tile(v), {}
        for k, x in pairs(t) do
            c[k] = x
        end
        out[i] = c
    end
    return out
end

-- ---------------------------------------------------------------------------------------------
-- Saved settings
-- ---------------------------------------------------------------------------------------------

local function PlayerClass()
    local _, class = UnitClass("player")
    return class or "UNKNOWN"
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
                mode = ready.mode or "order",
                start = CopyTiles(ready.start),
                loop = CopyTiles(ready.loop),
                mod = ready.mod,
                autoTarget = true,
                autoAttack = false,
            })
        end
    end
end

-- Rotations saved by version 0.1 held plain spell names and no mode.
local function Upgrade(rot)
    rot.mode = (rot.mode == "best") and "best" or "order"
    rot.start = CopyTiles(rot.start)
    rot.loop = CopyTiles(rot.loop)
    if type(rot.mod) == "table" then rot.mod = rot.mod.spell end
end

function OK.InitDB()
    OneKeyDB = OneKeyDB or {}
    local db = OneKeyDB
    db.rotations = db.rotations or {}
    db.nextId = db.nextId or 0
    db.modifier = db.modifier or "alt"
    if db.quiet == nil then db.quiet = true end
    for _, rot in ipairs(db.rotations) do
        Upgrade(rot)
    end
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
        mode = copyOf and copyOf.mode or "order",
        start = copyOf and CopyTiles(copyOf.start) or {},
        loop = copyOf and CopyTiles(copyOf.loop) or {},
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

local known = {} -- lower-case name -> { name =, id = }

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
                        known[item.name:lower()] = { name = item.name, id = item.spellID or item.actionID }
                        found = found + 1
                    end
                end
            end
        end
    elseif GetNumSpellTabs and GetSpellTabInfo and GetSpellBookItemName then
        for tab = 1, GetNumSpellTabs() do
            local _, _, offset, count = GetSpellTabInfo(tab)
            for slot = offset + 1, offset + count do
                local kind, id
                if GetSpellBookItemInfo then
                    kind, id = GetSpellBookItemInfo(slot, "spell")
                end
                local name = GetSpellBookItemName(slot, "spell")
                if name and kind ~= "FUTURESPELL" then
                    known[name:lower()] = { name = name, id = id }
                    found = found + 1
                end
            end
        end
    end
    OK.spellbookRead = found > 0
end

--- True when the character can cast this spell now. When the spellbook cannot be read at all,
--- every spell counts as known (the game then simply refuses what is not learnt).
function OK.Knows(name)
    if not name or name == "" then return false end
    if not OK.spellbookRead then return true end
    return known[name:lower()] ~= nil
end

--- The spell's name as the spellbook writes it ("mind flay" -> "Mind Flay"), or the name as typed.
function OK.ProperName(name)
    local k = known[name:lower()]
    return k and k.name or name
end

function OK.SpellId(name)
    local k = name and known[name:lower()]
    return k and k.id or nil
end

-- A value the game gave that code may use (the current game hides some values in combat).
local function Plain(v)
    if v == nil then return nil end
    if issecretvalue and issecretvalue(v) then return nil end
    return v
end

local function SpellIcon(name)
    if C_Spell and C_Spell.GetSpellTexture then
        local ok, icon = pcall(C_Spell.GetSpellTexture, name)
        if ok and Plain(icon) then return icon end
    end
    if GetSpellTexture then
        local ok, icon = pcall(GetSpellTexture, name)
        if ok and Plain(icon) then return icon end
    end
    return nil
end
OK.SpellIcon = SpellIcon

-- "harm" (needs a live enemy), "self" (cast on me) or "none" (needs no target), from what the
-- game says about the spell, else from the lists in Defaults.lua, else "harm".
local function SpellAim(name)
    local low = name:lower()
    if OK.SELF[low] then return "self" end
    if OK.NOTARGET[low] then return "none" end
    if C_Spell and C_Spell.IsSpellHarmful and C_Spell.IsSpellHelpful then
        local ok1, harm = pcall(C_Spell.IsSpellHarmful, name)
        local ok2, help = pcall(C_Spell.IsSpellHelpful, name)
        harm, help = Plain(harm), Plain(help)
        if ok1 and ok2 and type(harm) == "boolean" and type(help) == "boolean" then
            if harm then return "harm" end
            if help then return "self" end
            if OK.Knows(name) and OK.spellbookRead then return "none" end
        end
    end
    return "harm"
end
OK.SpellAim = SpellAim

--- What is known about a spell out of combat: { cooldown = seconds or nil, aim = "harm"... }.
--- cooldown 0 means the game says it has none; nil means not known.
function OK.SpellFacts(name)
    local facts = { aim = SpellAim(name) }
    local id = OK.SpellId(name)
    if id and GetSpellBaseCooldown then
        local ok, ms = pcall(GetSpellBaseCooldown, id)
        ms = Plain(ms)
        if ok and type(ms) == "number" then facts.cooldown = ms / 1000 end
    end
    local fallback = OK.COOLDOWNS[name:lower()]
    if fallback and (facts.cooldown == nil or facts.cooldown == 0) then facts.cooldown = fallback end
    return facts
end

-- ---------------------------------------------------------------------------------------------
-- The player's own macros inside a rotation
-- ---------------------------------------------------------------------------------------------

--- True for text that presses a OneKey button (a rotation inside itself would never end).
function OK.IsOwnText(text)
    text = (text or ""):lower()
    return text:find(BUTTON_PREFIX:lower(), 1, true) ~= nil or text:find(HELPER_PREFIX:lower(), 1, true) ~= nil
end

--- The macro's icon and text, or nil when no macro has that name any more.
function OK.MacroInfo(name)
    local index = name and GetMacroIndexByName(name) or 0
    if not index or index == 0 then return nil end
    local _, icon, body = GetMacroInfo(index)
    return icon, body or ""
end

-- Why a tile cannot be used right now (plain words), or nil when it can.
function OK.TileProblem(tile)
    local kind = OK.TileKind(tile)
    if kind == "spell" then
        if not OK.Knows(tile.spell) then return "not in your spellbook yet: skipped until you learn it" end
    elseif kind == "macro" then
        local _, body = OK.MacroInfo(tile.macro)
        if not body then return "that macro no longer exists: skipped" end
        if OK.IsOwnText(body) then return "that macro presses a OneKey button: skipped" end
    elseif kind == "text" then
        if (tile.text or ""):match("^%s*$") then return "no lines typed yet: skipped" end
        if OK.IsOwnText(tile.text) then return "these lines press a OneKey button: skipped" end
    else
        return "empty"
    end
    return nil
end

-- ---------------------------------------------------------------------------------------------
-- Changing a rotation's rows ("start", "loop" and the one-tile "mod" row)
-- ---------------------------------------------------------------------------------------------

local function Row(rot, row)
    if row == "start" then return rot.start end
    if row == "loop" then return rot.loop end
    return nil
end

--- Puts a tile in a row (at `index`, or at the end). Returns true, or false and why.
function OK.AddTile(rot, row, tile, index)
    tile = Tile(tile)
    local kind = OK.TileKind(tile)
    if not kind then return false, "Only spells and macros can go in a tile." end
    if kind ~= "spell" and row ~= "loop" then
        if row == "mod" then return false, "The held-key tile takes a spell (the wand, usually), not a macro." end
        return false, "Macros go in the second row: the game cannot limit a macro to once per target."
    end
    if kind == "macro" then
        local _, body = OK.MacroInfo(tile.macro)
        if body and OK.IsOwnText(body) then
            return false, "That is a OneKey button's own macro: it cannot go inside a rotation."
        end
    elseif kind == "text" and OK.IsOwnText(tile.text) then
        return false, "Macro lines cannot press a OneKey button."
    end
    if row == "mod" then
        rot.mod = tile.spell
        return true
    end
    local list = Row(rot, row)
    if not list then return false, "No such row." end
    if #list >= MAX_TILES then return false, "That row is full (" .. MAX_TILES .. " tiles)." end
    index = math.max(1, math.min(index or (#list + 1), #list + 1))
    table.insert(list, index, tile)
    return true
end

function OK.RemoveTile(rot, row, index)
    if row == "mod" then
        rot.mod = nil
        return true
    end
    local list = Row(rot, row)
    if not list or not list[index] then return false end
    table.remove(list, index)
    return true
end

--- Moves a tile within its row or to another row. Returns true, or false and why.
function OK.MoveTile(rot, fromRow, from, toRow, to)
    local tile
    if fromRow == "mod" then
        tile = rot.mod and { spell = rot.mod }
    else
        local list = Row(rot, fromRow)
        tile = list and list[from]
    end
    if not tile then return false, "Nothing to move." end
    if fromRow == toRow then
        if fromRow == "mod" then return true end
        local list = Row(rot, fromRow)
        to = math.max(1, math.min(to or #list, #list))
        table.remove(list, from)
        table.insert(list, to, tile)
        return true
    end
    -- Another row: add first (it may refuse), then take it out of the old row.
    local kept = fromRow ~= "mod" and Row(rot, fromRow) or nil
    local ok, why = OK.AddTile(rot, toRow, tile, to)
    if not ok then return false, why end
    if kept then
        for i, t in ipairs(kept) do
            if t == tile then
                table.remove(kept, i)
                break
            end
        end
    else
        rot.mod = nil
    end
    return true
end

-- ---------------------------------------------------------------------------------------------
-- Building the macro text of each press
-- ---------------------------------------------------------------------------------------------

local AIM_COND = { harm = "[harm,nodead] ", self = "[@player] ", none = "" }

local function Join(...)
    local out = {}
    for i = 1, select("#", ...) do
        for _, l in ipairs((select(i, ...))) do
            out[#out + 1] = l
        end
    end
    return table.concat(out, "\n")
end

--- What each press of a rotation does, from what the character knows now. Returns
---   steps   = { macro text ... }  the main button's text per press (one, unless engine = "steps")
---   loop    = index where repeating starts (always 1)
---   engine  = "empty", "single", "best", "sequence" (the game's own in-order list) or "steps"
---   helpers = { { text = } or { macro = } ... }  helper buttons, by number
---   once, main = the usable tiles of each row;  skipped = { { tile =, why = } ... }
---   filler  = the spell cast when the one in turn is not ready (in order only), or nil
---   modText = text of the held-key press, or nil;  icon = spell shown on the bar
function OK.Build(rot)
    local plan = { steps = {}, loop = 1, helpers = {}, once = {}, main = {}, skipped = {} }
    local function usable(list, into)
        for _, v in ipairs(list or {}) do
            local tile = Tile(v)
            local why = OK.TileProblem(tile)
            if why then
                table.insert(plan.skipped, { tile = tile, why = why })
            else
                table.insert(into, tile)
            end
        end
    end
    usable(rot.start, plan.once)
    usable(rot.loop, plan.main)
    local once, main = plan.once, plan.main

    -- One guard at the top instead of a condition on every line, when every tile needs an enemy.
    local allHarm = true
    for _, list in ipairs({ once, main }) do
        for _, tile in ipairs(list) do
            if not tile.spell or SpellAim(tile.spell) ~= "harm" then allHarm = false end
        end
    end
    local function cond(spell)
        if allHarm then return "" end
        return AIM_COND[SpellAim(spell)]
    end

    local helperOf = {} -- content -> helper name (the same content is one helper)
    local function helper(entry)
        local key = entry.macro and ("m:" .. entry.macro) or ("t:" .. entry.text)
        if helperOf[key] then return helperOf[key] end
        table.insert(plan.helpers, entry)
        local name = HELPER_PREFIX .. rot.id .. "_" .. #plan.helpers
        helperOf[key] = name
        return name
    end
    local function line(tile)
        if tile.spell then return "/cast " .. cond(tile.spell) .. tile.spell end
        if tile.macro then return "/click " .. helper({ macro = tile.macro }) end
        return "/click " .. helper({ text = tile.text })
    end

    local head = {}
    if rot.autoTarget then table.insert(head, "/targetenemy [noharm][dead]") end
    table.insert(head, allHarm and "/stopmacro [channeling][noharm][dead]" or "/stopmacro [channeling]")
    if rot.autoAttack then table.insert(head, allHarm and "/startattack" or "/startattack [harm,nodead]") end

    local onceLines = {}
    for _, tile in ipairs(once) do
        table.insert(onceLines, "/castsequence " .. cond(tile.spell) .. "reset=target " .. tile.spell .. ", null")
    end

    -- Lines that do not fit one press's text carry on in helper buttons, each ending with a
    -- "/click" on the next.
    local RESERVE = #"\n/click " + #HELPER_PREFIX + 12
    local function chain(lines)
        local chunks, cur, len = {}, {}, 0
        for _, l in ipairs(lines) do
            if #cur > 0 and len + 1 + #l > MACRO_LIMIT - RESERVE then
                table.insert(chunks, cur)
                cur, len = {}, 0
            end
            table.insert(cur, l)
            len = len + (#cur > 1 and 1 or 0) + #l
        end
        table.insert(chunks, cur)
        local nextName
        for i = #chunks, 1, -1 do
            if nextName then table.insert(chunks[i], "/click " .. nextName) end
            nextName = helper({ text = table.concat(chunks[i], "\n") })
        end
        return nextName
    end
    local function assemble(mainLines)
        local text = Join(head, onceLines, mainLines)
        if #text <= MACRO_LIMIT then return text end
        local onceRef = onceLines
        if #onceLines > 0 then
            onceRef = { "/click " .. chain(onceLines) }
            text = Join(head, onceRef, mainLines)
            if #text <= MACRO_LIMIT then return text end
        end
        return Join(head, onceRef, { "/click " .. chain(mainLines) })
    end

    local allMainHarm = #main > 0
    for _, tile in ipairs(main) do
        if not tile.spell or SpellAim(tile.spell) ~= "harm" then allMainHarm = false end
    end
    local last = main[#main]

    if #once == 0 and #main == 0 then
        plan.engine = "empty"
    elseif rot.mode == "best" then
        plan.engine = "best"
        local lines = {}
        for _, tile in ipairs(main) do
            table.insert(lines, line(tile))
        end
        plan.steps[1] = assemble(lines)
    elseif #main <= 1 then
        plan.engine = "single"
        plan.steps[1] = assemble(last and { line(last) } or {})
    else
        local names = {}
        for _, tile in ipairs(main) do
            names[#names + 1] = tile.spell
        end
        local seq = allMainHarm
            and ("/castsequence " .. cond(last.spell) .. "reset=target/combat " .. table.concat(names, ", "))
        if seq and #seq <= MACRO_LIMIT - RESERVE then
            -- The game's own list: it moves on only when the spell in turn really went off. When
            -- that spell is not ready, the last one is cast instead on the same press.
            plan.engine = "sequence"
            plan.filler = last.spell
            plan.steps[1] = assemble({ seq, line(last) })
        else
            -- A macro (or a spell with another kind of target) in the row: one tile per press.
            plan.engine = "steps"
            plan.filler = last.spell
            for i, tile in ipairs(main) do
                local lines = { line(tile) }
                if last.spell and tile ~= last and tile.spell ~= last.spell then table.insert(lines, line(last)) end
                plan.steps[i] = assemble(lines)
            end
        end
    end

    if rot.mod and rot.mod ~= "" and OK.db.modifier ~= "none" and OK.Knows(rot.mod) then
        local lines = {}
        if rot.autoTarget then table.insert(lines, "/targetenemy [noharm][dead]") end
        table.insert(lines, "/cast " .. AIM_COND[SpellAim(rot.mod)] .. rot.mod)
        plan.modText = table.concat(lines, "\n")
    end
    local first = main[1] and main[1].spell and main[1] or nil
    for _, tile in ipairs(main) do
        if not first and tile.spell then first = tile end
    end
    plan.icon = (plan.engine ~= "best" and last and last.spell)
        or (first and first.spell)
        or (once[1] and once[1].spell)
        or nil
    return plan
end

-- ---------------------------------------------------------------------------------------------
-- Secure buttons
-- ---------------------------------------------------------------------------------------------

-- Runs in the game's restricted environment before each click: pick this press's macro text.
-- The held key gives its own text. With one tile per press ("steps"), move on to the next tile,
-- except while channelling; no live enemy targeted starts again from the first tile.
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
-- friendly, or combat over -> every rotation starts again from its first tile.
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
local helpers = {} -- by helper name
local refCount = 0

local function Header()
    if header then return header end
    header = CreateFrame("Frame", "OneKeyHeader", UIParent, "SecureHandlerStateTemplate")
    header:SetAttribute("_onstate-okfight", OK.RESET_SNIPPET)
    RegisterStateDriver(header, "okfight", "[combat,@target,harm,nodead] fight; idle")
    return header
end

function OK.ButtonName(rot) return BUTTON_PREFIX .. rot.id end

-- The "not ready yet" voice and red text: a press tries several spells and the ones that are
-- not ready would each complain. Ordinary code around the click, nothing secure.
local SPEECH = "Sound_EnableErrorSpeech"
local function CVar(set, value)
    local api = C_CVar or {}
    local fn = set and (api.SetCVar or SetCVar) or (not set and (api.GetCVar or GetCVar)) or nil
    if not fn then return nil end
    local ok, result = pcall(fn, SPEECH, value)
    return ok and result or nil
end
local function Hush()
    local db = OK.db
    if not (db and db.quiet) then return end
    if tostring(CVar(false)) == "1" then
        db.hushed = true
        CVar(true, "0")
    end
end
local function Unhush()
    local db = OK.db
    if not db then return end
    if db.hushed then
        db.hushed = nil
        CVar(true, "1")
    end
    if db.quiet and UIErrorsFrame and UIErrorsFrame.Clear then pcall(UIErrorsFrame.Clear, UIErrorsFrame) end
end
OK.Unhush = Unhush

local function HiddenButton(name)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:SetSize(1, 1)
    b:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -50, 50)
    b:EnableMouse(false)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("useOnKeyDown", false) -- act on the click "/click" sends, whatever the key-down setting
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "")
    b:Show()
    return b
end

local function Button(rot)
    local b = buttons[rot.id]
    if b then return b end
    local h = Header()
    b = HiddenButton(OK.ButtonName(rot))
    b:SetAttribute("step", 1)
    SecureHandlerWrapScript(b, "OnClick", h, OK.PRESS_SNIPPET)
    b:SetScript("PreClick", Hush)
    b:SetScript("PostClick", Unhush)
    refCount = refCount + 1
    h:SetFrameRef("ok" .. refCount, b)
    h:SetAttribute("oknum", refCount)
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

-- A helper runs one of the player's macros by name, or a piece of text.
local function SetHelper(name, entry)
    local b = helpers[name]
    if not b then
        if not entry then return end
        b = HiddenButton(name)
        helpers[name] = b
    end
    if entry and entry.macro then
        b:SetAttribute("macrotext", nil)
        b:SetAttribute("macro", entry.macro)
    else
        b:SetAttribute("macro", nil)
        b:SetAttribute("macrotext", entry and entry.text or "")
    end
end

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
    local oldHelpers = b.okHelpers or 0
    for i = 1, math.max(oldHelpers, #plan.helpers) do
        SetHelper(HELPER_PREFIX .. rot.id .. "_" .. i, plan.helpers[i])
    end
    b.okHelpers = #plan.helpers
end

-- Buttons of deleted rotations do nothing any more (a button cannot be destroyed).
local function EmptyButton(id, b)
    b:SetAttribute("okcount", 0)
    b:SetAttribute("okmod", nil)
    b:SetAttribute("okmodtext", nil)
    for i = 1, b.okHelpers or 0 do
        SetHelper(HELPER_PREFIX .. id .. "_" .. i, nil)
    end
    b.okHelpers = 0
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
    local show = plan.icon and ("#showtooltip " .. plan.icon) or "#showtooltip"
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
        if not live[id] then EmptyButton(id, b) end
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
events:RegisterEvent("UPDATE_MACROS")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        OK.InitDB()
        Unhush() -- the voice back on, had the game closed in the middle of a press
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
        OK.Print("every rotation starts again from its first tile.")
    else
        OK.ToggleEditor()
    end
end
