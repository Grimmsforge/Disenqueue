-- tests/wow.lua - A small fake WoW client, just big enough to run the real add-on.
--
-- Each client gets its own global environment, so tests cannot affect each other. The
-- environment only holds what the real client has: code that reaches for `os` or `io`,
-- or for an API the flavor does not have, fails here as it would in game.

local ROOT = os.getenv("DISENQUEUE_ROOT") or "."

local BUILDS = {
    retail = { toc = 120107, project = 1 },
    mop = { toc = 50504, project = 19 },
    era = { toc = 11509, project = 2 },
}

-- id = { name, quality, classID, subClassID, equipLoc, base item level, expansion }
local ITEMS = {
    [1] = { "Axe", 2, 2, 0, "INVTYPE_WEAPON", 100, 11 },
    [2] = { "Ring", 3, 4, 0, "INVTYPE_FINGER", 100, 11 },
    [3] = { "Uncollected Helm", 2, 4, 1, "INVTYPE_HEAD", 100, 11 },
    [4] = { "Boots", 2, 4, 1, "INVTYPE_FEET", 100, 11 },
    [5] = { "Neck", 3, 4, 0, "INVTYPE_NECK", 100, 11 },
    [6] = { "Ore", 1, 7, 7, "", 1, 11 },
    [7] = { "Herb", 1, 7, 9, "", 1, 11 },
    [8] = { "Epic Axe", 4, 2, 0, "INVTYPE_WEAPON", 100, 11 },
    [9] = { "Old Boots", 2, 4, 1, "INVTYPE_FEET", 20, 3 },
    [10] = { "Bread", 1, 0, 5, "", 1, 11 },
}
local COLLECTED = { [1] = true, [4] = true, [8] = true, [9] = true }

local SPELLS = { [13262] = "Disenchant", [31252] = "Prospecting", [51005] = "Milling" }
local SPELL_IDS = { disenchant = 13262, prospect = 31252, mill = 51005 }

local STD = {
    "assert", "error", "getmetatable", "ipairs", "next", "pairs", "pcall", "rawequal", "rawget",
    "rawset", "select", "setmetatable", "tonumber", "tostring", "type", "math", "string", "table",
}

local function noop() end

-- Stands in for anything whose return value the add-on only passes along.
local STUB = setmetatable({}, {
    __index = function(self) return self end,
    __call = function(self) return self end,
})

local function loadInto(path, env)
    if setfenv then
        return setfenv(assert(loadfile(path)), env)
    end
    return assert(loadfile(path, "t", env))
end

local function readFile(path)
    local file = assert(io.open(ROOT .. "/" .. path, "rb"))
    local content = file:read("*a")
    file:close()
    return (content:gsub("\r\n", "\n"))
end

