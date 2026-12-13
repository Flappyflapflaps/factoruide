-- Draws the OneKey window as an HTML page from the stand-in's frames (positions, colours, text),
-- to look at the layout outside the game. Icons are coloured squares with initials: the game's
-- icon art is not available here.
-- Run from the repository root: luajit addon/tests/onekey_render.lua out.html [state]
-- (states: cooldowns, checks, cycle, stuck, wired, macro)
package.path = "addon/tests/?.lua;" .. package.path
local game = require("onekey_stub")
local outPath, state = arg[1] or "onekey.html", arg[2] or "cooldowns"

game.spells = {
    ["shadow word: pain"] = { aim = "harm" },
    ["mind blast"] = { cd = 8, cast = 1.5, aim = "harm" },
    ["devouring plague"] = { cd = 24, aim = "harm" },
    ["vampiric embrace"] = { cd = 30, aim = "harm" },
    ["mind flay"] = { channel = 3, aim = "harm" },
    ["smite"] = { cast = 2, aim = "harm" },
    ["shoot"] = { aim = "harm" },
    ["power word: shield"] = { cd = 4, aim = "self" },
}
local OK = game.load()
game.learn(
    "Shadow Word: Pain",
    "Mind Blast",
    "Smite",
    "Shoot",
    "Power Word: Shield",
    "Mind Flay",
    "Devouring Plague",
    "Vampiric Embrace"
)
game.fire("PLAYER_LOGIN")
SlashCmdList.ONEKEY("")
local ui = OK.EditorUI
local function pick(name)
    for _, n in ipairs(ui.nav) do
        if n.rot and n.rot.name == name then n:GetScript("OnClick")(n) end
    end
end
if state == "cooldowns" then
    pick("Cooldowns")
elseif state == "checks" then
    CreateMacro("Trinkets", "icon", "/use 13\n/use 14", true)
    local rot = OK.NewRotation()
    rot.name, rot.mode = "My burst", "best"
    OK.AddTile(rot, "start", "Shadow Word: Pain")
    OK.AddTile(rot, "loop", "Mind Flay")
    OK.AddTile(rot, "loop", "Mind Blast")
    OK.AddTile(rot, "loop", { macro = "Trinkets" })
    OK.AddTile(rot, "loop", "Shoot")
    OK.AddTile(rot, "loop", "Holy Fire")
    OK.Apply()
    pick("My burst")
elseif state == "cycle" or state == "stuck" or state == "wired" then
    -- Four of the player's own mouseover macros: cycling in order, or stuck in Best available.
    for _, m in ipairs({
        { "pain mouse", "Shadow Word: Pain" },
        { "Plaugue mouse", "Devouring Plague" },
        { "Mind mouse", "Mind Blast" },
        { "Mind Flay", "Mind Flay" },
    }) do
        CreateMacro(m[1], "icon", "#showtooltip\n/cast [@mouseover,harm,nodead][] " .. m[2], true)
    end
    local rot = OK.NewRotation()
    rot.name, rot.mode, rot.mod = "Macro shadow", state == "stuck" and "best" or "order", "Shoot"
    for _, name in ipairs({ "pain mouse", "Plaugue mouse", "Mind mouse", "Mind Flay" }) do
        OK.AddTile(rot, "loop", { macro = name })
    end
    OK.Apply()
    OK.EnsureMacro(rot)
    if state == "wired" then
        -- On a Dominos bar button bound to two keys, after a short fight.
        _G.Dominos = {}
        game.barButton("MultiBar5Button3", 135, "MULTIACTIONBAR5BUTTON3")
        game.bindings.MULTIACTIONBAR5BUTTON3 = { "1", "BUTTON5" }
        game.slots[135] = rot.macro
        function GetBindingText(key) return key == "BUTTON5" and "Mouse Button 5" or key end
        OK.Wire()
        game.combat = true
        game.setTarget("enemy")
        for _ = 1, 12 do
            game.pressKey("BUTTON5")
            game.now = game.now + 0.8
        end
        game.combat = false
    end
    pick("Macro shadow")
elseif state == "macro" then
    pick("Shadow levelling")
    ui.OpenMacroBox(nil)
    ui.macroBox.name:SetText("Trinket")
    ui.macroBox.text:SetText("/use 13\n/cast Inner Focus")
else
    pick(state)
end

