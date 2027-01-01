-- What a bag scan does and does not queue.

test("a scan queues eligible gear only", function(c)
    c:fill(1, 4, 10)
    c.ns.RebuildQueue()
    equal(#c.ns.queue, 2, "queue size")
    assert(not c:has(10), "bread was queued")
end)

test("jewellery queues, uncollected armor stays protected", function(c)
    c:fill(2, 5, 3)
    c.ns.RebuildQueue()
    assert(c:has(2) and c:has(5), "jewellery was skipped")
    assert(not c:has(3), "uncollected helm was queued")
    c.db.protectUncollectedAppearances = false
    c.ns.RebuildQueue()
    assert(c:has(3), "helm should queue once the protection is off")
end)

test("quality limits are respected", function(c)
    c:fill(1, 2, 8)
    c.db.minQuality, c.db.maxQuality = 3, 3
    c.ns.RebuildQueue()
    equal(#c.ns.queue, 1, "queue size")
    assert(c:has(2), "rare ring missing")
end)

test("bind-state filter", function(c)
    c:put(0, 1, 1, { bound = true })
    c:put(0, 2, 4)
    c.db.bindState = "soulbound"
    c.ns.RebuildQueue()
    assert(c:has(1) and not c:has(4), "soulbound filter is wrong")
    c.db.bindState = "unbound"
    c.ns.RebuildQueue()
    assert(c:has(4) and not c:has(1), "unbound filter is wrong")
end)

test("refundable items are never queued", { flavors = { "retail" } }, function(c)
    c:put(0, 1, 1, { refundable = true })
    c.ns.RebuildQueue()
    equal(#c.ns.queue, 0, "queue size")
end)

test("items whose tooltip says they cannot be disenchanted are skipped", function(c)
    c:put(0, 1, 1, { lines = { "Cannot be disenchanted" } })
    c.ns.RebuildQueue()
    equal(#c.ns.queue, 0, "queue size")
end)

test("slot and expansion filters", function(c)
    c:fill(1, 4, 9)
    c.db.slotFilter = "feet"
    c.ns.RebuildQueue()
    assert(not c:has(1) and c:has(4) and c:has(9), "slot filter is wrong")
    c.db.currentExpansionOnly = true
    c.ns.RebuildQueue()
    assert(c:has(4) and not c:has(9), "expansion filter is wrong")
end)

test("item-level filters use the upgraded level, not the base level", function(c)
    c:put(0, 1, 1, { itemLevel = 250 })
    c:put(0, 2, 4)
    c.db.maxItemLevel = 200
    c.ns.RebuildQueue()
    assert(not c:has(1), "an upgraded item slipped under the maximum")
    assert(c:has(4), "a normal item is missing")
    c.db.minItemLevel, c.db.maxItemLevel = 200, 0
    c.ns.RebuildQueue()
    assert(c:has(1) and not c:has(4), "minimum level is wrong")
    equal(c.ns.queue[1].itemLevel, 250, "stored item level")
end)

test("sorting by item level uses the upgraded level", function(c)
    c:put(0, 1, 1, { itemLevel = 250 })
    c:put(0, 2, 4)
    c.db.sortMode = "itemLevel"
    c.ns.RebuildQueue()
    equal(c.ns.queue[1].itemID, 4, "first item")
end)

test("ore and herbs need the setting and a stack of five", function(c)
    c:put(0, 1, 6, { count = 20 })
    c:put(0, 2, 7, { count = 4 })
    c.ns.RebuildQueue()
    equal(#c.ns.queue, 0, "queue size while disabled")
    c.db.lesserProfsEnabled, c.db.prospectingEnabled, c.db.millingEnabled = true, true, true
    c.ns.RebuildQueue()
    assert(c:has(6) and not c:has(7), "stack size rule is wrong")
end)

test("the Retail reagent bag is scanned and can be processed", { flavors = { "retail" } }, function(c)
    c.db.lesserProfsEnabled, c.db.prospectingEnabled = true, true
    c:put(5, 3, 6, { count = 10 })
    c:start()
    assert(c:has(6), "ore in the reagent bag was missed")
    local cast = c:processOne()
    equal(cast.bag, 5, "bag")
    equal(cast.slot, 3, "slot")
    assert(c:has(6), "the remaining five ore left the queue")
    c:processOne()
    equal(#c.ns.queue, 0, "queue size")
end)

test("bag 5 is a bank bag on MoP and is never scanned", { flavors = { "mop" } }, function(c)
    c:put(5, 1, 1)
    c.ns.RebuildQueue()
    equal(#c.ns.queue, 0, "queue size")
end)
