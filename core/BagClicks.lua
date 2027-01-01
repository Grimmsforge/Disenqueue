local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- BagClicks.lua — Alt+Click on bag items to add or remove them
-- ═══════════════════════════════════════════════════════════════════════════════

local Core = ns.Core
if not Core then return end -- unsupported client, see Core.lua

local L = ns.L
local chat = ns.Chat
local queue = ns.queue
local parseItemID = ns.ParseItemID
local getContainerItemLink = ns.GetContainerItemLink
local isDisenchantCandidate = ns.IsDisenchantCandidate
local MODE_DISENCHANT = ns.MODE_DISENCHANT
local NOTIFY_WARNINGS = Core.NOTIFY_WARNINGS
local NOTIFY_QUEUE = Core.NOTIFY_QUEUE
local getHideKey = Core.getHideKey
local getItemMetadata = Core.getItemMetadata
local hiddenItems = Core.hiddenItems
local isItemInQueue = Core.isItemInQueue
local isProtected = Core.isProtected
local queueItem = Core.queueItem

-- ─── Bag Click Hooks ─────────────────────────────────────────────────────────

local function toggleQueueItem(bag, slot)
    local itemLink = getContainerItemLink(bag, slot)
    if not itemLink then return end

    local index = isItemInQueue(bag, slot)
    if index then
        local removed = table.remove(queue, index)
        Core.adjustProcessTotal(-1)
        if ns.isProcessing then ns.UpdateSecureButton() end
        chat(L("CORE_REMOVED_FROM_QUEUE", removed.itemName or "Unknown"), NOTIFY_QUEUE)
    else
        local info = getItemMetadata(itemLink)
        if not info then
            chat(L("CORE_ITEM_INFO_UNAVAILABLE"))
            return
        end
        local itemID = parseItemID(itemLink)
        if isProtected(itemID) then
            chat(L("CORE_ITEM_IS_PROTECTED", info.name), NOTIFY_WARNINGS)
            return
        end
        if not isDisenchantCandidate(itemLink, bag, slot, info) then
            chat(L("CORE_ITEM_NOT_ELIGIBLE", info.name), NOTIFY_WARNINGS)
            return
        end
        hiddenItems[getHideKey(bag, slot, itemLink)] = nil
        queueItem(queue, bag, slot, itemLink, MODE_DISENCHANT, info)
        Core.adjustProcessTotal(1)
        local qualityColor = ITEM_QUALITY_COLORS[info.quality]
        local colorStr = qualityColor and ("|cff%02x%02x%02x"):format(qualityColor.r * 255, qualityColor.g * 255, qualityColor.b * 255) or "|cffffffff"
        chat(L("CORE_ADDED_TO_QUEUE", colorStr, info.name), NOTIFY_QUEUE)
    end
    ns.FireCallback("QUEUE_UPDATED")

    if _G.WDQ_QueueFrame and not _G.WDQ_QueueFrame:IsShown() then
        _G.WDQ_QueueFrame:Show()
        DisenqueueDB.showUI = true
    end
end

function ns.HookBagClicks()
    local function hookModernBagButton(button)
        if not button or button.wdqHooked then return end
        if button.GetObjectType and button:GetObjectType() ~= "Button" then return end
        local name = button.GetName and button:GetName() or ""
        local parent = button.GetParent and button:GetParent()
        local parentName = parent and parent.GetName and parent:GetName() or ""
        local isBagButton = button.GetBagID
            or name:find("ContainerFrame", 1, true)
            or parentName:find("ContainerFrame", 1, true)
        if not isBagButton then return end

        if button.HookScript then
            button:HookScript("OnClick", function(self, mouseButton)
                if IsAltKeyDown() and mouseButton == "LeftButton" then
                    local bag = self.GetBagID and self:GetBagID() or (self:GetParent() and self:GetParent():GetID())
                    local slot = self.GetID and self:GetID()
                    if bag and slot then
                        toggleQueueItem(bag, slot)
                    end
                end
            end)
            button.wdqHooked = true
        end
    end

    local function hookFrameButtons(frame)
        if not frame or not frame.GetChildren then return end
        local children = { frame:GetChildren() }
        for _, child in ipairs(children) do
            hookModernBagButton(child)
        end
    end

    if ContainerFrameCombinedBags and ContainerFrameCombinedBags.Items then
        for _, itemButton in pairs(ContainerFrameCombinedBags.Items) do
            hookModernBagButton(itemButton)
        end
    end

    if EnumerateFrames then
        local frame = EnumerateFrames()
        while frame do
            hookModernBagButton(frame)
            frame = EnumerateFrames(frame)
        end
    else
        for i = 1, 13 do
            hookFrameButtons(_G["ContainerFrame" .. i])
        end
    end

    if EventRegistry then
        EventRegistry:RegisterCallback("ContainerFrame.OpenBag", function()
            C_Timer.After(0.05, function()
                if ContainerFrameCombinedBags and ContainerFrameCombinedBags.Items then
                    for _, itemButton in pairs(ContainerFrameCombinedBags.Items) do
                        hookModernBagButton(itemButton)
                    end
                end
                if EnumerateFrames then
                    local frame = EnumerateFrames()
                    while frame do
                        hookModernBagButton(frame)
                        frame = EnumerateFrames(frame)
                    end
                else
                    for i = 1, 13 do
                        hookFrameButtons(_G["ContainerFrame" .. i])
                    end
                end
            end)
        end)
    end
end
