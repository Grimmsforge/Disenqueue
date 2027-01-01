local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Commands.lua — The /wdq slash command
-- ═══════════════════════════════════════════════════════════════════════════════

local Core = ns.Core
if not Core then return end -- unsupported client, see Core.lua

local L = ns.L
local chat = ns.Chat
local queue = ns.queue
local parseItemID = ns.ParseItemID
local getProtectedItemIDs = ns.GetProtectedItemIDs
local NOTIFY_WARNINGS = Core.NOTIFY_WARNINGS
local NOTIFY_QUEUE = Core.NOTIFY_QUEUE

-- ─── Slash Commands ──────────────────────────────────────────────────────────

local function listQueue()
    if #queue == 0 then
        chat(L("CORE_LIST_EMPTY"))
        return
    end
    chat(L("CORE_LIST_HEADER", #queue))
    for index, entry in ipairs(queue) do
        chat(L("CORE_LIST_ENTRY", index, entry.itemName or L("CORE_UNKNOWN_ITEM")))
    end
end

local function parseProtectArgument(raw)
    if not raw or raw == "" then return nil end
    local itemID = tonumber(raw)
    if itemID then return itemID end
    return parseItemID(raw)
end

local function handleProtectCommand(action, arg)
    if action == "list" then
        local count = 0
        for _ in pairs(getProtectedItemIDs()) do count = count + 1 end
        if count == 0 then
            chat(L("CORE_PROTECTED_NONE"))
            return
        end
        chat(L("CORE_PROTECTED_HEADER", count))
        for itemID in pairs(getProtectedItemIDs()) do
            chat(tostring(itemID))
        end
        return
    end
    local itemID = parseProtectArgument(arg)
    if not itemID then
        chat(L("CORE_PROTECT_USAGE"))
        return
    end
    if action == "add" then
        getProtectedItemIDs()[itemID] = { name = tostring(itemID) }
        chat(L("CORE_PROTECTED_ADDED", itemID))
        ns.FireCallback("LOCKED_UPDATED")
        return
    end
    if action == "remove" then
        getProtectedItemIDs()[itemID] = nil
        chat(L("CORE_PROTECTED_REMOVED", itemID))
        ns.FireCallback("LOCKED_UPDATED")
        return
    end
    chat(L("CORE_PROTECT_USAGE_SHORT"))
end

local function setQualityRange(minQ, maxQ)
    local minQuality = tonumber(minQ)
    local maxQuality = tonumber(maxQ)
    if not minQuality or not maxQuality then
        chat(L("CORE_QUALITY_USAGE"))
        return
    end
    if minQuality < 0 or maxQuality > 6 or minQuality > maxQuality then
        chat(L("CORE_QUALITY_INVALID"))
        return
    end
    DisenqueueDB.minQuality = minQuality
    DisenqueueDB.maxQuality = maxQuality
    chat(L("CORE_QUALITY_SET", minQuality, maxQuality))
end

local function listSessionStats()
    local stats = ns.GetSessionStats()
    chat(L("CORE_STATS_SUMMARY", stats.processed, stats.skipped, stats.failed))
    chat(L("CORE_STATS_HISTORY", stats.historyCount))
end

local function handlePresetCommand(action, name)
    action = (action or ""):lower()
    name = name and name:match("^%s*(.-)%s*$")

    if action == "list" then
        local names = ns.ListPresets()
        if #names == 0 then
            chat(L("CORE_PRESET_NONE"))
            return
        end
        chat(L("CORE_PRESET_LIST"))
        for _, presetName in ipairs(names) do chat("- " .. presetName) end
        return
    end
    if action == "save" then
        local ok, message = ns.SavePreset(name)
        chat(message, ok and NOTIFY_QUEUE or NOTIFY_WARNINGS)
        return
    end
    if action == "load" then
        local ok, message = ns.LoadPreset(name)
        chat(message, ok and NOTIFY_QUEUE or NOTIFY_WARNINGS)
        return
    end
    if action == "delete" then
        local ok, message = ns.DeletePreset(name)
        chat(message, ok and NOTIFY_QUEUE or NOTIFY_WARNINGS)
        return
    end
    if action == "export" then
        local exportStr, message = ns.ExportSettings(name)
        if not exportStr then
            chat(message, NOTIFY_WARNINGS)
            return
        end
        ns.FireCallback("SHOW_EXPORT", exportStr, nil, L("EXPORT_PRESET_TITLE"), "settings")
        return
    end
    if action == "import" then
        ns.FireCallback("SHOW_IMPORT", "settings")
        return
    end
    chat(L("CORE_PRESET_USAGE"))
end

SLASH_DISENQUEUE1 = "/wdq"
SlashCmdList.DISENQUEUE = function(input)
    local command, rest = input:match("^(%S*)%s*(.-)$")
    command = (command or ""):lower()

    if command == "" or command == "help" then
        chat(L("CORE_HELP_BUILD"))
        chat(L("CORE_HELP_START"))
        chat(L("CORE_HELP_STOP"))
        chat(L("CORE_HELP_NEXT"))
        chat(L("CORE_HELP_LIST"))
        chat(L("CORE_HELP_CLEAR"))
        chat(L("CORE_HELP_UNHIDE"))
        chat(L("CORE_HELP_QUALITY"))
        chat(L("CORE_HELP_PROTECT"))
        chat(L("CORE_HELP_PRESET"))
        chat(L("CORE_HELP_STATS"))
        chat(L("CORE_HELP_UI"))
        return
    end

    if command == "build" then ns.RebuildQueue(); return end
    if command == "start" then ns.StartProcessing(); return end
    if command == "stop" then ns.StopProcessing(); return end

    if command == "next" then
        -- A command cannot cast for the player, so this readies the process key for one item.
        if ns.isProcessing then
            chat(L("CORE_NEXT_ALREADY_RUNNING"))
        else
            ns.StartProcessing(true)
        end
        return
    end

    if command == "list" then listQueue(); return end
    if command == "clear" then ns.ClearQueue(); return end
    if command == "stats" then listSessionStats(); return end
    if command == "unhide" then ns.UnhideAll(); return end

    if command == "quality" then
        local minQ, maxQ = rest:match("^(%S+)%s+(%S+)$")
        setQualityRange(minQ, maxQ)
        return
    end

    if command == "protect" then
        local action, arg = rest:match("^(%S+)%s*(.-)$")
        handleProtectCommand((action or ""):lower(), arg)
        return
    end

    if command == "preset" then
        local action, name = rest:match("^(%S+)%s*(.-)$")
        handlePresetCommand(action, name)
        return
    end

    if command == "ui" or command == "show" or command == "hide" then
        local queueFrame = _G.WDQ_QueueFrame
        if queueFrame then
            if command == "hide" then
                queueFrame:Hide()
                DisenqueueDB.showUI = false
                chat(L("CORE_UI_HIDDEN"))
            elseif command == "show" or not queueFrame:IsShown() then
                queueFrame:Show()
                DisenqueueDB.showUI = true
                chat(L("CORE_UI_SHOWN"))
            else
                queueFrame:Hide()
                DisenqueueDB.showUI = false
                chat(L("CORE_UI_HIDDEN"))
            end
        end
        return
    end

    chat(L("CORE_UNKNOWN_COMMAND"))
end
