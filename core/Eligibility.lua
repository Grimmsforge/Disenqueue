local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Eligibility.lua — Decides which bag items can be queued, and for which profession
-- ═══════════════════════════════════════════════════════════════════════════════

local Core = ns.Core
if not Core then return end -- unsupported client, see Core.lua

local MODE_DISENCHANT = ns.MODE_DISENCHANT
local MODE_PROSPECT = ns.MODE_PROSPECT
local MODE_MILL = ns.MODE_MILL
local parseItemID = ns.ParseItemID
local MIN_STACK_SIZE = Core.MIN_STACK_SIZE
local getContainerItemCount = Core.getContainerItemCount
local getItemGUID = Core.getItemGUID
local getItemMetadata = Core.getItemMetadata
local getItemLevel = Core.getItemLevel
local isProtected = Core.isProtected

local hiddenItems = {} -- item GUID (or link) -> true, until logout or /reload

-- ─── Filters ─────────────────────────────────────────────────────────────────

local function isSlotAllowed(equipLoc)
    local filter = DisenqueueDB.slotFilter
    if type(filter) ~= "string" or filter == "" or not equipLoc then
        return true
    end

    local shortName = equipLoc:gsub("^INVTYPE_", "")
    for token in filter:gmatch("[^,%s]+") do
        token = token:upper()
        if token == equipLoc or token == shortName then
            return true
        end
    end
    return false
end

local function isCurrentExpansion(info)
    if not DisenqueueDB.currentExpansionOnly or not info.expacID or not GetExpansionLevel then
        return true
    end
    local currentExpansion = GetExpansionLevel()
    return not currentExpansion or info.expacID == currentExpansion
end

-- Gear in these slots never has an appearance, so "not collected" means nothing for it.
local NO_APPEARANCE_EQUIP_LOCS = {
    [""] = true,
    INVTYPE_NECK = true,
    INVTYPE_FINGER = true,
    INVTYPE_TRINKET = true,
    INVTYPE_RELIC = true,
    INVTYPE_NON_EQUIP = true,
    INVTYPE_NON_EQUIP_IGNORE = true,
}

local function isAppearanceProtected(itemLink, equipLoc)
    if not DisenqueueDB.protectUncollectedAppearances then return false end
    if equipLoc and NO_APPEARANCE_EQUIP_LOCS[equipLoc] then return false end
    if not (ns.HasCapability and ns.HasCapability("transmogAPI")) then return false end
    if not ns.APIAdapter.IsAppearanceCollected then return false end

    local collected = ns.APIAdapter.IsAppearanceCollected(itemLink)
    return collected ~= true
end

-- ─── Item Eligibility ────────────────────────────────────────────────────────

-- Item binding check delegated to version-specific adapter
local function isItemBound(bag, slot)
    return ns.APIAdapter.IsItemBound(bag, slot)
end

-- Item refund check delegated to version-specific adapter
local function isItemRefundable(bag, slot)
    return ns.APIAdapter.IsItemRefundable(bag, slot)
end

-- Disenchant restriction check delegated to version-specific adapter
local function hasCannotDisenchantLine(bag, slot)
    return ns.APIAdapter.HasCannotDisenchantLine(bag, slot)
end

local function isDisenchantCandidate(itemLink, bag, slot, info)
    info = info or getItemMetadata(itemLink)
    if not info or not info.name or not info.quality or not info.classID then
        return false
    end
    if info.quality < DisenqueueDB.minQuality or info.quality > DisenqueueDB.maxQuality then
        return false
    end
    if DisenqueueDB.minItemLevel > 0 or DisenqueueDB.maxItemLevel > 0 then
        local itemLevel = getItemLevel(bag, slot, itemLink, info)
        if DisenqueueDB.minItemLevel > 0 and (not itemLevel or itemLevel < DisenqueueDB.minItemLevel) then
            return false
        end
        if DisenqueueDB.maxItemLevel > 0 and itemLevel and itemLevel > DisenqueueDB.maxItemLevel then
            return false
        end
    end
    if not isSlotAllowed(info.equipLoc) or not isCurrentExpansion(info) then
        return false
    end
    if info.bindType and info.bindType == 4 then
        return false
    end
    local isValidClass = (info.classID == 2) or (info.classID == 4)
        or (info.classID == 3 and info.subClassID == 11)
    if not isValidClass then
        return false
    end
    local itemID = parseItemID(itemLink)
    if isProtected(itemID) then
        return false
    end
    if isAppearanceProtected(itemLink, info.equipLoc) then
        return false
    end
    if DisenqueueDB.bindState == "soulbound" and bag and slot then
        if not isItemBound(bag, slot) then
            return false
        end
    elseif DisenqueueDB.bindState == "unbound" and bag and slot then
        if isItemBound(bag, slot) then
            return false
        end
    end
    if isItemRefundable(bag, slot) then
        return false
    end
    if hasCannotDisenchantLine(bag, slot) then
        return false
    end
    return true
end
ns.IsDisenchantCandidate = isDisenchantCandidate

local function isProspectCandidate(itemLink, bag, slot, info)
    if not DisenqueueDB.lesserProfsEnabled or not DisenqueueDB.prospectingEnabled then
        return false
    end
    info = info or getItemMetadata(itemLink)
    if not info or not info.name or not info.classID then return false end
    if info.classID ~= 7 or info.subClassID ~= 7 then return false end
    if getContainerItemCount(bag, slot) < MIN_STACK_SIZE then return false end
    local itemID = parseItemID(itemLink)
    if isProtected(itemID) then return false end
    return true
end

local function isMillingCandidate(itemLink, bag, slot, info)
    if not DisenqueueDB.lesserProfsEnabled or not DisenqueueDB.millingEnabled then
        return false
    end
    info = info or getItemMetadata(itemLink)
    if not info or not info.name or not info.classID then return false end
    if info.classID ~= 7 or info.subClassID ~= 9 then return false end
    if getContainerItemCount(bag, slot) < MIN_STACK_SIZE then return false end
    local itemID = parseItemID(itemLink)
    if isProtected(itemID) then return false end
    return true
end

-- Hiding covers one particular item, so an identical copy can stay queued.
local function getHideKey(bag, slot, itemLink)
    return getItemGUID(bag, slot) or itemLink
end

local function getModeForItem(itemLink, bag, slot, info)
    if hiddenItems[getHideKey(bag, slot, itemLink)] then return nil end
    if isDisenchantCandidate(itemLink, bag, slot, info) then return MODE_DISENCHANT end
    if isProspectCandidate(itemLink, bag, slot, info) then return MODE_PROSPECT end
    if isMillingCandidate(itemLink, bag, slot, info) then return MODE_MILL end
    return nil
end

-- ─── Shared with the other core files ────────────────────────────────────────

Core.hiddenItems = hiddenItems
Core.getHideKey = getHideKey
Core.getModeForItem = getModeForItem
