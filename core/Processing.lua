local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Processing.lua — Secure button, process key, and everything that happens during a run
-- ═══════════════════════════════════════════════════════════════════════════════

local Core = ns.Core
if not Core then return end -- unsupported client, see Core.lua

local L = ns.L
local chat = ns.Chat
local queue = ns.queue
local parseItemID = ns.ParseItemID
local getContainerItemLink = ns.GetContainerItemLink
local getProtectedItemIDs = ns.GetProtectedItemIDs
local isDisenchantCandidate = ns.IsDisenchantCandidate
local MODE_DISENCHANT = ns.MODE_DISENCHANT
local MODE_PROSPECT = ns.MODE_PROSPECT
local MODE_MILL = ns.MODE_MILL
local MIN_STACK_SIZE = Core.MIN_STACK_SIZE
local NOTIFY_PROCESS = Core.NOTIFY_PROCESS
local NOTIFY_WARNINGS = Core.NOTIFY_WARNINGS
local SPELL_IDS = Core.SPELL_IDS
local SPELL_NAMES = Core.SPELL_NAMES
local sessionStats = Core.sessionStats
local failStrikes = Core.failStrikes
local getContainerItemCount = Core.getContainerItemCount
local getItemInfo = Core.getItemInfo
local getSpellNameByID = Core.getSpellNameByID
local getSpellNameForMode = Core.getSpellNameForMode
local isProtected = Core.isProtected
local isRuntimeReady = Core.isRuntimeReady
local recordHistory = Core.recordHistory

local POST_CAST_COOLDOWN = 0.4
local MAX_FAIL_STRIKES = 2
local ATTEMPT_ERROR_WINDOW = 5      -- seconds a game error can be blamed on the last cast

local lastCastSucceeded = 0
local currentAttempt = nil          -- the one cast the secure button was last armed for
local equippedSnapshot = {}
local secureButtonClearPending = false
local processOnlyOne = false        -- set by /wdq next

-- ─── Secure Action Button ────────────────────────────────────────────────────

local secureBtn = CreateFrame("Button", "WDQ_SecureProcessButton", UIParent, "SecureActionButtonTemplate")
secureBtn:SetSize(1, 1)
secureBtn:SetPoint("TOPLEFT", UIParent, "TOPLEFT", -100, 100)
-- Only key-down clicks are registered, so act on them whatever the player's
-- "cast on key down" setting (ActionButtonUseKeyDown) is.
secureBtn:SetAttribute("useOnKeyDown", true)
secureBtn:RegisterForClicks("AnyDown")

-- Casts the spell, then targets the bag slot only if the game is waiting for an item
-- target. Unlike "/use bag slot", a failed cast can never equip or use the item.
-- Call with no arguments to disarm the button.
local function setSecureAction(spellName, bag, slot)
    secureBtn:SetAttribute("type", spellName and "spell" or nil)
    secureBtn:SetAttribute("spell", spellName)
    secureBtn:SetAttribute("target-bag", bag)
    secureBtn:SetAttribute("target-slot", slot)
end

local function clearSecureBtn()
    if InCombatLockdown() then
        secureButtonClearPending = true
        return false
    end
    secureButtonClearPending = false
    setSecureAction()
    return true
end

-- Spell readiness check delegated to version-specific adapter
local function isSpellReady(spellName, mode)
    local spellID = SPELL_IDS[mode or MODE_DISENCHANT]
    return ns.APIAdapter.IsSpellReady(spellID, spellName)
end

