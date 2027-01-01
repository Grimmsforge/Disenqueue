local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- adapters/retail.lua — Retail (12.x+) API implementation
-- ═══════════════════════════════════════════════════════════════════════════════

-- Only load this adapter for Retail flavor
if not (ns.IsFlavor and ns.IsFlavor("retail")) then
    return
end

-- Container APIs (all C_Container namespace in Retail)
-- Includes the reagent bag, which follows the normal bags.
function ns.APIAdapter.GetLastBagIndex()
    return _G.NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5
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

function ns.APIAdapter.RequestItemData(itemID)
    if itemID and C_Item and C_Item.RequestLoadItemDataByID then
        C_Item.RequestLoadItemDataByID(itemID)
    end
end

-- Item APIs (modern C_Item and C_TooltipInfo)
-- The GetItemInfo/GetItemIcon globals were removed from Retail in 12.1.5.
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

function ns.APIAdapter.IsItemBound(bag, slot)
    if not C_Item or not C_Item.IsBound or not ItemLocation then return false end
    if not bag or not slot then return false end
    local itemLocation = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if itemLocation and itemLocation:IsValid() then
        return C_Item.IsBound(itemLocation)
    end
    return false
end

function ns.APIAdapter.IsItemRefundable(bag, slot)
    if not C_Item or not C_Item.CanBeRefunded or not ItemLocation then return false end
    if not bag or not slot then return false end
    local itemLocation = ItemLocation:CreateFromBagAndSlot(bag, slot)
    if itemLocation and itemLocation:IsValid() then
        return C_Item.CanBeRefunded(itemLocation)
    end
    return false
end

function ns.APIAdapter.HasCannotDisenchantLine(bag, slot)
    if not C_TooltipInfo or not C_TooltipInfo.GetBagItem or not bag or not slot then return false end

    -- Try modern tooltip API first
    local data = C_TooltipInfo.GetBagItem(bag, slot)
    if data and data.lines then
        for _, line in ipairs(data.lines) do
            if line.type and line.type == 41 and line.leftText
                and line.leftText:find("[Dd]isenchant") then
                return true
            end
            if line.leftText then
                local text = line.leftText
                if text == (_G.ITEM_DISENCHANT_NOT_DISENCHANTABLE or "")
                    or text == (_G.ERR_CANT_BE_DISENCHANTED or "")
                    or text == "Cannot be disenchanted"
                    or text == "Item cannot be disenchanted" then
                    return true
                end
                if line.leftColor and line.leftColor.r and line.leftColor.r > 0.9
                    and line.leftColor.g < 0.2 and line.leftColor.b < 0.2 then
                    if text:find("[Dd]isenchant") then
                        return true
                    end
                end
            end
        end
    end
    return false
end

function ns.APIAdapter.IsAppearanceCollected(itemLink)
    if not C_TransmogCollection or not itemLink then return nil end

    if C_TransmogCollection.PlayerHasTransmogByItemInfo then
        local ok, collected = pcall(C_TransmogCollection.PlayerHasTransmogByItemInfo, itemLink)
        if ok and type(collected) == "boolean" then
            return collected
        end
    end

    return nil
end

-- Spell APIs (all C_Spell namespace in Retail)
function ns.APIAdapter.GetSpellName(spellID, fallbackName)
    if spellID and C_Spell then
        if C_Spell.GetSpellInfo then
            local info = C_Spell.GetSpellInfo(spellID)
            if type(info) == "table" and info.name and info.name ~= "" then
                return info.name
            end
        end
        if C_Spell.GetSpellName then
            local name = C_Spell.GetSpellName(spellID)
            if name and name ~= "" then
                return name
            end
        end
    end
    return fallbackName
end

function ns.APIAdapter.IsSpellKnown(spellID)
    if not spellID or not C_SpellBook or not C_SpellBook.IsSpellKnown then
        return false
    end
    return C_SpellBook.IsSpellKnown(spellID) == true
end

function ns.APIAdapter.IsSpellReady(spellID, spellName)
    if UnitCastingInfo("player") or UnitChannelInfo("player") then
        return false
    end

    if not spellID or not C_Spell or not C_Spell.IsSpellUsable then
        return false
    end

    if not ns.APIAdapter.IsSpellKnown(spellID, spellName) then
        return false
    end

    if not C_Spell.IsSpellUsable(spellID) then
        return false
    end

    local cdInfo = C_Spell.GetSpellCooldown(spellID)
    if cdInfo and cdInfo.startTime and cdInfo.startTime > 0 and cdInfo.duration > 0 then
        return false
    end

    return true
end

ns.APIAdapter.AdapterId = "retail.lua"
