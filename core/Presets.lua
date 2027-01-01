local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Presets.lua — Filter presets, and import/export of settings and locked lists
-- ═══════════════════════════════════════════════════════════════════════════════

local Core = ns.Core
if not Core then return end -- unsupported client, see Core.lua

local L = ns.L
local chat = ns.Chat
local getProtectedItemIDs = ns.GetProtectedItemIDs
local VALID_BIND_STATES = Core.VALID_BIND_STATES
local VALID_SORT_MODES = Core.VALID_SORT_MODES
local NOTIFY_WARNINGS = Core.NOTIFY_WARNINGS
local NOTIFY_QUEUE = Core.NOTIFY_QUEUE
local isWholeNumber = Core.isWholeNumber
local isQuality = Core.isQuality
local isItemLevel = Core.isItemLevel
local isBoolean = Core.isBoolean

local MAX_SLOT_FILTER_LENGTH = 256
local MAX_PRESET_NAME_LENGTH = 32

-- ─── Presets ─────────────────────────────────────────────────────────────────

local PRESET_FIELDS = {
    "minQuality",
    "maxQuality",
    "soulboundOnly",
    "bindState",
    "protectUncollectedAppearances",
    "currentExpansionOnly",
    "minItemLevel",
    "maxItemLevel",
    "slotFilter",
    "sortMode",
    "lesserProfsEnabled",
    "prospectingEnabled",
    "millingEnabled",
}

local function copyPresetSettings(source)
    local snapshot = {}
    for _, field in ipairs(PRESET_FIELDS) do
        snapshot[field] = source[field]
    end
    return snapshot
end

local PRESET_VALIDATORS = {
    minQuality = isQuality,
    maxQuality = isQuality,
    soulboundOnly = isBoolean,
    bindState = function(value) return VALID_BIND_STATES[value] == true end,
    protectUncollectedAppearances = isBoolean,
    currentExpansionOnly = isBoolean,
    minItemLevel = isItemLevel,
    maxItemLevel = isItemLevel,
    slotFilter = function(value)
        return type(value) == "string" and #value <= MAX_SLOT_FILTER_LENGTH and not value:find("|", 1, true)
    end,
    sortMode = function(value) return VALID_SORT_MODES[value] == true end,
    lesserProfsEnabled = isBoolean,
    prospectingEnabled = isBoolean,
    millingEnabled = isBoolean,
}

-- Returns a copy with only the valid settings, plus the name of the first invalid one.
local function readPresetSettings(source)
    local clean = {}
    local invalidField
    for _, field in ipairs(PRESET_FIELDS) do
        local value = source[field]
        if value ~= nil then
            if PRESET_VALIDATORS[field](value) then
                clean[field] = value
            else
                invalidField = invalidField or field
            end
        end
    end
    -- bindState replaced soulboundOnly; older presets only have the latter.
    if clean.bindState == nil and clean.soulboundOnly ~= nil then
        clean.bindState = clean.soulboundOnly and "soulbound" or "any"
    end
    if clean.bindState then
        clean.soulboundOnly = clean.bindState == "soulbound"
    end
    return clean, invalidField
end

local function applyPresetSettings(settings)
    for field, value in pairs(settings) do
        DisenqueueDB[field] = value
    end
    if ns.isProcessing then ns.StopProcessing() end
    ns.RebuildQueue()
end

local function cleanPresetName(name)
    name = type(name) == "string" and name:match("^%s*(.-)%s*$")
    if not name or name == "" or #name > MAX_PRESET_NAME_LENGTH or name:find("|", 1, true) then
        return nil
    end
    return name
end

local RECOMMENDED_PRESETS = {
    ["Uncommon gear"] = {
        minQuality = 2,
        maxQuality = 2,
        bindState = "any",
        soulboundOnly = false,
        lesserProfsEnabled = false,
        prospectingEnabled = false,
        millingEnabled = false,
    },
    ["Soulbound only"] = {
        bindState = "soulbound",
        soulboundOnly = true,
        lesserProfsEnabled = false,
        prospectingEnabled = false,
        millingEnabled = false,
    },
    ["Prospecting"] = {
        minQuality = 0,
        maxQuality = 6,
        bindState = "any",
        soulboundOnly = false,
        lesserProfsEnabled = true,
        prospectingEnabled = true,
        millingEnabled = false,
    },
}

