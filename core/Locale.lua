local _, ns = ...

-- ═══════════════════════════════════════════════════════════════════════════════
-- Locale.lua — Lightweight localization registry + lookup
-- ═══════════════════════════════════════════════════════════════════════════════

local localeCode = (GetLocale and GetLocale()) or "enUS"
local locales = {}

ns.LocaleCode = localeCode

function ns.RegisterLocale(code, strings)
    if type(code) ~= "string" or type(strings) ~= "table" then
        return
    end
    locales[code] = strings
end

function ns.GetLocaleTable(code)
    return locales[code]
end

function ns.L(key, ...)
    local active = locales[localeCode]
    local fallback = locales.enUS
    local value = (active and active[key]) or (fallback and fallback[key]) or key

    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, value, ...)
        if ok then
            return formatted
        end
    end

    return value
end
