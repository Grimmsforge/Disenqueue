local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Queue.lua — Scans bags, keeps the queue in step with them, and handles manual edits
-- ═══════════════════════════════════════════════════════════════════════════════

local Core = ns.Core
if not Core then return end -- unsupported client, see Core.lua

local L = ns.L
local chat = ns.Chat
local queue = ns.queue
local parseItemID = ns.ParseItemID
local getContainerItemLink = ns.GetContainerItemLink
local getProtectedItemIDs = ns.GetProtectedItemIDs
local MODE_DISENCHANT = ns.MODE_DISENCHANT
local DEFAULT_SORT_MODE = Core.DEFAULT_SORT_MODE
local NOTIFY_SCAN = Core.NOTIFY_SCAN
local NOTIFY_WARNINGS = Core.NOTIFY_WARNINGS
local NOTIFY_QUEUE = Core.NOTIFY_QUEUE
local sessionStats = Core.sessionStats
local forEachBagItem = Core.forEachBagItem
local getItemGUID = Core.getItemGUID
local getItemLevel = Core.getItemLevel
local getItemMetadata = Core.getItemMetadata
local hiddenItems = Core.hiddenItems
local getModeForItem = Core.getModeForItem
local isRuntimeReady = Core.isRuntimeReady
local lookupItemMetadata = Core.lookupItemMetadata
local recordHistory = Core.recordHistory
local requestItemData = Core.requestItemData

local ITEM_DATA_RETRY_DELAYS = { 0.5, 1.5, 3 }
local MODE_ORDER = {
    [ns.MODE_DISENCHANT] = 1,
    [ns.MODE_PROSPECT] = 2,
    [ns.MODE_MILL] = 3,
}

local failStrikes = {}              -- failed casts per item, reset by each scan
local pendingItemIDs = {}           -- items the last scan could not read yet
local scanGeneration = 0            -- bumped per scan/clear so stale retries are ignored
local itemDataResolvePending = false
local queueRefreshPending = false

-- ─── Queue Operations ────────────────────────────────────────────────────────

local function queueItem(target, bag, slot, itemLink, mode, info)
    local itemID = parseItemID(itemLink)
    info = info or getItemMetadata(itemLink)
    table.insert(target or queue, {
        bag = bag,
        slot = slot,
        itemID = itemID,
        itemLink = itemLink,
        itemGUID = getItemGUID(bag, slot),
        itemName = info and info.name or itemLink,
        quality = info and info.quality,
        itemLevel = info and getItemLevel(bag, slot, itemLink, info),
        equipLoc = info and info.equipLoc,
        mode = mode or MODE_DISENCHANT,
    })
end

function ns.SortQueue()
    local sortMode = DisenqueueDB.sortMode or DEFAULT_SORT_MODE
    table.sort(queue, function(left, right)
        local leftMode = MODE_ORDER[left.mode] or 99
        local rightMode = MODE_ORDER[right.mode] or 99

        if sortMode == "mode" and leftMode ~= rightMode then
            return leftMode < rightMode
        end
        if sortMode == "bag" then
            if left.bag ~= right.bag then return left.bag < right.bag end
            if left.slot ~= right.slot then return left.slot < right.slot end
        end

        if sortMode == "quality" and left.quality ~= right.quality then
            return (left.quality or -1) < (right.quality or -1)
        end
        if sortMode == "itemLevel" and left.itemLevel ~= right.itemLevel then
            return (left.itemLevel or 0) < (right.itemLevel or 0)
        end
        if sortMode == "name" and left.itemName ~= right.itemName then
            return (left.itemName or "") < (right.itemName or "")
        end

        if leftMode ~= rightMode then return leftMode < rightMode end
        if left.bag ~= right.bag then return left.bag < right.bag end
        return left.slot < right.slot
    end)
end

local function clearQueue()
    scanGeneration = scanGeneration + 1
    wipe(pendingItemIDs)
    wipe(queue)
    ns.isProcessing = false
    ns.isPaused = false
    ns.PauseReason = nil
    ns.FireCallback("QUEUE_UPDATED")
end

local function scheduleQueueRefresh()
    if queueRefreshPending then return end
    queueRefreshPending = true
    C_Timer.After(0.05, function()
        queueRefreshPending = false
        ns.FireCallback("QUEUE_UPDATED")
    end)