function ns.CreateRecommendedPresets()
    local created = 0
    for name, overrides in pairs(RECOMMENDED_PRESETS) do
        if not DisenqueueDB.presets[name] then
            local preset = copyPresetSettings(DisenqueueDB)
            for field, value in pairs(overrides) do
                preset[field] = value
            end
            DisenqueueDB.presets[name] = preset
            created = created + 1
        end
    end
    return created
end

function ns.SavePreset(name)
    name = cleanPresetName(name)
    if not name then
        return false, L("CORE_PRESET_INVALID_NAME")
    end
    DisenqueueDB.presets[name] = copyPresetSettings(DisenqueueDB)
    return true, L("CORE_PRESET_SAVED", name)
end

function ns.LoadPreset(name)
    local preset = name and DisenqueueDB.presets[name]
    if type(preset) ~= "table" then
        return false, L("CORE_PRESET_NOT_FOUND", tostring(name or ""))
    end
    applyPresetSettings((readPresetSettings(preset)))
    return true, L("CORE_PRESET_LOADED", name)
end

function ns.DeletePreset(name)
    if not name or not DisenqueueDB.presets[name] then
        return false, L("CORE_PRESET_NOT_FOUND", tostring(name or ""))
    end
    DisenqueueDB.presets[name] = nil
    return true, L("CORE_PRESET_DELETED", name)
end

function ns.ListPresets()
    local names = {}
    for name in pairs(DisenqueueDB.presets) do
        table.insert(names, name)
    end
    table.sort(names)
    return names
end

-- ─── Export / Import ─────────────────────────────────────────────────────────

local EXPORT_PREFIX = "!WDQ:1!"

function ns.ExportLockedList()
    if not (ns.HasCapability and ns.HasCapability("encodingUtil")) then
        chat(L("CORE_IMPORT_EXPORT_UNAVAILABLE"), NOTIFY_WARNINGS)
        return nil
    end

    local items = {}
    for itemID, entry in pairs(getProtectedItemIDs()) do
        local name = (type(entry) == "table" and entry.name) or tostring(itemID)
        local isAuto = (type(entry) == "table" and entry.autoProtected) or false
        table.insert(items, { id = itemID, name = name, auto = isAuto })
    end
    if #items == 0 then
        chat(L("CORE_NO_LOCKED_EXPORT"), NOTIFY_QUEUE)
        return nil
    end
    local exportTable = { version = 1, items = items }
    local ok, serialized = pcall(C_EncodingUtil.SerializeCBOR, exportTable)
    if not ok then
        chat(L("CORE_EXPORT_SERIALIZE_FAIL"), NOTIFY_WARNINGS)
        return nil
    end
    local compressed = C_EncodingUtil.CompressString(serialized, Enum.CompressionMethod.Deflate, Enum.CompressionLevel.OptimizeForSize)
    local encoded = C_EncodingUtil.EncodeBase64(compressed)
    return EXPORT_PREFIX .. encoded, #items
end

-- Decodes the part of an import string after its prefix. Returns the data, or nil and a
-- message. The string can come from anyone, so nothing in the result can be trusted.
local function decodeImport(payload)
    local ok, decoded = pcall(C_EncodingUtil.DecodeBase64, payload)
    if not ok or not decoded or decoded == "" then
        return nil, L("CORE_IMPORT_DECODE_FAIL")
    end
    local ok2, decompressed = pcall(C_EncodingUtil.DecompressString, decoded, Enum.CompressionMethod.Deflate)
    if not ok2 or not decompressed then
        return nil, L("CORE_IMPORT_DECOMPRESS_FAIL")
    end
    local ok3, data = pcall(C_EncodingUtil.DeserializeCBOR, decompressed)
    if not ok3 or type(data) ~= "table" then
        return nil, L("CORE_IMPORT_DESERIALIZE_FAIL")
    end
    return data
end

local function readLockedItem(item)
    if type(item) ~= "table" or not isWholeNumber(item.id, 1, 2^31 - 1) or type(item.name) ~= "string" then
        return nil
    end
    return item.id, { name = (item.name:gsub("|", "")), autoProtected = item.auto and true or nil }
end

