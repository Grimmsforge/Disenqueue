local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Values.lua — Gold formatting and queue value estimates
-- ═══════════════════════════════════════════════════════════════════════════════

local Core = ns.Core
if not Core then return end -- unsupported client, see Core.lua

local queue = ns.queue
local MODE_DISENCHANT = ns.MODE_DISENCHANT
local getContainerItemCount = Core.getContainerItemCount

-- ─── Dust Estimation ─────────────────────────────────────────────────────────
-- All money in this file is in copper, like every WoW API.
local COPPER_PER_SILVER = 100
local COPPER_PER_GOLD = 10000

-- Simple quality-based average dust value (approximate market estimates)
local DUST_VALUE_BY_QUALITY = {
    [0] = 0,                        -- Poor
    [1] = 0,                        -- Common
    [2] = 12 * COPPER_PER_GOLD,     -- Uncommon: dust/essences
    [3] = 35 * COPPER_PER_GOLD,     -- Rare: shards/crystals
    [4] = 80 * COPPER_PER_GOLD,     -- Epic: crystals
}

function ns.GetDustEstimate()
    local total = 0
    for _, entry in ipairs(queue) do
        if entry.mode == MODE_DISENCHANT then
            total = total + (DUST_VALUE_BY_QUALITY[entry.quality] or 0)
        end
    end
    return total
end

function ns.FormatGold(copperAmount)
    local gold = copperAmount / COPPER_PER_GOLD
    if gold >= 1000 then
        return ("%.1fk g"):format(gold / 1000)
    elseif gold >= 1 then
        return ("%dg"):format(math.floor(gold))
    elseif copperAmount >= COPPER_PER_SILVER then
        return ("%ds"):format(math.floor(copperAmount / COPPER_PER_SILVER))
    end
    return ("%dc"):format(copperAmount)
end

-- TSM value of one item in copper, or nil. priceSource is a TSM source such as "DBMarket"
-- or "Destroy" (the average value of what destroying the item gives).
function ns.GetItemMarketValue(itemLink, priceSource)
    local tsmAPI = _G.TSM_API
    if not itemLink or not tsmAPI or not tsmAPI.GetCustomPriceValue or not tsmAPI.ToItemString then
        return nil
    end
    -- TSM only looks up its own item strings; it finds nothing for a game item link.
    local converted, itemString = pcall(tsmAPI.ToItemString, itemLink)
    if not converted or not itemString then return nil end
    local ok, value = pcall(tsmAPI.GetCustomPriceValue, priceSource or "DBMarket", itemString)
    if ok and type(value) == "number" and value >= 0 then
        return value
    end
    return nil
end

function ns.GetQueueValueEstimate(priceSource)
    local total = 0
    local found = false
    for _, entry in ipairs(queue) do
        local value = ns.GetItemMarketValue(entry.itemLink, priceSource)
        if value then
            total = total + value * math.max(getContainerItemCount(entry.bag, entry.slot), 1)
            found = true
        end
    end
    return found and total or nil
end
