-- tests/wow_api.lua - Every game global the add-on may use.
--
-- luacheck (see .luacheckrc) rejects any global that is not listed here, and
-- scripts/check-api.lua checks the lists against the APIs Blizzard currently ships. Add a
-- name here when you start using it.

return {
    -- Functions that must exist on every supported client.
    shared = {
        "C_Container.GetContainerItemInfo", "C_Container.GetContainerItemLink",
        "C_Container.GetContainerNumSlots",
        "C_EncodingUtil.CompressString", "C_EncodingUtil.DecodeBase64",
        "C_EncodingUtil.DecompressString", "C_EncodingUtil.DeserializeCBOR",
        "C_EncodingUtil.EncodeBase64", "C_EncodingUtil.SerializeCBOR",
        "C_Item.CanBeRefunded", "C_Item.GetCurrentItemLevel", "C_Item.GetDetailedItemLevelInfo",
        "C_Item.GetItemGUID", "C_Item.GetItemIconByID", "C_Item.GetItemInfo", "C_Item.IsBound",
        "C_Item.RequestLoadItemDataByID",
        "C_SpellBook.IsSpellKnown",
        "C_Timer.After",
        "C_TransmogCollection.PlayerHasTransmogByItemInfo",
        "ClearCursor", "ClearOverrideBindings", "CreateFont", "CreateFrame", "EnumerateFrames",
        "GetCursorInfo", "GetCursorPosition", "GetExpansionLevel", "GetInventoryItemLink", "GetLocale",
        "GetNumLootItems", "GetScreenWidth", "GetTime", "InCombatLockdown", "IsAltKeyDown",
        "IsShiftKeyDown", "SetOverrideBindingClick", "SpellIsTargeting", "SpellStopTargeting",
        "UnitCastingInfo", "UnitChannelInfo",
        "date", "debugstack", "time", "wipe",
    },

    -- Only for adapters/retail.lua.
    retail = {
        "C_Spell.GetSpellCooldown", "C_Spell.GetSpellInfo", "C_Spell.GetSpellName", "C_Spell.IsSpellUsable",
        "C_TooltipInfo.GetBagItem",
    },

    -- Only for adapters/mop.lua.
    mop = {
        "GetSpellCooldown", "GetSpellInfo",
    },

    -- Frames, constants and helpers that Blizzard defines in Lua. The published API lists do
    -- not cover these, so they are not checked against the game.
    blizzardLua = {
        "ContainerFrameCombinedBags", "CreateColor", "CreateSettingsListSectionHeaderInitializer",
        "DEFAULT_CHAT_FRAME", "Enum", "EventRegistry", "GameTooltip", "ITEM_ACCOUNTBOUND",
        "ITEM_BNETACCOUNTBOUND", "ITEM_QUALITY_COLORS", "ITEM_SOULBOUND", "ItemLocation", "LootFrame",
        "Minimap", "Settings", "UIParent", "WorldFrame",
    },
}
