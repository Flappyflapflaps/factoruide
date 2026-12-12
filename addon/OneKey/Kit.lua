-- The look: the "Dashboard" theme of Nick's Hoard addon (off-white paper, white panels, thick
-- black outlines, hard black shadows, flat colour blocks, a heavy font for titles and buttons,
-- no shadow on any text). Own code, flat colour textures only: no game art, no templates.
local _, OK = ...

local K = {}
OK.Kit = K

K.C = {
    paper = { 0.961, 0.957, 0.937, 1 },
    white = { 1, 1, 1, 1 },
    ink = { 0.067, 0.067, 0.067, 1 },
    muted = { 0.333, 0.333, 0.31, 1 },
    yellow = { 1, 0.761, 0.102, 1 },
    green = { 0.184, 0.816, 0.435, 1 },
    red = { 1, 0.365, 0.365, 1 },
    blue = { 0.239, 0.545, 1, 1 },
    hover = { 0.93, 0.925, 0.90, 1 },
    down = { 0.86, 0.855, 0.83, 1 },
    disabled = { 0.90, 0.895, 0.87, 1 },
    wash = { 0, 0, 0, 0.06 },
    clear = { 0, 0, 0, 0 },
    -- darker shades for coloured words on paper
    goodText = { 0.02, 0.45, 0.18, 1 },
    badText = { 0.78, 0.11, 0.11, 1 },
}
local C = K.C

-- Inter Display Black (SIL Open Font License, see Media\OneKeyHeavy-LICENSE.txt).
K.HEAVY = "Interface\\AddOns\\OneKey\\Media\\OneKeyHeavy.ttf"
K.PLAIN = "Fonts\\ARIALN.TTF"

function K.Paint(tex, c) tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1) end

--- A flat box on `frame`: outline `border` px thick, fill inside, and a hard shadow `shadow` px
--- down and right (0 = none). frame:SetFill(colour) repaints the face.
function K.Box(frame, fill, border, shadow)
    border = border or 2
    if shadow and shadow > 0 then
        local s = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
        s:SetPoint("TOPLEFT", frame, "TOPLEFT", shadow, -shadow)
        s:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", shadow, -shadow)
        K.Paint(s, C.ink)
        frame.kitShadow = s
    end
    local edge = frame:CreateTexture(nil, "BACKGROUND", nil, -4)
    edge:SetAllPoints(frame)
    K.Paint(edge, C.ink)
    local face = frame:CreateTexture(nil, "BORDER")
    face:SetPoint("TOPLEFT", frame, "TOPLEFT", border, -border)
    face:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -border, border)
    K.Paint(face, fill or C.white)
    frame.kitEdge, frame.kitFace = edge, face
    function frame:SetFill(c) K.Paint(face, c) end
    return frame
end

--- A flat line of colour.
function K.Block(parent, c, layer)
    local t = parent:CreateTexture(nil, layer or "ARTWORK")
    K.Paint(t, c or C.ink)
    return t
end

local function SetFont(fs, size, heavy)
    local ok = fs:SetFont(heavy and K.HEAVY or K.PLAIN, size, "")
    if ok == false or not fs:GetFont() then
        -- The game could not read the font file (a new file needs the game closed and started
        -- again, not only a reload): the game's own font.
        ok = fs:SetFont(K.PLAIN, size, "")
        if ok == false or not fs:GetFont() then
            fs:SetFontObject(heavy and "GameFontNormal" or "GameFontHighlightSmall")
        end
    end
    fs:SetShadowOffset(0, 0)
    fs:SetShadowColor(0, 0, 0, 0)
end
K.SetFont = SetFont

--- One line of text: a fixed width, cut with "..." when the words do not fit.
function K.Text(parent, text, size, heavy, width, colour, justify)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    SetFont(fs, size or 11.5, heavy)
    fs:SetJustifyH(justify or "LEFT")
    fs:SetJustifyV("MIDDLE")
    fs:SetWordWrap(false)
    if width then fs:SetWidth(width) end
    fs:SetHeight((size or 11.5) + 4)
    local c = colour or C.ink
    fs:SetTextColor(c[1], c[2], c[3], 1)
    fs:SetText(text or "")
    return fs
end

