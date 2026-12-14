-- The macro sheet (Defaults.lua, OK.SHEETS): OneKey writes the class's macros for the player, and
-- puts the sheet's rotation on the bar slots that held the rotation it replaces, so the keys bound
-- there press the new one. Only out of combat. Everything it changed is kept in the saved file,
-- and "/onekey macros undo" puts it all back.
local _, OK = ...

local SLOTS = 180 -- every action slot of the game's bars (Dominos shows the same slots)
local KEEP_FREE = 2 -- places in the character's macro list left for OneKey's own bar macros

local function Me()
    local name = UnitName and UnitName("player") or "?"
    local realm = GetRealmName and GetRealmName() or ""
    return name .. "-" .. realm
end

local function Class()
    local _, class = UnitClass("player")
    return class
end

local function Sheet() return OK.SHEETS and OK.SHEETS[Class() or ""] end

local function RotationNamed(name)
    for _, rot in ipairs(OK.MyRotations()) do
        if rot.name == name then return rot end
    end
end

-- This character's record of what the sheet changed, made the first time only (so a second run
-- does not lose the player's own texts).
local function Backup()
    local db = OK.db
    db.sheetBackup = db.sheetBackup or {}
    local me = Me()
    db.sheetBackup[me] = db.sheetBackup[me] or { macros = {}, made = {}, slots = {} }
    return db.sheetBackup[me]
end

--- Writes the sheet's macros. Returns how many were changed and made, and the names that found no
--- room; or nil and why.
function OK.InstallMacros()
    if InCombatLockdown() then return nil, "you are in combat: it is done when the fight ends" end
    local sheet = Sheet()
    if not sheet then return nil, "there is no macro sheet for your class yet" end
    local backup = Backup()
    local changed, made, full = 0, 0, {}
    for _, m in ipairs(sheet.macros) do
        local name, body = m[1], m[2]
        local index = GetMacroIndexByName(name)
        if index > 0 then
            local _, icon, old = GetMacroInfo(index)
            if old ~= body then
                if backup.macros[name] == nil and not backup.made[name] then backup.macros[name] = old or "" end
                EditMacro(index, name, icon, body)
                changed = changed + 1
            end
        else
            local general, perChar = GetNumMacros()
            local charMax = MAX_CHARACTER_MACROS or 18
            local generalMax = MAX_ACCOUNT_MACROS or 120
            local inChar = (perChar or 0) < charMax - KEEP_FREE
            if inChar or (general or 0) < generalMax then
                local ok = pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, inChar)
                if ok and GetMacroIndexByName(name) > 0 then
                    backup.made[name] = true
                    made = made + 1
                else
                    full[#full + 1] = name
                end
            else
                full[#full + 1] = name
            end
        end
    end
    return changed, made, full
end

--- Puts the sheet's rotation where the rotation it replaces sat on the bars. Returns the slots
--- changed (0 when there were none), or nil and why.
function OK.TakeOverBars()
    if InCombatLockdown() then return nil, "you are in combat" end
    local sheet = Sheet()
    if not sheet then return nil, "there is no macro sheet for your class yet" end
    local rot, old = RotationNamed(sheet.rotation), RotationNamed(sheet.replaces)
    if not rot then return nil, '"' .. sheet.rotation .. '" is not in your list (deleted?)' end
    if not (old and old.macro) or GetCursorInfo() then return 0 end
    local name, why = OK.EnsureMacro(rot)
    if not name then return nil, why end
    local backup, moved = Backup(), 0
    for slot = 1, SLOTS do
        if OK.SlotHolds(slot, old.macro) then
            PickupMacro(name)
            PlaceAction(slot)
            ClearCursor() -- (the old macro comes back on the cursor; it stays in the macro list)
            backup.slots[slot] = backup.slots[slot] or old.macro
            moved = moved + 1
        end
    end
    return moved
end

--- The whole sheet, as one click or "/onekey macros" does it. Says what happened in chat.
function OK.SetUpSheet()
    local changed, made, full = OK.InstallMacros()
    if not changed then
        OK.Print("macros not written: " .. made .. ".")
        return false
    end
    local sheet = Sheet()
    local moved, why = OK.TakeOverBars()
    OK.db.sheetDone = OK.db.sheetDone or {}
    OK.db.sheetDone[Me()] = sheet.name
    OK.Print(("%s macros written: %d changed, %d new."):format(sheet.name, changed, made))
    if #full > 0 then OK.Print("no room in your macro list for: " .. table.concat(full, ", ") .. ".") end
    if moved and moved > 0 then
        OK.Print("the keys that pressed " .. sheet.replaces .. " now press " .. sheet.rotation .. ".")
    elseif not moved then
        OK.Print(sheet.rotation .. " is not on a bar: " .. tostring(why) .. ".")
    end
    OK.Print("/onekey macros undo puts everything back as it was.")
    if OK.Note then OK.Note("sheet " .. sheet.name .. ": " .. changed .. " changed, " .. made .. " new") end
    return true
end

--- Puts back what the sheet changed on this character: the old macro texts, the old bar macro,
--- and removes the macros it made.
function OK.UndoSheet()
    if InCombatLockdown() then
        OK.Print("you are in combat: type this again after the fight.")
        return false
    end
    local db = OK.db
    local backup = db.sheetBackup and db.sheetBackup[Me()]
    if not backup then
        OK.Print("nothing to put back on this character.")
        return false
    end
    for slot, macro in pairs(backup.slots) do
        if GetMacroIndexByName(macro) > 0 then
            PickupMacro(macro)
            PlaceAction(slot)
            ClearCursor()
        end
    end
    for name, body in pairs(backup.macros) do
        local index = GetMacroIndexByName(name)
        if index > 0 then
            local _, icon = GetMacroInfo(index)
            EditMacro(index, name, icon, body)
        end
    end
    for name in pairs(backup.made) do
        local index = GetMacroIndexByName(name)
        if index > 0 then DeleteMacro(index) end
    end
    db.sheetBackup[Me()] = nil
    db.sheetDone = db.sheetDone or {}
    db.sheetDone[Me()] = "undone" -- (not written again by itself)
    OK.Print("your macros and bars are back as they were.")
    return true
end

-- By itself, once per character, from the sheet's level: a few seconds after logging in (when the
-- bars are known), or after the fight if there was one.
local waiting = false
function OK.AutoSheet()
    local sheet = OK.db and Sheet()
    if not sheet or (OK.db.sheetDone and OK.db.sheetDone[Me()]) then return false end
    if (UnitLevel and UnitLevel("player") or 0) < (sheet.minLevel or 1) then return false end
    if InCombatLockdown() then
        waiting = true
        return false
    end
    waiting = false
    return OK.SetUpSheet()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("PLAYER_LEVEL_UP")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" or event == "PLAYER_LEVEL_UP" then
        C_Timer.After(3, OK.AutoSheet)
    elseif event == "PLAYER_REGEN_ENABLED" and waiting then
        OK.AutoSheet()
    end
end)
