local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Core.lua — Callbacks, shared state, item lookups, saved settings and history
-- ═══════════════════════════════════════════════════════════════════════════════

ns.ADDON_VERSION = "1.2.0"
local L = ns.L

-- Processing modes
ns.MODE_DISENCHANT = "disenchant"
ns.MODE_PROSPECT = "prospect"
ns.MODE_MILL = "mill"

-- ─── Callback System ─────────────────────────────────────────────────────────
local callbacks = {}

function ns.RegisterCallback(event, fn)
    if not callbacks[event] then callbacks[event] = {} end
    table.insert(callbacks[event], fn)
end

function ns.FireCallback(event, ...)
    if callbacks[event] then
        for _, fn in ipairs(callbacks[event]) do
            local ok, err = xpcall(fn, function(e) return tostring(e) .. "\n" .. debugstack(2, 6, 0) end, ...)
            if not ok then
                -- Print error prominently so it's hard to miss
                print(L("CORE_ERROR_IN_EVENT", event, tostring(err)))
            end
        end
    end
end

-- Everything above this line also runs on unsupported clients, where the UI files still
-- load and register callbacks that then never fire.
if ns.IsSupportedBuild and not ns.IsSupportedBuild() then
    local flavorId = ns.Flavor and ns.Flavor.id or "unknown"
    local tocVersion = ns.Flavor and ns.Flavor.tocVersion or 0
    print(L("CORE_UNSUPPORTED_FLAVOR", tostring(flavorId), tostring(tocVersion)))
    return
end

-- Spell constants
local DISENCHANT_SPELL_ID = 13262
local PROSPECTING_SPELL_ID = 31252
local MILLING_SPELL_ID = 51005
local DEFAULT_MIN_QUALITY = 2
local DEFAULT_MAX_QUALITY = 4
local DEFAULT_MIN_ITEM_LEVEL = 0
local DEFAULT_MAX_ITEM_LEVEL = 0
local DEFAULT_SORT_MODE = "bag"
local MAX_HISTORY_ENTRIES = 100
local MAX_QUALITY = 6
local MAX_ITEM_LEVEL = 100000
local VALID_SORT_MODES = {
    bag = true,
    mode = true,
    quality = true,
    itemLevel = true,
    name = true,
}
local VALID_BIND_STATES = {
    any = true,
    soulbound = true,
    unbound = true,
}

local MODE_DISENCHANT = ns.MODE_DISENCHANT
local MODE_PROSPECT = ns.MODE_PROSPECT
local MODE_MILL = ns.MODE_MILL

-- Spell names used in macros
local SPELL_NAMES = {
    [MODE_DISENCHANT] = "Disenchant",
    [MODE_PROSPECT] = "Prospecting",
    [MODE_MILL] = "Milling",
}

-- Spell IDs for modern API calls
local SPELL_IDS = {
    [MODE_DISENCHANT] = DISENCHANT_SPELL_ID,
    [MODE_PROSPECT] = PROSPECTING_SPELL_ID,
    [MODE_MILL] = MILLING_SPELL_ID,
}

local function getSpellNameByID(spellID, fallbackName)
    if not spellID then return nil end
    return ns.APIAdapter.GetSpellName(spellID, fallbackName)
end

local function getSpellNameForMode(mode)
    local currentMode = mode or MODE_DISENCHANT
    local spellID = SPELL_IDS[currentMode] or SPELL_IDS[MODE_DISENCHANT]
    local resolved = getSpellNameByID(spellID, SPELL_NAMES[currentMode])
    if resolved then
        return resolved
    end
    return SPELL_NAMES[currentMode] or SPELL_NAMES[MODE_DISENCHANT]
end

-- Notification categories
local NOTIFY_SCAN = "notifyScan"
local NOTIFY_PROCESS = "notifyProcess"
local NOTIFY_WARNINGS = "notifyWarnings"
local NOTIFY_QUEUE = "notifyQueue"

-- ─── State ───────────────────────────────────────────────────────────────────
-- ns.Core holds what the core files share with each other. The UI files use ns directly.
local Core = {}
ns.Core = Core

