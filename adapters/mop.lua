local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- adapters/mop.lua — Classic MoP API implementation
-- ═══════════════════════════════════════════════════════════════════════════════

-- Only load this adapter for Classic MoP flavor
if not (ns.IsFlavor and ns.IsFlavor("classic-mop")) then
    return
end

if not _G.WDQ_ScanTip then
    CreateFrame("GameTooltip", "WDQ_ScanTip", nil, "GameTooltipTemplate")
end
local scanTip = _G.WDQ_ScanTip

-- Container APIs (the old globals are gone here too)
-- There is no reagent bag here; the next bag index belongs to the bank.
function ns.APIAdapter.GetLastBagIndex()
    return _G.NUM_BAG_SLOTS or 4
end

function ns.APIAdapter.GetContainerNumSlots(bag)
    return C_Container.GetContainerNumSlots(bag) or 0
end

function ns.APIAdapter.GetContainerItemLink(bag, slot)
    return C_Container.GetContainerItemLink(bag, slot)
end

function ns.APIAdapter.GetContainerItemCount(bag, slot)
    local info = C_Container.GetContainerItemInfo(bag, slot)
    return info and info.stackCount or 0
end

function ns.APIAdapter.GetItemGUID(bag, slot)
    if not ItemLocation or not C_Item or not C_Item.GetItemGUID then return nil end
    if not bag or not slot then return nil end
    local itemLocation = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if itemLocation and itemLocation:IsValid() then
        return C_Item.GetItemGUID(itemLocation)
    end
    return nil
end

function ns.APIAdapter.RequestItemData()
    -- Classic clients load item data through the legacy item APIs.
end

-- MoP Classic has the transmog API too. Returning nil ("unknown") here would make the
-- appearance filter protect, and so never queue, every piece of gear.
function ns.APIAdapter.IsAppearanceCollected(itemLink)
    if not itemLink or not C_TransmogCollection
        or not C_TransmogCollection.PlayerHasTransmogByItemInfo then
        return nil
    end
    local ok, collected = pcall(C_TransmogCollection.PlayerHasTransmogByItemInfo, itemLink)
    if ok and type(collected) == "boolean" then
        return collected
    end
    return nil
end

function ns.APIAdapter.GetItemInfo(item)
    if not item then return nil end
    return C_Item.GetItemInfo(item)
end

function ns.APIAdapter.GetItemIcon(itemID)
    if not itemID then return nil end
    return C_Item.GetItemIconByID(itemID)
end

-- The item's real level including upgrades, or nil when the client cannot tell.
function ns.APIAdapter.GetItemLevel(bag, slot, itemLink)
    if ItemLocation and C_Item and C_Item.GetCurrentItemLevel and bag and slot then
        local itemLocation = ItemLocation:CreateFromBagAndSlot(bag, slot)
        if itemLocation and itemLocation:IsValid() then
            local itemLevel = C_Item.GetCurrentItemLevel(itemLocation)
            if itemLevel and itemLevel > 0 then return itemLevel end
        end
    end
    if itemLink and C_Item and C_Item.GetDetailedItemLevelInfo then
        return (C_Item.GetDetailedItemLevelInfo(itemLink))
    end
    return nil
end

-- Item APIs (tooltip scanning for MoP - no modern API)
function ns.APIAdapter.IsItemBound(bag, slot)
    if not bag or not slot then return false end

    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetBagItem(bag, slot)

    for i = 2, scanTip:NumLines() do
        local text = _G["WDQ_ScanTipTextLeft" .. i]
        if text then
            local line = text:GetText()
            if line == ITEM_SOULBOUND or line == ITEM_BNETACCOUNTBOUND or line == ITEM_ACCOUNTBOUND then
                return true
            end
        end
    end
    return false
end

function ns.APIAdapter.IsItemRefundable(bag, slot)
    if not bag or not slot then return false end
    -- MoP doesn't have a direct API for this, conservative approach: never refundable
    return false
end

function ns.APIAdapter.HasCannotDisenchantLine(bag, slot)
    if not bag or not slot then return false end

    scanTip:SetOwner(WorldFrame, "ANCHOR_NONE")
    scanTip:ClearLines()
    scanTip:SetBagItem(bag, slot)

    for i = 2, scanTip:NumLines() do
        local textObj = _G["WDQ_ScanTipTextLeft" .. i]
        if textObj then
            local line = textObj:GetText()
            if not line then break end

            if line == (_G.ITEM_DISENCHANT_NOT_DISENCHANTABLE or "")
                or line == (_G.ERR_CANT_BE_DISENCHANTED or "")
                or line == "Cannot be disenchanted"
                or line == "Item cannot be disenchanted" then
                return true
            end

            local r, g, b = textObj:GetTextColor()
            if r and r > 0.9 and g < 0.2 and b < 0.2 and line:find("[Dd]isenchant") then
                return true
            end
        end
    end
    return false
end

-- Spell APIs (legacy pre-C_Spell functions)
function ns.APIAdapter.GetSpellName(spellID, fallbackName)
    if spellID and GetSpellInfo then
        local name = GetSpellInfo(spellID)
        if name and name ~= "" then
            return name
        end
    end
    return fallbackName
end

function ns.APIAdapter.IsSpellKnown(spellID)
    return spellID ~= nil and C_SpellBook.IsSpellKnown(spellID) == true
end

function ns.APIAdapter.IsSpellReady(spellID, spellName)
    if UnitCastingInfo("player") or UnitChannelInfo("player") then
        return false
    end

    if not ns.APIAdapter.IsSpellKnown(spellID, spellName) then
        return false
    end

    local start, duration = GetSpellCooldown(spellName)
    if start and start > 0 and duration > 0 then
        return false
    end

    return true
end

ns.APIAdapter.AdapterId = "mop.lua"