secureBtn:SetScript("PreClick", function(self)
    if InCombatLockdown() then
        return
    end
    if not ns.isProcessing or ns.isPaused or #queue == 0 then
        clearSecureBtn()
        return
    end
    if ns.isCasting then
        clearSecureBtn()
        return
    end
    if GetTime() - lastCastSucceeded < POST_CAST_COOLDOWN then
        clearSecureBtn()
        return
    end
    ClearCursor()
    if GetCursorInfo() then
        clearSecureBtn()
        return
    end
    if GetNumLootItems and GetNumLootItems() > 0 then
        clearSecureBtn()
        return
    end
    if LootFrame and LootFrame:IsShown() then
        clearSecureBtn()
        return
    end
    if SpellIsTargeting and SpellIsTargeting() then
        SpellStopTargeting()
        clearSecureBtn()
        return
    end
    local nextItem = queue[1]
    if not nextItem then
        clearSecureBtn()
        return
    end
    local spellName = getSpellNameForMode(nextItem.mode)
    if not spellName or spellName == "" then
        clearSecureBtn()
        chat(L("CORE_SPELL_RESOLVE_FAILED"), NOTIFY_WARNINGS)
        return
    end
    if not isSpellReady(spellName, nextItem.mode) then
        clearSecureBtn()
        return
    end
    local currentLink = getContainerItemLink(nextItem.bag, nextItem.slot)
    if not currentLink then
        clearSecureBtn()
        chat(L("CORE_SLOT_EMPTY_SKIP"), NOTIFY_WARNINGS)
        sessionStats.skipped = sessionStats.skipped + 1
        recordHistory(nextItem, "skipped")
        table.remove(queue, 1)
        C_Timer.After(0.1, function() ns.UpdateSecureButton(); ns.FireCallback("QUEUE_UPDATED") end)
        return
    end
    local currentID = parseItemID(currentLink)
    if currentID ~= nextItem.itemID then
        clearSecureBtn()
        chat(L("CORE_ITEM_CHANGED_SKIP"), NOTIFY_WARNINGS)
        sessionStats.skipped = sessionStats.skipped + 1
        recordHistory(nextItem, "skipped")
        table.remove(queue, 1)
        C_Timer.After(0.1, function() ns.UpdateSecureButton(); ns.FireCallback("QUEUE_UPDATED") end)
        return
    end
    if nextItem.mode == MODE_DISENCHANT then
        if not isDisenchantCandidate(currentLink, nextItem.bag, nextItem.slot) then
            clearSecureBtn()
            chat(L("CORE_ITEM_INVALID_SKIP"), NOTIFY_WARNINGS)
            sessionStats.skipped = sessionStats.skipped + 1
            recordHistory(nextItem, "skipped")
            table.remove(queue, 1)
            C_Timer.After(0.1, function() ns.UpdateSecureButton(); ns.FireCallback("QUEUE_UPDATED") end)
            return
        end
    end
    setSecureAction(spellName, nextItem.bag, nextItem.slot)
    currentAttempt = { entry = nextItem, time = GetTime() }
end)

secureBtn:SetScript("PostClick", function(self)
    if not InCombatLockdown() then
        clearSecureBtn()
    end
end)

function ns.UpdateSecureButton()
    if InCombatLockdown() then return end
    if ns.isProcessing and #queue == 0 then
        -- Every item left was skipped or removed: hand the process key back.
        ns.StopProcessing()
        return
    end
    if not ns.isProcessing or ns.isPaused then
        clearSecureBtn()
        return
    end
    local nextItem = queue[1]
    if not nextItem then
        clearSecureBtn()
        return
    end
    local currentLink = getContainerItemLink(nextItem.bag, nextItem.slot)
    if not currentLink then
        table.remove(queue, 1)
        sessionStats.skipped = sessionStats.skipped + 1
        recordHistory(nextItem, "skipped")
        chat(L("CORE_QUEUED_SLOT_EMPTY"), NOTIFY_WARNINGS)
        ns.FireCallback("QUEUE_UPDATED")
        ns.UpdateSecureButton()
        return
    end
    local currentID = parseItemID(currentLink)
    if currentID ~= nextItem.itemID then
        table.remove(queue, 1)
        sessionStats.skipped = sessionStats.skipped + 1
        recordHistory(nextItem, "skipped")
        chat(L("CORE_QUEUED_ITEM_CHANGED"), NOTIFY_WARNINGS)
        ns.FireCallback("QUEUE_UPDATED")
        ns.UpdateSecureButton()
        return
    end
    local spellName = getSpellNameForMode(nextItem.mode)
    if not spellName or spellName == "" then
        clearSecureBtn()
        chat(L("CORE_SPELL_RESOLVE_FAILED"), NOTIFY_WARNINGS)
        return
    end
    setSecureAction(spellName, nextItem.bag, nextItem.slot)
end

-- ─── Key Binding ─────────────────────────────────────────────────────────────

local function bindProcessKey()
    if InCombatLockdown() or ns.isPaused or not ns.isProcessing then return end
    local owner = _G.WDQ_QueueFrame or secureBtn
    local key = DisenqueueDB.processKey or "SCROLLWHEEL"
    ClearOverrideBindings(owner)
    if key == "SCROLLWHEEL" then
        SetOverrideBindingClick(owner, true, "MOUSEWHEELUP", "WDQ_SecureProcessButton")
        SetOverrideBindingClick(owner, true, "MOUSEWHEELDOWN", "WDQ_SecureProcessButton")
    else
        SetOverrideBindingClick(owner, true, key, "WDQ_SecureProcessButton")
    end
end
ns.BindProcessKey = bindProcessKey

