-- check-api.lua - Checks that every game function the add-on uses still exists.
--
--   lua scripts/check-api.lua <flavor> <GlobalAPI.lua>
--
-- <flavor> is retail or mop. The second file is that client's function list, from
-- https://github.com/Ketho/BlizzardInterfaceResources (branch `live` or `classic`).
-- CI does this on every push and once a week, because a game patch can remove a function
-- without any change here.

local flavor, listPath = arg[1], arg[2]
local api = dofile("tests/wow_api.lua")
if not listPath or (flavor ~= "retail" and flavor ~= "mop") then
    io.stderr:write("usage: lua scripts/check-api.lua retail|mop <GlobalAPI.lua>\n")
    os.exit(2)
end

local available, count = {}, 0
for _, names in ipairs(dofile(listPath)) do
    for _, name in ipairs(names) do
        available[name] = true
        count = count + 1
    end
end
-- Guards against an empty or renamed list passing, or failing, for the wrong reason.
if count < 1000 or not available.CreateFrame then
    io.stderr:write(listPath .. " does not look like a complete API list.\n")
    os.exit(2)
end

local missing, checked = {}, 0
for _, names in ipairs({ api.shared, api[flavor] }) do
    for _, name in ipairs(names) do
        checked = checked + 1
        if not available[name] then missing[#missing + 1] = name end
    end
end

if #missing > 0 then
    print(("%s: %d function(s) no longer exist: %s"):format(flavor, #missing, table.concat(missing, ", ")))
    os.exit(1)
end
print(("%s: all %d functions exist"):format(flavor, checked))