ns.queue = {}
ns.isProcessing = false
ns.isPaused = false
ns.PauseReason = nil
ns.isCasting = false
ns.castStartTime = 0
ns.castEndTime = 0

local runtimeBlockReason = nil
local itemInfoCache = {}
local sessionStats = {
    processed = 0,
    skipped = 0,
    failed = 0,
    startedAt = 0,
    lastMode = nil,
}

local function blockRuntime(reason)
    runtimeBlockReason = reason or L("CORE_RUNTIME_UNAVAILABLE")
    ns.RuntimeBlockReason = runtimeBlockReason
end

local function isRuntimeReady()
    if runtimeBlockReason then
        ns.Chat(runtimeBlockReason, NOTIFY_WARNINGS)
        return false
    end
    return true
end

-- ─── Utility Functions ───────────────────────────────────────────────────────

function ns.Chat(message, category)
    if category and DisenqueueDB then
        if DisenqueueDB[category] == false then return end
    end
    DEFAULT_CHAT_FRAME:AddMessage("|cff69ccf0WDQ|r: " .. message)
end

function ns.AnchorTooltip(owner)
    local centerX = owner:GetCenter()
    local screenWidth = GetScreenWidth()
    if centerX and centerX > screenWidth / 2 then
        GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
    else
        GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    end
end

-- Container APIs delegated to version-specific adapters (retail.lua / mop.lua)
local function getContainerNumSlots(bag)
    return ns.APIAdapter.GetContainerNumSlots(bag)
end

local function getContainerItemLink(bag, slot)
    return ns.APIAdapter.GetContainerItemLink(bag, slot)
end
ns.GetContainerItemLink = getContainerItemLink

local function getContainerItemCount(bag, slot)
    return ns.APIAdapter.GetContainerItemCount(bag, slot)
end

-- Calls fn(bag, slot, itemLink) for every item the character carries.
local function forEachBagItem(fn)
    for bag = _G.BACKPACK_CONTAINER or 0, ns.APIAdapter.GetLastBagIndex() do
        for slot = 1, getContainerNumSlots(bag) do
            local itemLink = getContainerItemLink(bag, slot)
            if itemLink then fn(bag, slot, itemLink) end
        end
    end
end

local function getItemGUID(bag, slot)
    return ns.APIAdapter.GetItemGUID and ns.APIAdapter.GetItemGUID(bag, slot) or nil
end

local function parseItemID(itemLink)
    if not itemLink then return nil end
    local id = itemLink:match("item:(%d+)")
    if not id then return nil end
    return tonumber(id)
end
ns.ParseItemID = parseItemID

local function getProtectedItemIDs()
    if DisenqueueDB.protectionScope == "character" and DisenqueueCharacterDB then
        return DisenqueueCharacterDB.protectedItemIDs
    end
    return DisenqueueDB.protectedItemIDs
end
ns.GetProtectedItemIDs = getProtectedItemIDs

local function requestItemData(itemID)
    ns.APIAdapter.RequestItemData(itemID)
end

local function getItemInfo(item)
    return ns.APIAdapter.GetItemInfo(item)
end

-- Cached lookup only: never asks the server for missing data.
local function lookupItemMetadata(itemLink)
    if not itemLink then return nil end
    local cached = itemInfoCache[itemLink]
    if cached then return cached end

    local itemName, resolvedLink, itemQuality, itemLevel, requiredLevel,
        itemType, itemSubType, itemStackCount, equipLoc, itemTexture,
        sellPrice, classID, subClassID, bindType, expacID = getItemInfo(itemLink)
    if not itemName then return nil end

    local info = {
        name = itemName,
        link = resolvedLink or itemLink,
        quality = itemQuality,
        itemLevel = itemLevel,
        requiredLevel = requiredLevel,
        itemType = itemType,
        itemSubType = itemSubType,
        stackCount = itemStackCount,
        equipLoc = equipLoc,
        texture = itemTexture,
        sellPrice = sellPrice,
        classID = classID,
        subClassID = subClassID,
        bindType = bindType,
        expacID = expacID,
    }
    itemInfoCache[itemLink] = info
    return info
