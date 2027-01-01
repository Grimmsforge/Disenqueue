# Disenqueue API Adapter Architecture

## Overview

Disenqueue now uses an **adapter pattern** for cross-version compatibility. This provides a clean separation between game-version-specific APIs and business logic.

Supported targets in the current release policy:

- Retail Live and PTR
- Classic MoP

One package covers all of them.

Detected but intentionally unsupported targets:

- Classic Era
- Classic Cata

## Pattern Structure

```txt
lib/APIAdapter.lua          - Interface/contract definition
├── Defines: GetLastBagIndex, GetContainerNumSlots, GetContainerItemLink, GetContainerItemCount
├── Defines: GetItemInfo, GetItemLevel, IsItemBound, IsItemRefundable, HasCannotDisenchantLine
├── Defines: IsSpellReady
├── Defines: Validate(expectedAdapterFile)
└── Exposes AdapterId set by the loaded adapter

adapters/retail.lua         - Retail (12.1+) implementation
├── Only loads if ns.IsFlavor("retail")
├── Uses modern C_* namespaces (C_Container, C_Item, C_Spell, C_TooltipInfo)
├── Uses modern ItemLocation API
├── Uses optional transmog and item-data APIs when available
└── Overrides all ns.APIAdapter methods with Retail implementations

adapters/mop.lua            - Classic MoP implementation
├── Only loads if ns.IsFlavor("classic-mop")
├── Uses C_Container and C_Item, like Retail
├── Uses tooltip scanning for binding and "cannot be disenchanted" (no C_TooltipInfo API)
├── Uses legacy GetSpellCooldown for spell checks
└── Overrides all ns.APIAdapter methods with MoP implementations

core/*.lua                  - Business logic (VERSION AGNOSTIC)
├── Calls ns.APIAdapter.* methods instead of direct WoW APIs
├── Verifies adapter readiness during ADDON_LOADED (Events.lua)
└── Enters safe mode if adapter contract validation fails
```

## Core Files

They load in this order. Later files may use earlier ones while loading.

| File | Holds |
| ---- | ----- |
| `Compat.lua` | Game version and capability detection |
| `Core.lua` | Callbacks, shared state, item lookups, saved settings, history |
| `Eligibility.lua` | Which items can be queued, and for which profession |
| `Values.lua` | Gold formatting and value estimates |
| `Queue.lua` | Bag scans, late item data, bag movement, hiding and locking |
| `Processing.lua` | Secure button, process key, cast results, combat pause, progress |
| `Presets.lua` | Presets, and import/export |
| `BagClicks.lua` | Alt+Click in bags |
| `Commands.lua` | `/wdq` |
| `Events.lua` | Passes game events to the files above |

`ns` is the add-on's shared namespace and is what the UI files use. `ns.Core` holds functions that only the core files share. On an unsupported client `Core.lua` stops before creating `ns.Core`, and the other core files then do nothing.

## Packaging Strategy

- `Disenqueue.toc` lists every supported interface version, and both adapters. Each adapter returns at once on the other client.
- Releases are built by the BigWigs packager from `.pkgmeta`. `scripts/build.ps1` makes the same package locally.

## Example Usage

**Before (Mixed version checks):**

```lua
local function getContainerItemLink(bag, slot)
    if C_Container and C_Container.GetContainerItemLink then
        return C_Container.GetContainerItemLink(bag, slot)
    end
    if GetContainerItemLink then
        return GetContainerItemLink(bag, slot)
    end
end
```

**After (Adapter pattern):**

```lua
local function getContainerItemLink(bag, slot)
    return ns.APIAdapter.GetContainerItemLink(bag, slot)
end
```

## Adding a New Version-Specific API

1. Add the method to `lib/APIAdapter.lua` with descriptive comments
2. Implement it in `adapters/retail.lua` for Retail
3. Implement it in `adapters/mop.lua` for MoP
4. Call it from the core files via `ns.APIAdapter.MethodName(...)`
5. List the game functions it uses in `tests/wow_api.lua`, and add them to the fake client in `tests/wow.lua`

## Queue Safety Model

- Appearance protection defaults to enabled on clients that expose the transmog API. Unknown appearance state is treated conservatively and remains eligible only when the user disables the setting.
- One bag scan classifies each item once, then applies quality, item-level, slot, expansion, binding, refund, tooltip, and protection checks.
- Retail queue entries retain an item GUID when available and reconcile against GUID or link after bag movement. Missing or changed items are removed and recorded as skipped.
- The secure button casts with a `spell` action plus `target-bag`/`target-slot`, so a failed cast can never use or equip the item. On combat entry (`PLAYER_REGEN_DISABLED`, before lockdown) the button is disarmed and the process key released; both are restored when combat ends.
- TSM integration is optional and read-only. Item links go through `TSM_API.ToItemString` first, because TSM price lookups only accept its own item strings. All amounts are in copper.
- Presets store filter state only; recommended templates are created on demand and never overwrite existing user presets.
- Imported strings are untrusted. `Presets.lua` checks every value before it changes any setting.
- Hidden items are remembered by item GUID until logout or reload, so an identical copy stays queued.
- Session history is capped at 100 entries and is surfaced through the history panel as well as `/wdq stats`.

## Tests

`tests/wow.lua` is a small fake client that loads the real add-on through its TOC. Each test in `tests/spec_*.lua` runs on a fresh Retail and a fresh MoP client. The fake client raises an error when the add-on touches bindings or secure attributes in combat.

It cannot show that the real client accepts the secure action, or how windows look. Check those in game.
