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
-- once switched on and is not held up by the global cooldown.
game.class = "HUNTER"
game.level = 6
game.spells = {
    ["auto shot"] = { aim = "harm", toggle = true, offGcd = true },
    ["hunter's mark"] = { aim = "harm" },
    ["arcane shot"] = { cd = 6, aim = "harm" },
    ["serpent sting"] = { aim = "harm" },
    ["raptor strike"] = { cd = 6, aim = "harm" },
    ["shoot"] = { aim = "harm" },
}

-- The account's saved file, as the priest left it.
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
    },
    nextId = 1,
    seen = { ["priest-shadow"] = true },
    modifier = "alt",
    quiet = true,
}

local OK = game.load()
game.learn("Auto Shot", "Raptor Strike", "Hunter's Mark", "Arcane Shot", "Serpent Sting")
game.fire("PLAYER_LOGIN")
local db = OneKeyDB
local mine = OK.MyRotations()
check(#mine == 2, "a hunter sees the two hunter rotations only: " .. #mine)
check(db.rotations[1].class == "PRIEST" and db.rotations[1].name == "Shadow levelling", "the priest's own kept")
local lev, sting = mine[1], mine[2]
check(lev.name == "Hunter levelling" and lev.class == "HUNTER", "Hunter levelling first")
check(sting.name == "Hunter with Sting", "Hunter with Sting second")
check(lev.mode == "order" and lev.autoTarget == true, "in order, picks a target")
check(db.seen["hunter-levelling"] and db.seen["hunter-sting"], "added once only")
game.fire("PLAYER_LOGIN")
check(#OK.MyRotations() == 2, "not added twice at the next login")

-- The "!": the spellbook knows the spell without it.
check(OK.Knows("!Auto Shot") and OK.KeptOn("!Auto Shot") and not OK.KeptOn("Auto Shot"), "! is understood")
check(OK.ProperName("!auto shot") == "!Auto Shot", "typed !auto shot: " .. OK.ProperName("!auto shot"))
check(OK.ProperName("arcane shot") == "Arcane Shot", "typed without !")
check(OK.SpellAim("!Auto Shot") == "harm", "aim of a kept-on spell")
check(OK.TileSpell({ spell = "!Auto Shot" }) == "Auto Shot", "the bar picture is the spell itself")
check(OK.TileProblem({ spell = "!Auto Shot" }) == nil, "a kept-on spell the character knows is usable")

-- One text does it all: Mark once per target, Arcane Shot whenever ready, Auto Shot every press.
OK.Apply()
local plan = OK.Build(lev)
check(plan.engine == "sequence", "the game's own list: " .. tostring(plan.engine))
local b = _G[OK.ButtonName(lev)]
check(
    b._attr.okm1
        == "/targetenemy [noharm][dead]\n/stopmacro [channeling][noharm][dead]\n"
            .. "/castsequence reset=target Hunter's Mark, null\n"
            .. "/castsequence reset=target/combat Arcane Shot\n/cast !Auto Shot",
    "hunter text:\n" .. tostring(b._attr.okm1)
)
check(#b._attr.okm1 <= 255, "fits one press")
check(b._attr.okmodtext == "/targetenemy [noharm][dead]\n/cast [harm,nodead] Raptor Strike", "Alt: Raptor Strike")

-- Spamming the key for 20 seconds, five presses a second.
game.combat = true
newFight()
spam(b, 20)
check(game.log[1].spell == "Hunter's Mark", "Hunter's Mark first: " .. casts())
check(count("Hunter's Mark") == 1, "Hunter's Mark once per target: " .. casts())
check(count("Auto Shot") == 1 and game.on["auto shot"], "Auto Shot switched on once and stays on")
check(game.switchedOff == 0, "spamming never switches Auto Shot off")
local arcane = times("Arcane Shot")
check(#arcane == 4, "Arcane Shot every time it is ready (4 in 20 s): " .. casts())
for i = 2, #arcane do
    check(arcane[i] - arcane[i - 1] < 6.3, "no Arcane Shot held back: " .. (arcane[i] - arcane[i - 1]))
end
check(game.log[2].spell == "Auto Shot" and game.log[2].t == game.log[1].t, "Auto Shot on the first press too")

-- A new target: marked again; Auto Shot carries on.
local from = #game.log + 1
game.setTarget("enemy")
game.now = game.now + 2
spam(b, 2)
check(casts(from):match("^Hunter's Mark"), "new target, marked again: " .. casts(from))
check(game.switchedOff == 0, "still never switched off")
game.combat = false
game.leaveCombat()

-- Alt held: Raptor Strike, and the rotation does not move on.
game.combat = true
newFight()
game.mods = { alt = true }
game.press(b)
check(casts() == "Raptor Strike", "Alt: Raptor Strike: " .. casts())
game.mods = {}
game.combat = false
game.leaveCombat()

-- Hunter with Sting: Mark and Sting once each, then the same.
local sb = _G[OK.ButtonName(sting)]
game.combat = true
newFight()
spam(sb, 8)
check(casts():match("^Hunter's Mark > Auto Shot > Serpent Sting > Arcane Shot"), "with Sting: " .. casts())
check(count("Serpent Sting") == 1 and game.switchedOff == 0, "Sting once, Auto Shot never off")
game.combat = false
game.leaveCombat()

-- The checks have nothing bad to say about the ready-made ones.
for _, rot in ipairs({ lev, sting }) do
    for _, a in ipairs(OK.Advise(rot)) do
        check(a.tone ~= "bad" and a.tone ~= "warn", rot.name .. ": " .. a.text)
    end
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
check(plan.engine == "single" and #plan.skipped == 2, "only Auto Shot is known: " .. plan.engine)
check(b._attr.okm1:find("/cast !Auto Shot", 1, true), "level 4 text: " .. b._attr.okm1)
game.combat = true
newFight()
spam(b, 5)
check(casts() == "Auto Shot" and game.switchedOff == 0, "level 4: " .. casts())
game.combat = false
game.leaveCombat()
game.spellbook = { "Auto Shot", "Raptor Strike", "Hunter's Mark", "Arcane Shot", "Serpent Sting" }
game.fire("SPELLS_CHANGED")
game.runTimers()

-- On the bar: its macro, the key pointed at the rotation, and the picture.
local name = OK.EnsureMacro(lev)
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
check(game.icon(name) == "Arcane Shot", "then the picture shows Arcane Shot: " .. tostring(game.icon(name)))
game.combat = false
game.leaveCombat()

io.write("OneKey hunter: " .. checks .. " checks passed\n")