end

local function getItemMetadata(itemLink)
    local info = lookupItemMetadata(itemLink)
    if not info and itemLink then
        requestItemData(parseItemID(itemLink))
    end
    return info
end

-- The level of this particular item, including upgrades. GetItemInfo only knows the base level.
local function getItemLevel(bag, slot, itemLink, info)
    return ns.APIAdapter.GetItemLevel(bag, slot, itemLink) or info.itemLevel
end

local function isProtected(itemID)
    return itemID and getProtectedItemIDs()[itemID] ~= nil
end
ns.IsProtected = isProtected

-- ─── DB Normalization ────────────────────────────────────────────────────────

local function isWholeNumber(value, min, max)
    return type(value) == "number" and value >= min and value <= max and value == math.floor(value)
end

local function isQuality(value) return isWholeNumber(value, 0, MAX_QUALITY) end
local function isItemLevel(value) return isWholeNumber(value, 0, MAX_ITEM_LEVEL) end
local function isBoolean(value) return type(value) == "boolean" end

function ns.NormalizeDB()
    if type(DisenqueueDB) ~= "table" then
        DisenqueueDB = {}
    end
    if type(DisenqueueCharacterDB) ~= "table" then
        DisenqueueCharacterDB = {}
    end
    if not isQuality(DisenqueueDB.minQuality) then
        DisenqueueDB.minQuality = DEFAULT_MIN_QUALITY
    end
    if not isQuality(DisenqueueDB.maxQuality) then
        DisenqueueDB.maxQuality = DEFAULT_MAX_QUALITY
    end
    if type(DisenqueueDB.protectedItemIDs) ~= "table" then
        DisenqueueDB.protectedItemIDs = {}
    end
    if type(DisenqueueCharacterDB.protectedItemIDs) ~= "table" then
        DisenqueueCharacterDB.protectedItemIDs = {}
    end
    if DisenqueueDB.protectionScope ~= "character" and DisenqueueDB.protectionScope ~= "account" then
        DisenqueueDB.protectionScope = "account"
    end
    if type(DisenqueueDB.processKey) ~= "string" then
        DisenqueueDB.processKey = "SCROLLWHEEL"
    end
    if type(DisenqueueDB.notifyScan) ~= "boolean" then
        DisenqueueDB.notifyScan = true
    end
    if type(DisenqueueDB.notifyProcess) ~= "boolean" then
        DisenqueueDB.notifyProcess = true
    end
    if type(DisenqueueDB.notifyWarnings) ~= "boolean" then
        DisenqueueDB.notifyWarnings = true
    end
    if type(DisenqueueDB.notifyQueue) ~= "boolean" then
        DisenqueueDB.notifyQueue = true
    end
    if type(DisenqueueDB.soulboundOnly) ~= "boolean" then
        DisenqueueDB.soulboundOnly = false
    end
    if type(DisenqueueDB.bindState) ~= "string" or not VALID_BIND_STATES[DisenqueueDB.bindState] then
        DisenqueueDB.bindState = DisenqueueDB.soulboundOnly and "soulbound" or "any"
    end
    DisenqueueDB.soulboundOnly = DisenqueueDB.bindState == "soulbound"
    if type(DisenqueueDB.lesserProfsEnabled) ~= "boolean" then
        DisenqueueDB.lesserProfsEnabled = false
    end
    if type(DisenqueueDB.prospectingEnabled) ~= "boolean" then
        DisenqueueDB.prospectingEnabled = false
    end
    if type(DisenqueueDB.millingEnabled) ~= "boolean" then
        DisenqueueDB.millingEnabled = false
    end
    if type(DisenqueueDB.protectUncollectedAppearances) ~= "boolean" then
        DisenqueueDB.protectUncollectedAppearances = true
    end
    if not isItemLevel(DisenqueueDB.minItemLevel) then
        DisenqueueDB.minItemLevel = DEFAULT_MIN_ITEM_LEVEL
    end
    if not isItemLevel(DisenqueueDB.maxItemLevel) then
        DisenqueueDB.maxItemLevel = DEFAULT_MAX_ITEM_LEVEL
    end
    if DisenqueueDB.maxItemLevel > 0 and DisenqueueDB.maxItemLevel < DisenqueueDB.minItemLevel then
        DisenqueueDB.maxItemLevel = DisenqueueDB.minItemLevel
    end
    if type(DisenqueueDB.slotFilter) ~= "string" then
        DisenqueueDB.slotFilter = ""
    end
    if type(DisenqueueDB.currentExpansionOnly) ~= "boolean" then
        DisenqueueDB.currentExpansionOnly = false
    end
    if type(DisenqueueDB.sortMode) ~= "string" or not VALID_SORT_MODES[DisenqueueDB.sortMode] then
        DisenqueueDB.sortMode = DEFAULT_SORT_MODE
    end
    if type(DisenqueueDB.presets) ~= "table" then
        DisenqueueDB.presets = {}
    end
    if type(DisenqueueDB.history) ~= "table" then
        DisenqueueDB.history = {}
    end
    -- Migrate old boolean-only entries
    for itemID, val in pairs(DisenqueueDB.protectedItemIDs) do
        if val == true then
            DisenqueueDB.protectedItemIDs[itemID] = { name = tostring(itemID) }
        end
    end
    for itemID, val in pairs(DisenqueueCharacterDB.protectedItemIDs) do
        if val == true then
            DisenqueueCharacterDB.protectedItemIDs[itemID] = { name = tostring(itemID) }
        end
    end
