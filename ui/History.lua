local _, ns = ...

-- History.lua - Session summary and recent processing results

local C = ns.C
local Theme = ns.Theme
local L = ns.L

local PANEL_WIDTH = 390
local PANEL_HEIGHT = 470
local TITLE_BAR_HEIGHT = 48
local STATS_HEIGHT = 72
local ROW_HEIGHT = 42
local VISIBLE_ROWS = 8

local panel
local rows = {}
local scrollOffset = 0

local RESULT_KEYS = {
    processed = "HISTORY_RESULT_PROCESSED",
    skipped = "HISTORY_RESULT_SKIPPED",
    failed = "HISTORY_RESULT_FAILED",
}

local MODE_KEYS = {
    [ns.MODE_DISENCHANT] = "HISTORY_MODE_DISENCHANT",
    [ns.MODE_PROSPECT] = "HISTORY_MODE_PROSPECT",
    [ns.MODE_MILL] = "HISTORY_MODE_MILL",
}

local RESULT_COLORS = {
    processed = C.success,
    skipped = C.warning,
    failed = C.danger,
}

local function createRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetHeight(ROW_HEIGHT)

    local divider = row:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("BOTTOMLEFT", 14, 0)
    divider:SetPoint("BOTTOMRIGHT", -14, 0)
    divider:SetColorTexture(C.divider.r, C.divider.g, C.divider.b, C.divider.a)

    local name = row:CreateFontString(nil, "OVERLAY")
    name:SetFontObject(ns.Font.Body)
    name:SetPoint("TOPLEFT", 14, -6)
    name:SetPoint("RIGHT", row, "RIGHT", -14, 0)
    name:SetJustifyH("LEFT")
    name:SetWordWrap(false)
    row._name = name

    local detail = row:CreateFontString(nil, "OVERLAY")
    detail:SetFontObject(ns.Font.SlotLabel)
    detail:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    detail:SetPoint("RIGHT", row, "RIGHT", -14, 0)
    detail:SetJustifyH("LEFT")
    detail:SetWordWrap(false)
    row._detail = detail

    row:Hide()
    return row
end

local function formatTimestamp(timestamp)
    if not timestamp or not date then return "-" end
    return date("%m/%d %H:%M", timestamp)
end

