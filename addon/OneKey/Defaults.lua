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
}

-- Spells that switch on and off when pressed again: wrong inside a rotation, right on the Alt key.
OK.TOGGLES = {
    ["shoot"] = true,
    ["auto shot"] = true,
    ["attack"] = true,
}
