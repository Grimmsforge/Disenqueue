# Localization Guide

Disenqueue now ships with a lightweight localization system:

- Locale loader: core/Locale.lua
- Base locale: locales/enUS.lua
- Optional overrides: locales/[locale].lua

## How It Works

1. Use `ns.RegisterLocale("<locale>", { ... })` to register locale strings.
2. Use `ns.L("KEY")` or `ns.L("KEY", arg1, arg2, ...)` in code.
3. If a key is missing in the active locale, Disenqueue falls back to `enUS`.
4. If a key is missing in `enUS`, the key name itself is shown.

## Adding a New Locale

1. Create `locales/[locale].lua` (for example: `frFR.lua`).
2. Register only translated keys that differ from `enUS`.
3. Add the file to `Disenqueue.toc` after `locales/enUS.lua`.

Example:

```lua
local _, ns = ...

ns.RegisterLocale("frFR", {
    CORE_QUEUE_COMPLETE = "File terminee !",
})
```

## Key Naming Convention

- Prefix keys by module (`CORE_`, `SETTINGS_`, `EXPORT_`, `LOCKED_`).
- Keep values user-facing and concise.
- Prefer `%s`/`%d` placeholders for dynamic values.

## Suggested Next Migration Targets

- ui/Main.lua labels and hints
- ui/Minimap.lua tooltips/menu labels
- Remaining Settings subcategory strings
- Disenqueue.toc localized `Title-<locale>` and `Notes-<locale>` metadata
