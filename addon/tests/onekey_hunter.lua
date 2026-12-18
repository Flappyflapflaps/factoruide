-- Test of OneKey's ready-made hunter rotations, outside the game (the stand-in is onekey_stub.lua).
-- Its own run, as a hunter logging in on an account whose saved file a priest already wrote.
-- Run from the repository root: luajit addon/tests/onekey_hunter.lua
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
local function times(spell)
    local out = {}
    for _, e in ipairs(game.log) do
        if e.spell == spell then out[#out + 1] = e.t end
    end
    return out
end
local function spam(b, secs, gap)
    local stop = game.now + secs
    while game.now < stop do
        game.press(b)
        game.now = game.now + (gap or 0.2)
    end
end
local function newFight()
    game.log, game.clipped, game.on, game.switchedOff = {}, 0, {}, 0
    game.now = game.now + 100
    game.gcdUntil, game.castUntil, game.channelUntil = 0, 0, 0
    game.setTarget("enemy")
end

-- Classic hunter numbers: Arcane Shot instant with a 6 s cooldown; Auto Shot repeats by itself
-- once switched on and is not held up by the global cooldown; Raptor Strike (next melee swing,
-- 6 s cooldown, no global cooldown) and Wing Clip only in melee range, the shots only outside it.
game.class = "HUNTER"
game.level = 6
game.spells = {
    ["auto shot"] = { aim = "harm", toggle = true, offGcd = true, ranged = true },
    ["hunter's mark"] = { aim = "harm" },
    ["arcane shot"] = { cd = 6, aim = "harm", ranged = true },
    ["serpent sting"] = { aim = "harm", ranged = true },
    ["raptor strike"] = { cd = 6, aim = "harm", offGcd = true, melee = true },
    ["wing clip"] = { aim = "harm", melee = true },
    ["shoot"] = { aim = "harm" },
}

-- The account's saved file: the priest's rotation, and the two hunter rotations as 0.5.0 made
-- them (unchanged), plus a copy of one the player changed.
local function v050(id, name, start)
    return {
        id = id,
        class = "HUNTER",
        name = name,
        mode = "order",
        start = start,
        loop = { { spell = "Arcane Shot" }, { spell = "!Auto Shot" } },
        mod = "Raptor Strike",
        autoTarget = true,
        macro = id == 2 and "1K Hunter levell" or nil,
    }
end
OneKeyDB = {
    rotations = {
        {
            id = 1,
            class = "PRIEST",
            name = "Shadow levelling",
            mode = "order",
            start = { { spell = "Shadow Word: Pain" } },
            loop = { { spell = "Mind Flay" } },
            mod = "Shoot",
            autoTarget = true,
        },
        v050(2, "Hunter levelling", { { spell = "Hunter's Mark" } }),
        v050(3, "Hunter with Sting", { { spell = "Hunter's Mark" }, { spell = "Serpent Sting" } }),
        v050(4, "Hunter levelling", { { spell = "Serpent Sting" } }), -- (changed by the player)
    },
    nextId = 4,
    seen = { ["priest-shadow"] = true, ["hunter-levelling"] = true, ["hunter-sting"] = true },
    modifier = "alt",
    quiet = true,
}

local OK = game.load()
game.learn("Auto Shot", "Raptor Strike", "Hunter's Mark", "Arcane Shot", "Serpent Sting")
game.fire("PLAYER_LOGIN")
local db = OneKeyDB
local mine = OK.MyRotations()
check(#mine == 3, "a hunter sees the hunter rotations only, none added: " .. #mine)
check(db.rotations[1].class == "PRIEST" and db.rotations[1].name == "Shadow levelling", "the priest's own kept")
local lev, sting, changed = mine[1], mine[2], mine[3]
local function shape(rot)
    local out = { rot.mode, tostring(rot.mod) }
    for _, row in ipairs({ rot.start, rot.loop }) do
        for _, t in ipairs(row) do
            out[#out + 1] = OK.TileName(t)
        end
    end
    return table.concat(out, ", ")
end
local FULL = "best, Wing Clip, Hunter's Mark, Serpent Sting, Arcane Shot, !Auto Shot, Raptor Strike"
check(shape(lev) == FULL, "0.5.0 Hunter levelling updated: " .. shape(lev))
check(lev.macro == "1K Hunter levell" and lev.id == 2, "same rotation, same bar macro")
check(shape(sting) == FULL, "0.5.0 Hunter with Sting updated too: " .. shape(sting))
check(shape(changed) == "order, Raptor Strike, Serpent Sting, Arcane Shot, !Auto Shot", "a changed one left alone")
check(db.upgraded["hunter-0.5.1"], "updated once only")
lev.mod = "Shoot"
game.fire("PLAYER_LOGIN")
check(lev.mod == "Shoot" and #OK.MyRotations() == 3, "not again at the next login")
lev.mod = "Wing Clip"

-- The "!": the spellbook knows the spell without it.
check(OK.Knows("!Auto Shot") and OK.KeptOn("!Auto Shot") and not OK.KeptOn("Auto Shot"), "! is understood")
check(OK.ProperName("!auto shot") == "!Auto Shot", "typed !auto shot: " .. OK.ProperName("!auto shot"))
check(OK.ProperName("arcane shot") == "Arcane Shot", "typed without !")
check(OK.SpellAim("!Auto Shot") == "harm", "aim of a kept-on spell")
check(OK.TileSpell({ spell = "!Auto Shot" }) == "Auto Shot", "the bar picture is the spell itself")
check(OK.TileProblem({ spell = "!Auto Shot" }) == nil, "a kept-on spell the character knows is usable")

-- One text does it all.
OK.Apply()
local plan = OK.Build(lev)
check(plan.engine == "best", "every line tried on every press: " .. tostring(plan.engine))
local b = _G[OK.ButtonName(lev)]
check(
    b._attr.okm1
        == "/targetenemy [noharm][dead]\n/stopmacro [channeling][noharm][dead]\n"
            .. "/castsequence reset=target Hunter's Mark, null\n"
            .. "/castsequence reset=target Serpent Sting, null\n"
            .. "/cast Arcane Shot\n/cast !Auto Shot\n/cast Raptor Strike",
    "hunter text:\n" .. tostring(b._attr.okm1)
)
check(#b._attr.okm1 <= 255, "fits one press")
check(b._attr.okmodtext == nil, "Alt does nothing before Wing Clip is learnt")

-- At range, spamming the key for 20 seconds, five presses a second.
game.combat = true
newFight()
game.close = false
spam(b, 20)
check(casts():match("^Hunter's Mark > Auto Shot > Serpent Sting > Arcane Shot"), "at range: " .. casts())
check(count("Hunter's Mark") == 1 and count("Serpent Sting") == 1, "Mark and Sting once per target")
check(count("Auto Shot") == 1 and game.on["auto shot"], "Auto Shot switched on once and stays on")
check(game.switchedOff == 0, "spamming never switches Auto Shot off")
check(count("Raptor Strike") == 0, "no Raptor Strike at range")
local arcane = times("Arcane Shot")
check(#arcane == 3, "Arcane Shot every time it is ready (3 in 20 s after Mark and Sting): " .. casts())
for i = 2, #arcane do
    check(arcane[i] - arcane[i - 1] < 6.3, "no Arcane Shot held back: " .. (arcane[i] - arcane[i - 1]))
end

-- The mob reaches you: Raptor Strike whenever it is ready, no shots, Auto Shot not switched off.
local from = #game.log + 1
game.close = true
spam(b, 8)
check(count("Raptor Strike", from) == 2, "in melee, Raptor Strike every 6 s: " .. casts(from))
check(count("Arcane Shot", from) == 0, "no shots in melee: " .. casts(from))
check(game.switchedOff == 0, "Auto Shot still never switched off")
-- It steps back out: the shots again.
from = #game.log + 1
game.close = false
spam(b, 6)
check(count("Arcane Shot", from) == 1 and count("Raptor Strike", from) == 0, "back at range: " .. casts(from))

-- A new target: marked and stung again.
from = #game.log + 1
game.setTarget("enemy")
game.now = game.now + 2
spam(b, 4)
check(casts(from):match("^Hunter's Mark > Serpent Sting"), "new target: " .. casts(from))
game.combat = false
game.leaveCombat()

-- Wing Clip learnt (level 12): Alt.
game.learn("Wing Clip")
game.fire("SPELLS_CHANGED")
game.runTimers()
check(b._attr.okmodtext == "/targetenemy [noharm][dead]\n/cast [harm,nodead] Wing Clip", "Alt: Wing Clip")
game.combat = true
newFight()
game.close = true
game.mods = { alt = true }
game.press(b)
check(casts() == "Wing Clip", "Alt in melee: " .. casts())
game.mods = {}
game.close = false
game.combat = false
game.leaveCombat()

-- The checks have nothing bad to say about it ("!Auto Shot" does not hold Raptor Strike back).
for _, a in ipairs(OK.Advise(lev)) do
    local onBar = a.text:find("not on a bar", 1, true) -- (true: its macro is on no bar yet)
    check(onBar or (a.tone ~= "bad" and a.tone ~= "warn"), lev.name .. ": " .. a.text)
end

-- A hand-made row with plain Auto Shot: Checks offers to keep it on.
local own = OK.NewRotation()
own.name = "Own"
OK.AddTile(own, "loop", { spell = "Arcane Shot" })
OK.AddTile(own, "loop", { spell = "Auto Shot" })
local fix
for _, a in ipairs(OK.Advise(own)) do
    if a.fixLabel == "Keep it on" then fix = a end
end
check(fix and fix.tone == "bad", "plain Auto Shot in a rotation is flagged")
fix.fix()
check(own.loop[2].spell == "!Auto Shot", "Keep it on: " .. tostring(own.loop[2].spell))
check(OK.Build(own).engine == "sequence", "then the game's own list")
-- Kept on somewhere other than last: one square per press (a list would switch it off).
own.loop = { { spell = "!Auto Shot" }, { spell = "Arcane Shot" } }
check(OK.Build(own).engine == "steps", "kept on in the middle: one square per press")

-- Before Hunter's Mark and Arcane Shot (level 4): only Auto Shot, still never switched off.
game.spellbook = { "Auto Shot", "Raptor Strike" }
game.fire("SPELLS_CHANGED")
game.runTimers()
plan = OK.Build(lev)
check(plan.engine == "best" and #plan.skipped == 3, "only Auto Shot and Raptor Strike: " .. plan.engine)
check(b._attr.okm1:find("/cast !Auto Shot", 1, true), "level 4 text: " .. b._attr.okm1)
game.combat = true
newFight()
spam(b, 5)
check(casts() == "Auto Shot" and game.switchedOff == 0, "level 4: " .. casts())
game.combat = false
game.leaveCombat()
game.spellbook = { "Auto Shot", "Raptor Strike", "Hunter's Mark", "Arcane Shot", "Serpent Sting", "Wing Clip" }
game.fire("SPELLS_CHANGED")
game.runTimers()

-- On the bar: its macro, the key pointed at the rotation, and the picture.
local name = OK.EnsureMacro(lev)
game.slots[133] = nil
check(name == "1K Hunter levell", "macro name: " .. tostring(name))
_G.Dominos = {}
game.barButton("MultiBar5Button1", 133, "MULTIACTIONBAR5BUTTON1")
game.bindings["MULTIACTIONBAR5BUTTON1"] = { "2" }
game.slots[133] = name
game.fire("ACTIONBAR_SLOT_CHANGED", 133)
game.runTimers()
check(game.overrides["2"] and game.overrides["2"].target == OK.ButtonName(lev), "key 2 presses the rotation")
game.combat = true
newFight()
game.tick()
check(game.icon(name) == "Hunter's Mark", "picture before the first press: " .. tostring(game.icon(name)))
game.pressKey("2")
check(casts() == "Hunter's Mark > Auto Shot", "key 2: " .. casts())
game.tick()
check(game.icon(name) == "Serpent Sting", "then the picture shows Serpent Sting: " .. tostring(game.icon(name)))
game.combat = false
game.leaveCombat()

-- A hunter new to OneKey gets the one ready-made hunter rotation.
OneKeyDB = nil
OK.InitDB()
check(#OK.MyRotations() == 1 and OK.MyRotations()[1].name == "Hunter levelling", "new: one hunter rotation")
check(shape(OK.MyRotations()[1]) == FULL, "new: the full one")

io.write("OneKey hunter: " .. checks .. " checks passed\n")
