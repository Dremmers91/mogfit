local addonName, Addon = ...

-- Keep Mogfit isolated when these files are embedded in another addon.
Addon.Mogfit = Addon.Mogfit or {}
local Mogfit = Addon.Mogfit

local NO_TRANSMOG_ID = 0
local TYPE_APPEARANCE = 0
local TYPE_ILLUSION = 1
local OPTION_NONE = 0
local DISPLAY_UNASSIGNED = 0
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
    if not IsTransmogOpen() then
        return nil, "Open a Transmogrifier before exporting an outfit."
    end

    local preview = TransmogFrame.CharacterPreview
    local itemTransmogInfoList = preview and preview:GetItemTransmogInfoList()
    if not itemTransmogInfoList then
        return nil, "WoW has not finished loading the outfit preview."
    end

    local customSetCommand = TransmogUtil.CreateCustomSetSlashCommand(itemTransmogInfoList)
    return customSetCommand:gsub("^/customset%s+", "MOGFIT ", 1)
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
        isHideVisual = matchedInfo and matchedInfo.isHideVisual,
    }
end

local function GetRecordTransmogLocation(record)
    local preview = TransmogFrame and TransmogFrame.CharacterPreview
    local slotFrame = preview and preview:GetSlotFrame(record.slot, record.type)
    return slotFrame and slotFrame:GetTransmogLocation()
end

local function ResolveAppearance(record)
    local sourceID = record.transmogID
    local original = C_TransmogCollection.GetSourceInfo(sourceID)
    if C_TransmogCollection.IsAppearanceHiddenVisual(sourceID) then
        return sourceID, nil, nil, original
    end
    if not original then
        return nil, "cannotUse", "Appearance information is not available yet."
    end

    local transmogLocation = GetRecordTransmogLocation(record)
    local sources
    if transmogLocation then
        sources = CollectionWardrobeUtil.GetSortedAppearanceSources(
            original.visualID,
            original.categoryID,
            transmogLocation
        )
    else
        sources = C_TransmogCollection.GetAppearanceSources(original.visualID, original.categoryID)
    end
    sources = sources or { original }

    local hasCollectedSource = false
    local inLegionArtifactCategory = TransmogUtil.IsCategoryLegionArtifact(original.categoryID)
    for _, source in ipairs(sources) do
        if source.isCollected then
            hasCollectedSource = true
            if CollectionWardrobeUtil.IsAppearanceUsable(source, inLegionArtifactCategory) then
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
    if illusion.isHideVisual or C_TransmogCollection.IsSpellItemEnchantmentHiddenVisual(sourceID) then
        return illusion.sourceID, nil, nil, illusion
    end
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

local function GetDisplayType(transmogID, transmogType)
    if not transmogID or transmogID <= NO_TRANSMOG_ID then
        return DISPLAY_UNASSIGNED
    end

    if transmogType == TYPE_ILLUSION then
        if C_TransmogCollection.IsSpellItemEnchantmentHiddenVisual(transmogID) then
            return DISPLAY_HIDDEN
        end
    else
        local sourceInfo = C_TransmogCollection.GetSourceInfo(transmogID)
        if C_TransmogCollection.IsAppearanceHiddenVisual(transmogID)
            or (sourceInfo and sourceInfo.isHideVisual)
        then
            return DISPLAY_HIDDEN
        end
    end

    return DISPLAY_ASSIGNED
end

local function FindWeaponOption(slot, sourceID)
    if not sourceID or sourceID <= NO_TRANSMOG_ID then
        return GetActiveWeaponOption(slot)
    end

    local category = C_TransmogOutfitInfo.GetItemModifiedAppearanceEffectiveCategory(sourceID)
    local weaponOptions, artifactOptions = C_TransmogOutfitInfo.GetWeaponOptionsForSlot(slot)
    local optionGroups = { weaponOptions or {}, artifactOptions or {} }
    for _, options in ipairs(optionGroups) do
        for _, optionInfo in ipairs(options) do
            if optionInfo.enabled then
                local collectionInfo = C_TransmogOutfitInfo.GetCollectionInfoForSlotAndOption(
                    slot,
                    optionInfo.weaponOption,
                    category
                )
                if collectionInfo then
                    return optionInfo.weaponOption
                end
            end
        end
    end

    return GetActiveWeaponOption(slot)
end

local function AddCustomSetRecord(outfit, slot, transmogType, option, transmogID)
    if transmogID and transmogID >= NO_TRANSMOG_ID then
        table.insert(outfit.records, {
            slot = slot,
            type = transmogType,
            option = option or OPTION_NONE,
            transmogID = transmogID,
            displayType = GetDisplayType(transmogID, transmogType),
            sheatheCategory = 0,
        })
    end
end

