-- luacheck settings. Run `luacheck .` from the repository root.

std = "lua51"
max_line_length = false
ignore = { "212" } -- unused arguments: common in callbacks
exclude_files = { "dist", ".release", ".lua", ".luarocks" }

local api = dofile("tests/wow_api.lua")

-- { "C_Item.IsBound", "GetTime" } -> { C_Item = { fields = { IsBound = {} } }, GetTime = {} }
local function toGlobals(...)
    local result = {}
    for _, names in ipairs({ ... }) do
        for _, name in ipairs(names) do
            local namespace, field = name:match("^([%w_]+)%.([%w_]+)$")
            if namespace then
                result[namespace] = result[namespace] or { fields = {} }
                result[namespace].fields[field] = {}
            else
                result[name] = { other_fields = true }
            end
        end
    end
    return result
end

read_globals = toGlobals(api.shared, api.blizzardLua)
globals = {
    "DisenqueueDB", "DisenqueueCharacterDB", "SLASH_DISENQUEUE1",
    SlashCmdList = { fields = { "DISENQUEUE" } },
}

files["adapters/retail.lua"] = { read_globals = toGlobals(api.retail) }
files["adapters/mop.lua"] = { read_globals = toGlobals(api.mop) }

-- The tests run on stock Lua, outside the game.
files["tests"] = { std = "max", read_globals = { "test", "testProject", "equal" } }
files["tests/run.lua"] = { globals = { "test", "testProject", "equal" } }
files["scripts"] = { std = "max" }
