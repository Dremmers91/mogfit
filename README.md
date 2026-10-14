# Mogfit

Mogfit is a World of Warcraft Retail 12.1.5 addon for sharing complete Transmogrifier previews. It exports the outfit currently visible in the Transmogrifier and imports collected, usable appearances back into the preview. It never purchases, equips, applies, or saves an outfit.

## Install

Download or clone this repository, then place its folder in `_retail_/Interface/AddOns`. If GitHub names the extracted folder `Mogfit-main`, rename it to `Mogfit`. The final layout must be:

```text
Interface/AddOns/
└── Mogfit/
    ├── Mogfit.toc
    ├── Codec.lua
    ├── Core.lua
    └── UI.lua
```

The four runtime files are `Mogfit.toc`, `Codec.lua`, `Core.lua`, and `UI.lua`. `README.md` is documentation only and WoW ignores it. After installing, restart WoW or run `/reload`.

## Player usage

- Open a Transmogrifier, then use **Export** or **Import** beside the outfit controls.
- `/mogfit` opens Import, `/mogfit export` opens Export, and `/mogfit hide` closes the results pane.
- Import applies every collected appearance the current character can use to the preview.
- Uncollected appearances appear under **Not Owned**; collected but incompatible appearances appear under **Cannot Use**.
- Hidden slots, split shoulders, weapon options, weapon illusions, and sheathe positions are preserved where Blizzard's transmog data supplies them.
- Nothing is stored between sessions; Mogfit declares no SavedVariables.

Exports use the readable `MOGFIT v1` wrapper around Blizzard's custom-set data. Blizzard `/customset v1` strings and the older checksummed `MOGFIT1` format remain importable.

## Runtime architecture

The `.toc` load order is part of the module contract:

| File | Responsibility | Important surface |
| --- | --- | --- |
| `Codec.lua` | Legacy `MOGFIT1` checksum codec and validation | `Mogfit.Codec:Encode`, `Decode`, `GetPrefix` |
| `Core.lua` | Capture, import conversion, collection/usability checks, preview application, slash command | `Mogfit:ExportPreview`, `ImportCode`, `ApplyOutfit`, `Print` |
| `UI.lua` | Import/export dialog, results pane, and Transmogrifier button attachment | `Mogfit:ShowImportDialog`, `ShowExportDialog`, `RefreshResultsPane` |

Every runtime file gets WoW's addon-private table from `...`, creates or reuses `Addon.Mogfit`, and then works only through that nested namespace:

```lua
local addonName, Addon = ...
Addon.Mogfit = Addon.Mogfit or {}
local Mogfit = Addon.Mogfit
```

This is intentional: the files can be embedded in a larger addon without putting generic keys such as `Codec`, `Print`, or `lastImportResults` on the parent addon's namespace.

Initialization is event-driven. `UI.lua` waits for Blizzard's load-on-demand `Blizzard_Transmog` addon before attaching controls. There is no database initialization, Ace library, external dependency, XML, media asset, or background update loop.

## Merge contract for another addon or coding agent

Mogfit is expected to become a module of one cohesive addon, not a second separately loaded addon. To merge it:

1. Copy the three Lua files into a clearly owned module directory such as `Modules/Mogfit/` in the destination addon.
2. Add them to the destination `.toc` in this exact order: `Codec.lua`, `Core.lua`, `UI.lua`. Do not copy `Mogfit.toc` into the combined addon.
3. Confirm the destination addon passes the same shared addon-private table as the second `...` value to its Lua files. Mogfit will live at `Addon.Mogfit` and will not require the destination's namespace name to change.
4. Keep the three files together unless deliberately refactoring their interfaces. `Core.lua` expects `Mogfit.Codec` to exist, and `UI.lua` expects the public functions installed by `Core.lua`.
5. Retain the `Blizzard_Transmog` load-on-demand wait. Calling the attachment code during ordinary addon startup is too early.
6. Decide which addon owns commands and UI globals. Mogfit currently reserves `/mogfit`, the `SlashCmdList.MOGFIT` key, `MogfitTransferDialog`, and `MogfitResultsPane`. Rename or route these only if the destination already uses them.
7. Package only the destination addon's single top-level folder. Do not ship a nested `Mogfit/` addon folder or a second `.toc` after integration.

The destination addon is expected to supply the final name and branding. Nothing in the module checks that `addonName` equals `Mogfit`; when embedded, WoW supplies the destination addon's name automatically. A merge agent may rename `Addon.Mogfit`, the slash command, named frames, and user-facing `Mogfit` labels together. Those identifiers are intentionally left unchanged in this repository so the publisher can make that decision during integration.

Treat the outfit-code labels separately from addon branding. Keeping imports for `MOGFIT v1`, `/customset v1`, and legacy `MOGFIT1` codes preserves compatibility with outfits users already shared, even if the combined addon exports under a new display name later.

Merge invariants an agent should preserve:

- `Mogfit:ImportCode(code)` returns `results` or `nil, error` and requires the Transmogrifier to be open.
- `Mogfit:ExportPreview()` returns `code` or `nil, error` and reads the visible preview, not equipped gear.
- `Mogfit.lastImportResults` is session-only UI state.
- Import clears pending transmogs and changes only the preview. WoW's normal save/apply action remains the user's final step.
- Outfit codes contain public appearance/illusion identifiers and preview state only—no character, realm, account, or inventory data.
- Named frames and slash-command identifiers are the only intentional global names owned by this module.

If the destination addon has its own module framework, lifecycle, dialogs, or slash router, the clean seam is to keep `Codec.lua` and the import/export logic in `Core.lua`, replace `UI.lua`, and route commands into `Mogfit:ImportCode` and `Mogfit:ExportPreview`.

## Pre-publish test checklist

Test on the supported Retail client before publishing or merging:

1. Export and re-import an ordinary armor outfit.
2. Round-trip hidden helm, cloak, chest, and other supported slots.
3. Use different left and right shoulder appearances.
4. Test one-handed, two-handed, dual-wield, shield, ranged, and Legion artifact options where available.
5. Test collected and uncollected weapon illusions.
6. Import an outfit from another armor class and confirm both results sections.
7. Change weapon sheathe position and confirm it survives a round trip.
8. Import a Blizzard `/customset v1` string and an older `MOGFIT1` string.
9. Confirm `/reload` produces no Lua errors with and without opening the Transmogrifier.
10. Confirm the installed folder contains the four runtime files directly under `Mogfit/`.

## Blizzard API boundary

The implementation targets the slot-based transmog APIs introduced for WoW 12, chiefly `C_TransmogOutfitInfo.GetAllSlotLocationInfo`, `GetViewedOutfitSlotInfo`, `SetPendingTransmog`, `SetSecondarySlotState`, `SetViewedWeaponOptionForSlot`, and `SetPendingTransmogSheatheCategory`. Re-test the full checklist whenever the `.toc` interface version changes.
