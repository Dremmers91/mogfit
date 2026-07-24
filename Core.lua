local addonName, Mogfit = ...

local NO_TRANSMOG_ID = 0
local TYPE_APPEARANCE = 0
local TYPE_ILLUSION = 1
local OPTION_NONE = 0
local DISPLAY_ASSIGNED = 1
local DISPLAY_HIDDEN = 3

Mogfit.lastImportResults = { notOwned = {}, cannotUse = {} }

local function Print(message)
    DEFAULT_CHAT_FRAME:AddMessage("|cffd6ad60Mogfit:|r " .. tostring(message))
end

Mogfit.Print = Print

local function IsTransmogOpen()
    return TransmogFrame and TransmogFrame:IsShown()
end

local function GetActiveWeaponOption(slot)
    if not C_TransmogOutfitInfo.IsSlotWeaponSlot(slot) then
        return OPTION_NONE
    end

    local preview = TransmogFrame and TransmogFrame.CharacterPreview
    local pool = preview and preview.CharacterAppearanceSlotFramePool
    if pool then
        for slotFrame in pool:EnumerateActive() do
            local slotData = slotFrame.slotData
            local location = slotData and slotData.transmogLocation
            if location and location:GetSlot() == slot then
                local weaponInfo = slotData.currentWeaponOptionInfo
                if weaponInfo then
                    return weaponInfo.weaponOption
                end
            end
        end
    end

    return C_TransmogOutfitInfo.GetEquippedSlotOptionFromTransmogSlot(slot) or OPTION_NONE
end

local function AddLocationRecords(records, locations)
    for _, location in ipairs(locations or {}) do
        local option = GetActiveWeaponOption(location.slot)
        local info = C_TransmogOutfitInfo.GetViewedOutfitSlotInfo(location.slot, location.type, option)
        if info then
            table.insert(records, {
                slot = location.slot,
                type = location.type,
                option = option,
                transmogID = info.transmogID or NO_TRANSMOG_ID,
                displayType = info.displayType,
                sheatheCategory = info.sheatheCategory or 0,
            })
        end
    end
end

function Mogfit:CapturePreview()
    if not IsTransmogOpen() then
        return nil, "Open a Transmogrifier before exporting an outfit."
    end

    local appearanceLocations, illusionLocations = C_TransmogOutfitInfo.GetAllSlotLocationInfo()
    if not appearanceLocations then
        return nil, "WoW has not finished loading the Transmogrifier slots."
    end

    local outfit = { records = {}, secondaryStates = {} }
    AddLocationRecords(outfit.records, appearanceLocations)
    AddLocationRecords(outfit.records, illusionLocations)

    for slot = 0, 14 do
        if C_TransmogOutfitInfo.SlotHasSecondary(slot) then
            outfit.secondaryStates[slot] = C_TransmogOutfitInfo.GetSecondarySlotState(slot)
        end
    end

    if #outfit.records == 0 then
        return nil, "No preview appearances were available to export."
    end
    return outfit
end

function Mogfit:ExportPreview()
    local outfit, captureError = self:CapturePreview()
    if not outfit then
        return nil, captureError
    end
    return self.Codec:Encode(outfit)
end

local function GetAppearanceNameAndIcon(sourceID)
    local sourceInfo = C_TransmogCollection.GetSourceInfo(sourceID)
    if not sourceInfo then
        return "Appearance " .. sourceID, 134400, nil
    end

    local itemID = sourceInfo.itemID
    local name = sourceInfo.name
    if not name and itemID then
        name = C_Item.GetItemNameByID(itemID)
    end
    local icon = itemID and C_Item.GetItemIconByID(itemID)
    return name or ("Appearance " .. sourceID), icon or 134400, itemID, sourceInfo
end

local function GetIllusionData(sourceID)
    local matchedInfo = C_TransmogCollection.GetIllusionInfo(sourceID)
    if not matchedInfo then
        for _, info in ipairs(C_TransmogCollection.GetIllusions() or {}) do
            if info.sourceID == sourceID or info.visualID == sourceID then
                matchedInfo = info
                break
            end
        end
    end

    local name, hyperlink = C_TransmogCollection.GetIllusionStrings(sourceID)
    return {
        sourceID = matchedInfo and matchedInfo.sourceID or sourceID,
        name = name or ("Illusion " .. sourceID),
        icon = matchedInfo and matchedInfo.icon or 134400,
        hyperlink = hyperlink,
        isCollected = matchedInfo and matchedInfo.isCollected,
        isUsable = matchedInfo and matchedInfo.isUsable,
    }
end

local function ResolveAppearance(sourceID)
    local original = C_TransmogCollection.GetSourceInfo(sourceID)
    if not original then
        return nil, "cannotUse", "Appearance information is not available yet."
    end

    local sources = C_TransmogCollection.GetAppearanceSources(original.visualID, original.categoryID) or { original }
    local hasCollectedSource = false
    for _, source in ipairs(sources) do
        if source.isCollected then
            hasCollectedSource = true
            if source.isValidSourceForPlayer and source.canDisplayOnPlayer then
                return source.sourceID, nil, nil, source
            end
        end
    end

    if hasCollectedSource then
        return nil, "cannotUse", original.useError or "This character cannot use this appearance.", original
    end
    return nil, "notOwned", "This appearance has not been collected.", original
