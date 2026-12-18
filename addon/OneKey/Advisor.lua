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
            .. ". Each press moves to the next square, and the bar button shows the spell that comes next."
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
    local function add(tone, text, fixLabel, fix, first)
        out[#out + 1] = { tone = tone, text = text, fixLabel = fixLabel, fix = fix, first = first or nil }
    end

    if plan.engine == "empty" and #plan.skipped == 0 then
        add("info", "Drag spells from your spellbook into the squares, or type a spell's name in a row's box.")
        return out
    end

    -- A spell that toggles (the wand) inside the rotation.
    for _, row in ipairs({ "start", "loop" }) do
        for i, v in ipairs(rot[row]) do
            local tile = OK.Tile(v)
            local toggle = tile.spell and OK.TOGGLES[tile.spell:lower()]
            if toggle == "keep" then
                -- (Auto Shot: wanted on every press, so it is kept switched on instead.)
                add(
                    "bad",
                    tile.spell .. " switches off when pressed again, so spamming the key would stop it. Keep it on?",
                    "Keep it on",
                    function()
                        if type(rot[row][i]) == "table" then
                            rot[row][i].spell = "!" .. tile.spell
                        else
                            rot[row][i] = { spell = "!" .. tile.spell }
                        end
                    end
                )
            elseif toggle then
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

    -- Best available with a macro: the game cannot see inside it, so the first macro that can
    -- cast wins every press.
    if plan.engine == "best" and #plan.main > 1 then
        local firstMacro
        for i, tile in ipairs(plan.main) do
            if not tile.spell and i < #plan.main then firstMacro = firstMacro or tile end
        end
        if firstMacro then
            add(
                "warn",
                "Best available cannot tell when a macro is ready: every press tries "
                    .. OK.TileName(firstMacro)
                    .. " again and the squares after it rarely get a turn. Cast one square per press instead?",
                "Cycle them",
                function() rot.mode = "order" end
            )
        end
    end

    -- Best available: a spell with no cooldown is always ready, so nothing after it gets a turn.
    if plan.engine == "best" then
        local blocker, blockerAt
        for i, tile in ipairs(plan.main) do
            -- (A spell kept switched on, "!Auto Shot", is not held to the global cooldown and lets
            -- the next line through.)
            if tile.spell and i < #plan.main and not OK.KeptOn(tile.spell) then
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
                    and "The game cannot tell whether a macro cast, so every press moves to the next square, also a press made while a spell is still casting. Press once per spell and watch the bar button."
                or "This row mixes spells for an enemy with spells for yourself, so each press moves to the next square. Presses made too fast can skip one."
        )
    end

    -- The picture on the bar.
    if #plan.main > 0 and plan.engine ~= "best" and plan.engine ~= "single" then
        if not OK.LiveIcon() then
            add("info", "This version of the game cannot change a bar picture in a fight: it stays on the first spell.")
        else
            for _, tile in ipairs(plan.main) do
                if not OK.TileSpell(tile) then
                    add(
                        "info",
                        "OneKey finds no spell in "
                            .. OK.TileName(tile)
                            .. ", so the bar button cannot show a picture for that square."
                    )
                    break
                end
            end
        end
    end

    -- Skipped squares.
    for _, s in ipairs(plan.skipped) do
        add(OK.TileKind(s.tile) == "spell" and "info" or "warn", OK.TileName(s.tile) .. ": " .. s.why .. ".")
    end
    if rot.mod and rot.mod ~= "" and not OK.Knows(rot.mod) then
        add("info", rot.mod .. " (held key): not in your spellbook yet.")
    end

    local quiet = #out == 0
    OK.AdviseReach(rot, plan, add)
    if quiet and #out == 0 then add("good", "No problems found.") end
    return out
end

-- A key as the game writes it ("Mouse Button 5" for BUTTON5), else as it is.
local function KeyName(key)
    if GetBindingText then
        local ok, text = pcall(GetBindingText, key)
        if ok and type(text) == "string" and text ~= "" then return text end
    end
    return key
end

--- How the rotation is reached (its key, its place on a bar) and whether presses arrive and cast.
--- The lines about that carry first = true: the window shows them before the tips.
function OK.AdviseReach(rot, plan, add)
    -- A text too long for one press, even with the top row packed into one list.
    if plan.chained then
        add(
            "bad",
            "Too long for one press: the end of it runs through a second hidden button, which WoW Forever "
                .. "may refuse (those spells then never cast). Take a square out, or use shorter rows."
        )
    elseif plan.packed then
        add(
            "info",
            "The top row is long, so it is cast strictly in order: a spell that is not ready holds back "
                .. "the ones after it (the second row still casts meanwhile)."
        )
    end

    local wire = OK.Wiring(rot)
    local presses, casts = OK.PressStats(rot)
    local seen = " No press has arrived yet since you logged in."
    if presses > 0 then
        seen = " "
            .. presses
            .. (presses == 1 and " press" or " presses")
            .. " arrived since you logged in, "
            .. casts
            .. " followed by a cast."
    end
    if #wire.keys > 0 then
        local names = {}
        for i, key in ipairs(wire.keys) do
            names[i] = KeyName(key)
        end
        add(
            "good",
            (#wire.bars > 0 and "On your bar. " or "")
                .. (#names > 1 and "Keys " or "Key ")
                .. table.concat(names, ", ")
                .. (#names > 1 and " press" or " presses")
                .. " this rotation directly."
                .. seen,
            nil,
            nil,
            true
        )
    elseif #wire.bars > 0 then
        add(
            "warn",
            "On your bar, but that bar button has no key yet: bind one as usual (Dominos: /kb). "
                .. "A mouse click on it works."
                .. (presses > 0 and seen or ""),
            nil,
            nil,
            true
        )
    elseif rot.macro and GetMacroIndexByName(rot.macro) > 0 then
        add(
            "warn",
            "Its macro is not on a bar OneKey can see (the game's bars, Dominos). Drag it onto one, "
                .. "or give the rotation a key of its own: type /onekey key F (any key).",
            nil,
            nil,
            true
        )
    else
        add("info", 'Not on a bar yet: press "Put it on my bar", then click a bar slot.')
    end

    -- Presses arrive and nothing ever casts: offer the other way of running the player's macros.
    if presses >= 5 and casts == 0 then
        local macros = false
        for _, tile in ipairs(plan.main) do
            if tile.macro then macros = true end
        end
        if macros and #plan.once == 0 and (plan.engine == "steps" or plan.engine == "single") then
            add(
                "warn",
                presses
                    .. " presses arrived and no spell followed. If an enemy was in range, let the game run your macros "
                    .. (OK.db.byName and "as written-out lines again." or "by their names instead."),
                "Try other way",
                function()
                    OK.db.byName = not OK.db.byName or nil
                    OK.ResetStats(rot)
                end,
                true
            )
        else
            add(
                "warn",
                presses
                    .. " presses arrived and no spell followed. With an enemy in range, that is the game refusing the press.",
                nil,
                nil,
                true
            )
        end
    end
end
