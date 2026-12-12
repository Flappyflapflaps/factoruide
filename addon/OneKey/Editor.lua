-- The editor: plain words, no code. /onekey opens it.
local _, OK = ...

local W, H = 640, 640
local ROW = 20
local frame, selected
local ui = {}

local MOD_LABEL = { alt = "Alt", ctrl = "Ctrl", shift = "Shift", none = "Off" }

local function Label(parent, text, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY", size or "GameFontHighlight")
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    if r then fs:SetTextColor(r, g, b) end
    return fs
end

local function PushButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return b
end

local function SmallButton(parent, text, onClick, tip)
    local b = PushButton(parent, text, 22, onClick)
    b:SetSize(22, 18)
    if tip then
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(tip)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    end
    return b
end

local function Check(parent, text, onClick)
    local c = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    c:SetSize(24, 24)
    local label = Label(c, text)
    label:SetPoint("LEFT", c, "RIGHT", 2, 0)
    c:SetScript("OnClick", function(self) onClick(self:GetChecked() and true or false) end)
    return c
end

-- The spell on the cursor (dragged from the spellbook or a bar), as a name.
local function CursorSpell()
    local kind, a, b, c = GetCursorInfo()
    if kind ~= "spell" then return nil end
    local id = c or a
    if C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, id)
        if ok and name then return name end
    end
    if GetSpellInfo then
        local name = GetSpellInfo(id)
        if name then return name end
    end
    if GetSpellBookItemName then return GetSpellBookItemName(a, b) end
    return nil
end

local function Changed()
    if OK.Apply() then
        ui.status:SetText("")
    else
        ui.status:SetText("You are in combat: changes apply when combat ends.")
    end
    OK.RefreshEditor()
end

-- ---------------------------------------------------------------------------------------------
-- A spell list: rows with move up, move down and remove, then an add box
-- ---------------------------------------------------------------------------------------------

local function SpellList(parent, title, field)
    local box = { field = field, rows = {} }
    box.title = Label(parent, title, "GameFontNormal")
    for i = 1, OK.MAX_SPELLS do
        local row = CreateFrame("Frame", nil, parent)
        row:SetSize(400, ROW)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(16, 16)
        row.icon:SetPoint("LEFT", 0, 0)
        row.text = Label(row, "")
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
        row.text:SetWidth(320)
        row.remove = SmallButton(row, "x", function()
            table.remove(selected[field], i)
            Changed()
        end, "Remove")
        row.remove:SetPoint("RIGHT", row, "RIGHT", 0, 0)
        row.down = SmallButton(row, "v", function()
            local list = selected[field]
            if list[i + 1] then
                list[i], list[i + 1] = list[i + 1], list[i]
                Changed()
            end
        end, "Move down")
        row.down:SetPoint("RIGHT", row.remove, "LEFT", -2, 0)
        row.up = SmallButton(row, "^", function()
            local list = selected[field]
            if i > 1 then
                list[i], list[i - 1] = list[i - 1], list[i]
                Changed()
            end
        end, "Move up")
        row.up:SetPoint("RIGHT", row.down, "LEFT", -2, 0)
        box.rows[i] = row
    end
    local input = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    input:SetSize(250, 20)
    input:SetAutoFocus(false)
    box.input = input
    local hint = Label(input, "Type a spell, or drop one here", "GameFontDisable")
    hint:SetPoint("LEFT", 4, 0)
    input:SetScript("OnEditFocusGained", function() hint:Hide() end)
    input:SetScript("OnEditFocusLost", function(self) hint:SetShown(self:GetText() == "") end)
    local function add(name)
        name = name and name:match("^%s*(.-)%s*$")
        if not name or name == "" or not selected then return end
        local list = selected[field]
        if #list >= OK.MAX_SPELLS then
            ui.status:SetText("That list is full (" .. OK.MAX_SPELLS .. " spells).")
            return
        end
        table.insert(list, OK.ProperName(name))
        input:SetText("")
        input:ClearFocus()
        hint:Show()
        Changed()
    end
    input:SetScript("OnEnterPressed", function(self) add(self:GetText()) end)
    input:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    local function drop()
        local name = CursorSpell()
        if name then
            ClearCursor()
            add(name)
        end
    end
    input:SetScript("OnReceiveDrag", drop)
    input:SetScript("OnMouseDown", function(self)
        if GetCursorInfo() then
            drop()
        else
            self:SetFocus()
        end
    end)
    box.add = PushButton(parent, "Add", 60, function() add(input:GetText()) end)
    return box
