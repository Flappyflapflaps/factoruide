-- Ready-made rotations. Spells you have not learnt yet are skipped until you learn them,
-- so one list works from level 1 upwards.
--
-- start = cast once on each new target.   loop = the main row.
-- mode  = "order" (the main row in order) or "best" (the first one that is ready, on every press).
local _, OK = ...

OK.READY = {
    PRIEST = {
        {
            key = "priest-shadow",
            name = "Shadow levelling",
            note = "Pain, Plague and Mind Blast once per target, then Mind Flay. Alt: wand.",
            start = { "Shadow Word: Pain", "Devouring Plague", "Mind Blast" },
            loop = { "Mind Flay" },
            mod = "Shoot",
        },
        {
            key = "priest-shield",
            name = "Shadow shield pull",
            note = "Shield yourself first, then the same as Shadow levelling.",
            start = { "Power Word: Shield", "Shadow Word: Pain", "Devouring Plague", "Mind Blast" },
            loop = { "Mind Flay" },
            mod = "Shoot",
        },
        {
            key = "priest-low",
            name = "Priest before 20",
            note = "Before Mind Flay: Pain and Mind Blast, then Smite. Alt: wand.",
            start = { "Shadow Word: Pain", "Mind Blast" },
            loop = { "Smite" },
            mod = "Shoot",
        },
        {
            key = "priest-cooldowns",
            name = "Cooldowns",
            note = "One button for Mind Blast, Devouring Plague and Vampiric Embrace: whichever is ready.",
            mode = "best",
            start = {},
            loop = { "Mind Blast", "Devouring Plague", "Vampiric Embrace" },
            mod = "Shoot",
        },
        -- Level 60, from the Shadow sheet (2026-12-14): spells straight in order, no openers, so a
        -- spell still cooling down never holds the rest up.
        {
            key = "priest-shadow-solo60",
            name = "Shadow Solo 60",
            note = "Pain, then six Mind Flays. Open with Mind Blast yourself; Plague by hand on tough ones. Alt: wand.",
            start = {},
            loop = {
                "Shadow Word: Pain",
                "Mind Flay",
                "Mind Flay",
                "Mind Flay",
                "Mind Flay",
                "Mind Flay",
                "Mind Flay",
            },
            mod = "Shoot",
        },
        {
            key = "priest-shadow-raid60",
            name = "Shadow Raid 60",
            note = "Mind Blast, Flay, Flay. Pain, Plague, Death and Embrace by hand. Never picks a target.",
            start = {},
            loop = { "Mind Blast", "Mind Flay", "Mind Flay" },
            mod = "Shoot",
            autoTarget = false,
        },
    },
    -- Hunter (2026-12-18): Hunter's Mark and Serpent Sting once per target. Then every press tries,
    -- in this order: Arcane Shot (when ready), "!Auto Shot" (only ever switches Auto Shot on, so
    -- spamming never stops it) and Raptor Strike (it only goes off when the mob is in melee range,
    -- where Auto Shot cannot fire; it also starts the melee swing). Best available, because a list
    -- in order would wait on Raptor Strike at range. Alt: Wing Clip, once learnt (level 12).
    HUNTER = {
        {
            key = "hunter-levelling",
            name = "Hunter levelling",
            note = "Hunter's Mark and Serpent Sting once per target. Every press: Arcane Shot when ready, "
                .. "Auto Shot kept on, Raptor Strike when the mob is in melee range. Alt: Wing Clip.",
            start = { "Hunter's Mark", "Serpent Sting" },
            mode = "best",
            loop = { "Arcane Shot", "!Auto Shot", "Raptor Strike" },
            mod = "Wing Clip",
        },
    },
}

-- Ready-made rotations changed after players got them: a saved rotation of that class and name
-- that still holds exactly an old version ("from") gets the new one, once. One the player changed
-- is left alone.
local HUNTER_050 = { start = { "Hunter's Mark" }, loop = { "Arcane Shot", "!Auto Shot" }, mod = "Raptor Strike" }
local HUNTER_STING_050 =
    { start = { "Hunter's Mark", "Serpent Sting" }, loop = { "Arcane Shot", "!Auto Shot" }, mod = "Raptor Strike" }
