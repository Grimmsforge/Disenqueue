-- The fake widgets accept anything, so this finds script errors, not layout problems.

test("windows, minimap button and settings load without errors", function(c)
    assert(c.env.WDQ_QueueFrame and c.env.WDQ_MinimapButton, "a frame is missing")
    c:fill(1, 4)
    c:start()
    c:enterCombat()
    c:leaveCombat()
    c:processOne()
    c.ns.StopProcessing()
    c.ns.ToggleHistoryPanel()
    c.ns.FireCallback("SHOW_IMPORT", "settings")
    c.ns.ToggleLock(4, "Boots")
    c.ns.FireCallback("SHOW_EXPORT", c.ns.ExportLockedList())
end)

test("every slash command runs", function(c)
    c:fill(1)
    for _, command in ipairs({
        "", "help", "build", "list", "start", "stop", "next", "stop", "stats", "quality 2 3", "quality x", "protect list",
        "protect add 5", "protect remove 5", "protect", "preset save A", "preset list", "preset load A",
        "preset export A", "preset import", "preset delete A", "preset", "ui", "ui", "hide", "show", "unhide",
        "clear", "nonsense",
    }) do c:slash(command) end
end)

test("Alt+Click adds and removes, and can bring back a hidden item", { setup = function(c)
    c.env.ContainerFrameCombinedBags = { Items = {} }
    local button = c.env.CreateFrame("Button", "ContainerFrameItem1")
    function button:GetObjectType() return "Button" end
    function button:GetBagID() return 0 end
    function button:GetID() return 1 end
    function button:HookScript(_, fn) c.bagClick = function() fn(button, "LeftButton") end end
    c.env.ContainerFrameCombinedBags.Items[1] = button
end }, function(c)
    c.altDown = true
    c:fill(1, 4)
    c.ns.RebuildQueue()
    c.bagClick()
    assert(not c:has(1), "not removed")
    c.bagClick()
    assert(c:has(1), "not added")
    c.ns.HideFromQueue(c:has(1))
    c.bagClick()
    c.ns.RebuildQueue()
    assert(c:has(1), "adding a hidden item by hand should unhide it")
end)

test("Alt+Clicking away the last item frees the key", { setup = function(c)
    c.env.ContainerFrameCombinedBags = { Items = {} }
    local button = c.env.CreateFrame("Button", "ContainerFrameItem1")
    function button:GetObjectType() return "Button" end
    function button:GetBagID() return 0 end
    function button:GetID() return 1 end
    function button:HookScript(_, fn) c.bagClick = function() fn(button, "LeftButton") end end
    c.env.ContainerFrameCombinedBags.Items[1] = button
end }, function(c)
    c.altDown = true
    c:fill(1)
    c:start()
    c.bagClick()
    assert(not c.ns.isProcessing and not c:isBound(), "key still captured with an empty queue")
end)

test("an unsupported client gets a message, not errors", { flavors = { "era" } }, function(c)
    assert(c:said("Unsupported WoW flavor"), "no message")
end)

test("German loads", { locale = "deDE" }, function(c)
    c:fill(1)
    c:start()
    c:processOne()
    assert(c:said("Entzaubert"), "no German text")
end)