end

-- ─── History ─────────────────────────────────────────────────────────────────

local function recordHistory(entry, result)
    if not DisenqueueDB.history then return end
    table.insert(DisenqueueDB.history, 1, {
        itemID = entry.itemID,
        itemName = entry.itemName,
        mode = entry.mode,
        result = result,
        timestamp = time(),
    })
    while #DisenqueueDB.history > MAX_HISTORY_ENTRIES do
        table.remove(DisenqueueDB.history)
    end
    ns.FireCallback("HISTORY_UPDATED")
end

function ns.GetSessionStats()
    return {
        processed = sessionStats.processed,
        skipped = sessionStats.skipped,
        failed = sessionStats.failed,
        startedAt = sessionStats.startedAt,
        lastMode = sessionStats.lastMode,
        historyCount = DisenqueueDB.history and #DisenqueueDB.history or 0,
    }
end

-- ─── Shared with the other core files ────────────────────────────────────────

Core.MIN_STACK_SIZE = 5 -- ore or herbs used by one cast
Core.VALID_SORT_MODES = VALID_SORT_MODES
Core.VALID_BIND_STATES = VALID_BIND_STATES
Core.DEFAULT_SORT_MODE = DEFAULT_SORT_MODE
Core.SPELL_IDS = SPELL_IDS
Core.SPELL_NAMES = SPELL_NAMES
Core.NOTIFY_SCAN = NOTIFY_SCAN
Core.NOTIFY_PROCESS = NOTIFY_PROCESS
Core.NOTIFY_WARNINGS = NOTIFY_WARNINGS
Core.NOTIFY_QUEUE = NOTIFY_QUEUE
Core.sessionStats = sessionStats
Core.getSpellNameByID = getSpellNameByID
Core.getSpellNameForMode = getSpellNameForMode
Core.blockRuntime = blockRuntime
Core.isRuntimeReady = isRuntimeReady
Core.getContainerItemCount = getContainerItemCount
Core.forEachBagItem = forEachBagItem
Core.getItemGUID = getItemGUID
Core.requestItemData = requestItemData
Core.getItemInfo = getItemInfo
Core.lookupItemMetadata = lookupItemMetadata
Core.getItemMetadata = getItemMetadata
Core.getItemLevel = getItemLevel
Core.isProtected = isProtected
Core.isWholeNumber = isWholeNumber
Core.isQuality = isQuality
Core.isItemLevel = isItemLevel
Core.isBoolean = isBoolean
Core.recordHistory = recordHistory
