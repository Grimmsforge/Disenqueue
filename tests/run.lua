-- tests/run.lua - Runs the test suite. From the repository root:
--   lua tests/run.lua [text in test name]
-- Written for Lua 5.1, the version the game uses. Set DISENQUEUE_ROOT to test another copy.

package.path = "./tests/?.lua;" .. package.path
local wow = require("wow")

local SPECS = {
    "spec_eligibility", "spec_queue", "spec_processing", "spec_combat",
    "spec_presets", "spec_values", "spec_ui", "spec_project",
}

local filter = arg and arg[1]
local passed, failures = 0, {}

local function check(name, fn)
    if filter and not name:lower():find(filter:lower(), 1, true) then return end
    local ok, err = xpcall(fn, function(e) return tostring(e) end)
    if ok then
        passed = passed + 1
    else
        failures[#failures + 1] = name .. "\n    " .. err
    end
end

-- test(name, fn) runs fn(client) on a fresh Retail client and a fresh MoP client.
-- test(name, options, fn) also takes options.flavors and wow.newClient's options.
-- Any error the add-on caught and printed while the test ran fails the test.
function test(name, options, fn)
    if not fn then options, fn = {}, options end
    for _, flavor in ipairs(options.flavors or { "retail", "mop" }) do
        check(("%s [%s]"):format(name, flavor), function()
            local client = wow.newClient(flavor, options)
            fn(client)
            for _, message in ipairs(client.chat) do
                assert(not message:find("ERROR in", 1, true) and not message:find("CRITICAL", 1, true), message)
            end
        end)
    end
end

-- For checks that need no client.
function testProject(name, fn) check(name, fn) end

function equal(actual, expected, what)
    if actual ~= expected then
        error(("%s: expected %s, got %s"):format(what or "value", tostring(expected), tostring(actual)), 2)
    end
end

for _, spec in ipairs(SPECS) do require(spec) end

for _, failure in ipairs(failures) do print("FAIL " .. failure) end
print(("%d passed, %d failed (%s)"):format(passed, #failures, _VERSION))
os.exit((#failures == 0 and passed > 0) and 0 or 1)