local function unbindProcessKey()
    if InCombatLockdown() then return end
    local owner = _G.WDQ_QueueFrame or secureBtn
    ClearOverrideBindings(owner)
end
ns.UnbindProcessKey = unbindProcessKey

-- ─── Progress Tracking ───────────────────────────────────────────────────────

local processTotal = 0          -- items in this run, including ones added along the way
local processStartTime = 0      -- moved forward by any time spent paused
local pausedAt = nil

function ns.GetProgress()
    local done = math.max(processTotal - #queue, 0)
    local eta = 0
    if done > 0 and #queue > 0 then
        local elapsed = (pausedAt or GetTime()) - processStartTime
        eta = elapsed / done * #queue
    end
    return { done = done, total = processTotal, etaSeconds = eta }
end

-- ─── Processing Control ──────────────────────────────────────────────────────

-- onlyOne stops the run after a single successful cast.
function ns.StartProcessing(onlyOne)
    if not isRuntimeReady() then return end

    if #queue == 0 then
        chat(L("CORE_NOTHING_IN_QUEUE"), NOTIFY_PROCESS)
        return
    end
    if InCombatLockdown() then
        chat(L("CORE_CANNOT_START_COMBAT"), NOTIFY_WARNINGS)
        return
    end

    -- Check that the player knows the required profession spells
    local missingModes = {}
    local checked = {}
    for _, entry in ipairs(queue) do
        local mode = entry.mode or MODE_DISENCHANT
        if not checked[mode] then
            checked[mode] = true
            local spellID = SPELL_IDS[mode]
            local spellName = getSpellNameForMode(mode)
            if spellID and not ns.APIAdapter.IsSpellKnown(spellID, spellName) then
                missingModes[#missingModes + 1] = getSpellNameForMode(mode) or mode
            end
        end
    end
    if #missingModes > 0 then
        chat(L("CORE_CANNOT_START_MISSING", table.concat(missingModes, ", ")), NOTIFY_WARNINGS)
        return
    end

    ns.isProcessing = true
    ns.isPaused = false
    ns.PauseReason = nil
    processOnlyOne = onlyOne == true
    processTotal = #queue
    processStartTime = GetTime()
    pausedAt = nil
    lastCastSucceeded = 0
    sessionStats.processed = 0
    sessionStats.skipped = 0
    sessionStats.failed = 0
    sessionStats.startedAt = GetTime()
    sessionStats.lastMode = nil
    wipe(equippedSnapshot)
    for slot = 1, 19 do
        local link = GetInventoryItemLink("player", slot)
        if link then
            equippedSnapshot[slot] = parseItemID(link)
        end
    end
    if processOnlyOne then
        chat(L("CORE_NEXT_READY", queue[1].itemName or "Unknown"), NOTIFY_PROCESS)
    else
        chat(L("CORE_PROCESSING_STARTED", #queue), NOTIFY_PROCESS)
    end
    ns.UpdateSecureButton()
    bindProcessKey()
    ns.FireCallback("STATE_CHANGED")
end

function ns.StopProcessing()
    ns.isProcessing = false
    ns.isPaused = false
    ns.PauseReason = nil
    unbindProcessKey()
    clearSecureBtn()
    chat(L("CORE_PROCESSING_STOPPED"), NOTIFY_PROCESS)
    ns.FireCallback("STATE_CHANGED")
end

local function advanceQueue()
    if not ns.isProcessing then return end
    if #queue == 0 then return end

    local entry = queue[1]
    local mode = entry and entry.mode or MODE_DISENCHANT

    if entry and entry.itemID then
        failStrikes[tostring(entry.itemID)] = nil
    end

    if mode == MODE_PROSPECT or mode == MODE_MILL then
        local remaining = getContainerItemCount(entry.bag, entry.slot)
        if remaining >= MIN_STACK_SIZE then
            local modeLabel = (mode == MODE_PROSPECT) and "Prospected" or "Milled"
            sessionStats.processed = sessionStats.processed + 1
            sessionStats.lastMode = mode
            recordHistory(entry, "processed")
            chat(L("CORE_MODE_ACTION_REMAINING", modeLabel, entry.itemName or "Unknown", remaining), NOTIFY_PROCESS)
            if processOnlyOne then
                ns.StopProcessing()
            elseif not InCombatLockdown() then
                ns.UpdateSecureButton()
                ns.FireCallback("QUEUE_UPDATED")
            end
            return
        end
        local modeLabel = (mode == MODE_PROSPECT) and "Prospected" or "Milled"
        sessionStats.processed = sessionStats.processed + 1
        sessionStats.lastMode = mode
        recordHistory(entry, "processed")
        table.remove(queue, 1)
        chat(L("CORE_MODE_ACTION_DEPLETED", modeLabel, entry.itemName or "Unknown"), NOTIFY_PROCESS)
    else
        sessionStats.processed = sessionStats.processed + 1
        sessionStats.lastMode = mode
        recordHistory(entry, "processed")
        table.remove(queue, 1)
        chat(L("CORE_DISENCHANTED", entry.itemName or "Unknown"), NOTIFY_PROCESS)
    end

    if #queue == 0 then
        ns.isProcessing = false
        unbindProcessKey()
        clearSecureBtn()
        chat(L("CORE_QUEUE_COMPLETE"), NOTIFY_PROCESS)
        ns.FireCallback("STATE_CHANGED")
        return
    end

    if processOnlyOne then
        ns.StopProcessing()
    elseif not InCombatLockdown() then
        ns.UpdateSecureButton()
        ns.FireCallback("QUEUE_UPDATED")
    end
end

-- ─── Cast Failure Handling ───────────────────────────────────────────────────

-- Errors that mean the game will never accept this item. Anything else (skill too low,
-- moving, looting, full bags) can succeed later and must not lock the item.
local REJECTION_STRINGS = {
    [MODE_DISENCHANT] = { "SPELL_FAILED_CANT_BE_DISENCHANTED", "ERR_CANT_BE_DISENCHANTED" },
    [MODE_PROSPECT] = { "SPELL_FAILED_CANT_BE_PROSPECTED" },
    [MODE_MILL] = { "SPELL_FAILED_CANT_BE_MILLED" },
}

local function isRejectionMessage(mode, message)
    for _, globalName in ipairs(REJECTION_STRINGS[mode] or {}) do
        local text = _G[globalName]
        if text and message == text then return true end
    end
    return false
end

local function removeFailedEntry(entry)
    failStrikes[tostring(entry.itemID or 0)] = nil
    for index, queued in ipairs(queue) do
        if queued == entry then
            table.remove(queue, index)
            break
        end
    end
    C_Timer.After(0.1, function()
        if ns.isProcessing and #queue == 0 then
            ns.StopProcessing()
        else
            ns.UpdateSecureButton()
        end
        ns.FireCallback("QUEUE_UPDATED")
    end)
end

local function recordFailure(attempt)
    if attempt.failed then return end
    attempt.failed = true
    sessionStats.failed = sessionStats.failed + 1
    recordHistory(attempt.entry, "failed")
end

-- The game refused the item itself: lock it so it is never queued again.
local function handleItemRejected(message)
    local attempt = currentAttempt
    if not ns.isProcessing or not attempt then return end
    if GetTime() - attempt.time > ATTEMPT_ERROR_WINDOW then return end
    local entry = attempt.entry
    if not isRejectionMessage(entry.mode, message) then return end

    currentAttempt = nil
    chat(L("CORE_SERVER_REJECTED", entry.itemName or "Unknown"), NOTIFY_WARNINGS)
    recordFailure(attempt)
    if entry.itemID and not isProtected(entry.itemID) then
        getProtectedItemIDs()[entry.itemID] = { name = entry.itemName or tostring(entry.itemID), autoProtected = true }
        chat(L("CORE_AUTO_PROTECTED", entry.itemID, entry.itemName or "Unknown"), NOTIFY_WARNINGS)
        ns.FireCallback("LOCKED_UPDATED")
    end
    removeFailedEntry(entry)
end

-- The cast failed for some other reason: at most one strike per cast, none if it was
-- under way and got interrupted. Strikes only skip the item until the next scan.
local function handleCastFailed()
    local attempt = currentAttempt
    if not ns.isProcessing or not attempt then return end
    if attempt.failed or attempt.started then return end
    recordFailure(attempt)

    local entry = attempt.entry
    local strikeKey = tostring(entry.itemID or 0)
    local strikes = (failStrikes[strikeKey] or 0) + 1
    failStrikes[strikeKey] = strikes
    if strikes >= MAX_FAIL_STRIKES then
        chat(L("CORE_AUTO_SKIPPING", entry.itemName or "Unknown", strikes), NOTIFY_WARNINGS)
        removeFailedEntry(entry)
    else
        chat(L("CORE_CAST_FAILED_RETRY", strikes, MAX_FAIL_STRIKES), NOTIFY_WARNINGS)
    end
end

-- ─── Combat ──────────────────────────────────────────────────────────────────

-- Runs on PLAYER_REGEN_DISABLED. Lockdown starts after that event, so this is the last
-- chance to hand the process key back and disarm the button before combat.
local function pauseForCombat()
    if not ns.isProcessing then return end
    clearSecureBtn()
    unbindProcessKey()
    if ns.isPaused then return end
    ns.isPaused = true
    ns.PauseReason = "combat"
    pausedAt = GetTime()
    chat(L("CORE_PROCESSING_PAUSED_COMBAT"), NOTIFY_WARNINGS)
    ns.FireCallback("STATE_CHANGED")
end

local function resumeAfterCombat()
    if secureButtonClearPending or not ns.isProcessing then
        clearSecureBtn()
    end
    if not ns.isProcessing then
        unbindProcessKey()
        return
    end
    if not ns.isPaused or ns.PauseReason ~= "combat" then return end

    ns.isPaused = false
    ns.PauseReason = nil
    if pausedAt then
        processStartTime = processStartTime + (GetTime() - pausedAt)
        pausedAt = nil
    end
    ns.UpdateSecureButton() -- ends the run if nothing is left
    if ns.isProcessing then
        bindProcessKey()
        chat(L("CORE_PROCESSING_RESUMED"), NOTIFY_PROCESS)
        ns.FireCallback("STATE_CHANGED")
    end
end

-- ─── Equipment Safety ────────────────────────────────────────────────────────

-- Global strings holding each slot's localized name, by slot ID.
local SLOT_NAME_GLOBALS = {
    "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "SHIRTSLOT", "CHESTSLOT", "WAISTSLOT", "LEGSSLOT",
    "FEETSLOT", "WRISTSLOT", "HANDSSLOT", "FINGER0SLOT", "FINGER1SLOT", "TRINKET0SLOT",
    "TRINKET1SLOT", "BACKSLOT", "MAINHANDSLOT", "SECONDARYHANDSLOT", "RANGEDSLOT", "TABARDSLOT",
}

local function handleEquipmentChanged(slot)
    if not ns.isProcessing then return end
    local currentLink = GetInventoryItemLink("player", slot)
    if (currentLink and parseItemID(currentLink)) == equippedSnapshot[slot] then return end

    local slotName = _G[SLOT_NAME_GLOBALS[slot] or ""] or ("Slot " .. slot)
    local itemName = currentLink and (getItemInfo(currentLink) or currentLink) or "empty"
    chat(L("CORE_EQUIPMENT_CHANGED", tostring(slotName), tostring(itemName)), NOTIFY_WARNINGS)
    chat(L("CORE_EQUIPMENT_HALTED"), NOTIFY_WARNINGS)
    ns.StopProcessing()
end

-- ─── Cast Tracking ───────────────────────────────────────────────────────────

local function isTrackedSpell(spellID)
    for _, trackedID in pairs(SPELL_IDS) do
        if spellID == trackedID then return true end
    end
    if not ns.isProcessing then return false end
    local name = getSpellNameByID(spellID)
    if not name then return false end
    for modeKey in pairs(SPELL_NAMES) do
        local tracked = getSpellNameForMode(modeKey)
        if name == tracked then return true end
    end
    return false
end

local function handleCastEvent(event, spellID)
    if not isTrackedSpell(spellID) then return end

    if event == "UNIT_SPELLCAST_START" then
        if currentAttempt then currentAttempt.started = true end
        local _, _, _, startMS, endMS = UnitCastingInfo("player")
        if startMS and endMS then
            ns.castStartTime = startMS / 1000
            ns.castEndTime = endMS / 1000
            ns.isCasting = true
            ns.FireCallback("CAST_START")
        end
        return
    end

    ns.isCasting = false
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        lastCastSucceeded = GetTime()
        currentAttempt = nil
    end
    ns.FireCallback("CAST_STOP")

    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        advanceQueue()
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" then
        -- Covers a FAILED that follows the interruption of the same cast.
        if currentAttempt then currentAttempt.started = true end
    elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_FAILED_QUIET" then
        handleCastFailed()
    end
end

-- Keeps the progress count right when items join or leave the queue by hand mid-run.
local function adjustProcessTotal(change)
    if ns.isProcessing then processTotal = processTotal + change end
end

-- ─── Shared with the other core files ────────────────────────────────────────

Core.pauseForCombat = pauseForCombat
Core.resumeAfterCombat = resumeAfterCombat
Core.handleEquipmentChanged = handleEquipmentChanged
Core.handleItemRejected = handleItemRejected
Core.handleCastEvent = handleCastEvent
Core.adjustProcessTotal = adjustProcessTotal
