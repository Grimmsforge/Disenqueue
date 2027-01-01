# Disenqueue

A lightweight disenchant queue that processes **one item per hardware input** - fully compliant with Blizzard's one-action-per-keypress rules. Scan your bags, bind a key (or your scroll wheel), and shred through items safely and efficiently.

Also supports the **Lesser Professions**™ - Prospecting and Milling - for those of us who recognise that Enchanting is the one true craft and everything else is just breaking rocks and grinding weeds.

<img width="1024" height="1024" alt="Disenqueue" src="https://github.com/user-attachments/assets/dbcaf466-e64d-4364-9ad5-a6140991d7bc" />

---

## Features

- **One action per input** - processes exactly one queued item per key/wheel press, staying within Blizzard's hardware input rules at all times
- **Smart bag scanning** - automatically detects eligible gear using quality, item-level, slot, expansion, bind, refund, tooltip, and appearance checks
- **Scroll wheel workflow** - bind Mouse Wheel Up/Down and scroll through your disenchant pile in seconds
- **Alt+Click bag integration** - Alt+Click items in your bags to toggle queue membership directly
- **Item locking** - permanently protect valuable items so they never enter the queue, with account-wide or character-only manual lock and auto-lock support
- **Auto-protection** - items the game refuses to disenchant, prospect, or mill are automatically locked; other failed casts only skip the item until the next scan
- **Import/Export locked lists** - share your protected item lists between characters or with friends via compact encoded strings
- **Preset settings** - save, load, list, export, and import named filter presets
- **Preset templates** - optionally create ready-to-use "Uncommon gear", "Soulbound only", and "Prospecting" presets
- **Session history** - open the history button in the queue window to review processed, skipped, and failed results; `/wdq stats` remains available
- **Lesser Professions** - optionally queue Prospecting (ore stacks of 5+) and Milling (herb stacks of 5+) alongside disenchants
- **Bind-state filter** - queue any, soulbound-only, or unbound-only gear
- **Value estimates** - a rough dust estimate, or TSM's `Destroy` and `DBMarket` totals when TSM is installed
- **Progress tracking** - live count, ETA, and percentage bar during processing
- **Resizable queue window** - drag grip to resize (4–16 visible rows) with snap-to-row and position persistence
- **Minimap button** - click to toggle the queue window; draggable with angle persistence, optional hide via settings
- **Customisable notifications** - toggle chat messages for scanning, processing, warnings, and queue changes independently
- **Combat-safe processing** - pauses while in combat, resumes after combat, and reconciles items moved between bag slots
- **Localization-ready string system** - base `enUS` locale with override files for additional client locales
- **Custom themed UI** - dark-violet design with animated chrome, cast bar, quality-bordered icons, and companion locked items panel
- **Zero combat footprint** - does nothing during combat; fully unloads keybinds when not processing

---

## Getting Started

1. Install the addon into your `Interface/AddOns/` folder and `/reload`
2. Type `/wdq build` to scan your bags and build the queue
3. Optional: choose a different **Process Key** under **Settings → AddOns → Disenqueue** (the default is the mouse wheel)
4. Click **Start** in the Disenqueue window, then scroll or press your key once per item

The process key only belongs to Disenqueue while it is processing. It returns to normal when you stop, when the queue is empty, and during combat.

---

## Slash Commands

| Command                          | Description                               |
| -------------------------------- | ----------------------------------------- |
| `/wdq build`                     | Scan bags and rebuild the queue           |
| `/wdq start`                     | Begin processing (activates the process key) |
| `/wdq stop`                      | Stop processing                           |
| `/wdq next`                      | Ready the process key for one item, then stop |
| `/wdq list`                      | Print queued items to chat                |
| `/wdq clear`                     | Clear the entire queue                    |
| `/wdq unhide`                    | Bring back items you hid from the queue   |
| `/wdq ui`                        | Toggle the queue window                   |
| `/wdq quality <min> <max>`       | Set quality filter (0–4, default: 2 4)    |
| `/wdq protect add <id\|link>`    | Permanently protect an item from queueing |
| `/wdq protect remove <id\|link>` | Remove item protection                    |
| `/wdq protect list`              | List all protected item IDs               |
| `/wdq stats`                     | Show current session totals and history count |
| `/wdq preset save <name>`        | Save current filter settings as a preset |
| `/wdq preset load <name>`        | Load a saved preset and rebuild the queue |
| `/wdq preset delete <name>`      | Delete a saved preset                    |
| `/wdq preset list`               | List saved presets                       |
| `/wdq preset export [name]`      | Open the settings export modal           |
| `/wdq preset import`             | Open the settings import modal           |
| `/wdq help`                      | Show available commands                   |

