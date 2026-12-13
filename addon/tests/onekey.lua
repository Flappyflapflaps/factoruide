-- Test of the OneKey addon outside the game (the stand-in is onekey_stub.lua).
-- Run from the repository root: luajit addon/tests/onekey.lua
package.path = "addon/tests/?.lua;" .. package.path
local game = require("onekey_stub")
local checks = 0
local function check(cond, msg)
    checks = checks + 1
    if not cond then error("FAILED: " .. tostring(msg), 2) end
end
local function casts(from)
    local out = {}
    for i = from or 1, #game.log do
        out[#out + 1] = game.log[i].spell
    end
    return table.concat(out, " > ")
end
local function count(spell, from)
    local n = 0
    for i = from or 1, #game.log do
        if game.log[i].spell == spell then n = n + 1 end
    end
    return n
end
-- Presses the key every `gap` seconds for `secs` seconds.
local function spam(b, secs, gap)
    local stop = game.now + secs
    while game.now < stop do
        game.press(b)
        game.now = game.now + (gap or 0.2)
    end
end
local function newFight()
    game.log, game.clipped = {}, 0
    game.now = game.now + 100 -- every cooldown over
    game.gcdUntil, game.castUntil, game.channelUntil = 0, 0, 0
    game.setTarget("enemy")
end

game.spells = {
    ["shadow word: pain"] = { aim = "harm" },
    ["mind blast"] = { cd = 8, cast = 1.5, aim = "harm" },
    ["devouring plague"] = { cd = 24, aim = "harm" },
    ["vampiric embrace"] = { cd = 30, aim = "harm" },
    ["mind flay"] = { channel = 3, aim = "harm" },
    ["smite"] = { cast = 2, aim = "harm" },
    ["shoot"] = { aim = "harm" },
    ["power word: shield"] = { cd = 4, aim = "self" },
    ["lesser heal"] = { cast = 2, aim = "self" },
    ["inner fire"] = { aim = "none" },
}

-- Saved by version 0.1: plain spell names, no mode, three ready-made rotations already seen.
OneKeyDB = {
    rotations = {
        {
            id = 1,
            class = "PRIEST",
            name = "Shadow levelling",
            start = { "Shadow Word: Pain", "Devouring Plague", "Mind Blast" },
            loop = { "Mind Flay" },
            mod = "Shoot",
            autoTarget = true,
        },
        {
            id = 2,
            class = "PRIEST",
            name = "Shadow shield pull",
            start = { "Power Word: Shield", "Shadow Word: Pain", "Devouring Plague", "Mind Blast" },
            loop = { "Mind Flay" },
            mod = "Shoot",
            autoTarget = true,
        },
    },
    nextId = 3,
    seen = { ["priest-shadow"] = true, ["priest-shield"] = true, ["priest-low"] = true },
    modifier = "alt",
    quiet = true,
}

local OK = game.load()
check(SlashCmdList.ONEKEY, "slash command registered")

-- A level 10 priest: no Mind Flay, Devouring Plague or Vampiric Embrace yet.
game.learn("Shadow Word: Pain", "Mind Blast", "Smite", "Shoot", "Power Word: Shield", "Lesser Heal", "Inner Fire")
game.future = { "Mind Flay", "Devouring Plague", "Vampiric Embrace" }
game.fire("PLAYER_LOGIN")
local db = OneKeyDB
check(#db.rotations == 3, "old rotations kept, the new ready-made one added: " .. #db.rotations)
local shadow, shield, cooldowns = db.rotations[1], db.rotations[2], db.rotations[3]
check(shadow.mode == "order" and shadow.start[1].spell == "Shadow Word: Pain", "version 0.1 lists become tiles")
check(cooldowns.name == "Cooldowns" and cooldowns.mode == "best", "the Cooldowns rotation is Best available")
check(#game.buttons == 3, "one secure button per rotation")
check(game.drivers.okfight.cond == "[combat,@target,harm,nodead] fight; idle", "reset driver")
local b = _G[OK.ButtonName(shadow)]
check(b._attr.type == "macro" and b._attr.useOnKeyDown == false, "button acts on /click's up click")
check(not OK.Knows("Mind Flay"), "a spell still to learn is not known")
check(
    b._attr.okm1
        == "/targetenemy [noharm][dead]\n/stopmacro [channeling][noharm][dead]\n"
            .. "/castsequence reset=target Shadow Word: Pain, null\n/castsequence reset=target Mind Blast, null",
    "level 10 text: " .. b._attr.okm1
)
check(
    game.runSnippet(game.wraps[b], b, { button = "LeftButton", down = true }) == false,
    "the down half of a click does nothing"
)

-- Level 10: Pain and Mind Blast once each, then nothing (and the checks say so).
game.combat = true
newFight()
spam(b, 8)
check(casts() == "Shadow Word: Pain > Mind Blast", "level 10 fight: " .. casts())
local advice = OK.Advise(shadow)
local found
for _, a in ipairs(advice) do
    if a.text:find("presses do nothing more", 1, true) then found = true end
end
check(found, "warns that nothing is cast after the top row")
game.combat = false
game.leaveCombat()

-- Learns the rest: rebuilt after the spell change.
game.learn("Mind Flay", "Devouring Plague", "Vampiric Embrace")
game.future = {}
game.fire("SPELLS_CHANGED")
game.runTimers()
local text = b._attr.okm1
check(b._attr.okcount == 1, "one text does the whole rotation")
check(text:find("/castsequence reset=target Devouring Plague, null", 1, true), "Plague once per target")
check(text:find("\n/cast Mind Flay", 1, true), "then Mind Flay: " .. text)
check(#text <= 255, "within the game's macro limit: " .. #text)
check(not text:find("/run", 1, true) and not text:find("/console", 1, true), "no script or console lines")

-- A fight under key spam (a press every 0.2 s): each opener once, never a clipped Mind Flay.
game.combat = true
newFight()
spam(b, 14)
check(
    casts():find("^Shadow Word: Pain > Devouring Plague > Mind Blast > Mind Flay > Mind Flay"),
    "spam fight: " .. casts()
)
check(count("Shadow Word: Pain") == 1 and count("Mind Blast") == 1 and count("Devouring Plague") == 1, "openers once")
check(game.clipped == 0, "Mind Flay never cut short")
-- The target dies; the next one gets the opener again (Plague still cooling down: it waits).
local mark = #game.log + 1
game.gcdUntil, game.channelUntil = 0, 0
game.setTarget("enemy")
spam(b, 6)
check(casts(mark):find("^Shadow Word: Pain > Mind Blast > Mind Flay"), "second target: " .. casts(mark))
check(count("Devouring Plague", mark) == 0, "Plague waits for its cooldown")
spam(b, 12)
check(count("Devouring Plague", mark) == 1, "Plague cast once it was ready: " .. casts(mark))
check(count("Shadow Word: Pain", mark) == 1 and game.clipped == 0, "still once per target, nothing clipped")
-- Switching between two living targets in a fight restarts the opener too (the game's reset=target).
mark = #game.log + 1
game.gcdUntil, game.channelUntil = 0, 0
game.setTarget("enemy")
spam(b, 3)
check(casts(mark):find("^Shadow Word: Pain"), "a new living target starts with Pain: " .. casts(mark))

-- Alt: the wand.
game.mods.alt = true
mark = #game.log + 1
game.gcdUntil, game.channelUntil = game.now, 0
game.press(b)
check(casts(mark) == "Shoot", "Alt = wand: " .. casts(mark))
game.mods.alt = false

-- The quiet setting: the voice goes off for the press and comes back.
local seen
local oldSet = C_CVar.SetCVar
C_CVar.SetCVar = function(k, v)
    seen = (seen or "") .. v
    oldSet(k, v)
end
local cleared = UIErrorsFrame.cleared
game.press(b)
check(seen == "01" and game.cvars.Sound_EnableErrorSpeech == "1", "voice off then on again: " .. tostring(seen))
check(UIErrorsFrame.cleared == cleared + 1 and db.hushed == nil, "red text cleared after the press")
db.quiet, seen = false, nil
game.press(b)
check(seen == nil, "quiet off: the voice setting is left alone")
db.quiet = true
C_CVar.SetCVar = oldSet

-- The Cooldowns button (Best available): Mind Blast, else Plague, else Embrace.
local cb = _G[OK.ButtonName(cooldowns)]
check(
    cb._attr.okm1
        == "/targetenemy [noharm][dead]\n/stopmacro [channeling][noharm][dead]\n"
            .. "/cast Mind Blast\n/cast Devouring Plague\n/cast Vampiric Embrace",
    "cooldowns text: " .. cb._attr.okm1
)
newFight()
spam(cb, 60)
check(casts():find("^Mind Blast > Devouring Plague > Vampiric Embrace > Mind Blast"), "cooldowns order: " .. casts())
check(count("Mind Blast") >= 7, "Mind Blast every time it is ready: " .. count("Mind Blast"))
check(count("Devouring Plague") == 3 and count("Vampiric Embrace") == 2, "Plague and Embrace only when ready")
local desc = table.concat(OK.Describe(cooldowns), " ")
check(desc:find("first one that is ready: Mind Blast, else Devouring Plague, else Vampiric Embrace", 1, true), desc)
advice = OK.Advise(cooldowns)
check(advice[1].tone == "info" and advice[1].text:find("Every square has a cooldown", 1, true), advice[1].text)
check(advice[1].text:find("Mind Blast 8 s", 1, true), "cooldowns named: " .. advice[1].text)

-- Shield pull: the shield goes on yourself, the rest needs an enemy.
local sb = _G[OK.ButtonName(shield)]
local all = sb._attr.okm1
for _, h in ipairs(OK.Build(shield).helpers) do
    all = all .. "\n" .. h.text
end
check(all:find("/castsequence [@player] reset=target Power Word: Shield, null", 1, true), all)
check(all:find("/cast [harm,nodead] Mind Flay", 1, true), "enemy spells keep their condition")
check(
    sb._attr.okm1:find("/click OneKeyH" .. shield.id .. "_", 1, true),
    "too long for one text: the opener carries on in a helper"
)
newFight()
spam(sb, 9)
check(
    casts():find("^Power Word: Shield > Shadow Word: Pain > Devouring Plague > Mind Blast > Mind Flay"),
    "shield pull: " .. casts()
)
check(game.log[1].on == "me", "the shield is on me")
game.combat = false
game.leaveCombat()

-- In order, spells only: the game's own list, strict order even under spam.
local order = OK.NewRotation()
order.name = "Order"
check(OK.AddTile(order, "loop", "Shadow Word: Pain") and OK.AddTile(order, "loop", "Smite"), "tiles added")
check(OK.AddTile(order, "loop", { spell = "Mind Blast" }), "a third")
OK.Apply()
local plan = OK.Build(order)
check(plan.engine == "sequence" and plan.filler == "Mind Blast", "in order uses the game's list: " .. plan.engine)
local ob = _G[OK.ButtonName(order)]
check(
    ob._attr.okm1:find(
        "/castsequence reset=target/combat Shadow Word: Pain, Smite, Mind Blast\n/cast Mind Blast",
        1,
        true
    ),
    ob._attr.okm1
)
game.combat = true
newFight()
spam(ob, 12)
check(
    casts():find("^Shadow Word: Pain > Smite > Mind Blast > Shadow Word: Pain > Smite > Mind Blast"),
    "strict order: " .. casts()
)
game.combat = false
game.leaveCombat()

-- Your own macros in a rotation: dragged from the macro window (by name) or typed lines.
CreateMacro("Buff me", "icon", "#showtooltip\n/cast Inner Fire", true)
local mine = OK.NewRotation()
mine.name = "Mine"
check(OK.AddTile(mine, "loop", "Shadow Word: Pain"), "spell tile")
check(OK.AddTile(mine, "loop", { macro = "Buff me" }), "macro tile")
check(OK.AddTile(mine, "loop", "Smite"), "spell tile")
local ok, why = OK.AddTile(mine, "start", { macro = "Buff me" })
check(not ok and why:find("second row", 1, true), "no macro in the once-per-target row: " .. tostring(why))
ok, why = OK.AddTile(mine, "mod", { macro = "Buff me" })
check(not ok, "no macro on the held key")
OK.Apply()
plan = OK.Build(mine)
check(plan.engine == "steps" and #plan.steps == 3, "a macro in an in-order row: one tile per press")
local mb = _G[OK.ButtonName(mine)]
local helperName = "OneKeyH" .. mine.id .. "_1"
check(mb._attr.okm2:find("/click " .. helperName, 1, true), "the macro's press clicks its helper: " .. mb._attr.okm2)
check(
    _G[helperName]._attr.macro == "Buff me" and _G[helperName]._attr.macrotext == nil,
    "the helper runs the macro by name"
)
game.combat = true
newFight()
spam(mb, 9, 2.2) -- unhurried presses: one tile each
check(
    casts() == "Shadow Word: Pain > Inner Fire > Smite > Shadow Word: Pain > Inner Fire",
    "macro in order: " .. casts()
)
game.fightState()
game.setTarget("dead")
game.fightState()
check(mb._attr.step == 1, "target dead: back to the first tile")
game.combat = false
game.leaveCombat()
game.fightState()
advice = OK.Advise(mine)
found = nil
for _, a in ipairs(advice) do
    if a.text:find("cannot tell whether a macro cast", 1, true) then found = true end
end
check(found, "says why each press moves on")
-- Best available with a macro and typed lines.
mine.mode = "best"
check(OK.AddTile(mine, "loop", { text = "/cast Inner Fire", title = "Typed" }), "typed lines tile")
OK.Apply()
plan = OK.Build(mine)
check(plan.engine == "best" and #plan.helpers == 2, "two helpers: the macro and the typed lines")
check(_G["OneKeyH" .. mine.id .. "_2"]._attr.macrotext == "/cast Inner Fire", "typed lines sit on their helper")
-- The macro is deleted: the tile is skipped and the checks say so.
DeleteMacro(GetMacroIndexByName("Buff me"))
game.fire("UPDATE_MACROS")
game.runTimers()
plan = OK.Build(mine)
check(#plan.main == 3 and plan.skipped[1].why:find("no longer exists", 1, true), "a deleted macro is skipped")
-- A rotation cannot hold its own macro.
check(OK.EnsureMacro(shadow) == "1K Shadow levell", "macro name fits 16 letters")
ok, why = OK.AddTile(mine, "loop", { macro = "1K Shadow levell" })
check(not ok and why:find("OneKey button", 1, true), "refuses a OneKey macro: " .. tostring(why))
ok = OK.AddTile(mine, "loop", { text = "/click OneKeyButton1" })
check(not ok, "refuses typed lines that press a OneKey button")

-- The macro for the bar.
local _, _, body = GetMacroInfo(GetMacroIndexByName("1K Shadow levell"))
check(body == "#showtooltip Shadow Word: Pain\n/click " .. OK.ButtonName(shadow), "macro body: " .. body)
check(game.macros[GetMacroIndexByName("1K Shadow levell")].perChar == true, "character macro")
shadow.name = "Shadow"
OK.Apply()
check(
    GetMacroIndexByName("1K Shadow") > 0 and GetMacroIndexByName("1K Shadow levell") == 0,
    "rename edits the same macro"
)
local copy = OK.NewRotation(shadow)
copy.name = "Shadow"
check(OK.EnsureMacro(copy) == "1K" .. copy.id .. " Shadow", "a copy gets its own macro")
local nMacros = #game.macros
OK.DeleteRotation(copy)
check(#game.macros == nMacros - 1, "deleting a rotation removes its macro")
check(OK.ProperName("mind flay") == "Mind Flay", "typed names take the spellbook's spelling")
check(OK.EnsureMacro(cooldowns) == "1K Cooldowns", "cooldowns macro")
_, _, body = GetMacroInfo(GetMacroIndexByName("1K Cooldowns"))
check(body:find("#showtooltip Mind Blast", 1, true), "its icon is the first choice: " .. body)

-- Long rows: the text carries on in helper buttons, every piece within 255 letters.
local long = OK.NewRotation()
long.name, long.mode = "Long", "best"
for i = 1, 8 do
    local once, main = "Opening Spell Number " .. i, "Cooldown Spell Number " .. i
    game.spells[once:lower()] = { aim = "harm" }
    game.spells[main:lower()] = { aim = "harm", cd = i < 8 and 60 or nil }
    game.learn(once, main)
    check(OK.AddTile(long, "start", once) and OK.AddTile(long, "loop", main), "long tiles")
end
check(not OK.AddTile(long, "loop", "Smite"), "a row holds 8 tiles")
OK.Apply()
plan = OK.Build(long)
check(#plan.helpers >= 2, "long rows use helpers: " .. #plan.helpers)
for _, h in ipairs(plan.helpers) do
    check(#h.text <= 255, "helper text within 255 letters")
end
game.combat = true
newFight()
spam(_G[OK.ButtonName(long)], 40) -- (the stand-in refuses any text over 255 letters)
check(#game.log >= 20, "long rotation casts: " .. #game.log)
for i = 1, 8 do
    check(game.log[i].spell == "Opening Spell Number " .. i, "openers in order: " .. casts())
    check(game.log[8 + i].spell == "Cooldown Spell Number " .. i, "then best available in order")
end
check(game.log[17].spell == "Cooldown Spell Number 8", "then the one without a cooldown")
game.combat = false
game.leaveCombat()
OK.DeleteRotation(long)
check(_G["OneKeyH" .. long.id .. "_1"]._attr.macrotext == "", "a deleted rotation's helpers do nothing")

-- Changes in combat wait for the end of combat.
game.combat = true
check(not pcall(function() b:SetAttribute("x", 1) end), "the stand-in refuses insecure SetAttribute in combat")
OK.AddTile(shadow, "loop", "Smite")
check(OK.Apply() == false and OK.IsPending(), "apply waits for the end of combat")
check(OK.EnsureMacro(shadow) == nil, "no macro changes in combat")
game.combat = false
game.fire("PLAYER_REGEN_ENABLED")
check(not OK.IsPending() and b._attr.okm1:find("Mind Flay, Smite", 1, true), "applied after combat")
OK.RemoveTile(shadow, "loop", 2)
OK.Apply()

-- Moving and removing tiles.
local t = OK.NewRotation()
t.name = "Tiles"
for _, s in ipairs({ "Shadow Word: Pain", "Mind Blast", "Smite" }) do
    OK.AddTile(t, "loop", s)
end
check(OK.MoveTile(t, "loop", 1, "loop", 3) and t.loop[3].spell == "Shadow Word: Pain", "move to the end")
check(OK.MoveTile(t, "loop", 3, "loop", 1) and t.loop[1].spell == "Shadow Word: Pain", "move to the front")
check(OK.MoveTile(t, "loop", 2, "start") and #t.start == 1 and #t.loop == 2, "move to the other row")
check(OK.MoveTile(t, "loop", 2, "mod") and t.mod == "Smite" and #t.loop == 1, "move onto the held key")
check(OK.MoveTile(t, "mod", 1, "loop", 1) and t.mod == nil and t.loop[1].spell == "Smite", "and back")
check(OK.RemoveTile(t, "loop", 1) and #t.loop == 1, "remove")
check(
    OK.AddTile(t, "loop", { text = "/use 13" }) and not OK.MoveTile(t, "loop", 2, "start"),
    "typed lines stay in the second row"
)
check(#t.loop == 2, "a refused move changes nothing")

-- Checks: a spell without a cooldown first in a Best available row, and the one-press fix.
t.loop, t.start, t.mode = {}, {}, "best"
for _, s in ipairs({ "Mind Flay", "Mind Blast", "Shoot" }) do
    OK.AddTile(t, "loop", s)
end
advice = OK.Advise(t)
check(advice[1].tone == "bad" and advice[1].text:find("^Shoot switches off"), "wand in the row: " .. advice[1].text)
advice[1].fix()
check(t.mod == "Shoot" and #t.loop == 2, "fix: the wand moves to the held key")
advice = OK.Advise(t)
check(advice[1].tone == "warn" and advice[1].text:find("no cooldown for Mind Flay", 1, true), advice[1].text)
advice[1].fix()
check(t.loop[1].spell == "Mind Blast" and t.loop[2].spell == "Mind Flay", "fix: the spell without a cooldown goes last")
for _, a in ipairs(OK.Advise(t)) do
    check(a.tone ~= "bad", "no problem left: " .. a.text)
end
OK.AddTile(t, "loop", "Mind Blast")
found = nil
for _, a in ipairs(OK.Advise(t)) do
    if a.text:find("twice", 1, true) then found = true end
end
check(found, "says when a spell is in a row twice")
OK.AddTile(t, "loop", "Holy Fire")
plan = OK.Build(t)
check(plan.skipped[1].tile.spell == "Holy Fire", "a spell not learnt is skipped")

-- Without the game's harmful / helpful answers, the lists in Defaults.lua decide.
game.apiAim = false
check(OK.SpellAim("Power Word: Shield") == "self" and OK.SpellAim("Inner Fire") == "none", "fallback aims")
check(OK.SpellAim("Mind Blast") == "harm", "fallback: an enemy spell")
game.apiAim = true
check(OK.SpellAim("Lesser Heal") == "self", "the game says a heal is helpful")

-- Modifier off: no wand override.
db.modifier = "none"
OK.Apply()
check(b._attr.okmod == nil, "modifier off")
db.modifier = "alt"
OK.Apply()

-- ---------------------------------------------------------------------------------------------
-- The window
-- ---------------------------------------------------------------------------------------------
game.noHeavyFont = true -- the font file not found: the window still builds, with the plain font
SlashCmdList.ONEKEY("")
game.noHeavyFont = false
check(OneKeyEditor and OneKeyEditor:IsShown(), "window opens")
local ui = OK.EditorUI
local function selectRot(rot)
    for _, n in ipairs(ui.nav) do
        if n.rot == rot then n:GetScript("OnClick")(n) end
    end
end
local function click(w, button) w:GetScript("OnClick")(w, button or "LeftButton") end
selectRot(t)
t.loop, t.start, t.mod, t.mode = {}, {}, nil, "order"
OK.Apply()
local startRow, loopRow, modRow = ui.rows.start.tiles, ui.rows.loop.tiles, ui.rows.mod.tiles
check(#startRow == 8 and #loopRow == 8 and #modRow == 1, "rows of square tiles")
-- Drag a spell from the spellbook onto a square.
game.cursor = { "spell", 3, "spell", game.spellId("Mind Blast") }
startRow[1]:GetScript("OnReceiveDrag")(startRow[1])
check(#t.start == 1 and t.start[1].spell == "Mind Blast" and game.cursor == nil, "spell dropped into the top row")
check(
    startRow[1].tile == t.start[1] and startRow[1].icon:IsShown() and not startRow[1].plus:IsShown(),
    "the tile shows it"
)
-- A click with a spell on the cursor drops it too; dropping on a filled tile goes in front of it.
game.cursor = { "spell", 1, "spell", game.spellId("Shadow Word: Pain") }
click(startRow[1])
check(t.start[1].spell == "Shadow Word: Pain" and t.start[2].spell == "Mind Blast", "dropped in front")
-- A macro from the macro window.
CreateMacro("Buff me", "icon", "/cast Inner Fire", true)
game.cursor = { "macro", GetMacroIndexByName("Buff me") }
loopRow[1]:GetScript("OnReceiveDrag")(loopRow[1])
check(t.loop[1].macro == "Buff me" and loopRow[1].mark:IsShown(), "macro dropped into the second row")
game.cursor = { "macro", GetMacroIndexByName("Buff me") }
startRow[3]:GetScript("OnReceiveDrag")(startRow[3])
check(#t.start == 2 and ui.status:GetText():find("second row", 1, true), "macro refused in the top row, in plain words")
game.cursor = { "item", 1234 }
click(loopRow[2])
check(#t.loop == 1 and ui.status:GetText():find("Only spells and macros", 1, true), "an item is refused")
ClearCursor()
-- Typing a spell's name.
local input = ui.rows.loop.input
input:SetText("mind flay")
input:GetScript("OnEnterPressed")(input)
check(t.loop[2].spell == "Mind Flay", "typed spell added with the spellbook's spelling")
input:SetText("Holy Nova")
input:GetScript("OnEnterPressed")(input)
check(
    t.loop[3].spell == "Holy Nova" and ui.status:GetText():find("not in your spellbook", 1, true),
    "an unknown spell is added and flagged"
)
-- Reorder by dragging a tile onto another; drag it out of the window to remove it.
loopRow[3]:GetScript("OnDragStart")(loopRow[3])
check(ui.ghost:IsShown(), "the dragged icon follows the mouse")
ui.ghost:GetScript("OnUpdate")(ui.ghost, 0.1)
game.over = { [loopRow[1]] = true, [OneKeyEditor] = true }
loopRow[3]:GetScript("OnDragStop")(loopRow[3])
check(
    t.loop[1].spell == "Holy Nova" and t.loop[2].macro == "Buff me" and not ui.ghost:IsShown(),
    "dragged to the front"
)
loopRow[1]:GetScript("OnDragStart")(loopRow[1])
game.over = {}
loopRow[1]:GetScript("OnDragStop")(loopRow[1])
check(#t.loop == 2 and t.loop[1].macro == "Buff me", "dragged out of the window: removed")
-- Drag between rows, and onto the held-key square.
startRow[2]:GetScript("OnDragStart")(startRow[2])
game.over = { [loopRow[5]] = true, [OneKeyEditor] = true }
startRow[2]:GetScript("OnDragStop")(startRow[2])
check(#t.start == 1 and t.loop[3].spell == "Mind Blast", "dragged to the end of the other row")
game.cursor = { "spell", 4, "spell", game.spellId("Shoot") }
click(modRow[1])
check(t.mod == "Shoot" and modRow[1].tile.spell == "Shoot", "the wand on the held key")
game.over = {}
-- Right-click removes.
click(loopRow[3], "RightButton")
check(#t.loop == 2, "right-click removes a tile")
-- Tooltips in plain words.
loopRow[1]:GetScript("OnEnter")(loopRow[1])
check(
    GameTooltip.lines[1] == "Buff me" and table.concat(GameTooltip.lines, " "):find("Right-click to remove", 1, true),
    "tile tooltip"
)
loopRow[8]:GetScript("OnEnter")(loopRow[8])
check(GameTooltip.lines[1] == "Empty square", "empty tile tooltip")
-- In order / Best available.
click(ui.best)
check(
    t.mode == "best" and ui.describe:GetText():find("first one that is ready", 1, true),
    "switch to Best available: " .. ui.describe:GetText()
)
check(
    ui.checks[1]:IsShown() and ui.checks[1].text:GetText():find("no cooldown for Mind Flay", 1, true) == nil,
    "macro first: no blocker yet"
)
OK.MoveTile(t, "loop", 2, "loop", 1)
OK.Apply()
check(
    ui.checks[1].text:GetText():find("no cooldown for Mind Flay", 1, true),
    "the check shows: " .. ui.checks[1].text:GetText()
)
check(ui.checks[1].fix:IsShown(), "with a fix button")
click(ui.checks[1].fix)
check(OK.TileName(t.loop[2]) == "Mind Flay", "the fix button moved it last")
click(ui.order)
check(t.mode == "order", "back to In order")
-- Your own macro lines: add, then change.
click(ui.addMacro)
check(ui.macroBox:IsShown(), "the macro lines box opens")
ui.macroBox.name:SetText("Trinket")
ui.macroBox.text:SetText("/use 13\n/cast Inner Fire")
check(ui.macroBox.count:GetText() == "24 of 255 letters", "letters counted: " .. ui.macroBox.count:GetText())
click(ui.macroBox.save)
check(
    t.loop[3].text == "/use 13\n/cast Inner Fire" and t.loop[3].title == "Trinket" and not ui.macroBox:IsShown(),
    "typed lines saved as a tile"
)
click(loopRow[3])
check(
    ui.macroBox:IsShown() and ui.macroBox.text:GetText() == "/use 13\n/cast Inner Fire",
    "click the tile to change its lines"
)
ui.macroBox.text:SetText("/use 14")
click(ui.macroBox.save)
check(t.loop[3].text == "/use 14" and #t.loop == 3, "changed in place")
click(ui.addMacro)
ui.macroBox.text:SetText("/click OneKeyButton1")
click(ui.macroBox.save)
check(#t.loop == 3 and ui.macroBox:IsShown(), "lines that press a OneKey button are refused")
click(ui.macroBox.cancel)
-- Options, the held key, the bar button.
click(ui.autoAttack)
check(t.autoAttack == true and _G[OK.ButtonName(t)]._attr.okm1:find("/startattack", 1, true), "auto attack option")
click(ui.modKey)
check(db.modifier == "ctrl", "the held key cycles")
db.modifier = "alt"
click(ui.place)
check(game.cursor and game.cursor[1] == "macro" and t.macro == "1K Tiles", "the macro is on the cursor for a bar slot")
ClearCursor()
-- Rename.
ui.name:SetText("Tiles two")
ui.name:GetScript("OnEnterPressed")(ui.name)
check(t.name == "Tiles two" and GetMacroIndexByName("1K Tiles two") > 0, "renamed, macro too")
-- Delete needs a second press.
click(ui.delete)
check(tContains(db.rotations, t), "first press only asks")
click(ui.delete)
check(
    not tContains(db.rotations, t) and GetMacroIndexByName("1K Tiles two") == 0,
    "second press deletes it and its macro"
)
-- New and copy.
click(ui.new)
check(#OK.MyRotations() == 6, "new rotation: " .. #OK.MyRotations())
click(ui.copy)
check(#OK.MyRotations() == 7, "copy")
SlashCmdList.ONEKEY("reset")
SlashCmdList.ONEKEY("")
check(not OneKeyEditor:IsShown(), "window toggles closed")

-- ---------------------------------------------------------------------------------------------
-- First report from the game on 0.2: a "Best available" rotation of four mouseover macros showed
-- a question mark on the bar and never got past its first macro.
-- ---------------------------------------------------------------------------------------------
game.combat = false
game.leaveCombat()
game.mods = {}
game.mouseover = "none"
-- Which spell a macro is about.
check(
    OK.TextSpell("#showtooltip\n/cast [@mouseover,harm,nodead][] Shadow Word: Pain") == "Shadow Word: Pain",
    "mouseover macro"
)
check(OK.TextSpell("/castsequence reset=target Smite, Mind Blast") == "Smite", "first spell of a sequence")
check(OK.TextSpell("/cast !Shoot") == "Shoot", "the ! in front of a toggle")
check(OK.TextSpell("/cast smite(Rank 2)") == "Smite", "a rank after the name")
check(OK.TextSpell("/use 13\n/cast Mind Blast") == "Mind Blast", "an item line is passed over")
check(OK.TextSpell("/use 13\n/startattack") == nil, "no spell in it")
check(OK.TextSpell("#showtooltip Mind Blast\n/cast Smite") == "Mind Blast", "#showtooltip names the picture")
check(OK.TextSpell("/cast [mod:shift] Smite; Mind Blast") == "Mind Blast", "the choice that holds now")
game.mods.shift = true
check(OK.TextSpell("/cast [mod:shift] Smite; Mind Blast") == "Smite", "the choice that holds with Shift held")
game.mods = {}

CreateMacro("pain mouse", "icon", "#showtooltip\n/cast [@mouseover,harm,nodead][] Shadow Word: Pain", true)
CreateMacro(
    "Plaugue mouse",
    "icon",
    "#showtooltip Devouring Plague\n/cast [@mouseover,harm,nodead][] Devouring Plague",
    true
)
CreateMacro("Mind mouse", "icon", "/cast [@mouseover,harm,nodead][] Mind Blast", true)
CreateMacro("Mind Flay", "icon", "#showtooltip\n/cast Mind Flay", true)
-- As version 0.2.0 saved it.
db.nextId = db.nextId + 1
local nick = {
    id = db.nextId,
    class = "PRIEST",
    name = "Nick shadow",
    mode = "best",
    start = {},
    loop = { { macro = "pain mouse" }, { macro = "Plaugue mouse" }, { macro = "Mind mouse" }, { macro = "Mind Flay" } },
    mod = "Shoot",
    autoTarget = false,
}
table.insert(db.rotations, nick)
cooldowns.mode = "best"
db.cycled = nil
OK.InitDB()
check(nick.mode == "order", "a Best available row of nothing but macros now cycles")
check(cooldowns.mode == "best", "a Best available row of spells is left alone")
check(#OK.notices == 1 and OK.notices[1]:find("Nick shadow", 1, true), "and says so once: " .. tostring(OK.notices[1]))
nick.mode = "best"
OK.InitDB()
check(nick.mode == "best", "switched back by the player, it stays Best available")
-- The checks offer the switch.
found = nil
for _, a in ipairs(OK.Advise(nick)) do
    if a.fixLabel == "Cycle them" then found = a end
end
check(found and found.text:find("pain mouse", 1, true), "Best available with macros: the checks say why it sticks")
found.fix()
check(nick.mode == "order", "one press of the fix makes it cycle")
OK.Apply()
plan = OK.Build(nick)
check(plan.engine == "steps" and #plan.steps == 4 and plan.free, "four macros in order: one per press")
check(plan.icon == "Shadow Word: Pain", "its first picture is the first macro's spell")
local nb = _G[OK.ButtonName(nick)]
check(nb._attr.okalive == "[@target,harm,nodead][@mouseover,harm,nodead] 1", "an enemy under the mouse counts")
check(b._attr.okalive == "[@target,harm,nodead] 1", "spells only: the target counts, as before")
check(OK.EnsureMacro(nick) == "1K Nick shadow", "its macro")
_, _, body = GetMacroInfo(GetMacroIndexByName("1K Nick shadow"))
check(body == "#showtooltip Shadow Word: Pain\n/click " .. OK.ButtonName(nick), "never a bare question mark: " .. body)
found = nil
for _, a in ipairs(OK.Advise(nick)) do
    if a.text:find("finds no spell", 1, true) then found = true end
end
check(not found, "every macro's spell was found")

-- A fight, one press per spell: the macros in turn, and the bar shows the one that comes next.
local function icon() return game.icon("1K Nick shadow") end
local function pressAt(gap)
    game.press(nb)
    game.now = game.now + gap
end
game.combat = true
newFight()
game.fightState()
game.tick()
check(icon() == "Shadow Word: Pain", "before the first press: " .. tostring(icon()))
pressAt(1.6)
check(icon() == "Devouring Plague", "after Pain the bar shows Plague: " .. tostring(icon()))
pressAt(1.6)
check(icon() == "Mind Blast", "then Mind Blast: " .. tostring(icon()))
pressAt(1.6)
check(icon() == "Mind Flay", "then Mind Flay: " .. tostring(icon()))
pressAt(1)
check(icon() == "Shadow Word: Pain", "then round to Pain: " .. tostring(icon()))
pressAt(1) -- Mind Flay is still channelling: nothing happens and the turn is kept
check(icon() == "Shadow Word: Pain" and game.clipped == 0, "a press during Mind Flay changes nothing")
game.now = game.now + 1.5
pressAt(1.6)
check(
    casts() == "Shadow Word: Pain > Devouring Plague > Mind Blast > Mind Flay > Shadow Word: Pain",
    "four macros, one per press, round and round: " .. casts()
)
-- The game puts the picture back to what the macro's text says; OneKey corrects it at once.
game.reshow()
check(icon() == "Shadow Word: Pain", "the game's own picture is the first spell")
game.tick()
check(icon() == "Devouring Plague", "put right within a tick: " .. tostring(icon()))
local sets = game.iconSets
game.tick()
game.tick()
check(game.iconSets == sets, "nothing is sent to the game while the picture is right")
-- The held key.
game.mods.alt = true
game.tick()
check(icon() == "Shoot", "Alt held: the bar shows the wand: " .. tostring(icon()))
game.mods = {}
game.tick()
check(icon() == "Devouring Plague", "Alt let go: back to the spell in turn")
-- The target dies: the next one starts from the first macro.
game.setTarget("dead")
game.fightState()
game.tick()
check(nb._attr.step == 1 and icon() == "Shadow Word: Pain", "dead target: first macro again")

-- No target at all, an enemy under the mouse: the macros aim by themselves and still take turns.
game.setTarget("none")
game.fightState()
game.mouseover = "enemy"
game.now = game.now + 100
game.log = {}
pressAt(1.6)
pressAt(1.6)
check(
    casts() == "Shadow Word: Pain > Devouring Plague" and game.log[2].on == "mouseover",
    "mouseover without a target cycles: " .. casts()
)
check(icon() == "Mind Blast", "and the bar keeps up: " .. tostring(icon()))
game.mouseover = "none"
game.tick()
check(icon() == "Shadow Word: Pain", "nothing to hit: the next press starts from the first macro")
game.combat = false
game.leaveCombat()
game.fightState()
check(nb._attr.step == 3, "(a fight by mouseover alone never told the button it was over)")
game.fire("PLAYER_REGEN_ENABLED")
check(nb._attr.step == 1, "combat over: every rotation starts from its first tile")

-- "Macros changed" from the game for no reason of ours does not start the turn again.
game.fire("UPDATE_MACROS") -- (the one from making the rotation's own macro)
game.runTimers()
game.setTarget("enemy")
game.now = game.now + 100
pressAt(1.6)
pressAt(1.6)
check(nb._attr.step == 3, "two presses out of combat: third macro next: " .. tostring(nb._attr.step) .. " " .. casts())
game.fire("UPDATE_MACROS")
game.runTimers()
check(nb._attr.step == 3, "an unrelated macro change keeps the turn")
-- One of its macros is rewritten: the button is written again and the bar follows.
local pm = GetMacroIndexByName("pain mouse")
EditMacro(pm, "pain mouse", "icon", "#showtooltip\n/cast [@mouseover,harm,nodead][] Smite")
game.fire("UPDATE_MACROS")
game.runTimers()
check(nb._attr.step == 1 and icon() == "Smite", "the macro now casts Smite, and the bar shows it: " .. tostring(icon()))
-- A macro with no spell in it has no picture, and the checks say which.
EditMacro(pm, "pain mouse", "icon", "/use 13")
game.fire("UPDATE_MACROS")
game.runTimers()
found = nil
for _, a in ipairs(OK.Advise(nick)) do
    if a.text:find("finds no spell in pain mouse", 1, true) then found = true end
end
check(found, "the checks name the macro without a spell")
check(icon() == "Devouring Plague", "the bar then shows the first spell it can find: " .. tostring(icon()))
EditMacro(pm, "pain mouse", "icon", "#showtooltip\n/cast [@mouseover,harm,nodead][] Shadow Word: Pain")
game.fire("UPDATE_MACROS")
game.runTimers()

-- Spells in order (the game's own list): the bar follows the list as spells really go off.
check(OK.EnsureMacro(order), "macro for the in-order rotation")
local function orderIcon() return game.icon(order.macro) end
game.combat = true
newFight()
game.tick()
check(orderIcon() == "Shadow Word: Pain", "in order, first: " .. tostring(orderIcon()))
game.press(ob)
check(orderIcon() == "Smite", "in order, after Pain: " .. tostring(orderIcon()))
game.now = game.now + 0.5
game.press(ob) -- still on the global cooldown: Smite did not go off
check(orderIcon() == "Smite", "a press that cast nothing does not move the picture")
game.now = game.now + 1.2
game.press(ob)
check(orderIcon() == "Mind Blast", "in order, after Smite: " .. tostring(orderIcon()))
-- Once-per-target spells come first on the picture too.
shadow.name = "Shadow levelling"
OK.Apply()
local function shadowIcon() return game.icon(shadow.macro) end
newFight()
game.tick()
check(shadowIcon() == "Shadow Word: Pain", "new target: its first once-only spell: " .. tostring(shadowIcon()))
game.press(b)
check(shadowIcon() == "Devouring Plague", "then the next once-only spell: " .. tostring(shadowIcon()))
game.now = game.now + 1.6
game.press(b)
game.now = game.now + 1.6
game.press(b)
check(shadowIcon() == "Mind Flay", "then the filler: " .. tostring(shadowIcon()))
game.combat = false
game.leaveCombat()
game.fightState()

-- A game without SetMacroSpell: the picture stays on the first spell, and the checks say so.
local keep = SetMacroSpell
SetMacroSpell = nil
found = nil
for _, a in ipairs(OK.Advise(nick)) do
    if a.text:find("cannot change a bar picture", 1, true) then found = true end
end
check(found and not OK.LiveIcon(), "no live picture in this game: said plainly")
OK.UpdateIcons()
SetMacroSpell = keep
check(OK.LiveIcon(), "back with the function")
game.fire("ADDON_ACTION_BLOCKED", "SomeOtherAddon", "SetMacroSpell()")
check(OK.LiveIcon(), "another addon's refusal is not ours")
game.fire("ADDON_ACTION_BLOCKED", "OneKey", "SetMacroSpell()")
sets = game.iconSets
game.reshow()
game.tick()
check(not OK.LiveIcon() and game.iconSets == sets, "refused by the game once: OneKey stops asking")
OK.iconRefused = nil

-- Ready-made rotations are added once: a deleted one stays deleted after a reload.
OK.DeleteRotation(cooldowns)
local n = #db.rotations
OK.InitDB()
check(#db.rotations == n, "deleted ready-made rotation not added back")

-- A new character gets all four.
OneKeyDB = nil
OK.InitDB()
check(#OneKeyDB.rotations == 4 and OneKeyDB.rotations[4].name == "Cooldowns", "four ready-made priest rotations")

io.write("OneKey: " .. checks .. " checks passed\n")