--- Several lines of wrapped text in a fixed box.
function K.Para(parent, width, height, size, colour)
    local fs = K.Text(parent, "", size or 11.5, false, width, colour)
    fs:SetWordWrap(true)
    fs:SetJustifyV("TOP")
    fs:SetHeight(height)
    if fs.SetSpacing then fs:SetSpacing(2) end
    return fs
end

local KINDS = {
    default = { fill = C.white, hover = C.hover, down = C.down },
    primary = { fill = C.green, hover = { 0.33, 0.88, 0.56, 1 }, down = { 0.13, 0.66, 0.35, 1 } },
    danger = { fill = C.red, hover = { 1, 0.50, 0.50, 1 }, down = { 0.85, 0.28, 0.28, 1 } },
    yellow = { fill = C.yellow, hover = { 1, 0.82, 0.30, 1 }, down = { 0.90, 0.68, 0.05, 1 } },
}

--- A button: white (or a colour block), black outline, hard shadow, heavy words.
function K.Button(parent, text, width, height, kind, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height or 24)
    K.Box(b, C.white, 2, 2)
    b.kitKind = KINDS[kind or "default"]
    b.kitOn = true
    b.label = K.Text(b, text, 11, true, width - 8, C.ink, "CENTER")
    b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
    local function paint(state)
        if not b.kitOn then
            b:SetFill(C.disabled)
            b.label:SetTextColor(C.muted[1], C.muted[2], C.muted[3], 1)
        else
            b:SetFill(b.kitKind[state or "fill"])
            b.label:SetTextColor(C.ink[1], C.ink[2], C.ink[3], 1)
        end
    end
    b.kitPaint = paint
    b:SetScript("OnEnter", function(self)
        paint("hover")
        if self.tip then K.ShowTip(self, self.tip, self.tipLines) end
    end)
    b:SetScript("OnLeave", function()
        paint("fill")
        GameTooltip:Hide()
    end)
    b:SetScript("OnMouseDown", function() paint("down") end)
    b:SetScript("OnMouseUp", function() paint("fill") end)
    b:SetScript("OnClick", function(self, ...)
        if self.kitOn and onClick then onClick(self, ...) end
    end)
    function b:SetLabel(t) self.label:SetText(t) end
    function b:SetKind(k)
        self.kitKind = KINDS[k or "default"]
        paint("fill")
    end
    function b:SetOn(on)
        self.kitOn = on and true or false
        paint("fill")
    end
    paint("fill")
    return b
end

--- A typing box: white, black outline.
function K.Input(parent, width, height, hint)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(width, height or 22)
    K.Box(e, C.white, 2, 0)
    e:SetAutoFocus(false)
    e:SetFont(K.PLAIN, 12, "")
    e:SetTextColor(C.ink[1], C.ink[2], C.ink[3], 1)
    e:SetTextInsets(6, 6, 0, 0)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    if hint then
        e.hint = K.Text(e, hint, 11, false, width - 12, C.muted)
        e.hint:SetPoint("LEFT", e, "LEFT", 6, 0)
        e:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
        e:SetScript("OnEditFocusLost", function(self) self.hint:SetShown(self:GetText() == "") end)
    end
    return e
end

--- A tick box with words.
function K.Check(parent, text, width, onClick)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(width, 18)
    c.box = CreateFrame("Frame", nil, c)
    c.box:SetSize(16, 16)
    c.box:SetPoint("LEFT", c, "LEFT", 0, 0)
    K.Box(c.box, C.white, 2, 0)
    c.tick = K.Block(c.box, C.ink, "ARTWORK")
    c.tick:SetPoint("TOPLEFT", c.box, "TOPLEFT", 4, -4)
    c.tick:SetPoint("BOTTOMRIGHT", c.box, "BOTTOMRIGHT", -4, 4)
    c.label = K.Text(c, text, 11.5, false, width - 24)
    c.label:SetPoint("LEFT", c, "LEFT", 24, 0)
    function c:SetChecked(on)
        self.checked = on and true or false
        self.tick:SetShown(self.checked)
    end
    function c:GetChecked() return self.checked end
    c:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        onClick(self.checked)
    end)
    c:SetChecked(false)
    return c
end

--- The game's tooltip with a title and plain lines.
function K.ShowTip(owner, title, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    for _, l in ipairs(lines or {}) do
        GameTooltip:AddLine(l, 0.9, 0.88, 0.82, true)
    end
    GameTooltip:Show()
end
