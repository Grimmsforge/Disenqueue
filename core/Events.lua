local ADDON_NAME, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Events.lua — Passes game events to the other core files. Loads last of them
-- ═══════════════════════════════════════════════════════════════════════════════

local Core = ns.Core
if not Core then return end -- unsupported client, see Core.lua

local L = ns.L
local chat = ns.Chat
local NOTIFY_WARNINGS = Core.NOTIFY_WARNINGS
local blockRuntime = Core.blockRuntime

local eventFrame = CreateFrame("Frame")

local CAST_EVENTS = {
    "UNIT_SPELLCAST_START",
    "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_FAILED_QUIET",
    "UNIT_SPELLCAST_INTERRUPTED",
}

local handlers = {}

function handlers.ADDON_LOADED(loadedName)
    if loadedName ~= ADDON_NAME then return end
    ns.NormalizeDB()

    local expectedAdapter = ns.GetExpectedAdapterFile and ns.GetExpectedAdapterFile() or nil
    local adapterReady, adapterErr = true, nil
    if ns.APIAdapter and ns.APIAdapter.Validate then
        adapterReady, adapterErr = ns.APIAdapter.Validate(expectedAdapter)
    end

    if not adapterReady then
        local flavorLabel = (ns.Flavor and ns.Flavor.id) or "unknown"
        blockRuntime("Processing disabled: " .. tostring(adapterErr))
        chat(L("CORE_LOADED_SAFE", ns.ADDON_VERSION, flavorLabel), NOTIFY_WARNINGS)
        return
    end

    ns.HookBagClicks()
    ns.FireCallback("ADDON_LOADED")
    local flavorLabel = (ns.Flavor and ns.Flavor.id) or "unknown"
    chat(L("CORE_LOADED", ns.ADDON_VERSION, flavorLabel))
end

function handlers.BAG_UPDATE_DELAYED()
    ns.ReconcileQueue()
    if ns.isProcessing and not ns.isPaused and not InCombatLockdown() then
        ns.UpdateSecureButton()
    end
    Core.scheduleQueueRefresh()
end

function handlers.UI_ERROR_MESSAGE(_, message)
    Core.handleItemRejected(message)
end

handlers.ITEM_DATA_LOAD_RESULT = Core.handleItemData
handlers.PLAYER_REGEN_DISABLED = Core.pauseForCombat
handlers.PLAYER_REGEN_ENABLED = Core.resumeAfterCombat
handlers.PLAYER_EQUIPMENT_CHANGED = Core.handleEquipmentChanged

for _, event in ipairs(CAST_EVENTS) do
    handlers[event] = function(unit, _, spellID)
        if unit == "player" then Core.handleCastEvent(event, spellID) end
    end
end

for event in pairs(handlers) do
    eventFrame:RegisterEvent(event)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    handlers[event](...)
end)