local function ConvertCustomSetList(itemTransmogInfoList)
    local outfit = { records = {}, secondaryStates = {} }

    local armorSlots = {
        { inventorySlot = INVSLOT_HEAD, outfitSlot = Enum.TransmogOutfitSlot.Head },
        { inventorySlot = INVSLOT_BACK, outfitSlot = Enum.TransmogOutfitSlot.Back },
        { inventorySlot = INVSLOT_CHEST, outfitSlot = Enum.TransmogOutfitSlot.Chest },
        { inventorySlot = INVSLOT_BODY, outfitSlot = Enum.TransmogOutfitSlot.Body },
        { inventorySlot = INVSLOT_TABARD, outfitSlot = Enum.TransmogOutfitSlot.Tabard },
        { inventorySlot = INVSLOT_WRIST, outfitSlot = Enum.TransmogOutfitSlot.Wrist },
        { inventorySlot = INVSLOT_HAND, outfitSlot = Enum.TransmogOutfitSlot.Hand },
        { inventorySlot = INVSLOT_WAIST, outfitSlot = Enum.TransmogOutfitSlot.Waist },
        { inventorySlot = INVSLOT_LEGS, outfitSlot = Enum.TransmogOutfitSlot.Legs },
        { inventorySlot = INVSLOT_FEET, outfitSlot = Enum.TransmogOutfitSlot.Feet },
    }

    for _, slotMapping in ipairs(armorSlots) do
        local info = itemTransmogInfoList[slotMapping.inventorySlot]
        if info then
            AddCustomSetRecord(outfit, slotMapping.outfitSlot, TYPE_APPEARANCE, OPTION_NONE, info.appearanceID)
        end
    end

    local shoulderInfo = itemTransmogInfoList[INVSLOT_SHOULDER]
    if shoulderInfo then
        local shoulderSlot = Enum.TransmogOutfitSlot.ShoulderRight
        AddCustomSetRecord(outfit, shoulderSlot, TYPE_APPEARANCE, OPTION_NONE, shoulderInfo.appearanceID)

        local shouldersAreSplit = shoulderInfo.secondaryAppearanceID
            and shoulderInfo.secondaryAppearanceID > NO_TRANSMOG_ID
        outfit.secondaryStates[shoulderSlot] = shouldersAreSplit
        if shouldersAreSplit then
            AddCustomSetRecord(
                outfit,
                Enum.TransmogOutfitSlot.ShoulderLeft,
                TYPE_APPEARANCE,
                OPTION_NONE,
                shoulderInfo.secondaryAppearanceID
            )
        end
    end

    local mainHandInfo = itemTransmogInfoList[INVSLOT_MAINHAND]
    if mainHandInfo then
        local mainHandSlot = Enum.TransmogOutfitSlot.WeaponMainHand
        local mainHandOption = FindWeaponOption(mainHandSlot, mainHandInfo.appearanceID)
        AddCustomSetRecord(outfit, mainHandSlot, TYPE_APPEARANCE, mainHandOption, mainHandInfo.appearanceID)
        AddCustomSetRecord(outfit, mainHandSlot, TYPE_ILLUSION, mainHandOption, mainHandInfo.illusionID)

        if mainHandInfo.secondaryAppearanceID and mainHandInfo.secondaryAppearanceID > NO_TRANSMOG_ID then
            local linkedSlotInfo = C_TransmogOutfitInfo.GetLinkedSlotInfo(mainHandSlot)
            if linkedSlotInfo then
                local secondary = linkedSlotInfo.secondarySlotInfo
                local recordCount = #outfit.records
                AddCustomSetRecord(outfit, secondary.slot, secondary.type, mainHandOption, mainHandInfo.secondaryAppearanceID)
                if #outfit.records > recordCount then
                    outfit.records[#outfit.records].linkedSecondary = true
                end
            end
        end
        if C_TransmogOutfitInfo.SlotHasSecondary(mainHandSlot) then
            outfit.secondaryStates[mainHandSlot] = mainHandInfo.secondaryAppearanceID
                and mainHandInfo.secondaryAppearanceID > NO_TRANSMOG_ID
        end
    end

    local offHandInfo = itemTransmogInfoList[INVSLOT_OFFHAND]
    if offHandInfo and offHandInfo.appearanceID and offHandInfo.appearanceID >= NO_TRANSMOG_ID then
        local offHandSlot = Enum.TransmogOutfitSlot.WeaponOffHand
        local offHandOption = FindWeaponOption(offHandSlot, offHandInfo.appearanceID)
        AddCustomSetRecord(outfit, offHandSlot, TYPE_APPEARANCE, offHandOption, offHandInfo.appearanceID)
        AddCustomSetRecord(outfit, offHandSlot, TYPE_ILLUSION, offHandOption, offHandInfo.illusionID)
    end

    return outfit
end

function Mogfit:ApplyOutfit(outfit)
    if not IsTransmogOpen() then
        return nil, "Open a Transmogrifier before importing an outfit."
    end

    C_TransmogOutfitInfo.ClearAllPendingTransmogs()

    local selectedWeaponOptions = {}
    for _, record in ipairs(outfit.records) do
        if C_TransmogOutfitInfo.IsSlotWeaponSlot(record.slot)
            and not record.linkedSecondary
            and not selectedWeaponOptions[record.slot]
        then
            C_TransmogOutfitInfo.SetViewedWeaponOptionForSlot(record.slot, record.option)
            selectedWeaponOptions[record.slot] = true
        end
    end

    for slot, enabled in pairs(outfit.secondaryStates or {}) do
        if C_TransmogOutfitInfo.SlotHasSecondary(slot) then
            C_TransmogOutfitInfo.SetSecondarySlotState(slot, enabled)
        end
    end

    local results = { notOwned = {}, cannotUse = {}, applied = 0 }
    local appliedRecords = {}
    for _, record in ipairs(outfit.records) do
        local resolvedID = record.transmogID
        local category, reason, sourceData
        local isHiddenDisplay = record.displayType == DISPLAY_HIDDEN
        local isSpecialDisplayRecord = ApplySpecialDisplayRecord(record) or isHiddenDisplay

        if isHiddenDisplay then
            -- Hidden is a slot display state in WoW 12, not an appearance that
            -- needs to pass the importing character's collection checks.
            resolvedID = NO_TRANSMOG_ID
        elseif not isSpecialDisplayRecord then
            if record.type == TYPE_ILLUSION then
                resolvedID, category, reason, sourceData = ResolveIllusion(record.transmogID)
            else
                resolvedID, category, reason, sourceData = ResolveAppearance(record)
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
                results.applied = results.applied + 1
                table.insert(appliedRecords, {
                    record = record,
                    sourceData = sourceData,
                    isSpecialDisplayRecord = isSpecialDisplayRecord,
                })
                if C_TransmogOutfitInfo.IsSlotWeaponSlot(record.slot) then
                    pcall(
                        C_TransmogOutfitInfo.SetPendingTransmogSheatheCategory,
                        record.slot,
                        record.option,
                        record.sheatheCategory
                    )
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

    -- Some slot errors arrive after SetPendingTransmog returns. Validate armor
    -- and weapon appearances after WoW updates the viewed outfit, then validate
    -- illusions after rejected weapons have been reverted. Otherwise an
    -- illusion can inherit the warning from an unusable weapon appearance.
    self.importValidationID = (self.importValidationID or 0) + 1
    local validationID = self.importValidationID

    local function RefreshValidatedResults()
        if Mogfit.importValidationID ~= validationID then
            return
        end
        Mogfit.lastImportResults = results
        if Mogfit.RefreshResultsPane then
            Mogfit:RefreshResultsPane(results)
        end
        if TransmogFrame and TransmogFrame.RefreshSlots then
            TransmogFrame:RefreshSlots()
        end
    end

    local function ValidateRecordType(recordType)
        if Mogfit.importValidationID ~= validationID or not IsTransmogOpen() then
            return
        end

        for _, applied in ipairs(appliedRecords) do
            local record = applied.record
            if not applied.isSpecialDisplayRecord and record.type == recordType then
                local pendingInfo = C_TransmogOutfitInfo.GetViewedOutfitSlotInfo(
                    record.slot,
                    record.type,
                    record.option
                )
                local hasError = pendingInfo and pendingInfo.error and pendingInfo.error ~= 0
                local hasWarning = pendingInfo and pendingInfo.warning and pendingInfo.warning ~= 0
                if hasError or hasWarning then
                    pcall(
                        C_TransmogOutfitInfo.RevertPendingTransmog,
                        record.slot,
                        record.type,
                        record.option
                    )
                    results.applied = math.max(0, results.applied - 1)
                    local reason = pendingInfo.errorText
                        or pendingInfo.warningText
                        or "WoW rejected this appearance for the current slot."
                    table.insert(
                        results.cannotUse,
                        BuildMissingEntry(record, "cannotUse", reason, applied.sourceData)
                    )
                end
            end
        end
        RefreshValidatedResults()
    end

    C_Timer.After(0.15, function()
        ValidateRecordType(TYPE_APPEARANCE)
        C_Timer.After(0.05, function()
            ValidateRecordType(TYPE_ILLUSION)
        end)
    end)

    return results
end

function Mogfit:ImportCode(code)
    if type(code) == "string" then
        code = code:gsub("[\r\n\t]", "")
        code = code:match("^%s*(.-)%s*$") or ""

        local customSetPayload = code:match("^[Mm][Oo][Gg][Ff][Ii][Tt]%s+(.+)$")
            or code:match("^/customset%s+(.+)$")
            or code:match("^customset%s+(.+)$")
        if customSetPayload then
            local itemTransmogInfoList = TransmogUtil.ParseCustomSetSlashCommand(customSetPayload)
            if not itemTransmogInfoList then
                return nil, "This is not a valid /customset v1 outfit."
            end
            return self:ApplyOutfit(ConvertCustomSetList(itemTransmogInfoList))
        end
    end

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