-- Where a region is, from its anchors: x, y (from the top left, y downwards), width, height.
local cache = {}
local function rect(r)
    if cache[r] then return unpack(cache[r]) end
    if r == UIParent then return 0, 0, 1366, 768 end
    local w, h = r._w or nil, r._h or nil
    if r._kind == "FontString" then
        local size = r._font and r._font[2] or 12
        w = w or (#(r._text or "") * size * 0.55)
        h = h or (size + 4)
    end
    local left, right, top, bottom, cx, cy
    for _, p in ipairs(r._points) do
        local rx, ry, rw, rh = rect(p[2])
        local ax = rx + (p[3]:find("LEFT") and 0 or p[3]:find("RIGHT") and rw or rw / 2) + p[4]
        local ay = ry + (p[3]:find("TOP") and 0 or p[3]:find("BOTTOM") and rh or rh / 2) - p[5]
        if p[1]:find("LEFT") then
            left = ax
        elseif p[1]:find("RIGHT") then
            right = ax
        else
            cx = ax
        end
        if p[1]:find("TOP") then
            top = ay
        elseif p[1]:find("BOTTOM") then
            bottom = ay
        else
            cy = ay
        end
    end
    if left and right then w = right - left end
    if top and bottom then h = bottom - top end
    w, h = w or 0, h or 0
    local x = left or (right and right - w) or (cx and cx - w / 2) or 0
    local y = top or (bottom and bottom - h) or (cy and cy - h / 2) or 0
    cache[r] = { x, y, w, h }
    return x, y, w, h
end

local out = {}
local function emit(s) out[#out + 1] = s end
local function rgba(c) return string.format("rgba(%d,%d,%d,%.2f)", c[1] * 255, c[2] * 255, c[3] * 255, c[4] or 1) end
local function esc(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub("\n", "<br>")) end
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
local overlaps = {}

local function drawRegion(r)
    if not r._shown then return end
    local x, y, w, h = rect(r)
    local box = string.format("left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;", x, y, w, h)
    if r._kind == "Texture" then
        if r._fill then
            emit('<div style="' .. box .. "background:" .. rgba(r._fill) .. '"></div>')
        elseif r._file then
            local name = tostring(r._file):gsub("^icon:", ""):gsub("^.*\\", "")
            local hue = 0
            for i = 1, #name do
                hue = (hue * 7 + name:byte(i)) % 360
            end
            local initials = name:gsub("(%a)%a*[^%a]*", "%1"):sub(1, 2):upper()
            emit(
                '<div class="icon" style="'
                    .. box
                    .. "background:hsl("
                    .. hue
                    .. ",45%,"
                    .. (r._grey and "62%" or "38%")
                    .. ");line-height:"
                    .. h
                    .. 'px">'
                    .. esc(initials)
                    .. "</div>"
            )
        end
    else
        local f, c = r._font or { "", 12 }, r._colour or { 1, 1, 1, 1 }
        local heavy = f[1]:find("Heavy") ~= nil
        local wrap = r._wrap == true
        emit(
            '<div class="'
                .. (heavy and "heavy" or "plain")
                .. '" style="'
                .. box
                .. "font-size:"
                .. f[2]
                .. "px;color:"
                .. rgba(c)
                .. ";text-align:"
                .. (r._jh or "LEFT"):lower()
                .. (wrap and ";white-space:normal;line-height:" .. (f[2] + 3) .. "px" or ";white-space:nowrap;text-overflow:ellipsis;line-height:" .. h .. "px")
                .. '">'
                .. esc(r._text or "")
                .. "</div>"
        )
    end
end

local function drawFrame(f)
    if not f._shown then return end
    local regions = {}
    for i, r in ipairs(f._regions) do
        regions[i] = {
            r = r,
            k = (LAYER[r._layer] or 3) * 1000 + (r._sub or 0) * 10 + (r._kind == "FontString" and 5 or 0),
            i = i,
        }
    end
    table.sort(regions, function(a, b)
        if a.k ~= b.k then return a.k < b.k end
        return a.i < b.i
    end)
    for _, e in ipairs(regions) do
        drawRegion(e.r)
    end
    if f._kind == "EditBox" and (f._text or "") ~= "" then
        local x, y, w, h = rect(f)
        emit(
            string.format(
                '<div class="plain" style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;font-size:12px;color:#111;white-space:pre;line-height:%s">%s</div>',
                x + 6,
                y,
                w - 12,
                h,
                f._text:find("\n") and "15px" or (h .. "px"),
                esc(f._text)
            )
        )
    end
    local kids = {}
    for i, c in ipairs(f._children) do
        kids[i] = { c = c, k = c._level or 0, i = i }
    end
    table.sort(kids, function(a, b)
        if a.k ~= b.k then return a.k < b.k end
        return a.i < b.i
    end)
    for _, e in ipairs(kids) do
        drawFrame(e.c)
    end
end

-- Sibling frames that overlap (a layout mistake), reported on the console.
local function checkOverlap(f)
    local kids = {}
    for _, c in ipairs(f._children) do
        if c._shown and not c._level then kids[#kids + 1] = c end
    end
    for i = 1, #kids do
        for j = i + 1, #kids do
            local ax, ay, aw, ah = rect(kids[i])
            local bx, by, bw, bh = rect(kids[j])
            if aw > 0 and bw > 0 and ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah then
                overlaps[#overlaps + 1] = string.format(
                    "overlap: %.0f,%.0f %.0fx%.0f and %.0f,%.0f %.0fx%.0f",
                    ax,
                    ay,
                    aw,
                    ah,
                    bx,
                    by,
                    bw,
                    bh
                )
            end
        end
    end
    for _, c in ipairs(kids) do
        checkOverlap(c)
    end
end
-- Text that runs outside its parent frame.
local function checkInside(f)
    if not f._shown then return end
    local fx, fy, fw, fh = rect(f)
    for _, r in ipairs(f._regions) do
        if r._kind == "FontString" and r._shown and (r._text or "") ~= "" then
            local x, y, w, h = rect(r)
            if x < fx - 1 or y < fy - 1 or x + w > fx + fw + 1 or y + h > fy + fh + 1 then
                overlaps[#overlaps + 1] = string.format(
                    'text outside its frame: "%s" %.0f,%.0f %.0fx%.0f in %.0f,%.0f %.0fx%.0f',
                    r._text:sub(1, 30),
                    x,
                    y,
                    w,
                    h,
                    fx,
                    fy,
                    fw,
                    fh
                )
            end
        end
    end
    for _, c in ipairs(f._children) do
        checkInside(c)
    end
end

local win = OneKeyEditor
drawFrame(win)
checkOverlap(win)
checkInside(win)
local x, y, w, h = rect(win)
local font = io.open("addon/OneKey/Media/OneKeyHeavy.ttf", "rb")
local b64 = ""
if font then
    local data = font:read("*a")
    font:close()
    local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    b64 = (data:gsub(".", function(ch)
        local r, byte = "", ch:byte()
        for i = 8, 1, -1 do
            r = r .. (byte % 2 ^ i - byte % 2 ^ (i - 1) > 0 and "1" or "0")
        end
        return r
    end) .. "0000"):gsub("%d%d%d?%d?%d?%d?", function(bits)
        if #bits < 6 then return "" end
        local c = 0
        for i = 1, 6 do
            c = c + (bits:sub(i, i) == "1" and 2 ^ (6 - i) or 0)
        end
        return alphabet:sub(c + 1, c + 1)
    end) .. ({ "", "==", "=" })[#data % 3 + 1]
end
local html = [[<!DOCTYPE html><html><head><meta charset="utf-8"><style>
@font-face{font-family:Heavy;src:url(data:font/ttf;base64,]] .. b64 .. [[)}
body{margin:0;background:#3a4038}
#stage{position:relative;width:]] .. (w + 40) .. "px;height:" .. (h + 40) .. [[px;overflow:hidden}
#origin{position:absolute;left:]] .. (20 - x) .. "px;top:" .. (20 - y) .. [[px}
#origin div{position:absolute;overflow:hidden;box-sizing:border-box}
.heavy{font-family:Heavy,Arial Black,sans-serif}
.plain{font-family:"Liberation Sans Narrow","Arial Narrow",Arial,sans-serif}
.icon{font-family:Heavy,sans-serif;color:#fff;text-align:center;font-size:13px}
</style></head><body><div id="stage"><div id="origin">
]] .. table.concat(out, "\n") .. "\n</div></div></body></html>\n"
local fh = assert(io.open(outPath, "w"))
fh:write(html)
fh:close()
for _, o in ipairs(overlaps) do
    io.write(o, "\n")
end
io.write("wrote " .. outPath .. " (" .. #out .. " pieces, " .. #overlaps .. " layout warnings)\n")
