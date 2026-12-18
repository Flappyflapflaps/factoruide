-- The OneKey window (/onekey): rotations on the left, the chosen one on the right as rows of
-- square tiles. Spells are dragged in from the spellbook, macros from the macro window; tiles
-- are dragged to reorder, right-clicked (or dragged out of the window) to remove.
local _, OK = ...
local K = OK.Kit
local C = K.C

local W, H, B, HEAD, SIDE = 800, 670, 3, 34, 170
local CX = B + SIDE + 2 + 12 -- left edge of the content column
local CW = W - CX - 15 -- its width
local TILE, GAP = 40, 6
local NAV_ROWS = 12
local CHECK_ROWS = 3
local CHECK_H = 32

local frame, selected, drag
local ui = { rows = {} }
OK.EditorUI = ui

--- The rotation open in the window, or nil.
function OK.Selected() return selected end

local MOD_LABEL = { alt = "ALT", ctrl = "CTRL", shift = "SHIFT", none = "OFF" }
local NOTE_ICON = "Interface\\Icons\\INV_Misc_Note_01"
local UNKNOWN_ICON = 134400 -- the game's question mark

local function Say(text, tone)
    if not ui.status then return end
    local c = (tone == "bad" and C.badText) or (tone == "good" and C.goodText) or C.ink
    ui.status:SetTextColor(c[1], c[2], c[3], 1)
    ui.status:SetText(text or "")
end

local function Changed(said)
    local applied = OK.Apply()
    OK.RefreshEditor()
    if not applied then
        Say("You are in combat: the change takes effect when combat ends.")
    elseif said then
        Say(said)
    else
        Say("")
    end
end

-- What is on the cursor, as a tile: a spell (from the spellbook or a bar) or a macro.
local function CursorTile()
    local kind, a, b, c = GetCursorInfo()
    if kind == "spell" then
        local id = c or a
        local name
        if C_Spell and C_Spell.GetSpellName then
            local ok, n = pcall(C_Spell.GetSpellName, id)
            if ok then name = n end
        end
        if not name and GetSpellInfo then name = GetSpellInfo(id) end
        if not name and GetSpellBookItemName then name = GetSpellBookItemName(a, b) end
        if not name then return nil, "The game did not say which spell that is. Type its name instead." end
        return { spell = name, id = id }
    elseif kind == "macro" then
        local name = GetMacroInfo(a)
        if not name then return nil, "The game did not say which macro that is." end
        return { macro = name }
    elseif kind then
        return nil, "Only spells and macros can go in a square."
    end
    return nil, nil
end

-- ---------------------------------------------------------------------------------------------
-- Tiles
-- ---------------------------------------------------------------------------------------------

local function RowTiles(rot, rowKey)
    if not rot then return {} end
    if rowKey == "mod" then return (rot.mod and rot.mod ~= "") and { { spell = rot.mod } } or {} end
    return rot[rowKey] or {}
end

local function TileIcon(tile)
    local kind = OK.TileKind(tile)
    if kind == "spell" then return OK.SpellIcon(tile.spell) or UNKNOWN_ICON end
    if kind == "macro" then return OK.MacroInfo(tile.macro) or UNKNOWN_ICON end
    return NOTE_ICON
end