local HUNTER_051 = OK.READY.HUNTER[1]
OK.UPGRADES = {
    { key = "hunter-0.5.1", class = "HUNTER", name = "Hunter levelling", from = HUNTER_050, to = HUNTER_051 },
    -- (0.5.0's second hunter rotation: it gets Raptor Strike too, and so is the same as the first.)
    {
        key = "hunter-sting-0.5.1",
        class = "HUNTER",
        name = "Hunter with Sting",
        from = HUNTER_STING_050,
        to = HUNTER_051,
    },
}

-- Macro sheets: written into the player's macros by OneKey (see Setup.lua), so nothing has to be
-- pasted. A macro of the same name gets the new text (the old text is kept to put back); a missing
-- one is made. Every text is under the game's 255 letters (the tests check).
--   minLevel   written by itself once per character from this level; /onekey macros any time.
--   rotation   the ready-made rotation the sheet's key goes to,
--   replaces   on the bar slots that hold this rotation's macro (keys 1 and mouse 5 follow).
OK.SHEETS = {
    PRIEST = {
        name = "Shadow 60",
        minLevel = 40,
        rotation = "Shadow Solo 60",
        replaces = "Shadow levelling",
        macros = {
            -- Damage
            {
                "pain mouse",
                "#showtooltip\n/stopmacro [channeling]\n/cast [@mouseover,harm,nodead][harm,nodead] Shadow Word: Pain",
            },
            {
                "Plaugue mouse",
                "#showtooltip\n/stopmacro [channeling]\n/cast [@mouseover,harm,nodead][harm,nodead] Devouring Plague",
            },
            {
                "Mind mouse",
                "#showtooltip\n/stopmacro [channeling]\n/cast [@mouseover,harm,nodead][harm,nodead] Mind Blast",
            },
            { "Mind Flay", "#showtooltip\n/cast [nochanneling,harm,nodead] Mind Flay" },
            {
                "Despelleje menta",
                "#showtooltip\n/cast [@mouseover,harm,nodead,nochanneling][harm,nodead,nochanneling] Mind Flay",
            },
            { "swd", "#showtooltip\n/stopattack\n/cast [harm,nodead,nochanneling] Shadow Word: Death" },
            {
                "VE mouse",
                "#showtooltip\n/stopmacro [channeling]\n/cast [@mouseover,harm,nodead][harm,nodead] Vampiric Embrace",
            },
            -- Interrupts and control
            { "silence", "#showtooltip\n/stopcasting\n/cast [@mouseover,harm,nodead][harm,nodead] Silence" },
            {
                "! Shackle",
                "#showtooltip Shackle Undead\n/stopcasting\n/clearfocus [mod:shift][btn:2]\n"
                    .. "/focus [@mouseover,harm,nodead][mod:shift,harm,nodead][btn:2,harm,nodead]\n"
                    .. "/tm [@focus,harm,nodead] !5\n/cast [@focus,harm,nodead][harm,nodead] Shackle Undead",
            },
            -- Shield and healing: friendly mouseover, friendly target, then yourself. Holy heals
            -- cannot be cast in Shadowform, so the heals drop it first.
            {
                "Escudo",
                "#showtooltip\n/stopcasting\n"
                    .. "/cast [mod:alt,@player][@mouseover,help,nodead][help,nodead][@player] Power Word: Shield",
            },
            {
                "Flash",
                "#showtooltip\n/cancelaura Shadowform\n/stopcasting\n"
                    .. "/cast [@mouseover,help,nodead][help,nodead][@player] Flash Heal",
            },
            {
                "Renovar Grande",
                "#showtooltip\n/cancelaura Shadowform\n/stopcasting\n"
                    .. "/cast [@mouseover,help,nodead][help,nodead][@player] Renew",
            },
            {
                "Renovar Peque",
                "#showtooltip\n/cancelaura Shadowform\n/cast [@mouseover,help,nodead][help,nodead][@player] Renew(Rank 2)",
            },
            {
                "Rezo ", -- (the name ends in a space, as on Nick's list)
                "#showtooltip\n/cancelaura Shadowform\n/stopcasting\n"
                    .. "/cast [@mouseover,help,nodead][help,nodead][@player] Prayer of Healing",
            },
            -- (The sheet calls this one "Decursive", but the Decursive addon writes a macro of that
            -- name itself, so it is kept apart.)
            {
                "Dispel",
                "#showtooltip\n/stopcasting\n/cast [mod:shift] Will of the Forsaken;"
                    .. "[mod:ctrl,@mouseover,help,nodead][mod:ctrl,help,nodead][mod:ctrl,@player] Abolish Disease;"
                    .. "[@mouseover,exists,nodead][exists,nodead][@player] Dispel Magic",
            },
            -- Additional essentials
            { "Inner Focus", "#showtooltip\n/cast [nochanneling] Inner Focus" },
            { "Fade", "#showtooltip\n/stopcasting\n/cast Fade" },
            { "Wand", "#showtooltip\n/cast [harm,nodead,nochanneling] !Shoot" },
            { "Shadowform", "#showtooltip\n/cast !Shadowform" },
            { "Dark Sacrifice", "#showtooltip\n/cast [nochanneling] Dark Sacrifice" },
            {
                "Dots flay",
                "#showtooltip\n/stopmacro [channeling][noharm][dead]\n/cast [mod:shift] Devouring Plague\n"
                    .. "/stopmacro [mod:shift]\n/castsequence reset=target/combat Shadow Word: Pain, "
                    .. "Mind Flay, Mind Flay, Mind Flay, Mind Flay, Mind Flay, Mind Flay",
            },
        },
    },
}

-- Spells cast on yourself whatever you are targeting (used when the game does not say).
OK.SELF = {
    ["power word: shield"] = true,
    ["power word: fortitude"] = true,
    ["renew"] = true,
    ["lesser heal"] = true,
    ["heal"] = true,
    ["flash heal"] = true,
    ["greater heal"] = true,
    ["desperate prayer"] = true,
    ["shadow protection"] = true,
    ["fear ward"] = true,
}

-- Spells that need no target at all (used when the game does not say).
OK.NOTARGET = {
    ["inner fire"] = true,
    ["fade"] = true,
    ["shadowform"] = true,
    ["inner focus"] = true,
    ["elune's grace"] = true,
    ["psychic scream"] = true,
}

-- Cooldowns in seconds, used only when the game does not give one. From the Hekili Forever
-- addon's priest data (not measured by us in game).
OK.COOLDOWNS = {
    ["mind blast"] = 8,
    ["devouring plague"] = 24,
    ["vampiric embrace"] = 30,
    ["arcane shot"] = 6, -- (the Classic values)
    ["raptor strike"] = 6,
}

-- Spells that switch on and off when pressed again: wrong inside a rotation, right on the Alt key.
-- "keep": better kept switched on inside the rotation ("!Auto Shot"), and Checks offers that.
OK.TOGGLES = {
    ["shoot"] = true,
    ["auto shot"] = "keep",
    ["attack"] = true,
}
