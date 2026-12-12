-- Ready-made rotations. Spells you have not learnt yet are skipped until you learn them,
-- so one list works from level 1 upwards.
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
    },
}

-- Spells cast on yourself whatever you are targeting.
OK.SELF = {
    ["power word: shield"] = true,
    ["power word: fortitude"] = true,
    ["inner fire"] = true,
    ["renew"] = true,
    ["lesser heal"] = true,
    ["heal"] = true,
    ["flash heal"] = true,
    ["greater heal"] = true,
    ["fade"] = true,
    ["shadowform"] = true,
    ["inner focus"] = true,
    ["desperate prayer"] = true,
    ["shadow protection"] = true,
    ["elune's grace"] = true,
    ["fear ward"] = true,
}
