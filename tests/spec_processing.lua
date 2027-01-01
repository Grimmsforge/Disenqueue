-- The secure button, cast results, progress and /wdq next.

test("a full run casts on the right slot, then stops and frees the key", function(c)
    c:put(0, 3, 1)
    c:start()
    local cast = c:processOne()
    equal(cast.slot, 3, "slot")
    equal(cast.spell, "Disenchant", "spell")
    equal(#c.ns.queue, 0, "queue size")
    assert(not c.ns.isProcessing and not c:isBound(), "still running")
    equal(c.ns.GetSessionStats().processed, 1, "processed")
end)

test("works with 'cast on key down' off", { castOnKeyDown = false }, function(c)
    c:fill(1)
    c:start()
    c:press()
    equal(#c.casts, 1, "casts")
end)

test("a failed cast never uses or equips the item", function(c)
    c:fill(1)
    c:start()
    c.castResult = "fail"
    c:press()
    equal(#c.used, 0, "items used")
end)

test("the button only acts on the item that was queued", function(c)
    c:fill(1, 4)
    c:start()
    c:put(0, 1, 8) -- swapped without a bag event
    c:press()
    equal(#c.casts, 0, "casts")
end)

test("interrupted casts neither lock nor skip", function(c)
    c:fill(1)
    c:start()
    for attempt = 1, 2 do
        c:advance(2)
        c:press()
        c:spell("START", nil, attempt)
        c:spell("INTERRUPTED", nil, attempt)
        c:spell("FAILED", nil, attempt)
    end
    c:advance(1)
    assert(not c:isLocked(1), "locked")
    assert(c:has(1), "skipped")
end)

test("FAILED plus FAILED_QUIET counts once", function(c)
    c:fill(1)
    c:start()
    c.castResult = "fail"
    c:press()
    c:spell("FAILED")
    c:spell("FAILED_QUIET")
    c:advance(1)
    assert(c:has(1), "removed after a single failed cast")
end)

test("two failures skip the item until the next scan", function(c)
    c:fill(1)
    c:start()
    c.castResult = "fail"
    for _ = 1, 2 do
        c:advance(1)
        c:press()
        c:spell("FAILED")
    end
    c:advance(1)
    assert(not c:isLocked(1), "locked")
    assert(not c:has(1), "still queued")
    assert(not c.ns.isProcessing and not c:isBound(), "key still captured with nothing left")
    c.ns.RebuildQueue()
    assert(c:has(1), "not back after a scan")
end)

for _, order in ipairs({ "error first", "FAILED first" }) do
    test("a game rejection locks only that item, " .. order, function(c)
        c:fill(1, 4)
        c:start()
        c.castResult = "fail"
        c:press()
        if order == "FAILED first" then c:spell("FAILED") end
        c:fire("UI_ERROR_MESSAGE", 1, c.env.SPELL_FAILED_CANT_BE_DISENCHANTED)
        if order == "error first" then c:spell("FAILED") end
        c:advance(1)
        assert(c:isLocked(1), "not locked")
        assert(not c:isLocked(4) and c:has(4), "the wrong item was affected")
        equal(c.ns.GetSessionStats().failed, 1, "failed")
    end)
end

test("a skill-too-low error does not lock", function(c)
    c:fill(1)
    c:start()
    c.castResult = "fail"
    c:press()
    c:fire("UI_ERROR_MESSAGE", 1, c.env.SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL)
    assert(not c:isLocked(1), "locked")
end)

test("an equipment change halts processing", function(c)
    c:fill(1)
    c:start()
    c.env.MAINHANDSLOT = "Main Hand"
    c.equipment[16] = "item:1:0"
    c:fire("PLAYER_EQUIPMENT_CHANGED", 16)
    assert(not c.ns.isProcessing and not c:isBound(), "still running")
    assert(c:said("Main Hand"), "the slot is not named")
end)

test("an unknown profession spell blocks the start", function(c)
    c:fill(1)
    c.unknownSpells[13262] = true
    c:start()
    assert(not c.ns.isProcessing, "started")
end)

test("the key is freed when the last queued item disappears", function(c)
    c:fill(1)
    c:start()
    c.bags[0][1] = nil -- emptied without a bag event
    c:press()
    c:advance(1)
    equal(#c.ns.queue, 0, "queue size")
    assert(not c.ns.isProcessing and not c:isBound(), "key still captured")
end)

test("progress counts processed items", function(c)
    c:fill(1, 4, 9)
    c:start()
    equal(c.ns.GetProgress().done, 0, "done")
    c:processOne()
    local progress = c.ns.GetProgress()
    equal(progress.done, 1, "done")
    equal(progress.total, 3, "total")
    assert(progress.etaSeconds > 0, "no ETA")
end)

test("/wdq next processes exactly one item, then stops", function(c)
    c:fill(1, 4)
    c.ns.RebuildQueue()
    c:slash("next")
    assert(c.ns.isProcessing and c:isBound(), "the process key is not ready")
    c:processOne()
    equal(#c.ns.queue, 1, "queue size")
    assert(not c.ns.isProcessing and not c:isBound(), "did not stop after one item")
    c:start()
    c:processOne()
    equal(#c.ns.queue, 0, "a normal run afterwards must not stop early")
end)

test("/wdq next with an empty queue starts nothing", function(c)
    c:slash("next")
    assert(not c.ns.isProcessing and not c:isBound(), "left processing switched on")
end)

test("/wdq next with an unknown spell starts nothing", function(c)
    c:fill(1)
    c.unknownSpells[13262] = true
    c.ns.RebuildQueue()
    c:slash("next")
    assert(not c.ns.isProcessing, "left processing switched on")
end)
