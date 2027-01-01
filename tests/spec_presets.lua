-- Presets, and importing settings and locked lists from strings other people wrote.

local function encode(c, prefix, data)
    local util = c.env.C_EncodingUtil
    return prefix .. util.EncodeBase64(util.CompressString(util.SerializeCBOR(data)))
end

local function importSettings(c, settings, name)
    return c.ns.ImportSettings(encode(c, "!WDQS:1!", { version = 1, name = name, settings = settings }))
end

test("presets save, load and delete", function(c)
    c.db.maxQuality = 3
    assert(c.ns.SavePreset("Mine"))
    c.db.maxQuality = 4
    assert(c.ns.LoadPreset("Mine"))
    equal(c.db.maxQuality, 3, "maxQuality")
    assert(c.ns.DeletePreset("Mine"))
    assert(not c.ns.LoadPreset("Mine"), "loaded a deleted preset")
end)

test("settings survive an export and import", function(c)
    c.db.minQuality, c.db.maxQuality, c.db.slotFilter, c.db.bindState = 3, 4, "HEAD, CHEST", "unbound"
    local text = assert(c.ns.ExportSettings("Shared"))
    c.db.minQuality, c.db.slotFilter, c.db.bindState = 2, "", "any"
    assert(c.ns.ImportSettings(text))
    equal(c.db.minQuality, 3, "minQuality")
    equal(c.db.slotFilter, "HEAD, CHEST", "slotFilter")
    equal(c.db.bindState, "unbound", "bindState")
    equal(c.db.presets.Shared.minQuality, 3, "preset copy")
end)

local BAD_SETTINGS = {
    ["text as a quality"] = { minQuality = "2" },
    ["quality out of range"] = { maxQuality = 99 },
    ["fractional quality"] = { minQuality = 2.5 },
    ["minimum quality above maximum"] = { minQuality = 4, maxQuality = 2 },
    ["minimum above the current maximum"] = { minQuality = 6 },
    ["negative item level"] = { minItemLevel = -5 },
    ["minimum item level above maximum"] = { minItemLevel = 300, maxItemLevel = 200 },
    ["unknown bind state"] = { bindState = "everything" },
    ["unknown sort mode"] = { sortMode = "random" },
    ["table as a slot filter"] = { slotFilter = {} },
    ["text as a switch"] = { protectUncollectedAppearances = "no" },
    ["nothing recognisable"] = { hello = "world" },
}
for what, settings in pairs(BAD_SETTINGS) do
    test("import rejected, nothing saved: " .. what, function(c)
        local before = {}
        for key, value in pairs(c.db) do before[key] = value end
        settings.lesserProfsEnabled = what ~= "nothing recognisable" and true or nil
        local ok, message = importSettings(c, settings, "Bad")
        assert(not ok, "import was accepted")
        assert(type(message) == "string" and message ~= "", "no explanation given")
        for key, value in pairs(before) do equal(c.db[key], value, key) end
        assert(not c.db.presets.Bad, "a preset was saved")
    end)
end

test("imports with an unusable preset name are rejected", function(c)
    for _, name in ipairs({ ("x"):rep(33), "|cffff0000red|r", 7 }) do
        assert(not importSettings(c, { minQuality = 3 }, name), "accepted name " .. tostring(name))
    end
    equal(c.db.minQuality, 2, "minQuality")
end)

test("an older export with only soulboundOnly still imports", function(c)
    assert(importSettings(c, { soulboundOnly = true }))
    equal(c.db.bindState, "soulbound", "bindState")
end)

test("unknown fields in an import are not saved", function(c)
    assert(importSettings(c, { minQuality = 3, protectedItemIDs = {} }, "Extra"))
    assert(c.db.presets.Extra.protectedItemIDs == nil, "saved a field that is not a preset setting")
end)

test("a damaged saved preset cannot corrupt settings", function(c)
    c.db.presets.Broken = { minQuality = "lots", maxQuality = 3 }
    assert(c.ns.LoadPreset("Broken"))
    equal(c.db.minQuality, 2, "minQuality")
    equal(c.db.maxQuality, 3, "maxQuality")
end)

test("damaged saved settings fall back to defaults at login",
    { db = { minQuality = 99, maxQuality = -1, sortMode = 5 } }, function(c)
    equal(c.db.minQuality, 2, "minQuality")
    equal(c.db.maxQuality, 4, "maxQuality")
    equal(c.db.sortMode, "bag", "sortMode")
end)

test("locked lists survive an export and import", function(c)
    c.ns.ToggleLock(1, "Axe")
    local text = assert(c.ns.ExportLockedList())
    c.ns.ToggleLock(1, "Axe")
    assert(c.ns.ImportLockedList(text))
    assert(c:isLocked(1), "not imported")
end)

test("bad rows in a locked list are skipped", function(c)
    local ok = c.ns.ImportLockedList(encode(c, "!WDQ:1!", { version = 1, items = {
        "junk", { id = "1", name = "text id" }, { id = -4, name = "negative" }, { id = 1.5, name = "fraction" },
        { id = 8 }, { id = 4, name = "Boots" },
    } }))
    assert(ok, "the good row was not imported")
    local count = 0
    for id in pairs(c.ns.GetProtectedItemIDs()) do count = count + 1; equal(id, 4, "locked item") end
    equal(count, 1, "locked items")
end)

test("a locked list with no usable rows is rejected", function(c)
    assert(not c.ns.ImportLockedList(encode(c, "!WDQ:1!", { version = 1, items = { "junk" } })))
end)

test("garbage strings are rejected without an error", function(c)
    for _, text in ipairs({ "", "hello", "!WDQ:1!", "!WDQ:9!bzcbor1", "!WDQ:1!???", "!WDQ:1!bnope", "!WDQ:1!bzcbor99" }) do
        assert(not c.ns.ImportLockedList(text), "locked list accepted: " .. text)
        assert(not c.ns.ImportSettings((text:gsub("!WDQ:", "!WDQS:"))), "settings accepted: " .. text)
    end
    assert(not c.ns.ImportLockedList(nil) and not c.ns.ImportSettings(nil), "nil accepted")
end)