local function TileTip(b)
    local tile = b.tile
    if not tile then
        local lines = { "Drag a spell here from your spellbook." }
        if b.rowKey == "loop" then
            lines[#lines + 1] = "Or drag one of your macros here from the macro window (/macro)."
        end
        if b.rowKey ~= "mod" then lines[#lines + 1] = "Click to type a spell's name instead." end
        K.ShowTip(b, "Empty square", lines)
        return
    end
    local kind, lines = OK.TileKind(tile), {}
    if kind == "spell" then
        local cd = OK.SpellFacts(tile.spell).cooldown
        if cd and cd > 0 then
            lines[#lines + 1] = "Cooldown: about " .. cd .. " seconds."
        elseif cd == 0 then
            lines[#lines + 1] = "No cooldown."
        end
    elseif kind == "macro" then
        lines[#lines + 1] = "Your macro. It always runs the macro's current text."
        local spell = OK.TileSpell(tile)
        lines[#lines + 1] = spell and ("Casts " .. spell .. ": that is the picture the bar button shows for it.")
            or "OneKey finds no spell in it, so the bar button has no picture for it."
    else
        lines[#lines + 1] = "Your own macro lines:"
        for l in (tile.text or ""):gmatch("[^\n]+") do
            lines[#lines + 1] = l
        end
        local spell = OK.TileSpell(tile)
        if spell then lines[#lines + 1] = "Casts " .. spell .. "." end
        lines[#lines + 1] = "Click to change them."
    end
    local why = OK.TileProblem(tile)
    if why then lines[#lines + 1] = "Skipped for now: " .. why .. "." end
    lines[#lines + 1] = "Drag to move it. Right-click to remove it."
    K.ShowTip(b, OK.TileName(tile), lines)
end

local function DropCursor(b)
    if not selected then return false end
    local tile, why = CursorTile()
    if not tile then
        if why then Say(why, "bad") end
        return false
    end
    ClearCursor()
    local ok, refused = OK.AddTile(selected, b.rowKey, tile, b.tile and b.index or nil)
    if not ok then
        Say(refused, "bad")
        return true
    end
    local said
    if tile.spell and not OK.Knows(tile.spell) then
        said = tile.spell .. " is not in your spellbook yet, so it is skipped until you learn it."
    end
    Changed(said)
    return true
end

local function EndDrag()
    if not drag then return end
    local d = drag
    drag = nil
    ui.ghost:Hide()
    if not selected then return end
    local target
    for _, key in ipairs({ "start", "loop", "mod" }) do
        for _, t in ipairs(ui.rows[key].tiles) do
            if t:IsShown() and t:IsMouseOver() then target = t end
        end
    end
    if target then
        if target.rowKey == d.row and target.index == d.index then return end
        local ok, why = OK.MoveTile(selected, d.row, d.index, target.rowKey, target.tile and target.index or nil)
        if ok then
            Changed()
        else
            Say(why, "bad")
        end
    elseif not frame:IsMouseOver() then
        OK.RemoveTile(selected, d.row, d.index)
        Changed("Removed.")
    end
end

local function MakeTile(parent, rowKey, index)
    local b = CreateFrame("Button", nil, parent)
    b.rowKey, b.index = rowKey, index
    b:SetSize(TILE, TILE)
    K.Box(b, C.paper, 2, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
    b.icon:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.plus = K.Text(b, "+", 16, true, TILE, C.muted, "CENTER")
    b.plus:SetPoint("CENTER", b, "CENTER", 0, 0)
    -- The tile's number (top left) and a mark for a macro (bottom right), on small colour blocks.
    b.badge = CreateFrame("Frame", nil, b)
    b.badge:SetSize(14, 13)
    b.badge:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    K.Box(b.badge, C.yellow, 2, 0)
    b.badge.text = K.Text(b.badge, "", 9, true, 14, C.ink, "CENTER")
    b.badge.text:SetPoint("CENTER", b.badge, "CENTER", 0, 0)
    b.mark = CreateFrame("Frame", nil, b)
    b.mark:SetSize(14, 13)
    b.mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 0, 0)
    K.Box(b.mark, C.blue, 2, 0)
    b.mark.text = K.Text(b.mark, "M", 9, true, 14, C.ink, "CENTER")
    b.mark.text:SetPoint("CENTER", b.mark, "CENTER", 0, 0)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnReceiveDrag", function(self) DropCursor(self) end)
    b:SetScript("OnClick", function(self, button)
        if not selected then return end
        if GetCursorInfo() then
            DropCursor(self)
        elseif self.tile and button == "RightButton" then
            OK.RemoveTile(selected, self.rowKey, self.index)
            Changed("Removed.")
        elseif self.tile and OK.TileKind(self.tile) == "text" then
            ui.OpenMacroBox(self.index)
        elseif not self.tile and ui.rows[self.rowKey].input then
            ui.rows[self.rowKey].input:SetFocus()
        end
    end)
    b:SetScript("OnDragStart", function(self)
        if not self.tile or not selected then return end
        drag = { row = self.rowKey, index = self.index }
        ui.ghost.icon:SetTexture(self.iconFile or UNKNOWN_ICON)
        ui.ghost:Show()
        GameTooltip:Hide()
    end)
    b:SetScript("OnDragStop", EndDrag)
    b:SetScript("OnEnter", function(self)
        if not drag then TileTip(self) end
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function PaintTile(b, tile)
    b.tile = tile
    if not tile then
        b.icon:Hide()
        b.badge:Hide()
        b.mark:Hide()
        b.plus:Show()
        b:SetFill(C.paper)
        K.Paint(b.kitEdge, C.ink)
        return
    end
    b.iconFile = TileIcon(tile)
    b.icon:SetTexture(b.iconFile)
    b.icon:Show()
    b.plus:Hide()
    local why = OK.TileProblem(tile)
    b.icon:SetDesaturated(why ~= nil)
    K.Paint(b.kitEdge, why and C.red or C.ink)
    b.badge:SetShown(b.rowKey ~= "mod")
    b.badge.text:SetText(tostring(b.index))
    b.mark:SetShown(OK.TileKind(tile) ~= "spell")
end

-- A row of tiles in a panel. Returns the row and the x just right of the last tile.
local function TileRow(panel, rowKey, count, x, y)
    local row = { tiles = {} }
    for i = 1, count do
        local b = MakeTile(panel, rowKey, i)
        b:SetPoint("TOPLEFT", panel, "TOPLEFT", x + (i - 1) * (TILE + GAP), y)
        row.tiles[i] = b
    end
    ui.rows[rowKey] = row
    return row, x + count * (TILE + GAP) - GAP
end

-- The box in a row's heading where a spell's name can be typed.
local function TypeBox(panel, rowKey)
    local input = K.Input(panel, 150, 20, "or type a spell name")
    input:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -10, -8)
    input:SetScript("OnEnterPressed", function(self)
        local name = self:GetText():match("^%s*(.-)%s*$")
        self:SetText("")
        self:ClearFocus()
        if name == "" or not selected then return end
        name = OK.ProperName(name)
        local ok, why = OK.AddTile(selected, rowKey, { spell = name, id = OK.SpellId(name) })
        if not ok then
            Say(why, "bad")
        elseif OK.Knows(name) then
            Changed()
        else
            Changed(name .. " is not in your spellbook yet, so it is skipped until you learn it. Check the spelling.")
        end
    end)
    ui.rows[rowKey].input = input
    return input
end

local function Panel(parent, x, y, width, height, heading)
    local p = CreateFrame("Frame", nil, parent)
    p:SetSize(width, height)
    p:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    K.Box(p, C.white, 2, 4)
    if heading then
        p.heading = K.Text(p, heading, 12, true, 200)
        p.heading:SetPoint("TOPLEFT", p, "TOPLEFT", 10, -10)
    end
    return p
end

-- ---------------------------------------------------------------------------------------------
-- The box for typing your own macro lines
-- ---------------------------------------------------------------------------------------------

local function BuildMacroBox()
    local box = CreateFrame("Frame", nil, frame)
    box:SetSize(460, 300)
    box:SetPoint("CENTER", frame, "CENTER", 60, 0)
    box:SetFrameLevel(frame:GetFrameLevel() + 20)
    box:EnableMouse(true)
    K.Box(box, C.white, 3, 6)
    local title = K.Text(box, "YOUR OWN MACRO LINES", 14, true, 300)
    title:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -12)
    local nameLabel = K.Text(box, "Name", 11.5, false, 40, C.muted)
    nameLabel:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -42)
    box.name = K.Input(box, 200, 22)
    box.name:SetPoint("TOPLEFT", box, "TOPLEFT", 58, -38)
    box.name:SetMaxLetters(24)
    box.textBack = CreateFrame("Frame", nil, box)
    box.textBack:SetSize(432, 124)
    box.textBack:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -68)
    K.Box(box.textBack, C.paper, 2, 0)
    box.text = CreateFrame("EditBox", nil, box.textBack)
    box.text:SetPoint("TOPLEFT", box.textBack, "TOPLEFT", 8, -8)
    box.text:SetSize(416, 108)
    box.text:SetMultiLine(true)
    box.text:SetAutoFocus(false)
    box.text:SetMaxLetters(OK.MACRO_LIMIT)
    box.text:SetFont(K.PLAIN, 12, "")
    box.text:SetTextColor(C.ink[1], C.ink[2], C.ink[3], 1)
    box.text:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    box.count = K.Text(box, "", 11, false, 120, C.muted, "RIGHT")
    box.count:SetPoint("TOPRIGHT", box, "TOPRIGHT", -14, -42)
    box.text:SetScript(
        "OnTextChanged",
        function(self) box.count:SetText(#(self:GetText() or "") .. " of " .. OK.MACRO_LIMIT .. " letters") end
    )
    local help = K.Para(box, 432, 46, 11, C.muted)
    help:SetPoint("TOPLEFT", box, "TOPLEFT", 14, -198)
    help:SetText(
        "One command per line, as in a normal macro (for example /use 13 for a trinket). "
            .. "Still one spell per press: after a spell goes off, the rest of the press cannot cast. "
            .. "#showtooltip lines do nothing here."
    )
    box.save = K.Button(box, "SAVE", 100, 26, "primary", function()
        local text = (box.text:GetText() or ""):gsub("\r", ""):match("^%s*(.-)%s*$")
        local title2 = box.name:GetText():match("^%s*(.-)%s*$")
        if text == "" then
            Say("Nothing typed, so nothing was added.")
            box:Hide()
            return
        end
        if OK.IsOwnText(text) then
            Say("Macro lines cannot press a OneKey button.", "bad")
            return
        end
        local tile = selected and box.index and selected.loop[box.index]
        if tile and OK.TileKind(tile) == "text" then
            tile.text, tile.title = text, title2 ~= "" and title2 or nil
            box:Hide()
            Changed("Saved.")
        elseif selected then
            local ok, why = OK.AddTile(selected, "loop", { text = text, title = title2 ~= "" and title2 or nil })
            box:Hide()
            if ok then
                Changed("Added to the second row.")
            else
                Say(why, "bad")
            end
        end
    end)
    box.save:SetPoint("BOTTOMRIGHT", box, "BOTTOMRIGHT", -14, 14)
    box.cancel = K.Button(box, "CANCEL", 90, 26, "default", function() box:Hide() end)
    box.cancel:SetPoint("RIGHT", box.save, "LEFT", -10, 0)
    box:Hide()
    ui.macroBox = box
end

function ui.OpenMacroBox(index)
    if not selected then return end
    local box = ui.macroBox
    local tile = index and selected.loop[index]
    box.index = tile and index or nil
    box.name:SetText(tile and tile.title or "")
    box.text:SetText(tile and tile.text or "")
    box.count:SetText(#(tile and tile.text or "") .. " of " .. OK.MACRO_LIMIT .. " letters")
    box:Show()
    box.text:SetFocus()
end

-- ---------------------------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------------------------

local function BuildSidebar()
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", frame, "TOPLEFT", B, -(B + HEAD + 2))
    side:SetSize(SIDE, H - 2 * B - HEAD - 2)
    local rule = K.Block(frame, C.ink)
    rule:SetPoint("TOPLEFT", side, "TOPRIGHT", 0, 0)
    rule:SetPoint("BOTTOMLEFT", side, "BOTTOMRIGHT", 0, 0)
    rule:SetWidth(2)
    local head = K.Text(side, "YOUR ROTATIONS", 9.5, false, SIDE - 24, C.muted)
    head:SetPoint("TOPLEFT", side, "TOPLEFT", 12, -10)
    ui.nav = {}
    for i = 1, NAV_ROWS do
        local n = CreateFrame("Button", nil, side)
        n:SetSize(SIDE, 26)
        n:SetPoint("TOPLEFT", side, "TOPLEFT", 0, -30 - (i - 1) * 26)
        n.bg = K.Block(n, C.clear, "BACKGROUND")
        n.bg:SetAllPoints(n)
        n.bar = K.Block(n, C.ink, "ARTWORK")
        n.bar:SetPoint("TOPLEFT", n, "TOPLEFT", 0, 0)
        n.bar:SetPoint("BOTTOMLEFT", n, "BOTTOMLEFT", 0, 0)
        n.bar:SetWidth(4)
        n.label = K.Text(n, "", 11, true, SIDE - 24)
        n.label:SetPoint("LEFT", n, "LEFT", 12, 0)
        n:SetScript("OnEnter", function(self)
            if self.rot ~= selected then K.Paint(self.bg, C.wash) end
        end)
        n:SetScript("OnLeave", function(self) K.Paint(self.bg, self.rot == selected and C.yellow or C.clear) end)
        n:SetScript("OnClick", function(self)
            selected = self.rot
            ui.macroBox:Hide()
            Say("")
            OK.RefreshEditor()
        end)
        ui.nav[i] = n
    end
    ui.new = K.Button(side, "NEW", 40, 24, "default", function()
        selected = OK.NewRotation()
        OK.RefreshEditor()
        Say("New rotation. Drag spells into the squares.")
    end)
    ui.new:SetPoint("BOTTOMLEFT", side, "BOTTOMLEFT", 8, 12)
    ui.copy = K.Button(side, "COPY", 46, 24, "default", function()
        if not selected then return end
        selected = OK.NewRotation(selected)
        OK.RefreshEditor()
        Say("Copied.")
    end)
    ui.copy:SetPoint("LEFT", ui.new, "RIGHT", 4, 0)
    ui.delete = K.Button(side, "DELETE", 60, 24, "default", function()
        if not selected then return end
        if ui.confirmDelete ~= selected then
            ui.confirmDelete = selected
            ui.delete:SetKind("danger")
            Say('Press DELETE again to remove "' .. selected.name .. '" and its macro.', "bad")
            return
        end
        OK.DeleteRotation(selected)
        ui.confirmDelete, selected = nil, nil
        OK.RefreshEditor()
        Say("Deleted.")
    end)
    ui.delete:SetPoint("LEFT", ui.copy, "RIGHT", 4, 0)
end

local function BuildContent()
    local y = -(B + HEAD + 12)

    -- Name and the In order / Best available switch.
    local nameLabel = K.Text(frame, "Name", 11.5, false, 36, C.muted)
    nameLabel:SetPoint("TOPLEFT", frame, "TOPLEFT", CX, y - 4)
    ui.name = K.Input(frame, 200, 24)
    ui.name:SetPoint("TOPLEFT", frame, "TOPLEFT", CX + 40, y)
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
    local function mode(m)
        if not selected or selected.mode == m then return end
        selected.mode = m
        Changed()
    end
    ui.best = K.Button(frame, "BEST AVAILABLE", 130, 24, "default", function() mode("best") end)
    ui.best:SetPoint("TOPRIGHT", frame, "TOPLEFT", CX + CW, y)
    ui.best.tip = "Best available"
    ui.best.tipLines = {
        "Every press casts the first spell in the second row that is ready.",
        "Good for a few cooldown spells on one button.",
    }
    ui.order = K.Button(frame, "IN ORDER", 96, 24, "default", function() mode("order") end)
    ui.order:SetPoint("RIGHT", ui.best, "LEFT", 0, 0)
    ui.order.tip = "In order"
    ui.order.tipLines = { "The second row is cast in order, round and round." }
    ui.note = K.Text(frame, "", 11.5, false, CW, C.muted)
    ui.note:SetPoint("TOPLEFT", frame, "TOPLEFT", CX, y - 30)
    y = y - 52

    -- 1. New target (once each).
    local p1 = Panel(frame, CX, y, CW, 86, "1. NEW TARGET")
    local sub1 = K.Text(p1, "cast once on each new target", 11.5, false, 220, C.muted)
    sub1:SetPoint("TOPLEFT", p1, "TOPLEFT", 128, -10)
    local _, right = TileRow(p1, "start", OK.MAX_TILES, 10, -36)
    TypeBox(p1, "start")
    local hint1 = K.Para(p1, CW - right - 22, 40, 11, C.muted)
    hint1:SetPoint("TOPLEFT", p1, "TOPLEFT", right + 12, -36)
    hint1:SetText("Drag spells here from your spellbook. Each is cast once per target.")
    y = y - 96

    -- 2. Then (in order or best available).
    local p2 = Panel(frame, CX, y, CW, 86, "2. THEN")
    ui.sub2 = K.Text(p2, "", 11.5, false, 150, C.muted)
    ui.sub2:SetPoint("TOPLEFT", p2, "TOPLEFT", 78, -10)
    TileRow(p2, "loop", OK.MAX_TILES, 10, -36)
    local input2 = TypeBox(p2, "loop")
    ui.addMacro = K.Button(p2, "+ MACRO LINES", 112, 20, "default", function() ui.OpenMacroBox(nil) end)
    ui.addMacro:SetPoint("RIGHT", input2, "LEFT", -8, 0)
    ui.addMacro.tip = "Your own macro lines"
    ui.addMacro.tipLines = {
        "Type macro commands that run as one square of this row.",
        "To use a macro you already have, drag it here from the macro window (/macro).",
    }
    ui.hint2 = K.Para(p2, CW - right - 22, 40, 11, C.muted)
    ui.hint2:SetPoint("TOPLEFT", p2, "TOPLEFT", right + 12, -36)
    y = y - 96

    -- 3. The held key, and the options.
    local p3 = Panel(frame, CX, y, CW, 86, "3. HOLD")
    ui.modKey = K.Button(p3, "ALT", 54, 20, "yellow", function()
        local mods, current = OK.MODIFIERS, OK.db.modifier
        for i, m in ipairs(mods) do
            if m == current then
                OK.db.modifier = mods[i % #mods + 1]
                break
            end
        end
        Changed()
    end)
    ui.modKey:SetPoint("TOPLEFT", p3, "TOPLEFT", 76, -8)
    ui.modKey.tip = "The held key"
    ui.modKey.tipLines = { "Click to change it: Alt, Ctrl, Shift or off. One setting for every rotation." }
    local sub3 = K.Text(p3, "AND PRESS FOR", 12, true, 120)
    sub3:SetPoint("LEFT", ui.modKey, "RIGHT", 10, 0)
    TileRow(p3, "mod", 1, 10, -36)
    local hint3 = K.Para(p3, 190, 40, 11, C.muted)
    hint3:SetPoint("TOPLEFT", p3, "TOPLEFT", 10 + TILE + 12, -36)
    hint3:SetText("Usually your wand (Shoot), or Raptor Strike. It does not move the rotation on.")
    local divider = K.Block(p3, C.ink)
    divider:SetPoint("TOPLEFT", p3, "TOPLEFT", 270, -2)
    divider:SetPoint("BOTTOMLEFT", p3, "BOTTOMLEFT", 270, 2)
    divider:SetWidth(2)
    ui.autoTarget = K.Check(p3, "Pick the nearest enemy when I have no target", 300, function(on)
        selected.autoTarget = on
        Changed()
    end)
    ui.autoTarget:SetPoint("TOPLEFT", p3, "TOPLEFT", 284, -10)
    ui.autoAttack = K.Check(p3, "Also start melee auto attack", 300, function(on)
        selected.autoAttack = on
        Changed()
    end)
    ui.autoAttack:SetPoint("TOPLEFT", p3, "TOPLEFT", 284, -34)
    ui.quiet = K.Check(p3, 'Hide the "not ready yet" voice and red text', 300, function(on)
        OK.db.quiet = on
        Changed()
    end)
    ui.quiet:SetPoint("TOPLEFT", p3, "TOPLEFT", 284, -58)
    y = y - 96

    -- What each press does.
    local p4 = Panel(frame, CX, y, CW, 82, "WHAT EACH PRESS DOES")
    ui.describe = K.Para(p4, CW - 20, 46, 11.5)
    ui.describe:SetPoint("TOPLEFT", p4, "TOPLEFT", 10, -30)
    y = y - 92

    -- Checks.
    local p5 = Panel(frame, CX, y, CW, 34 + CHECK_ROWS * CHECK_H, "CHECKS")
    ui.checksHead = p5.heading
    ui.checks = {}
    for i = 1, CHECK_ROWS do
        local r = CreateFrame("Frame", nil, p5)
        r:SetSize(CW - 20, CHECK_H - 2)
        r:SetPoint("TOPLEFT", p5, "TOPLEFT", 10, -30 - (i - 1) * CHECK_H)
        r.tag = CreateFrame("Frame", nil, r)
        r.tag:SetSize(58, 18)
        r.tag:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -1)
        K.Box(r.tag, C.blue, 2, 0)
        r.tag.text = K.Text(r.tag, "", 9, true, 54, C.ink, "CENTER")
        r.tag.text:SetPoint("CENTER", r.tag, "CENTER", 0, 0)
        r.text = K.Para(r, CW - 20 - 66, CHECK_H - 4, 11)
        r.text:SetPoint("TOPLEFT", r, "TOPLEFT", 66, 0)
        r.fix = K.Button(r, "FIX", 96, 20, "yellow", function(self)
            if self.run then
                self.run()
                Changed("Done.")
            end
        end)
        r.fix:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -1)
        ui.checks[i] = r
    end
    y = y - (34 + CHECK_ROWS * CHECK_H) - 12

    -- Put it on a bar.
    ui.place = K.Button(frame, "PUT IT ON MY BAR", 170, 30, "primary", function()
        if not selected then return end
        local name, why = OK.EnsureMacro(selected)
        if not name then
            Say("Could not make the macro: " .. why .. ".", "bad")
            return
        end
        PickupMacro(name)
        OK.RefreshEditor()
        Say(
            "Now click any action bar slot (Dominos too). Bind that slot's key as usual (Dominos: /kb): "
                .. "the key then presses this rotation.",
            "good"
        )
    end)
    ui.place:SetPoint("TOPLEFT", frame, "TOPLEFT", CX, y)
    ui.status = K.Para(frame, CW - 184, 30, 11.5)
    ui.status:SetPoint("TOPLEFT", frame, "TOPLEFT", CX + 184, y - 1)
end

local function Build()
    frame = CreateFrame("Frame", "OneKeyEditor", UIParent)
    frame:SetSize(W, H)
    local pos = OK.db.pos
    if pos then
        frame:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
    else
        frame:SetPoint("RIGHT", UIParent, "RIGHT", -40, 0)
    end
    frame:SetFrameStrata("MEDIUM")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    K.Box(frame, C.paper, B, 6)
    frame:Hide()
    table.insert(UISpecialFrames, "OneKeyEditor")

    -- Header: drag it to move the window.
    local head = CreateFrame("Frame", nil, frame)
    head:SetPoint("TOPLEFT", frame, "TOPLEFT", B, -B)
    head:SetSize(W - 2 * B, HEAD)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() frame:StartMoving() end)
    head:SetScript("OnDragStop", function()
        frame:StopMovingOrSizing()
        local p, _, rp, x, y = frame:GetPoint(1)
        if p then OK.db.pos = { p, rp, x, y } end
    end)
    local rule = K.Block(frame, C.ink)
    rule:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 0)
    rule:SetPoint("TOPRIGHT", head, "BOTTOMRIGHT", 0, 0)
    rule:SetHeight(2)
    local mark = CreateFrame("Frame", nil, head)
    mark:SetSize(26, 20)
    mark:SetPoint("LEFT", head, "LEFT", 10, 0)
    K.Box(mark, C.yellow, 2, 0)
    local markText = K.Text(mark, "1K", 11, true, 26, C.ink, "CENTER")
    markText:SetPoint("CENTER", mark, "CENTER", 0, 0)
    local title = K.Text(head, "ONEKEY ROTATIONS", 14, true, 180)
    title:SetPoint("LEFT", mark, "RIGHT", 8, 0)
    local tagline = K.Text(head, "one key, one spell per press", 11.5, false, 260, C.muted)
    tagline:SetPoint("LEFT", title, "RIGHT", 6, 0)
    local close = K.Button(head, "X", 22, 22, "default", function() frame:Hide() end)
    close:SetPoint("RIGHT", head, "RIGHT", -8, 0)
    local version = K.Text(head, "v" .. OK.VERSION, 11, false, 60, C.muted, "RIGHT")
    version:SetPoint("RIGHT", close, "LEFT", -10, 0)

    BuildSidebar()
    BuildContent()
    BuildMacroBox()

    -- The icon that follows the mouse while a tile is dragged.
    local ghost = CreateFrame("Frame", nil, UIParent)
    ghost:SetSize(TILE - 4, TILE - 4)
    ghost:SetFrameStrata("TOOLTIP")
    ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
    ghost.icon:SetAllPoints(ghost)
    ghost.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    ghost:SetScript("OnUpdate", function(self)
        local x, y = GetCursorPosition()
        local s = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    end)
    ghost:Hide()
    ui.ghost = ghost
    frame:SetScript("OnHide", function()
        drag = nil
        ghost:Hide()
    end)
end

local TAGS = {
    bad = { "FIX THIS", C.red },
    warn = { "CHECK", C.yellow },
    info = { "TIP", C.blue },
    good = { "GOOD", C.green },
}
local TONE_ORDER = { bad = 1, warn = 2, info = 3, good = 4 }

local function RefreshChecks(plan)
    local advice = OK.Advise(selected, plan)
    for i, a in ipairs(advice) do
        a.at = i
    end
    -- Mistakes first, then how the rotation is reached (advice.first), then the rest.
    local function rank(a) return a.first and 1.5 or TONE_ORDER[a.tone] end
    table.sort(advice, function(a, b)
        if rank(a) ~= rank(b) then return rank(a) < rank(b) end
        return a.at < b.at
    end)
    ui.advice = advice
    ui.checksHead:SetText(#advice > CHECK_ROWS and ("CHECKS (" .. CHECK_ROWS .. " of " .. #advice .. ")") or "CHECKS")
    for i, r in ipairs(ui.checks) do
        local a = advice[i]
        if a then
            local tag = TAGS[a.tone]
            r.tag.text:SetText(tag[1])
            r.tag:SetFill(tag[2])
            r.text:SetWidth(CW - 20 - 66 - (a.fix and 104 or 0))
            r.text:SetText(a.text)
            r.fix.run = a.fix
            r.fix:SetLabel((a.fixLabel or "FIX"):upper())
            r.fix:SetShown(a.fix ~= nil)
            r:Show()
        else
            r:Hide()
        end
    end
end

function OK.RefreshEditor()
    if not frame or not frame:IsShown() then return end
    local rots = OK.MyRotations()
    if selected and not tContains(rots, selected) then selected = nil end
    selected = selected or rots[1]
    for i, n in ipairs(ui.nav) do
        local rot = rots[i]
        n.rot = rot
        if rot then
            n.label:SetText(rot.name)
            K.Paint(n.bg, rot == selected and C.yellow or C.clear)
            n.bar:SetShown(rot == selected)
            n:Show()
        else
            n:Hide()
        end
    end
    ui.new:SetOn(#rots < NAV_ROWS)
    ui.copy:SetOn(selected ~= nil and #rots < NAV_ROWS)
    ui.delete:SetOn(selected ~= nil)
    if ui.confirmDelete ~= selected then
        ui.confirmDelete = nil
        ui.delete:SetKind("default")
    end

    local has = selected ~= nil
    for _, w in ipairs({ ui.name, ui.order, ui.best, ui.place, ui.addMacro, ui.modKey }) do
        w:SetShown(has)
    end
    for _, key in ipairs({ "start", "loop", "mod" }) do
        local tiles = RowTiles(selected, key)
        for i, b in ipairs(ui.rows[key].tiles) do
            PaintTile(b, tiles[i])
        end
    end
    if not has then
        ui.note:SetText("Press NEW to make a rotation.")
        ui.describe:SetText("")
        ui.sub2:SetText("")
        ui.hint2:SetText("")
        for _, r in ipairs(ui.checks) do
            r:Hide()
        end
        ui.macroBox:Hide()
        return
    end
    if not ui.name:HasFocus() then ui.name:SetText(selected.name) end
    ui.note:SetText(selected.note or "")
    local best = selected.mode == "best"
    ui.best:SetKind(best and "yellow" or "default")
    ui.order:SetKind(best and "default" or "yellow")
    ui.sub2:SetText(best and "the first one that is ready" or "in order, round and round")
    ui.hint2:SetText(
        best and "Every press casts the first of these that is ready. Put the most important first."
            or "Cast in this order. Spells from your spellbook, or your own macros."
    )
    ui.modKey:SetLabel(MOD_LABEL[OK.db.modifier] or "ALT")
    ui.modKey:SetKind(OK.db.modifier == "none" and "default" or "yellow")
    ui.autoTarget:SetChecked(selected.autoTarget)
    ui.autoAttack:SetChecked(selected.autoAttack)
    ui.quiet:SetChecked(OK.db.quiet)
    local plan = OK.Build(selected)
    ui.describe:SetText(table.concat(OK.Describe(selected, plan), " "))
    RefreshChecks(plan)
    local macro = selected.macro and GetMacroIndexByName(selected.macro) > 0
    ui.place:SetLabel(macro and "PICK UP ITS MACRO" or "PUT IT ON MY BAR")
    if OK.IsPending() then Say("You are in combat: the change takes effect when combat ends.") end
end

function OK.ToggleEditor()
    if not frame then Build() end
    if frame:IsShown() then
        frame:Hide()
    else
        Say("")
        frame:Show()
        OK.RefreshEditor()
    end
end
