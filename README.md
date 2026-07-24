# Mogfit

Mogfit is a World of Warcraft Retail 12.0.7 addon for sharing complete Transmogrifier previews.

## MVP behavior

- Adds **Export** and **Import** buttons beside the Transmogrifier outfit controls.
- Exports the appearances currently shown in the preview—not merely the character's equipped items.
- Preserves all 12.0 outfit slots, separate shoulders, hidden/equipped/unassigned states, weapon options, weapon illusions, and sheathe positions.
- Imports every collected appearance that the current character can use directly into the preview.
- Shows uncollected appearances in a right-side **Not Owned** section.
- Shows collected but incompatible appearances in a **Cannot Use** section.
- Does not purchase, equip, apply, or save an outfit. WoW's normal save/apply button remains the final action.
- Stores nothing between sessions.

## Install for testing

1. Copy this repository folder into `_retail_/Interface/AddOns/Mogfit`.
2. The resulting folder must contain `Mogfit.toc`, `Codec.lua`, `Core.lua`, and `UI.lua` directly.
3. Restart WoW or run `/reload`.
4. Talk to a Transmogrifier and use the new **Export** and **Import** buttons.

The slash command `/mogfit` opens Import while the Transmogrifier is open. `/mogfit export` opens Export, and `/mogfit hide` closes the results pane.

## Outfit code

Mogfit exports a readable `MOGFIT v1` code. It contains 17 comma-separated appearance and illusion identifiers in Blizzard's fixed custom-set slot order, including split shoulders and paired artifact weapons. The code is intentionally not a slash command; paste it into Mogfit's Import panel rather than WoW chat.

Blizzard `/customset v1` strings and the original checksummed `MOGFIT1` format remain importable for backward compatibility.

Codes intentionally contain only public transmog identifiers and preview state. They contain no character, account, realm, or inventory information.

## In-game test checklist

Test these cases on Retail 12.0.7 before publishing:

1. Export and re-import an ordinary armor outfit.
2. Hide the helm, cloak, chest, and other supported slots, then round-trip the preview.
3. Use different left and right shoulder appearances.
4. Test one-handed, two-handed, dual-wield, shield, ranged, and Legion artifact options where available.
5. Test collected and uncollected weapon illusions.
6. Import an outfit from another armor class and confirm the two result sections.
7. Change weapon sheathe position and confirm that it survives a round trip.
8. Damage the final character of a code and confirm that Mogfit rejects it.

## Development notes

Mogfit targets the slot-based transmog API introduced in WoW 12:

- `C_TransmogOutfitInfo.GetAllSlotLocationInfo`
- `C_TransmogOutfitInfo.GetViewedOutfitSlotInfo`
- `C_TransmogOutfitInfo.SetPendingTransmog`
- `C_TransmogOutfitInfo.SetSecondarySlotState`
- `C_TransmogOutfitInfo.SetViewedWeaponOptionForSlot`
- `C_TransmogOutfitInfo.SetPendingTransmogSheatheCategory`

The UI integration intentionally waits for Blizzard's load-on-demand `Blizzard_Transmog` addon.