end

local function ResolveIllusion(sourceID)
    local illusion = GetIllusionData(sourceID)
    if not illusion.isCollected then
        return nil, "notOwned", "This illusion has not been collected.", illusion
    end
    if not illusion.isUsable then
        return nil, "cannotUse", "This character or weapon cannot use this illusion.", illusion
    end
    return illusion.sourceID, nil, nil, illusion
end

local function BuildMissingEntry(record, category, reason, sourceData)
    local name, icon, itemID, sourceInfo
    local hyperlink
    if record.type == TYPE_ILLUSION then
        local illusion = sourceData or GetIllusionData(record.transmogID)
        name, icon, hyperlink = illusion.name, illusion.icon, illusion.hyperlink
    else
        name, icon, itemID, sourceInfo = GetAppearanceNameAndIcon(record.transmogID)
        sourceInfo = sourceData or sourceInfo
    end

    return {
        category = category,
        name = name,
        icon = icon,
        itemID = itemID or (sourceInfo and sourceInfo.itemID),
        hyperlink = hyperlink,
        reason = reason,
        slot = record.slot,
        type = record.type,
        sourceID = record.transmogID,
    }
end

local function ApplySpecialDisplayRecord(record)
    return record.transmogID == NO_TRANSMOG_ID
        or (record.displayType ~= DISPLAY_ASSIGNED and record.displayType ~= DISPLAY_HIDDEN)
end

function Mogfit:ApplyOutfit(outfit)
    if not IsTransmogOpen() then
        return nil, "Open a Transmogrifier before importing an outfit."
    end

    C_TransmogOutfitInfo.ClearAllPendingTransmogs()

    for slot, enabled in pairs(outfit.secondaryStates or {}) do
        if C_TransmogOutfitInfo.SlotHasSecondary(slot) then
            C_TransmogOutfitInfo.SetSecondarySlotState(slot, enabled)
        end
    end

    local selectedWeaponOptions = {}
    for _, record in ipairs(outfit.records) do
        if C_TransmogOutfitInfo.IsSlotWeaponSlot(record.slot) and not selectedWeaponOptions[record.slot] then
            C_TransmogOutfitInfo.SetViewedWeaponOptionForSlot(record.slot, record.option)
            selectedWeaponOptions[record.slot] = true
        end
    end

    local results = { notOwned = {}, cannotUse = {}, applied = 0 }
    for _, record in ipairs(outfit.records) do
        local resolvedID = record.transmogID
        local category, reason, sourceData

        if not ApplySpecialDisplayRecord(record) then
            if record.type == TYPE_ILLUSION then
                resolvedID, category, reason, sourceData = ResolveIllusion(record.transmogID)
            else
                resolvedID, category, reason, sourceData = ResolveAppearance(record.transmogID)
            end
        end

        if resolvedID then
            local ok, callError = pcall(
                C_TransmogOutfitInfo.SetPendingTransmog,
                record.slot,
                record.type,
                record.option,
                resolvedID,
                record.displayType
            )
            if ok then
                local pendingInfo = C_TransmogOutfitInfo.GetViewedOutfitSlotInfo(
                    record.slot,
                    record.type,
                    record.option
                )
                if pendingInfo and pendingInfo.error and pendingInfo.error ~= 0 then
                    pcall(
                        C_TransmogOutfitInfo.RevertPendingTransmog,
                        record.slot,
                        record.type,
                        record.option
                    )
                    category = "cannotUse"
                    reason = pendingInfo.errorText or "WoW rejected this appearance for the current slot."
                else
                    results.applied = results.applied + 1
                    if C_TransmogOutfitInfo.IsSlotWeaponSlot(record.slot) then
                        pcall(
                            C_TransmogOutfitInfo.SetPendingTransmogSheatheCategory,
                            record.slot,
                            record.option,
                            record.sheatheCategory
                        )
                    end
                end
            else
                category = "cannotUse"
                reason = tostring(callError or "WoW rejected this preview appearance.")
            end
        end

        if category then
            table.insert(results[category], BuildMissingEntry(record, category, reason, sourceData))
        end
    end

    self.lastImportResults = results
    if self.RefreshResultsPane then
        self:RefreshResultsPane(results)
    end

    if TransmogFrame.RefreshSlots then
        TransmogFrame:RefreshSlots()
    end
    return results
end

function Mogfit:ImportCode(code)
    local outfit, decodeError = self.Codec:Decode(code)
    if not outfit then
        return nil, decodeError
    end
    return self:ApplyOutfit(outfit)
end

SLASH_MOGFIT1 = "/mogfit"
SlashCmdList.MOGFIT = function(argument)
    argument = (argument or ""):lower():match("^%s*(.-)%s*$")
    if argument == "export" then
        if Mogfit.ShowExportDialog then
            Mogfit:ShowExportDialog()
        end
    elseif argument == "hide" then
        if Mogfit.resultsPane then
            Mogfit.resultsPane:Hide()
        end
    elseif Mogfit.ShowImportDialog then
        Mogfit:ShowImportDialog()
    else
        Print("The Transmogrifier UI is still loading. Try again in a moment.")
    end
end