---

## Settings

Access via **Settings → AddOns → Disenqueue** or the gear icon in the UI header.

**General**

- Process Key - Scroll Wheel, Enter, Space, F, E, or R
- Minimum/Maximum Quality - filter which item rarities get queued (Poor through Epic)
- Bind State - queue any, soulbound-only, or unbound-only gear
- Protect Uncollected Appearances - enabled by default; disable it if you intentionally disenchant uncollected appearances
- Current Expansion Items Only - exclude gear from older expansions when item data supports it
- Minimum/Maximum Item Level and Equipment Slots - narrow the eligible gear set
- Queue Sort - sort by bag position, processing mode, quality, item level, or name
- Protection List Scope - choose account-wide or character-specific protection
- Queue Presets - manage saved filters, recommended templates, and encoded preset import/export
- Minimap Button - show/hide the minimap toggle button

**Notifications**

- Scan, Processing, Warning, and Queue Change notifications can each be toggled on/off

**Lesser Professions** *(subcategory)*

- Master toggle to enable/disable
- Prospecting - queue ore stacks (requires Jewelcrafting)
- Milling - queue herb stacks (requires Inscription)

---

## Lesser Professions

When enabled, Scan Bags also queues:

- **Prospecting** - ore stacks of 5+ (Jewelcrafting), including the Retail reagent bag
- **Milling** - herb stacks of 5+ (Inscription), including the Retail reagent bag

Items are grouped by mode in the queue (disenchants first, then prospect, then mill) and the correct spell is cast automatically. Stack-based items keep processing until the stack drops below 5.

---

## FAQ / Troubleshooting

**Item not appearing in queue?**
Run `/wdq build` again after opening your bags. Uncached items may appear on a second scan. Also check the quality, item-level, slot, bind, refund, appearance, and current-expansion filters.

**Nothing happens when I scroll?**
Click Start in the Disenqueue window first, and check which Process Key is chosen under Settings → AddOns → Disenqueue. Nothing happens during combat.

**"Disenchant spell not known"?**
The current character doesn't have the Enchanting profession or hasn't learned Disenchant.

**Will this get me banned?**
No. Disenqueue processes exactly one item per hardware input event, which is the same rule Blizzard applies to all actions. It does not automate, queue multiple actions, or bypass any restrictions.

---

## Compatibility

- **WoW Retail** - Midnight 12.1.7 (Interface 120107)
- **WoW Classic MoP** - 5.5.4 (Interface 50504)
- **Dependencies** - None. Fully standalone, no libraries required.
- **Conflicts** - None known. Works alongside TSM, Enchantrix, and other inventory addons.

---

## Localization

- Locale files live under `locales/`
- Base string table is `locales/enUS.lua`
- Per-locale overrides (for example `locales/deDE.lua`) can define only translated keys
- Implementation details and migration guidance are in `docs/LOCALIZATION.md`

---

## Development

- `./scripts/test.ps1` runs the tests against a simulated Retail and MoP client. It needs Lua 5.1, or Python with `pip install lupa`.
- `./scripts/validate.ps1` builds `dist/Disenqueue-<version>.zip` and checks it.
- GitHub Actions runs the tests, luacheck, and a check that every game function the add-on uses still exists. It repeats weekly, because a game patch can remove one.

### Releasing

1. Move the `Unreleased` changelog entries under a new version heading, such as `## [1.2.0] — 2027-01-31`, and set that version with `./scripts/build.ps1 -Bump minor`.
2. Smoke test one queue cycle on Retail and Classic MoP. The tests cannot replace this.
3. Commit, then push a matching tag, such as `v1.2.0`. GitHub Actions uploads the package to CurseForge, Wago, and GitHub.

Uploading needs some one-time setup, described at the top of `.github/workflows/release.yml`.

---

## License

Licensed under the [Apache License 2.0](https://www.apache.org/licenses/LICENSE-2.0). Attribution and license notices must be preserved when redistributing or modifying.