-- The Lua files the client would load, in TOC order.
local function tocFiles()
    local files = {}
    for line in readFile("Disenqueue.toc"):gmatch("[^\n]+") do
        local path = line:match("^%s*([^#%s][^%[]-%.lua)")
        if path then files[#files + 1] = path end
    end
    return files
end

-- ─── Frames ──────────────────────────────────────────────────────────────────

local function buildFrameClass(client)
    local methods = {}
    local class = {}

    function class.__index(_, key)
        if methods[key] then return methods[key] end
        -- Unknown widget methods do nothing; fields the add-on sets itself stay nil.
        if type(key) == "string" and key:match("^%u") and not class.absent[key] then return noop end
        return nil
    end
    class.absent = { GetBagID = true, Items = true }

    local function new(parent, name)
        local frame = setmetatable({ parent = parent, name = name, scripts = {}, events = {}, attributes = {}, shown = true }, class)
        client.frames[#client.frames + 1] = frame
        if name then client.env[name] = frame end
        return frame
    end

    function methods:CreateTexture() return new(self) end
    function methods:CreateFontString() return new(self) end
    function methods:CreateAnimationGroup() return new(self) end
    function methods:CreateAnimation() return new(self) end
    function methods:GetParent() return self.parent end
    function methods:GetName() return self.name end
    function methods:GetObjectType() return "Frame" end
    function methods:GetWidth() return 100 end
    function methods:GetHeight() return 100 end
    function methods:GetStringWidth() return 50 end
    function methods:GetCenter() return 0, 0 end
    function methods:GetEffectiveScale() return 1 end
    function methods:GetVerticalScroll() return 0 end
    function methods:GetVerticalScrollRange() return 0 end
    function methods:GetFrameLevel() return 1 end
    function methods:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
    function methods:SetFont() return true end
    function methods:SetText(text) self.text = text end
    function methods:GetText() return self.text end
    function methods:SetScript(name2, fn) self.scripts[name2] = fn end
    function methods:GetScript(name2) return self.scripts[name2] end
    function methods:RegisterEvent(event) self.events[event] = true end
    function methods:IsShown() return self.shown end
    function methods:IsVisible() return self.shown end
    function methods:SetShown(shown) if shown then self:Show() else self:Hide() end end
    function methods:Show()
        if self.shown then return end
        self.shown = true
        if self.scripts.OnShow then self.scripts.OnShow(self) end
    end
    function methods:Hide()
        if not self.shown then return end
        self.shown = false
        if self.scripts.OnHide then self.scripts.OnHide(self) end
    end
    function methods:SetAttribute(key, value)
        assert(not client.combat, "ADDON_ACTION_BLOCKED: SetAttribute in combat")
        self.attributes[key] = value
    end

    -- Tooltip scanning, used by the MoP adapter.
    function methods:SetBagItem(bag, slot)
        self.lines = { "Item" }
        local item = client:item(bag, slot)
        if item and item.bound then self.lines[2] = client.env.ITEM_SOULBOUND end
        for _, line in ipairs(item and item.lines or {}) do self.lines[#self.lines + 1] = line end
        for i, line in ipairs(self.lines) do
            client.env[self.name .. "TextLeft" .. i] = {
                GetText = function() return line end,
                GetTextColor = function() return 1, 1, 1 end,
            }
        end
    end
    function methods:NumLines() return self.lines and #self.lines or 0 end

    return new
end

-- ─── Client ──────────────────────────────────────────────────────────────────

local Client = {}
Client.__index = Client

function Client:item(bag, slot)
    return self.bags[bag] and self.bags[bag][slot]
end

-- Puts an item in a slot: client:put(0, 1, 6, { count = 20, bound = true })
function Client:put(bag, slot, id, fields)
    local item = { id = id, count = 1 }
    for key, value in pairs(fields or {}) do item[key] = value end
    self.nextGUID = self.nextGUID + 1
    item.guid = "Item-" .. self.nextGUID
    self.bags[bag] = self.bags[bag] or {}
    self.bags[bag][slot] = item
    return item
end

-- Fills the backpack: client:fill(1, 4) puts item 1 in slot 1 and item 4 in slot 2.
function Client:fill(...)
    self.bags[0] = {}
    for slot, id in ipairs({ ... }) do self:put(0, slot, id) end
end

function Client:move(fromBag, fromSlot, toBag, toSlot)
    local item = self.bags[fromBag][fromSlot]
    self.bags[fromBag][fromSlot] = nil
    self.bags[toBag] = self.bags[toBag] or {}
    self.bags[toBag][toSlot] = item
end

function Client:fire(event, ...)
    for index = 1, #self.frames do
        local frame = self.frames[index]
        if frame.events[event] then frame.scripts.OnEvent(frame, event, ...) end
    end
end

-- Moves time forward, running timers that come due.
function Client:advance(seconds)
    local stop = self.now + seconds
    local ran = 0
    while true do
        local due
        for index, timer in ipairs(self.timers) do
            if timer.at <= stop and (not due or timer.at < self.timers[due].at) then due = index end
        end
        if not due then break end
        local timer = table.remove(self.timers, due)
        self.now = math.max(self.now, timer.at)
        timer.fn()
        ran = ran + 1
        assert(ran < 1000, "timers never settle")
    end
    self.now = stop
end

function Client:enterCombat()
    self:fire("PLAYER_REGEN_DISABLED") -- fires before lockdown begins
    self.combat = true
end

function Client:leaveCombat()
    self.combat = false
    self:fire("PLAYER_REGEN_ENABLED")
end

local function beginCast(self, name)
    if name and name ~= "" and self.castResult == "ok" then self.targeting = name end
end

-- Presses a bound key. Mirrors Blizzard's SecureTemplates.lua for a key-binding click.
function Client:press(key)
    if not self.bindings[key or "MOUSEWHEELUP"] then return false end
    local button = self.env.WDQ_SecureProcessButton
    button.scripts.PreClick(button, "LeftButton", true)
    local attributes = button.attributes
    local onKeyDown = attributes.useOnKeyDown
    if onKeyDown == nil then onKeyDown = self.castOnKeyDown end
    if onKeyDown then
        if attributes.type == "spell" then beginCast(self, attributes.spell) end
        if self.targeting and attributes["target-slot"] then
            self.env.C_Container.UseContainerItem(attributes["target-bag"], attributes["target-slot"])
        end
    end
    button.scripts.PostClick(button)
    return true
end

function Client:spell(event, mode, castID)
    self:fire("UNIT_SPELLCAST_" .. event, "player", castID or "cast", SPELL_IDS[mode or "disenchant"])
end

-- One full successful cast: key press, cast, and the bag change that follows.
function Client:processOne()
    local casts = #self.casts
    self:advance(1)
    self:press()
    assert(#self.casts == casts + 1, "the key press did not cast anything")
    local cast = self.casts[#self.casts]
    local item = assert(self:item(cast.bag, cast.slot))
    local mode = ({ Disenchant = "disenchant", Prospecting = "prospect", Milling = "mill" })[cast.spell]
    self:spell("START", mode)
    self:advance(1.5)
    item.count = item.count - (mode == "disenchant" and 1 or 5)
    if item.count <= 0 then self.bags[cast.bag][cast.slot] = nil end
    self:spell("SUCCEEDED", mode)
    self:fire("BAG_UPDATE_DELAYED")
    self:advance(0.5)
    return cast
end

function Client:start()
    self.ns.RebuildQueue()
    self.ns.StartProcessing()
end

function Client:slash(text)
    self.env.SlashCmdList.DISENQUEUE(text)
end

function Client:has(id)
    for index, entry in ipairs(self.ns.queue) do
        if entry.itemID == id then return index end
    end
    return nil
end

function Client:isLocked(id)
    return self.ns.GetProtectedItemIDs()[id] ~= nil
end

function Client:isBound()
    return next(self.bindings) ~= nil
end

function Client:said(text)
    for _, message in ipairs(self.chat) do
        if message:find(text, 1, true) then return true end
    end
    return false
end

-- ─── Globals ─────────────────────────────────────────────────────────────────

local function installGlobals(client, flavor)
    local env = client.env
    local build = BUILDS[flavor]
    for _, name in ipairs(STD) do env[name] = _G[name] end
    env._G = env
    env.unpack = unpack or table.unpack
    -- Unlike stock Lua 5.1, the game's xpcall passes extra arguments on.
    env.xpcall = function(fn, handler, ...)
        local args, count = { ... }, select("#", ...)
        return xpcall(function() return fn(env.unpack(args, 1, count)) end, handler)
    end
    env.print = function(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
        client.chat[#client.chat + 1] = table.concat(parts, " ")
    end
    env.wipe = function(t) for key in pairs(t) do t[key] = nil end return t end
    env.debugstack = function() return "" end
    env.time = function() return 1700000000 end
    env.date = function() return "12:00" end
    env.GetTime = function() return client.now end
    env.GetLocale = function() return client.locale end
    env.GetBuildInfo = function() return "x", "1", "d", build.toc end
    env.WOW_PROJECT_MAINLINE, env.WOW_PROJECT_CLASSIC, env.WOW_PROJECT_ID = 1, 2, build.project
    env.GetExpansionLevel = function() return 11 end

    local new = buildFrameClass(client)
    env.CreateFrame = function(_, name, parent) return new(parent, name) end
    env.CreateFont = function(name) return new(nil, name) end
    env.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    for _, name in ipairs({ "UIParent", "WorldFrame", "Minimap", "GameTooltip" }) do new(nil, name) end
    env.LootFrame = nil
    env.DEFAULT_CHAT_FRAME = {
        AddMessage = function(_, message) client.chat[#client.chat + 1] = message end,
    }
    env.SlashCmdList = {}
    env.C_Timer = {
        After = function(delay, fn)
            client.timers[#client.timers + 1] = { at = client.now + delay, fn = fn }
        end,
    }
    env.ITEM_QUALITY_COLORS = {}
    for quality = 0, 8 do env.ITEM_QUALITY_COLORS[quality] = { r = 1, g = 1, b = 1 } end
    env.GetScreenWidth = function() return 1920 end
    env.GetCursorPosition = function() return 0, 0 end
    env.IsAltKeyDown = function() return client.altDown end
    env.IsShiftKeyDown = function() return false end

    env.InCombatLockdown = function() return client.combat end
    env.SetOverrideBindingClick = function(_, _, key)
        assert(not client.combat, "ADDON_ACTION_BLOCKED: SetOverrideBindingClick in combat")
        client.bindings[key] = true
    end
    env.ClearOverrideBindings = function()
        assert(not client.combat, "ADDON_ACTION_BLOCKED: ClearOverrideBindings in combat")
        client.bindings = {}
    end

    -- Items
    local function parseID(item)
        return tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))
    end
    local function getItemInfo(item)
        local id = parseID(item)
        local data = ITEMS[id]
        if not data or client.uncached[id] then return nil end
        return data[1], "item:" .. id, data[2], data[6], 1, "", "", 1, data[5], 1, 1,
            data[3], data[4], 1, data[7]
    end
    env.ItemLocation = {
        CreateFromBagAndSlot = function(_, bag, slot)
            return { bag = bag, slot = slot, IsValid = function() return client:item(bag, slot) ~= nil end }
        end,
    }
    local function at(location) return client:item(location.bag, location.slot) end
    env.C_Item = {
        GetItemInfo = getItemInfo,
        GetItemIconByID = function() return 1 end,
        GetItemGUID = function(location) return at(location).guid end,
        IsBound = function(location) return at(location).bound == true end,
        CanBeRefunded = function(location) return at(location).refundable == true end,
        GetCurrentItemLevel = function(location)
            local item = at(location)
            return item.itemLevel or ITEMS[item.id][6]
        end,
        RequestLoadItemDataByID = function(id)
            client.requests[#client.requests + 1] = id
            if client.onRequest then client.onRequest(id) end
        end,
    }
    env.C_Container = {
        GetContainerNumSlots = function(bag) return bag <= 5 and 20 or 0 end,
        GetContainerItemLink = function(bag, slot)
            local item = client:item(bag, slot)
            return item and ("item:%d:%d"):format(item.id, item.itemLevel or 0) or nil
        end,
        GetContainerItemInfo = function(bag, slot)
            local item = client:item(bag, slot)
            return item and { stackCount = item.count } or nil
        end,
        UseContainerItem = function(bag, slot)
            if client.targeting then
                client.casts[#client.casts + 1] = { bag = bag, slot = slot, spell = client.targeting }
                client.targeting = nil
            else
                client.used[#client.used + 1] = { bag = bag, slot = slot }
            end
        end,
    }
    env.BACKPACK_CONTAINER, env.NUM_BAG_SLOTS = 0, 4
    env.C_TransmogCollection = {
        PlayerHasTransmogByItemInfo = function(item) return COLLECTED[parseID(item)] == true end,
    }
    env.GetInventoryItemLink = function(_, slot) return client.equipment[slot] end
    env.ITEM_SOULBOUND = "Soulbound"

    -- Spells
    env.C_SpellBook = { IsSpellKnown = function(id) return not client.unknownSpells[id] end }
    env.C_Spell = { GetSpellCooldown = function() return { startTime = 0, duration = 0 } end }
    env.SpellIsTargeting = function() return client.targeting ~= nil end
    env.SpellStopTargeting = function() client.targeting = nil end
    env.ClearCursor, env.GetCursorInfo = noop, noop
    env.GetNumLootItems = function() return 0 end
    env.UnitChannelInfo = noop
    env.UnitCastingInfo = noop
    env.SPELL_FAILED_CANT_BE_DISENCHANTED = "Item cannot be disenchanted"
    env.ERR_CANT_BE_DISENCHANTED = "Item cannot be disenchanted"
    env.SPELL_FAILED_CANT_BE_DISENCHANTED_SKILL = "Your Enchanting skill is not high enough"

    -- Encoding: reversible stand-ins that fail on malformed input like the real ones.
    env.Enum = { CompressionMethod = { Deflate = 0 }, CompressionLevel = { OptimizeForSize = 2 } }
    local store = {}
    env.C_EncodingUtil = {
        SerializeCBOR = function(value) store[#store + 1] = value return "cbor" .. #store end,
        DeserializeCBOR = function(text) return store[tonumber(text:match("^cbor(%d+)$"))] end,
        CompressString = function(text) return "z" .. text end,
        DecompressString = function(text) return (assert(text:match("^z(.*)$"), "bad data")) end,
        EncodeBase64 = function(text) return "b" .. text end,
        DecodeBase64 = function(text) return text:match("^b(.*)$") end,
    }

    env.Settings = setmetatable({
        RegisterVerticalLayoutCategory = function() return STUB, STUB end,
    }, { __index = function() return STUB end })
    env.CreateSettingsListSectionHeaderInitializer = function() return STUB end

    if flavor == "retail" then
        env.NUM_REAGENTBAG_SLOTS, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 1, 5
        env.C_Spell.IsSpellUsable = function() return true end
        env.C_Spell.GetSpellInfo = function(id) return SPELLS[id] and { name = SPELLS[id] } end
        env.C_TooltipInfo = {
            GetBagItem = function(bag, slot)
                local lines = {}
                for _, line in ipairs((client:item(bag, slot) or {}).lines or {}) do
                    lines[#lines + 1] = { leftText = line }
                end
                return { lines = lines }
            end,
        }
    else
        env.GetSpellInfo = function(id) return SPELLS[id] end
        env.GetSpellCooldown = function() return 0, 0 end
    end
end

local M = { BUILDS = BUILDS, readFile = readFile, tocFiles = tocFiles }

-- Starts a client and loads the add-on into it. Options: db, characterDB, locale,
-- castOnKeyDown, setup (called with the client before the add-on loads).
function M.newClient(flavor, options)
    options = options or {}
    local client = setmetatable({
        flavor = flavor, now = 100, combat = false, castResult = "ok",
        castOnKeyDown = options.castOnKeyDown ~= false, locale = options.locale or "enUS",
        env = {}, ns = {}, frames = {}, timers = {}, bags = {}, bindings = {}, casts = {}, used = {},
        chat = {}, requests = {}, uncached = {}, unknownSpells = {}, equipment = {}, nextGUID = 0,
    }, Client)
    installGlobals(client, flavor)
    client.env.DisenqueueDB = options.db
    client.env.DisenqueueCharacterDB = options.characterDB
    if options.setup then options.setup(client) end
    for _, path in ipairs(tocFiles()) do
        loadInto(ROOT .. "/" .. path, client.env)("Disenqueue", client.ns)
    end
    client:fire("ADDON_LOADED", "Disenqueue")
    client:advance(1)
    client.db = client.env.DisenqueueDB
    return client
end

return M
