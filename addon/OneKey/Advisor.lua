-- The "intelligent" part that needs no combat reads: what a rotation will do, in plain words, and
-- what is likely to be a mistake, checked when you change a tile (never during a fight).
local _, OK = ...

local function Names(tiles)
    local out = {}
    for _, t in ipairs(tiles) do
        out[#out + 1] = OK.TileName(t)
    end
    return out
end

-- "A", "A and B", "A, B and C"
local function List(names, last)
    local n = #names
    if n == 0 then return "" end
    if n == 1 then return names[1] end
    return table.concat(names, ", ", 1, n - 1) .. " " .. (last or "and") .. " " .. names[n]
end

local MOD_WORD = { alt = "Alt", ctrl = "Ctrl", shift = "Shift" }

--- What each press does, as sentences.
function OK.Describe(rot, plan)
    plan = plan or OK.Build(rot)
    local out = {}
    if plan.engine == "empty" then return { "Nothing yet. Drag spells from your spellbook into the squares." } end
    if #plan.once > 0 then
        local n = Names(plan.once)
        out[#out + 1] = "New target: "
            .. List(n)
            .. (#n > 1 and ", once each, in that order (one that is not ready waits its turn)." or ", once.")
    end
    local m = Names(plan.main)
    if plan.engine == "best" and #m > 0 then
        out[#out + 1] = (#plan.once > 0 and "Then every" or "Every")
            .. " press casts the first one that is ready: "
            .. table.concat(m, ", else ")
            .. "."
    elseif plan.engine == "single" and #m > 0 then
        out[#out + 1] = (#plan.once > 0 and "Then " or "Every press: ")
            .. m[1]
            .. (#plan.once > 0 and " on every press." or ".")
    elseif plan.engine == "sequence" then
        out[#out + 1] = (#plan.once > 0 and "Then " or "")
            .. table.concat(m, ", ")
            .. " in order, round and round. It only moves on when a spell really goes off; while one is not ready, "
            .. plan.filler
            .. " is cast instead."
    elseif plan.engine == "steps" then
        out[#out + 1] = (#plan.once > 0 and "Then one" or "One")
            .. " square per press, in order: "
            .. table.concat(m, ", ")
            .. ". Each press moves to the next square."
    end
    if plan.modText and MOD_WORD[OK.db.modifier] then
        out[#out + 1] = "Hold " .. MOD_WORD[OK.db.modifier] .. " and press: " .. rot.mod .. "."
    end
    return out
end

local function Seconds(s)
    if s >= 60 and s % 60 == 0 then return (s / 60) .. " min" end
    return (math.floor(s * 10 + 0.5) / 10) .. " s"
end

--- Likely mistakes and tips for a rotation: { { tone = "bad" | "warn" | "info" | "good",
--- text =, fix = function or nil, fixLabel = } ... }, the most important first.
function OK.Advise(rot, plan)
    plan = plan or OK.Build(rot)
    local out = {}
    local function add(tone, text, fixLabel, fix)
        out[#out + 1] = { tone = tone, text = text, fixLabel = fixLabel, fix = fix }
    end

    if plan.engine == "empty" and #plan.skipped == 0 then
        add("info", "Drag spells from your spellbook into the squares, or type a spell's name in a row's box.")
        return out
    end

    -- A spell that toggles (the wand) inside the rotation.
    for _, row in ipairs({ "start", "loop" }) do
        for i, v in ipairs(rot[row]) do
            local tile = OK.Tile(v)
            if tile.spell and OK.TOGGLES[tile.spell:lower()] then
                add(
                    "bad",
                    tile.spell
                        .. " switches off when pressed again, so it stutters inside a rotation. Keep it on the held key.",
                    "Move it",
                    function()
                        OK.RemoveTile(rot, row, i)
                        if not rot.mod then rot.mod = tile.spell end
                    end
                )
            end
        end
    end

    -- Best available: a spell with no cooldown is always ready, so nothing after it gets a turn.
    if plan.engine == "best" then
        local blocker, blockerAt
        for i, tile in ipairs(plan.main) do
            if tile.spell and i < #plan.main then
                local cd = OK.SpellFacts(tile.spell).cooldown
                if cd == 0 then
                    blocker, blockerAt = tile, i
                    break
                end
            end
        end
        if blocker then
            add(
                "warn",
                "The game lists no cooldown for "
                    .. blocker.spell
                    .. ", so it is always ready and the squares after it never get a turn. Put it last.",
                "Put it last",
                function()
                    for i, v in ipairs(rot.loop) do
                        if OK.Tile(v) == blocker or (type(v) == "string" and v == blocker.spell) then
                            table.insert(rot.loop, table.remove(rot.loop, i))
                            break
                        end
                    end
                end
            )
        end
        local cds, allCool = {}, #plan.main > 0
        for _, tile in ipairs(plan.main) do
            local cd = tile.spell and OK.SpellFacts(tile.spell).cooldown
            if cd and cd > 0 then
                cds[#cds + 1] = tile.spell .. " " .. Seconds(cd)
            else
                allCool = false
            end
        end
        if allCool and not blocker then
            add(
                "info",
                "Every square has a cooldown ("
                    .. table.concat(cds, ", ")
                    .. "), so a press while all are cooling down does nothing. "
                    .. "Want every press to cast? Add a filler such as Mind Flay last."
            )
        end
    end

    -- The same thing twice where the second can never matter.
    local function twice(tiles, where)
        local seen = {}
        for _, tile in ipairs(tiles) do
            local name = OK.TileName(tile):lower()
            if seen[name] then
                add(
                    "warn",
                    OK.TileName(tile) .. " is in the " .. where .. " row twice: the second one never gets a turn."
                )
                return
            end
            seen[name] = true
        end
    end
    twice(plan.once, "top")
    if plan.engine == "best" then twice(plan.main, "second") end

    -- Only once-per-target spells: nothing left to cast afterwards.
    if #plan.once > 0 and #plan.main == 0 then
        add(
            "warn",
            "After the top row, presses do nothing more on that target. Put a filler (Smite, Mind Flay) in the second row."
        )
    end

    -- One square per press: say why, and what it costs.
    if plan.engine == "steps" then
        local hasMacro = false
        for _, tile in ipairs(plan.main) do
            if not tile.spell then hasMacro = true end
        end
        add(
            "info",
            hasMacro
                    and "With a macro in the row the game cannot tell whether it cast, so each press moves to the next square. Presses made too fast can skip one."
                or "This row mixes spells for an enemy with spells for yourself, so each press moves to the next square. Presses made too fast can skip one."
        )
    end

    -- Skipped squares.
    for _, s in ipairs(plan.skipped) do
        add(OK.TileKind(s.tile) == "spell" and "info" or "warn", OK.TileName(s.tile) .. ": " .. s.why .. ".")
    end
    if rot.mod and rot.mod ~= "" and not OK.Knows(rot.mod) then
        add("info", rot.mod .. " (held key): not in your spellbook yet.")
    end

    if not (rot.macro and GetMacroIndexByName(rot.macro) > 0) then
        add("info", 'Not on a bar yet: press "Put it on my bar", then click a bar slot.')
    end
    if #out == 0 then add("good", "No problems found.") end
    return out
end