local function refresh()
    if not panel or not panel:IsShown() then return end

    local stats = ns.GetSessionStats()
    panel._stats:SetText(L(
        "HISTORY_SESSION_SUMMARY",
        stats.processed,
        stats.skipped,
        stats.failed
    ))
    panel._saved:SetText(L("HISTORY_SAVED_SUMMARY", stats.historyCount))

    local history = DisenqueueDB.history or {}
    local maxScroll = math.max(0, #history - VISIBLE_ROWS)
    scrollOffset = math.max(0, math.min(scrollOffset, maxScroll))

    for index = 1, VISIBLE_ROWS do
        local row = rows[index]
        local entry = history[index + scrollOffset]
        if entry then
            local result = entry.result or "skipped"
            local resultKey = RESULT_KEYS[result] or RESULT_KEYS.skipped
            local resultColor = RESULT_COLORS[result] or RESULT_COLORS.skipped
            local modeKey = MODE_KEYS[entry.mode] or MODE_KEYS[ns.MODE_DISENCHANT]
            row._name:SetText(entry.itemName or tostring(entry.itemID or "Unknown"))
            row._name:SetTextColor(resultColor.r, resultColor.g, resultColor.b)
            row._detail:SetText(L(
                "HISTORY_ROW_DETAIL",
                L(resultKey),
                L(modeKey),
                formatTimestamp(entry.timestamp)
            ))
            row:Show()
        else
            row:Hide()
        end
    end

    if panel._scrollHint then
        panel._scrollHint:SetShown(maxScroll > 0)
        if maxScroll > 0 then
            panel._scrollHint:SetText(L(
                "HISTORY_SCROLL_HINT",
                scrollOffset + 1,
                math.min(scrollOffset + VISIBLE_ROWS, #history),
                #history
            ))
        end
    end
end

local function createPanel()
    panel = CreateFrame("Frame", "WDQ_HistoryPanel", UIParent, "BackdropTemplate")
    panel:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:EnableMouseWheel(true)
    Theme.ApplyWindowBackdrop(panel)
    Theme.ApplyVioletCrown(panel)

    local mainFrame = _G.WDQ_QueueFrame
    if mainFrame then
        panel:SetPoint("TOPLEFT", mainFrame, "TOPRIGHT", 8, 0)
    else
        panel:SetPoint("CENTER", UIParent, "CENTER", 250, 0)
    end

    local titleBar = CreateFrame("Frame", nil, panel)
    titleBar:SetHeight(TITLE_BAR_HEIGHT)
    titleBar:SetPoint("TOPLEFT")
    titleBar:SetPoint("TOPRIGHT")

    local icon = titleBar:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("LEFT", 14, 0)
    icon:SetTexture("Interface\\AddOns\\Disenqueue\\icons\\scroll")
    icon:SetVertexColor(C.violetHi.r, C.violetHi.g, C.violetHi.b)

    local title = titleBar:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(ns.Font.Title)
    title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    title:SetText(L("HISTORY_TITLE"))

    local closeButton = Theme.CreateIconButton(
        titleBar,
        26,
        "Interface\\AddOns\\Disenqueue\\icons\\close",
        C.danger,
        L("HISTORY_CLOSE")
    )
    closeButton:SetPoint("RIGHT", titleBar, "RIGHT", -14, 0)
    closeButton:SetScript("OnClick", function() panel:Hide() end)

    local statsFrame = CreateFrame("Frame", nil, panel)
    statsFrame:SetHeight(STATS_HEIGHT)
    statsFrame:SetPoint("TOPLEFT", titleBar, "BOTTOMLEFT")
    statsFrame:SetPoint("TOPRIGHT", titleBar, "BOTTOMRIGHT")

    local stats = statsFrame:CreateFontString(nil, "OVERLAY")
    stats:SetFontObject(ns.Font.Body)
    stats:SetPoint("TOPLEFT", 14, -8)
    stats:SetTextColor(C.textHi.r, C.textHi.g, C.textHi.b)
    panel._stats = stats

    local saved = statsFrame:CreateFontString(nil, "OVERLAY")
    saved:SetFontObject(ns.Font.SlotLabel)
    saved:SetPoint("TOPLEFT", stats, "BOTTOMLEFT", 0, -6)
    saved:SetTextColor(C.textDim.r, C.textDim.g, C.textDim.b)
    panel._saved = saved

    local divider = statsFrame:CreateTexture(nil, "ARTWORK")
    divider:SetHeight(1)
    divider:SetPoint("BOTTOMLEFT", 14, 0)
    divider:SetPoint("BOTTOMRIGHT", -14, 0)
    divider:SetColorTexture(C.divider.r, C.divider.g, C.divider.b, C.divider.a)

    local list = CreateFrame("Frame", nil, panel)
    list:SetPoint("TOPLEFT", statsFrame, "BOTTOMLEFT")
    list:SetPoint("TOPRIGHT", statsFrame, "BOTTOMRIGHT")
    list:SetHeight(VISIBLE_ROWS * ROW_HEIGHT)
    panel._list = list

    for index = 1, VISIBLE_ROWS do
        local row = createRow(list)
        row:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -(index - 1) * ROW_HEIGHT)
        row:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, -(index - 1) * ROW_HEIGHT)
        rows[index] = row
    end

    local empty = list:CreateFontString(nil, "OVERLAY")
    empty:SetFontObject(ns.Font.BodyRegular)
    empty:SetPoint("CENTER")
    empty:SetText(L("HISTORY_EMPTY"))
    empty:SetTextColor(C.textMute.r, C.textMute.g, C.textMute.b)
    panel._empty = empty

    local hint = panel:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(ns.Font.SlotLabel)
    hint:SetPoint("BOTTOMLEFT", 14, 14)
    hint:SetTextColor(C.textGhost.r, C.textGhost.g, C.textGhost.b)
    panel._scrollHint = hint

    panel:SetScript("OnMouseWheel", function(_, delta)
        local historyCount = DisenqueueDB.history and #DisenqueueDB.history or 0
        local maxScroll = math.max(0, historyCount - VISIBLE_ROWS)
        scrollOffset = math.max(0, math.min(scrollOffset - delta, maxScroll))
        refresh()
    end)

    panel:SetScript("OnShow", function()
        scrollOffset = 0
        refresh()
    end)

    panel:Hide()
    return panel
end

function ns.ToggleHistoryPanel()
    if not panel then createPanel() end
    if panel:IsShown() then
        panel:Hide()
    else
        panel:Show()
    end
end

function ns.RefreshHistoryPanel()
    refresh()
end

ns.RegisterCallback("ADDON_LOADED", function()
    createPanel()
end)

ns.RegisterCallback("HISTORY_UPDATED", refresh)
ns.RegisterCallback("STATE_CHANGED", refresh)
