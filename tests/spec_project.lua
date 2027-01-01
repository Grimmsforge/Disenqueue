-- Checks on the project files themselves.

local wow = require("wow")

local function version()
    return assert(wow.readFile("Disenqueue.toc"):match("## Version: (%d+%.%d+%.%d+)"), "no version in the TOC")
end

testProject("the TOC and Core.lua agree on the version", function()
    equal(wow.readFile("core/Core.lua"):match('ADDON_VERSION = "([^"]+)"'), version(), "Core.lua version")
end)

testProject("the TOC lists the interface versions the tests use", function()
    local interface = wow.readFile("Disenqueue.toc"):match("## Interface: ([^\n]+)")
    for _, flavor in ipairs({ "retail", "mop" }) do
        assert(interface:find(tostring(wow.BUILDS[flavor].toc), 1, true), flavor .. " is missing from: " .. interface)
    end
end)

testProject("every text key used in code exists, and locales add no unknown keys", function()
    local strings = {}
    local function load(path)
        local code = wow.readFile(path)
        local ns = { RegisterLocale = function(code2, values) strings[code2] = values end }
        assert((loadstring or _G.load)(code, path))("Disenqueue", ns)
    end
    load("locales/enUS.lua")
    load("locales/deDE.lua")
    for _, path in ipairs(wow.tocFiles()) do
        for key in wow.readFile(path):gmatch('L%("([%u_%d]+)"') do
            assert(strings.enUS[key], path .. " uses unknown text key " .. key)
        end
    end
    for key, text in pairs(strings.deDE) do
        assert(strings.enUS[key], "deDE has unknown key " .. key)
        local function placeholders(value)
            local found = {}
            for spec in value:gsub("%%%%", ""):gmatch("%%%a") do found[#found + 1] = spec end
            return table.concat(found)
        end
        equal(placeholders(text), placeholders(strings.enUS[key]), "deDE placeholders in " .. key)
    end
end)