end

local function isItemInQueue(bag, slot)
    for i, entry in ipairs(queue) do
        if entry.bag == bag and entry.slot == slot then
            return i
        end
    end
    return nil
end

-- Adds items the last scan could not read, leaving the rest of the queue (and any
-- manual edits to it) alone.
local function resolvePendingItems(requestAgain)
    if not next(pendingItemIDs) then return end
    if ns.isProcessing then
        wipe(pendingItemIDs)
        return
    end

    local stillMissing = {}
    local added = 0
    forEachBagItem(function(bag, slot, itemLink)
        local itemID = parseItemID(itemLink)
        if not itemID or not pendingItemIDs[itemID] then return end
        local info = lookupItemMetadata(itemLink)
        if not info then
            stillMissing[itemID] = true
        elseif not isItemInQueue(bag, slot) then
            local mode = getModeForItem(itemLink, bag, slot, info)
            if mode then
                queueItem(queue, bag, slot, itemLink, mode, info)
                added = added + 1
            end
        end
    end)

    wipe(pendingItemIDs)
    for itemID in pairs(stillMissing) do
        pendingItemIDs[itemID] = true
        if requestAgain then requestItemData(itemID) end
    end

    if added > 0 then
        ns.SortQueue()
        ns.FireCallback("QUEUE_UPDATED")
        chat(L("CORE_SCAN_COMPLETE", #queue), NOTIFY_SCAN)
    end
end

local function scheduleItemDataRetry(generation, attempt)
    local delay = ITEM_DATA_RETRY_DELAYS[attempt]
    if not delay then
        wipe(pendingItemIDs)
        return
    end
    C_Timer.After(delay, function()
        if generation ~= scanGeneration or not next(pendingItemIDs) then return end
        resolvePendingItems(true)
        if next(pendingItemIDs) then
            scheduleItemDataRetry(generation, attempt + 1)
        end
    end)
end

-- Batches bursts of ITEM_DATA_LOAD_RESULT. Never re-requests, so it cannot feed itself.
local function scheduleItemDataResolve()
    if itemDataResolvePending then return end
    itemDataResolvePending = true
    local generation = scanGeneration
    C_Timer.After(0.1, function()
        itemDataResolvePending = false
        if generation == scanGeneration then resolvePendingItems(false) end
    end)
end

-- ITEM_DATA_LOAD_RESULT fires for every add-on's requests; only items our own scan is
-- missing matter.
local function handleItemData(itemID, success)
    if not pendingItemIDs[itemID] then return end
    if success == false then
        pendingItemIDs[itemID] = nil
    else
        scheduleItemDataResolve()
    end
end

function ns.RebuildQueue()
    if not isRuntimeReady() then return end
    if ns.isProcessing then
        chat(L("CORE_CANNOT_REBUILD_PROCESSING"), NOTIFY_WARNINGS)
        return
    end

    clearQueue()
    wipe(failStrikes)

    forEachBagItem(function(bag, slot, itemLink)
        local info = lookupItemMetadata(itemLink)
        if info then
            local mode = getModeForItem(itemLink, bag, slot, info)
            if mode then queueItem(queue, bag, slot, itemLink, mode, info) end
        else
            local itemID = parseItemID(itemLink)
            if itemID then pendingItemIDs[itemID] = true end
        end
    end)
    ns.SortQueue()

    if next(pendingItemIDs) then
        for itemID in pairs(pendingItemIDs) do requestItemData(itemID) end
        scheduleItemDataRetry(scanGeneration, 1)
    end

    ns.FireCallback("QUEUE_UPDATED")
    chat(L("CORE_SCAN_COMPLETE", #queue), NOTIFY_SCAN)
end

local function makeLocationKey(bag, slot)
    return tostring(bag) .. ":" .. tostring(slot)
end

function ns.ReconcileQueue()
    if #queue == 0 then return end

    local byGUID = {}
    local byLink = {}

    forEachBagItem(function(bag, slot, itemLink)
        local item = {
            bag = bag,
            slot = slot,
            link = itemLink,
            guid = getItemGUID(bag, slot),
        }
        if item.guid then
            byGUID[item.guid] = item
        end
        byLink[itemLink] = byLink[itemLink] or {}
        table.insert(byLink[itemLink], item)
    end)

    local usedLocations = {}
    for index = #queue, 1, -1 do
        local entry = queue[index]
        local currentLink = getContainerItemLink(entry.bag, entry.slot)
        local currentGUID = getItemGUID(entry.bag, entry.slot)
        local match

        if currentLink and ((entry.itemGUID and currentGUID == entry.itemGUID)
            or (not entry.itemGUID and currentLink == entry.itemLink)) then
            match = { bag = entry.bag, slot = entry.slot, link = currentLink, guid = currentGUID }
        elseif entry.itemGUID then
            match = byGUID[entry.itemGUID]
        end

        if not match and entry.itemLink and byLink[entry.itemLink] then
            for _, candidate in ipairs(byLink[entry.itemLink]) do
                if not usedLocations[makeLocationKey(candidate.bag, candidate.slot)] then
                    match = candidate
                    break
                end
            end
        end

        if match then
            entry.bag = match.bag
            entry.slot = match.slot
            entry.itemLink = match.link
            entry.itemGUID = match.guid or entry.itemGUID
            usedLocations[makeLocationKey(match.bag, match.slot)] = true
        else
            table.remove(queue, index)
            sessionStats.skipped = sessionStats.skipped + 1
            recordHistory(entry, "skipped")
            chat(L("CORE_QUEUED_ITEM_MISSING", entry.itemName or "Unknown"), NOTIFY_WARNINGS)
        end
    end

    if #queue == 0 and ns.isProcessing then
        ns.StopProcessing()
    end
end

function ns.ClearQueue()
    if ns.isProcessing then
        chat(L("CORE_CANNOT_CLEAR_PROCESSING"), NOTIFY_WARNINGS)
        return
    end
    clearQueue()
    chat(L("CORE_QUEUE_CLEARED"))
end

function ns.RemoveFromQueue(index)
    if index and index <= #queue then
        local removed = table.remove(queue, index)
        chat(L("CORE_QUEUE_REMOVED", removed.itemName or "Unknown"), NOTIFY_QUEUE)
        ns.FireCallback("QUEUE_UPDATED")
    end
end

function ns.HideFromQueue(index)
    if index and index <= #queue then
        local removed = table.remove(queue, index)
        hiddenItems[removed.itemGUID or removed.itemLink] = true
        chat(L("CORE_QUEUE_HIDDEN", removed.itemName or "Unknown"), NOTIFY_QUEUE)
        ns.FireCallback("QUEUE_UPDATED")
    end
end

function ns.UnhideAll()
    wipe(hiddenItems)
    chat(L("CORE_UNHIDDEN"), NOTIFY_QUEUE)
    if not ns.isProcessing then ns.RebuildQueue() end
end

function ns.ToggleLock(itemID, itemName)
    if not itemID then return end
    local protectedItemIDs = getProtectedItemIDs()
    if protectedItemIDs[itemID] then
        protectedItemIDs[itemID] = nil
        chat(L("CORE_QUEUE_UNLOCKED", itemName or tostring(itemID)), NOTIFY_QUEUE)
    else
        protectedItemIDs[itemID] = { name = itemName or tostring(itemID) }
        chat(L("CORE_QUEUE_LOCKED_NEVER", itemName or tostring(itemID)), NOTIFY_QUEUE)
        for i = #queue, 1, -1 do
            if queue[i].itemID == itemID then
                table.remove(queue, i)
            end
        end
    end
    ns.FireCallback("QUEUE_UPDATED")
    ns.FireCallback("LOCKED_UPDATED")
end

function ns.LockFromQueue(index)
    if not index or index > #queue then return end
    local entry = queue[index]
    if entry and entry.itemID then
        getProtectedItemIDs()[entry.itemID] = { name = entry.itemName or "Unknown" }
        table.remove(queue, index)
        chat(L("CORE_QUEUE_LOCKED", entry.itemName or "Unknown"), NOTIFY_QUEUE)
        ns.FireCallback("QUEUE_UPDATED")
        ns.FireCallback("LOCKED_UPDATED")
    end
end

-- ─── Shared with the other core files ────────────────────────────────────────

Core.failStrikes = failStrikes
Core.queueItem = queueItem
Core.isItemInQueue = isItemInQueue
Core.scheduleQueueRefresh = scheduleQueueRefresh
Core.handleItemData = handleItemData
