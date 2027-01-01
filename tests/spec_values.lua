-- Gold amounts are copper everywhere: 1g = 100s = 10000c.

test("gold is formatted from copper", function(c)
    local cases = {
        [0] = "0c", [99] = "99c", [100] = "1s", [9999] = "99s", [10000] = "1g", [125000] = "12g",
        [9999999] = "999g", [10000000] = "1.0k g", [123456789] = "12.3k g",
    }
    for copper, text in pairs(cases) do equal(c.ns.FormatGold(copper), text, copper .. " copper") end
end)

test("the dust estimate is in copper", function(c)
    c:fill(1)
    c.ns.RebuildQueue()
    equal(c.ns.FormatGold(c.ns.GetDustEstimate()), "12g", "one uncommon item")
end)

-- Like the real TSM_API, this only accepts TSM item strings such as "i:1".
local function withTSM(prices)
    return function(c)
        c.env.TSM_API = {
            ToItemString = function(item)
                local id = item:match("item:(%d+)")
                return id and "i:" .. id or nil
            end,
            GetCustomPriceValue = function(source, itemString)
                assert(itemString:match("^i:%d+$"), "not a TSM item string: " .. itemString)
                return prices[source] and prices[source][itemString]
            end,
        }
    end
end

test("TSM market and destroy values are totalled",
    { setup = withTSM({ DBMarket = { ["i:1"] = 50000, ["i:4"] = 20000 }, Destroy = { ["i:1"] = 30000 } }) },
    function(c)
        c:fill(1, 4)
        c.ns.RebuildQueue()
        equal(c.ns.GetQueueValueEstimate("DBMarket"), 70000, "market")
        equal(c.ns.GetQueueValueEstimate("Destroy"), 30000, "destroy")
        local shown = c.env.WDQ_QueueFrame._dustEst:GetText()
        assert(shown:find("7g", 1, true) and shown:find("3g", 1, true), "window shows: " .. tostring(shown))
    end)

test("stacks are valued per item", { setup = withTSM({ DBMarket = { ["i:6"] = 100 } }) }, function(c)
    c.db.lesserProfsEnabled, c.db.prospectingEnabled = true, true
    c:put(0, 1, 6, { count = 20 })
    c.ns.RebuildQueue()
    equal(c.ns.GetQueueValueEstimate("DBMarket"), 2000, "market")
end)

test("without TSM there is no market value", function(c)
    c:fill(1)
    c.ns.RebuildQueue()
    equal(c.ns.GetQueueValueEstimate("DBMarket"), nil, "market")
end)

test("an empty queue shows no stale value", { setup = withTSM({ DBMarket = { ["i:1"] = 50000 } }) }, function(c)
    c:fill(1)
    c.ns.RebuildQueue()
    c.bags[0] = {}
    c.ns.RebuildQueue()
    assert(not c.env.WDQ_QueueFrame._dustEst:IsShown(), "still showing a value")
end)
