local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Settings.lua — Blizzard Settings API registration
-- ═══════════════════════════════════════════════════════════════════════════════

local DEFAULT_MIN_QUALITY = 2
local DEFAULT_MAX_QUALITY = 4
local DEFAULT_MIN_ITEM_LEVEL = 0
local DEFAULT_MAX_ITEM_LEVEL = 0
local L = ns.L

local PROCESS_KEY_OPTIONS = {
    { value = "SCROLLWHEEL", label = L("SETTINGS_PROCESS_KEY_SCROLL") },
    { value = "ENTER",       label = L("SETTINGS_PROCESS_KEY_ENTER") },
    { value = "SPACE",       label = L("SETTINGS_PROCESS_KEY_SPACE") },
    { value = "F",           label = "F" },
    { value = "E",           label = "E" },
    { value = "R",           label = "R" },
}

local function registerSettings()
    if not (ns.HasCapability and ns.HasCapability("modernSettingsAPI")) then
        ns.Chat(L("SETTINGS_UNAVAILABLE"))
        return
    end

    local category, layout = Settings.RegisterVerticalLayoutCategory(L("SETTINGS_CATEGORY_TITLE"))
    _G.WDQ_SettingsCategory = category

    local function applyFilterChanges()
        if ns.isProcessing then
            ns.StopProcessing()
        end
        ns.RebuildQueue()
    end

    -- Section: General
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L("SETTINGS_SECTION_GENERAL")))

    -- Process Key dropdown
    do
        local name = L("SETTINGS_PROCESS_KEY")
        local variable = "DisenqueueProcessKey"
        local defaultValue = "SCROLLWHEEL"

        local function GetValue()
            return DisenqueueDB.processKey or defaultValue
        end

        local function SetValue(value)
            DisenqueueDB.processKey = value
            if ns.isProcessing and not InCombatLockdown() then
                ns.BindProcessKey()
            end
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)

        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            for _, opt in ipairs(PROCESS_KEY_OPTIONS) do
                container:Add(opt.value, opt.label)
            end
            return container:GetData()
        end

        Settings.CreateDropdown(category, setting, GetOptions, L("SETTINGS_PROCESS_KEY_HELP"))
    end

    -- Min Quality dropdown
    do
        local name = L("SETTINGS_MIN_QUALITY")
        local variable = "DisenqueueMinQuality"
        local defaultValue = DEFAULT_MIN_QUALITY

        local function GetValue()
            return DisenqueueDB.minQuality or defaultValue
        end

        local function SetValue(value)
            DisenqueueDB.minQuality = math.max(0, math.min(value, DisenqueueDB.maxQuality or DEFAULT_MAX_QUALITY))
            applyFilterChanges()
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)

        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add(0, L("SETTINGS_QUALITY_POOR"))
            container:Add(1, L("SETTINGS_QUALITY_COMMON"))
            container:Add(2, L("SETTINGS_QUALITY_UNCOMMON"))
            container:Add(3, L("SETTINGS_QUALITY_RARE"))
            container:Add(4, L("SETTINGS_QUALITY_EPIC"))
            container:Add(5, L("SETTINGS_QUALITY_LEGENDARY"))
            container:Add(6, L("SETTINGS_QUALITY_ARTIFACT"))
            return container:GetData()
        end

        Settings.CreateDropdown(category, setting, GetOptions, L("SETTINGS_MIN_QUALITY_HELP"))
    end

    -- Max Quality dropdown
    do
        local name = L("SETTINGS_MAX_QUALITY")
        local variable = "DisenqueueMaxQuality"
        local defaultValue = DEFAULT_MAX_QUALITY

        local function GetValue()
            return DisenqueueDB.maxQuality or defaultValue
        end

        local function SetValue(value)
            DisenqueueDB.maxQuality = math.max(DisenqueueDB.minQuality or DEFAULT_MIN_QUALITY, math.min(value, 6))
            applyFilterChanges()
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)

        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add(0, L("SETTINGS_QUALITY_POOR"))
            container:Add(1, L("SETTINGS_QUALITY_COMMON"))
            container:Add(2, L("SETTINGS_QUALITY_UNCOMMON"))
            container:Add(3, L("SETTINGS_QUALITY_RARE"))
            container:Add(4, L("SETTINGS_QUALITY_EPIC"))
            container:Add(5, L("SETTINGS_QUALITY_LEGENDARY"))
            container:Add(6, L("SETTINGS_QUALITY_ARTIFACT"))
            return container:GetData()
        end

        Settings.CreateDropdown(category, setting, GetOptions, L("SETTINGS_MAX_QUALITY_HELP"))
    end

    -- Safety and filtering
    do
        local name = L("SETTINGS_BIND_STATE")
        local variable = "DisenqueueBindState"
        local defaultValue = "any"

        local function GetValue()
            return DisenqueueDB.bindState or defaultValue
        end

        local function SetValue(value)
            DisenqueueDB.bindState = value
            DisenqueueDB.soulboundOnly = value == "soulbound"
            applyFilterChanges()
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)
        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add("any", L("SETTINGS_BIND_ANY"))
            container:Add("soulbound", L("SETTINGS_BIND_SOULBOUND"))
            container:Add("unbound", L("SETTINGS_BIND_UNBOUND"))
            return container:GetData()
        end
        Settings.CreateDropdown(category, setting, GetOptions, L("SETTINGS_BIND_STATE_HELP"))
    end

    do
        local name = L("SETTINGS_PROTECT_APPEARANCES")
        local variable = "DisenqueueProtectUncollectedAppearances"
        local defaultValue = true

        local function GetValue()
            return DisenqueueDB.protectUncollectedAppearances ~= false
        end

        local function SetValue(value)
            DisenqueueDB.protectUncollectedAppearances = value
            applyFilterChanges()
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)
        Settings.CreateCheckbox(category, setting, L("SETTINGS_PROTECT_APPEARANCES_HELP"))
    end

    do
        local name = L("SETTINGS_CURRENT_EXPANSION_ONLY")
        local variable = "DisenqueueCurrentExpansionOnly"
        local defaultValue = false

        local function GetValue()
            return DisenqueueDB.currentExpansionOnly == true
        end

        local function SetValue(value)
            DisenqueueDB.currentExpansionOnly = value
            applyFilterChanges()
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)
        Settings.CreateCheckbox(category, setting, L("SETTINGS_CURRENT_EXPANSION_ONLY_HELP"))
    end

    do
        local name = L("SETTINGS_PROTECTION_SCOPE")
        local variable = "DisenqueueProtectionScope"
        local defaultValue = "account"

        local function GetValue()
            return DisenqueueDB.protectionScope or defaultValue
        end

        local function SetValue(value)
            DisenqueueDB.protectionScope = value
            ns.FireCallback("LOCKED_UPDATED")
            applyFilterChanges()
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)
        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add("account", L("SETTINGS_SCOPE_ACCOUNT"))
            container:Add("character", L("SETTINGS_SCOPE_CHARACTER"))
            return container:GetData()
        end
        Settings.CreateDropdown(category, setting, GetOptions, L("SETTINGS_PROTECTION_SCOPE_HELP"))
    end

    do
        local name = L("SETTINGS_SORT_MODE")
        local variable = "DisenqueueSortMode"
        local defaultValue = "bag"

        local function GetValue()
            return DisenqueueDB.sortMode or defaultValue
        end

        local function SetValue(value)
            DisenqueueDB.sortMode = value
            ns.SortQueue()
            ns.FireCallback("QUEUE_UPDATED")
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)
        local function GetOptions()
            local container = Settings.CreateControlTextContainer()
            container:Add("bag", L("SETTINGS_SORT_BAG"))
            container:Add("mode", L("SETTINGS_SORT_PROCESSING_MODE"))
            container:Add("quality", L("SETTINGS_SORT_QUALITY"))
            container:Add("itemLevel", L("SETTINGS_SORT_ITEM_LEVEL"))
            container:Add("name", L("SETTINGS_SORT_NAME"))
            return container:GetData()
        end
        Settings.CreateDropdown(category, setting, GetOptions, L("SETTINGS_SORT_MODE_HELP"))
    end

    do
        local name = L("SETTINGS_MINIMAP_BUTTON")
        local variable = "DisenqueueHideMinimap"
        local defaultValue = false

        local function GetValue()
            return DisenqueueDB.hideMinimap == true
        end

        local function SetValue(value)
            DisenqueueDB.hideMinimap = value
            if _G.WDQ_MinimapButton then
                _G.WDQ_MinimapButton:SetShown(not value)
            end
        end

        local setting = Settings.RegisterProxySetting(category, variable, type(defaultValue), name, defaultValue, GetValue, SetValue)
        Settings.CreateCheckbox(category, setting, L("SETTINGS_MINIMAP_BUTTON_HELP"))
    end

    -- Section: Notifications
    layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L("SETTINGS_SECTION_NOTIFICATIONS")))

    -- Chat notification toggles
    do
        local notifications = {
            { key = "notifyScan", var = "DisenqueueNotifyScan", name = L("SETTINGS_NOTIFY_SCAN"), tooltip = L("SETTINGS_NOTIFY_SCAN_HELP") },
            { key = "notifyProcess", var = "DisenqueueNotifyProcess", name = L("SETTINGS_NOTIFY_PROCESS"), tooltip = L("SETTINGS_NOTIFY_PROCESS_HELP") },
            { key = "notifyWarnings", var = "DisenqueueNotifyWarnings", name = L("SETTINGS_NOTIFY_WARNINGS"), tooltip = L("SETTINGS_NOTIFY_WARNINGS_HELP") },
            { key = "notifyQueue", var = "DisenqueueNotifyQueue", name = L("SETTINGS_NOTIFY_QUEUE"), tooltip = L("SETTINGS_NOTIFY_QUEUE_HELP") },
        }
        for _, notif in ipairs(notifications) do
            local function GetValue()
                return DisenqueueDB[notif.key] ~= false
            end
            local function SetValue(value)
                DisenqueueDB[notif.key] = value
            end
            local setting = Settings.RegisterProxySetting(category, notif.var, type(true), notif.name, true, GetValue, SetValue)
            Settings.CreateCheckbox(category, setting, notif.tooltip)
        end
    end

    -- Lesser Professions
    do
        layout:AddInitializer(CreateSettingsListSectionHeaderInitializer(L("SETTINGS_SECTION_LESSER_PROFS")))

        local lesserSettings = {
            { key = "lesserProfsEnabled", var = "DisenqueueLesserProfsEnabled", name = L("SETTINGS_LESSER_PROFS"), help = L("SETTINGS_LESSER_PROFS_HELP"), default = false },
            { key = "prospectingEnabled", var = "DisenqueueProspectingEnabled", name = L("SETTINGS_PROSPECTING"), help = L("SETTINGS_PROSPECTING_HELP"), default = false },
            { key = "millingEnabled", var = "DisenqueueMillingEnabled", name = L("SETTINGS_MILLING"), help = L("SETTINGS_MILLING_HELP"), default = false },
        }
        for _, option in ipairs(lesserSettings) do
            local function GetValue()
                return DisenqueueDB[option.key] == true
            end
            local function SetValue(value)
                DisenqueueDB[option.key] = value
                applyFilterChanges()
            end
            local setting = Settings.RegisterProxySetting(category, option.var, type(option.default), option.name, option.default, GetValue, SetValue)
            Settings.CreateCheckbox(category, setting, option.help)
        end
    end

    -- Advanced filters use a modern canvas with regular EditBox controls.
    do
        local filterFrame = CreateFrame("Frame", nil, UIParent)
        filterFrame:SetSize(400, 260)
        filterFrame:Hide()

        local titleStr = filterFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        titleStr:SetPoint("TOPLEFT", 20, -16)
        titleStr:SetText(L("SETTINGS_FILTERS_TITLE"))

        local descStr = filterFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        descStr:SetPoint("TOPLEFT", titleStr, "BOTTOMLEFT", 0, -8)
        descStr:SetPoint("RIGHT", filterFrame, "RIGHT", -20, 0)
        descStr:SetJustifyH("LEFT")
        descStr:SetWordWrap(true)
        descStr:SetText(L("SETTINGS_FILTERS_HELP"))

        local function createInput(label, y, value)
            local labelStr = filterFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            labelStr:SetPoint("TOPLEFT", 20, y)
            labelStr:SetText(label)

            local input = CreateFrame("EditBox", nil, filterFrame, "InputBoxTemplate")
            input:SetAutoFocus(false)
            input:SetSize(140, 24)
            input:SetPoint("TOPLEFT", labelStr, "BOTTOMLEFT", 0, -4)
            input:SetText(tostring(value or ""))
            input:SetScript("OnEscapePressed", function(self)
                self:SetText(tostring(value or ""))
                self:ClearFocus()
            end)
            return input
        end

        local minLevelInput = createInput(L("SETTINGS_MIN_ITEM_LEVEL"), -92, DisenqueueDB.minItemLevel or DEFAULT_MIN_ITEM_LEVEL)
        local maxLevelInput = createInput(L("SETTINGS_MAX_ITEM_LEVEL"), -142, DisenqueueDB.maxItemLevel or DEFAULT_MAX_ITEM_LEVEL)
        local slotInput = createInput(L("SETTINGS_SLOT_FILTER"), -192, DisenqueueDB.slotFilter or "")

        local applyButton = CreateFrame("Button", nil, filterFrame, "UIPanelButtonTemplate")
        applyButton:SetSize(140, 28)
        applyButton:SetPoint("TOPLEFT", 20, -242)
        applyButton:SetText(L("SETTINGS_APPLY_FILTERS"))
        applyButton:SetScript("OnClick", function()
            local minLevel = tonumber(minLevelInput:GetText()) or 0
            local maxLevel = tonumber(maxLevelInput:GetText()) or 0
            if minLevel < 0 or maxLevel < 0 or (maxLevel > 0 and maxLevel < minLevel) then
                ns.Chat(L("SETTINGS_INVALID_ITEM_LEVELS"), "notifyWarnings")
                return
            end
            DisenqueueDB.minItemLevel = minLevel
            DisenqueueDB.maxItemLevel = maxLevel
            DisenqueueDB.slotFilter = slotInput:GetText():upper():gsub("[^%w_,%s]", "")
            applyFilterChanges()
        end)

        Settings.RegisterCanvasLayoutSubcategory(category, filterFrame, L("SETTINGS_FILTERS_TITLE"))
    end

    -- Slash Commands subcategory
    do
        local presetFrame = CreateFrame("Frame", nil, UIParent)
        presetFrame:SetSize(460, 380)
        presetFrame:Hide()

        local titleStr = presetFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        titleStr:SetPoint("TOPLEFT", 20, -16)
        titleStr:SetText(L("SETTINGS_PRESETS_TITLE"))

        local descStr = presetFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        descStr:SetPoint("TOPLEFT", titleStr, "BOTTOMLEFT", 0, -8)
        descStr:SetPoint("RIGHT", presetFrame, "RIGHT", -20, 0)
        descStr:SetJustifyH("LEFT")
        descStr:SetWordWrap(true)
        descStr:SetText(L("SETTINGS_PRESETS_HELP"))

        local nameLabel = presetFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        nameLabel:SetPoint("TOPLEFT", descStr, "BOTTOMLEFT", 0, -18)
        nameLabel:SetText(L("SETTINGS_PRESET_NAME"))

        local nameInput = CreateFrame("EditBox", nil, presetFrame, "InputBoxTemplate")
        nameInput:SetAutoFocus(false)
        nameInput:SetSize(260, 26)
        nameInput:SetPoint("TOPLEFT", nameLabel, "BOTTOMLEFT", 0, -6)
        nameInput:SetMaxLetters(32)
        nameInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

        local status = presetFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        status:SetPoint("TOPLEFT", nameInput, "BOTTOMLEFT", 0, -8)
        status:SetPoint("RIGHT", presetFrame, "RIGHT", -20, 0)
        status:SetJustifyH("LEFT")
        status:SetWordWrap(true)
        status:SetTextColor(0.7, 0.7, 0.7)

        local presetList = presetFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        presetList:SetPoint("TOPLEFT", status, "BOTTOMLEFT", 0, -24)
        presetList:SetPoint("RIGHT", presetFrame, "RIGHT", -20, 0)
        presetList:SetJustifyH("LEFT")
        presetList:SetWordWrap(true)

        local function refreshPresets()
            local names = ns.ListPresets()
            if #names == 0 then
                presetList:SetText(L("SETTINGS_PRESETS_NONE"))
            else
                presetList:SetText(L("SETTINGS_PRESETS_LIST") .. "\n" .. table.concat(names, "\n"))
            end
        end

        local function setStatus(message, ok)
            status:SetText(message or "")
            if ok then
                status:SetTextColor(0.4, 1, 0.4)
            else
                status:SetTextColor(1, 0.4, 0.4)
            end
            refreshPresets()
        end

        local function makeButton(label, x, y, handler)
            local button = CreateFrame("Button", nil, presetFrame, "UIPanelButtonTemplate")
            button:SetSize(104, 26)
            button:SetPoint("TOPLEFT", x, y)
            button:SetText(label)
            button:SetScript("OnClick", handler)
            return button
        end

        local function savePreset()
            local ok, message = ns.SavePreset(nameInput:GetText())
            setStatus(message, ok)
        end

        nameInput:SetScript("OnEnterPressed", savePreset)
        makeButton(L("SETTINGS_PRESET_SAVE"), 20, -220, savePreset)
        makeButton(L("SETTINGS_PRESET_LOAD"), 132, -220, function()
            local ok, message = ns.LoadPreset(nameInput:GetText())
            setStatus(message, ok)
        end)
        makeButton(L("SETTINGS_PRESET_DELETE"), 244, -220, function()
            local ok, message = ns.DeletePreset(nameInput:GetText())
            setStatus(message, ok)
        end)
        makeButton(L("SETTINGS_PRESET_EXPORT"), 20, -254, function()
            local exportString, message = ns.ExportSettings(nameInput:GetText())
            if exportString then
                ns.FireCallback("SHOW_EXPORT", exportString, nil, L("EXPORT_PRESET_TITLE"), "settings")
                setStatus(L("EXPORT_PRESET_TITLE"), true)
            else
                setStatus(message, false)
            end
        end)
        makeButton(L("SETTINGS_PRESET_IMPORT"), 132, -254, function()
            ns.FireCallback("SHOW_IMPORT", "settings")
        end)
        makeButton(L("SETTINGS_PRESET_RECOMMENDED"), 244, -254, function()
            local created = ns.CreateRecommendedPresets()
            setStatus(L("SETTINGS_PRESETS_CREATED", created), true)
        end)

        presetFrame:SetScript("OnShow", function()
            status:SetText("")
            refreshPresets()
        end)

        Settings.RegisterCanvasLayoutSubcategory(category, presetFrame, L("SETTINGS_PRESETS_TITLE"))
    end

    -- Slash Commands subcategory
    do
        local cmdFrame = CreateFrame("Frame", nil, UIParent)
        cmdFrame:SetSize(400, 320)
        cmdFrame:Hide()

        local titleStr = cmdFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        titleStr:SetPoint("TOPLEFT", 20, -16)
        titleStr:SetText("|cff60ff60" .. L("SETTINGS_COMMANDS_TITLE") .. "|r")

        local descStr = cmdFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        descStr:SetPoint("TOPLEFT", titleStr, "BOTTOMLEFT", 0, -6)
        descStr:SetPoint("RIGHT", cmdFrame, "RIGHT", -20, 0)
        descStr:SetJustifyH("LEFT")
        descStr:SetWordWrap(true)
        descStr:SetText(L("SETTINGS_COMMANDS_HELP"))

        local commands = {
            { cmd = "/wdq build",    desc = L("SETTINGS_CMD_BUILD") },
            { cmd = "/wdq start",    desc = L("SETTINGS_CMD_START") },
            { cmd = "/wdq stop",     desc = L("SETTINGS_CMD_STOP") },
            { cmd = "/wdq next",     desc = L("SETTINGS_CMD_NEXT") },
            { cmd = "/wdq list",     desc = L("SETTINGS_CMD_LIST") },
            { cmd = "/wdq clear",    desc = L("SETTINGS_CMD_CLEAR") },
            { cmd = "/wdq unhide",   desc = L("SETTINGS_CMD_UNHIDE") },
            { cmd = "/wdq quality <min> <max>", desc = L("SETTINGS_CMD_QUALITY") },
            { cmd = "/wdq protect add <item>",  desc = L("SETTINGS_CMD_PROTECT_ADD") },
            { cmd = "/wdq protect remove <item>", desc = L("SETTINGS_CMD_PROTECT_REMOVE") },
            { cmd = "/wdq protect list", desc = L("SETTINGS_CMD_PROTECT_LIST") },
            { cmd = "/wdq ui",       desc = L("SETTINGS_CMD_UI") },
            { cmd = "/wdq help",     desc = L("SETTINGS_CMD_HELP") },
        }

        local yOff = -8
        local prevAnchor = descStr
        for _, entry in ipairs(commands) do
            local line = cmdFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            line:SetPoint("TOPLEFT", prevAnchor, "BOTTOMLEFT", 0, yOff)
            line:SetPoint("RIGHT", cmdFrame, "RIGHT", -20, 0)
            line:SetJustifyH("LEFT")
            line:SetWordWrap(false)
            line:SetText("|cffffffcc" .. entry.cmd .. "|r  |cffaaaaaa\226\128\148|r  " .. entry.desc)
            prevAnchor = line
            yOff = -4
        end

        Settings.RegisterCanvasLayoutSubcategory(category, cmdFrame, L("SETTINGS_COMMANDS_TITLE"))
    end

    -- About subcategory
    do
        local aboutFrame = CreateFrame("Frame", nil, UIParent)
        aboutFrame:SetSize(300, 200)
        aboutFrame:Hide()

        local logo = aboutFrame:CreateTexture(nil, "ARTWORK")
        logo:SetSize(64, 64)
        logo:SetPoint("TOPLEFT", 20, -20)
        logo:SetTexture("Interface\\AddOns\\Disenqueue\\logos\\logo")

        local titleStr = aboutFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        titleStr:SetPoint("TOPLEFT", logo, "TOPRIGHT", 14, -4)
        titleStr:SetText("|cff60ff60" .. L("UI_TITLE") .. "|r")

        local versionStr = aboutFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        versionStr:SetPoint("TOPLEFT", titleStr, "BOTTOMLEFT", 0, -4)
        versionStr:SetText("|cffffffccv" .. ns.ADDON_VERSION .. "|r")

        local descStr = aboutFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        descStr:SetPoint("TOPLEFT", logo, "BOTTOMLEFT", 0, -16)
        descStr:SetPoint("RIGHT", aboutFrame, "RIGHT", -20, 0)
        descStr:SetJustifyH("LEFT")
        descStr:SetWordWrap(true)
        descStr:SetText(L("SETTINGS_ABOUT_DESCRIPTION"))

        local authorStr = aboutFrame:CreateFontString(nil, "OVERLAY", "GameFontDisable")
        authorStr:SetPoint("TOPLEFT", descStr, "BOTTOMLEFT", 0, -12)
        authorStr:SetText(L("SETTINGS_ABOUT_AUTHOR"))

        Settings.RegisterCanvasLayoutSubcategory(category, aboutFrame, L("SETTINGS_ABOUT_TITLE"))
    end

    Settings.RegisterAddOnCategory(category)
end

-- ─── Callback Wiring ─────────────────────────────────────────────────────────

ns.RegisterCallback("ADDON_LOADED", function()
    registerSettings()
end)