function ns.ImportLockedList(inputStr)
    if not (ns.HasCapability and ns.HasCapability("encodingUtil")) then
        return false, L("CORE_IMPORT_EXPORT_UNAVAILABLE")
    end

    local version, payload = (inputStr or ""):match("^!WDQ:(%d+)!(.+)$")
    if not version or not payload then
        return false, L("CORE_IMPORT_BAD_PREFIX")
    end
    version = tonumber(version)
    if version ~= 1 then
        return false, L("CORE_IMPORT_UNSUPPORTED_VERSION", tostring(version))
    end
    local data, message = decodeImport(payload)
    if not data then return false, message end
    if type(data.items) ~= "table" then
        return false, L("CORE_IMPORT_INVALID_SHAPE")
    end

    local protectedItemIDs = getProtectedItemIDs()
    local total, added = 0, 0
    for _, item in ipairs(data.items) do
        local itemID, entry = readLockedItem(item)
        if itemID then
            total = total + 1
            if not protectedItemIDs[itemID] then added = added + 1 end
            protectedItemIDs[itemID] = entry
        end
    end
    if total == 0 then
        return false, L("CORE_IMPORT_INVALID_SHAPE")
    end
    ns.FireCallback("LOCKED_UPDATED")
    return true, L("CORE_IMPORT_SUMMARY", total, added)
end

local SETTINGS_EXPORT_PREFIX = "!WDQS:1!"

function ns.ExportSettings(name)
    if not (ns.HasCapability and ns.HasCapability("encodingUtil")) then
        return nil, L("CORE_IMPORT_EXPORT_UNAVAILABLE")
    end

    local payload = {
        version = 1,
        name = name,
        settings = copyPresetSettings(DisenqueueDB),
    }
    local ok, serialized = pcall(C_EncodingUtil.SerializeCBOR, payload)
    if not ok then return nil, L("CORE_EXPORT_SERIALIZE_FAIL") end
    local compressedOk, compressed = pcall(
        C_EncodingUtil.CompressString,
        serialized,
        Enum.CompressionMethod.Deflate,
        Enum.CompressionLevel.OptimizeForSize
    )
    if not compressedOk then return nil, L("CORE_EXPORT_SERIALIZE_FAIL") end
    local encoded = C_EncodingUtil.EncodeBase64(compressed)
    return SETTINGS_EXPORT_PREFIX .. encoded
end

function ns.ImportSettings(inputStr)
    if not (ns.HasCapability and ns.HasCapability("encodingUtil")) then
        return false, L("CORE_IMPORT_EXPORT_UNAVAILABLE")
    end

    local version, payload = (inputStr or ""):match("^!WDQS:(%d+)!(.+)$")
    if not version or not payload then
        return false, L("CORE_IMPORT_BAD_PREFIX")
    end
    if tonumber(version) ~= 1 then
        return false, L("CORE_IMPORT_UNSUPPORTED_VERSION", tostring(version))
    end

    local data, message = decodeImport(payload)
    if not data then return false, message end
    if type(data.settings) ~= "table" then
        return false, L("CORE_SETTINGS_IMPORT_EMPTY")
    end

    -- Check everything before changing anything: a bad import must leave no trace.
    local settings, invalidField = readPresetSettings(data.settings)
    if invalidField then
        return false, L("CORE_SETTINGS_IMPORT_INVALID", invalidField)
    end
    if not next(settings) then
        return false, L("CORE_SETTINGS_IMPORT_EMPTY")
    end
    local minQuality = settings.minQuality or DisenqueueDB.minQuality
    local maxQuality = settings.maxQuality or DisenqueueDB.maxQuality
    if minQuality > maxQuality then
        return false, L("CORE_SETTINGS_IMPORT_INVALID", "minQuality")
    end
    local minItemLevel = settings.minItemLevel or DisenqueueDB.minItemLevel
    local maxItemLevel = settings.maxItemLevel or DisenqueueDB.maxItemLevel
    if maxItemLevel > 0 and minItemLevel > maxItemLevel then
        return false, L("CORE_SETTINGS_IMPORT_INVALID", "minItemLevel")
    end
    local presetName
    if data.name ~= nil and data.name ~= "" then
        presetName = cleanPresetName(data.name)
        if not presetName then return false, L("CORE_PRESET_INVALID_NAME") end
    end

    if presetName then
        DisenqueueDB.presets[presetName] = copyPresetSettings(settings)
    end
    applyPresetSettings(settings)
    return true, L("CORE_SETTINGS_IMPORTED")
end

function ns.GetExportByteCount(exportStr)
    return exportStr and #exportStr or 0
end