end

local function LayoutList(box, x, y)
    box.title:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
    y = y - 20
    local list = selected and selected[box.field] or {}
    for i, row in ipairs(box.rows) do
        local spell = list[i]
        if spell then
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", frame, "TOPLEFT", x + 6, y)
            row.icon:SetTexture(OK.SpellIcon(spell) or 134400)
            if OK.Knows(spell) then
                row.text:SetText(i .. ". " .. spell)
                row.text:SetTextColor(1, 1, 1)
                row.icon:SetDesaturated(false)
            else
                row.text:SetText(i .. ". " .. spell .. "  (not in your spellbook yet: skipped)")
                row.text:SetTextColor(0.55, 0.55, 0.55)
                row.icon:SetDesaturated(true)
            end
            row:Show()
            y = y - ROW
        else
            row:Hide()
        end
    end
    box.input:ClearAllPoints()
    box.input:SetPoint("TOPLEFT", frame, "TOPLEFT", x + 12, y - 2)
    box.add:ClearAllPoints()
    box.add:SetPoint("LEFT", box.input, "RIGHT", 6, 0)
    return y - 30
end

-- ---------------------------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------------------------

local function Build()
    frame = CreateFrame("Frame", "OneKeyEditor", UIParent, "BasicFrameTemplateWithInset")
    frame:SetSize(W, H)
    frame:SetPoint("CENTER")
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    table.insert(UISpecialFrames, "OneKeyEditor")
    local title = Label(frame, "OneKey Rotations", "GameFontHighlight")
    title:SetPoint("TOP", frame, "TOP", 0, -6)

    -- Left: the rotations of this class.
    local listTitle = Label(frame, "Your rotations", "GameFontNormal")
    listTitle:SetPoint("TOPLEFT", 14, -32)
    ui.rotButtons = {}
    for i = 1, 12 do
        local b = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
        b:SetSize(160, 22)
        b:SetPoint("TOPLEFT", 12, -50 - (i - 1) * 24)
        b:SetScript("OnClick", function(self)
            selected = self.rot
            OK.RefreshEditor()
        end)
        ui.rotButtons[i] = b
    end
    ui.new = PushButton(frame, "New", 52, function()
        selected = OK.NewRotation()
        OK.RefreshEditor()
    end)
    ui.new:SetPoint("TOPLEFT", 12, -50 - 12 * 24 - 6)
    ui.copy = PushButton(frame, "Copy", 52, function()
        if selected then
            selected = OK.NewRotation(selected)
            OK.RefreshEditor()
        end
    end)
    ui.copy:SetPoint("LEFT", ui.new, "RIGHT", 2, 0)
    ui.delete = PushButton(frame, "Delete", 56, function()
        if not selected then return end
        if ui.confirmDelete ~= selected then
            ui.confirmDelete = selected
            ui.status:SetText('Press Delete again to remove "' .. selected.name .. '".')
            return
        end
        OK.DeleteRotation(selected)
        ui.confirmDelete, selected = nil, nil
        OK.RefreshEditor()
    end)
    ui.delete:SetPoint("LEFT", ui.copy, "RIGHT", 2, 0)

    -- Right: the selected rotation.
    local x = 196
    ui.x = x
    local nameLabel = Label(frame, "Name", "GameFontNormal")
    nameLabel:SetPoint("TOPLEFT", x, -32)
    ui.name = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    ui.name:SetSize(260, 20)
    ui.name:SetAutoFocus(false)
    ui.name:SetPoint("LEFT", nameLabel, "RIGHT", 12, 0)
    ui.name:SetMaxLetters(40)
    local function saveName(self)
        local text = self:GetText():match("^%s*(.-)%s*$")
        if selected and text ~= "" and text ~= selected.name then
            selected.name = text
            Changed()
        end
        self:ClearFocus()
    end
    ui.name:SetScript("OnEnterPressed", saveName)
    ui.name:SetScript("OnEditFocusLost", saveName)
    ui.name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    ui.note = Label(frame, "", "GameFontDisableSmall")
    ui.note:SetPoint("TOPLEFT", x, -54)
    ui.note:SetWidth(W - x - 20)

    ui.start = SpellList(frame, "1. Start each fight with (once per target, in this order)", "start")
    ui.loop = SpellList(frame, "2. Then keep casting (repeats until the target dies)", "loop")

    ui.modTitle = Label(frame, "3. Hold", "GameFontNormal")
    ui.modKey = PushButton(frame, "Alt", 56, function()
        local mods, current = OK.MODIFIERS, OK.db.modifier
        for i, m in ipairs(mods) do
            if m == current then
                OK.db.modifier = mods[i % #mods + 1]
                break
            end
        end
        Changed()
    end)
    ui.modKey:SetPoint("LEFT", ui.modTitle, "RIGHT", 6, 0)
    ui.modText = Label(frame, "and press to cast:", "GameFontNormal")
    ui.modText:SetPoint("LEFT", ui.modKey, "RIGHT", 6, 0)
    ui.mod = CreateFrame("EditBox", nil, frame, "InputBoxTemplate")
    ui.mod:SetSize(150, 20)
    ui.mod:SetAutoFocus(false)
    ui.mod:SetPoint("LEFT", ui.modText, "RIGHT", 10, 0)
    local function saveMod(self)
        local text = self:GetText():match("^%s*(.-)%s*$")
        if selected and text ~= (selected.mod or "") then
            selected.mod = text ~= "" and OK.ProperName(text) or nil
            Changed()
        end
        self:ClearFocus()
    end
    ui.mod:SetScript("OnEnterPressed", saveMod)
    ui.mod:SetScript("OnEditFocusLost", saveMod)
    ui.mod:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    ui.mod:SetScript("OnReceiveDrag", function(self)
        local name = CursorSpell()
        if name then
            ClearCursor()
            self:SetText(name)
            saveMod(self)
        end
    end)

    ui.autoTarget = Check(frame, "Pick the nearest enemy when I have no target", function(on)
        selected.autoTarget = on
        Changed()
    end)
    ui.autoAttack = Check(frame, "Also start melee auto attack", function(on)
        selected.autoAttack = on
        Changed()
    end)
    ui.quiet = Check(frame, 'Hide the red "not ready yet" messages (all rotations)', function(on)
        OK.db.quiet = on
        Changed()
    end)

    ui.place = PushButton(frame, "Put it on my bar", 150, function()
        if not selected then return end
        local name, why = OK.EnsureMacro(selected)
        if not name then
            ui.status:SetText("Could not make the macro: " .. why .. ".")
            return
        end
        PickupMacro(name)
        ui.status:SetText("Now click any action bar slot (Dominos too). Bind its key as usual (Dominos: /kb).")
    end)
    ui.placeHelp = Label(frame, "", "GameFontDisableSmall")
    ui.placeHelp:SetPoint("LEFT", ui.place, "RIGHT", 8, 0)
    ui.placeHelp:SetWidth(W - x - 180)

    ui.status = Label(frame, "", "GameFontNormalSmall", 1, 0.82, 0)
    ui.status:SetPoint("BOTTOMLEFT", x, 54)
    ui.status:SetWidth(W - x - 20)
    local help = Label(
        frame,
        "Each press casts one spell. It starts again from the top when your target dies or you drop it, "
            .. "and when combat ends. Pressing while Mind Flay or any channel is going does nothing, so it is "
            .. 'never cut short. If a spell is not ready, the last "keep casting" spell is cast instead.',
        "GameFontDisableSmall"
    )
    help:SetPoint("BOTTOMLEFT", 14, 10)
    help:SetWidth(W - 28)
end

function OK.RefreshEditor()
    if not frame or not frame:IsShown() then return end
    local rots = OK.MyRotations()
    if selected and not tContains(rots, selected) then selected = nil end
    selected = selected or rots[1]
    for i, b in ipairs(ui.rotButtons) do
        local rot = rots[i]
        if rot then
            b.rot = rot
            b:SetText(rot == selected and ("> " .. rot.name .. " <") or rot.name)
            b:Show()
        else
            b:Hide()
        end
    end
    ui.new:SetEnabled(#rots < #ui.rotButtons)
    ui.copy:SetEnabled(selected ~= nil and #rots < #ui.rotButtons)
    ui.delete:SetEnabled(selected ~= nil)
    if ui.confirmDelete ~= selected then ui.confirmDelete = nil end

    local hasRot = selected ~= nil
    for _, w in ipairs({ ui.name, ui.mod, ui.autoTarget, ui.autoAttack, ui.place }) do
        w:SetShown(hasRot)
    end
    if not hasRot then
        ui.note:SetText("Press New to make a rotation.")
        for _, box in ipairs({ ui.start, ui.loop }) do
            box.title:Hide()
            box.input:Hide()
            box.add:Hide()
            for _, row in ipairs(box.rows) do
                row:Hide()
            end
        end
        return
    end
    for _, box in ipairs({ ui.start, ui.loop }) do
        box.title:Show()
        box.input:Show()
        box.add:Show()
    end
    if not ui.name:HasFocus() then ui.name:SetText(selected.name) end
    ui.note:SetText(selected.note or "")
    local y = LayoutList(ui.start, ui.x, -76)
    y = LayoutList(ui.loop, ui.x, y)
    ui.modTitle:ClearAllPoints()
    ui.modTitle:SetPoint("TOPLEFT", frame, "TOPLEFT", ui.x, y - 4)
    ui.modKey:SetText(MOD_LABEL[OK.db.modifier] or "Alt")
    if not ui.mod:HasFocus() then ui.mod:SetText(selected.mod or "") end
    y = y - 34
    ui.autoTarget:ClearAllPoints()
    ui.autoTarget:SetPoint("TOPLEFT", frame, "TOPLEFT", ui.x - 4, y)
    ui.autoTarget:SetChecked(selected.autoTarget and true or false)
    ui.autoAttack:ClearAllPoints()
    ui.autoAttack:SetPoint("TOPLEFT", frame, "TOPLEFT", ui.x - 4, y - 24)
    ui.autoAttack:SetChecked(selected.autoAttack and true or false)
    ui.quiet:ClearAllPoints()
    ui.quiet:SetPoint("TOPLEFT", frame, "TOPLEFT", ui.x - 4, y - 48)
    ui.quiet:SetChecked(OK.db.quiet and true or false)
    ui.place:ClearAllPoints()
    ui.place:SetPoint("TOPLEFT", frame, "TOPLEFT", ui.x, y - 82)
    local macro = selected.macro and GetMacroIndexByName(selected.macro) > 0
    ui.placeHelp:SetText(
        macro and ('Macro "' .. selected.macro .. '" is ready. You can also drag it from the macro window.')
            or "Makes a macro you can put on any bar."
    )
    if OK.IsPending() then ui.status:SetText("You are in combat: changes apply when combat ends.") end
end

function OK.ToggleEditor()
    if not frame then Build() end
    if frame:IsShown() then
        frame:Hide()
    else
        ui.status:SetText("")
        frame:Show()
        OK.RefreshEditor()
    end
end
