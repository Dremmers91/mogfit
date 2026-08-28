local addonName, Addon = ...

-- Keep Mogfit isolated when these files are embedded in another addon.
Addon.Mogfit = Addon.Mogfit or {}
local Mogfit = Addon.Mogfit

local PANEL_WIDTH = 310
local PANEL_HEIGHT = 600
local ROW_HEIGHT = 42

local function CreateButton(parent, text, width)
    local button = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    button:SetSize(width or 90, 24)
    button:SetText(text)
    return button
end

local function AddBackdrop(frame)
    frame:SetBackdrop({
        bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
        edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
        tile = true,
        tileSize = 32,
        edgeSize = 24,
        insets = { left = 6, right = 6, top = 6, bottom = 6 },
    })
    frame:SetBackdropColor(0.035, 0.04, 0.055, 0.98)
end

local function CreateTransferDialog()
    local dialogParent = TransmogFrame or UIParent
    local dialog = CreateFrame("Frame", "MogfitTransferDialog", dialogParent, "BackdropTemplate")
    dialog:SetSize(336, 300)
    dialog:SetPoint("CENTER", dialogParent, "CENTER", 0, 0)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetFrameLevel(dialogParent:GetFrameLevel() + 100)
    dialog:SetClampedToScreen(true)
    dialog:EnableMouse(true)
    AddBackdrop(dialog)
    dialog:Hide()

    dialog.Title = dialog:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    dialog.Title:SetPoint("TOP", 0, -18)

    dialog.Instructions = dialog:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    dialog.Instructions:SetPoint("TOPLEFT", 26, -50)
    dialog.Instructions:SetPoint("TOPRIGHT", -26, -50)
    dialog.Instructions:SetJustifyH("LEFT")

    local scrollFrame = CreateFrame("ScrollFrame", nil, dialog, "UIPanelScrollFrameTemplate")
    scrollFrame:SetPoint("TOPLEFT", 26, -82)
    scrollFrame:SetPoint("BOTTOMRIGHT", -46, 52)

    local editBox = CreateFrame("EditBox", nil, scrollFrame)
    editBox:SetMultiLine(true)
    editBox:SetAutoFocus(false)
    editBox:SetFontObject("ChatFontNormal")
    editBox:SetTextInsets(8, 8, 8, 8)
    editBox:SetWidth(244)
    editBox:SetScript("OnEscapePressed", function()
        dialog:Hide()
    end)
    editBox:SetScript("OnTextChanged", function(self)
        self:SetHeight(math.max(155, self:GetStringHeight() + 24))
    end)
    editBox:SetScript("OnKeyDown", function(_, key)
        if dialog.mode == "export" and key == "C" and IsControlKeyDown() then
            C_Timer.After(0, function()
                if dialog:IsShown() and dialog.mode == "export" then
                    dialog:Hide()
                end
            end)
        end
    end)
    scrollFrame:SetScrollChild(editBox)
    dialog.EditBox = editBox

    local editBackdrop = CreateFrame("Frame", nil, dialog, "BackdropTemplate")
    editBackdrop:SetPoint("TOPLEFT", scrollFrame, -6, 6)
    editBackdrop:SetPoint("BOTTOMRIGHT", scrollFrame, 26, -6)
    editBackdrop:SetFrameLevel(scrollFrame:GetFrameLevel() - 1)
    editBackdrop:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8X8",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    editBackdrop:SetBackdropColor(0.01, 0.012, 0.02, 0.9)
    editBackdrop:SetBackdropBorderColor(0.33, 0.29, 0.20, 1)

    dialog.PrimaryButton = CreateButton(dialog, "Apply Preview", 120)
    dialog.PrimaryButton:SetPoint("BOTTOMRIGHT", -26, 18)

    dialog.CancelButton = CreateButton(dialog, "Cancel", 90)
    dialog.CancelButton:SetPoint("RIGHT", dialog.PrimaryButton, "LEFT", -8, 0)
    dialog.CancelButton:SetScript("OnClick", function()
        dialog:Hide()
    end)

    dialog.ErrorText = dialog:CreateFontString(nil, "OVERLAY", "GameFontRedSmall")
    dialog.ErrorText:SetPoint("BOTTOMLEFT", 26, 24)
    dialog.ErrorText:SetPoint("RIGHT", dialog.CancelButton, "LEFT", -12, 0)
    dialog.ErrorText:SetJustifyH("LEFT")

    return dialog
end

local function SetRowTooltip(row, entry)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        if entry.itemID then
            GameTooltip:SetItemByID(entry.itemID)
        elseif entry.hyperlink then
            GameTooltip:SetHyperlink(entry.hyperlink)
        else
            GameTooltip:SetText(entry.name)
        end
        if entry.reason then
            GameTooltip_AddErrorLine(GameTooltip, entry.reason)
        end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
end

local function CreateResultRow(parent, entry, yOffset)
    local row = CreateFrame("Frame", nil, parent)
    row:SetPoint("TOPLEFT", 8, yOffset)
    row:SetPoint("TOPRIGHT", -8, yOffset)
    row:SetHeight(ROW_HEIGHT)
    row:EnableMouse(true)

    row.Icon = row:CreateTexture(nil, "ARTWORK")
    row.Icon:SetSize(32, 32)
    row.Icon:SetPoint("LEFT", 3, 0)
    row.Icon:SetTexture(entry.icon)
    row.Icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    row.Name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.Name:SetPoint("TOPLEFT", row.Icon, "TOPRIGHT", 9, -2)
    row.Name:SetPoint("RIGHT", -4, 0)
    row.Name:SetJustifyH("LEFT")
    row.Name:SetWordWrap(false)
    row.Name:SetText(entry.name)

    row.Detail = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.Detail:SetPoint("BOTTOMLEFT", row.Icon, "BOTTOMRIGHT", 9, 2)
    row.Detail:SetText(entry.type == 1 and "Weapon illusion" or ("Appearance source " .. entry.sourceID))

    local divider = row:CreateTexture(nil, "BORDER")
    divider:SetColorTexture(0.45, 0.38, 0.24, 0.22)
    divider:SetHeight(1)
    divider:SetPoint("BOTTOMLEFT", 2, 0)
    divider:SetPoint("BOTTOMRIGHT", -2, 0)

    SetRowTooltip(row, entry)
    return row
end

local function CreateResultsPane()
    local pane = CreateFrame("Frame", "MogfitResultsPane", UIParent, "BackdropTemplate")
    pane:SetSize(PANEL_WIDTH, PANEL_HEIGHT)
    pane:SetClampedToScreen(true)
    pane:SetFrameStrata("HIGH")
    AddBackdrop(pane)
    pane:Hide()

    pane.Title = pane:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    pane.Title:SetPoint("TOPLEFT", 22, -19)
    pane.Title:SetText("Mogfit Import")

    pane.Summary = pane:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    pane.Summary:SetPoint("TOPLEFT", pane.Title, "BOTTOMLEFT", 0, -6)
    pane.Summary:SetPoint("RIGHT", -22, 0)
    pane.Summary:SetJustifyH("LEFT")

    pane.CloseButton = CreateFrame("Button", nil, pane, "UIPanelCloseButton")
    pane.CloseButton:SetPoint("TOPRIGHT", -5, -5)

    pane.ScrollFrame = CreateFrame("ScrollFrame", nil, pane, "UIPanelScrollFrameTemplate")
    pane.ScrollFrame:SetPoint("TOPLEFT", 18, -68)
    pane.ScrollFrame:SetPoint("BOTTOMRIGHT", -38, 18)

    pane.Content = CreateFrame("Frame", nil, pane.ScrollFrame)
    pane.Content:SetWidth(PANEL_WIDTH - 62)
    pane.Content:SetHeight(1)
    pane.ScrollFrame:SetScrollChild(pane.Content)
    pane.rows = {}
    return pane
end

local function AddSection(pane, title, color, entries, yOffset)
    if #entries == 0 then
        return yOffset
    end

    local heading = pane.Content:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    heading:SetPoint("TOPLEFT", 10, yOffset)
    heading:SetText(title .. " (" .. #entries .. ")")
    heading:SetTextColor(color.r, color.g, color.b)
    table.insert(pane.rows, heading)
    yOffset = yOffset - 25

    for _, entry in ipairs(entries) do
        local row = CreateResultRow(pane.Content, entry, yOffset)
        table.insert(pane.rows, row)
        yOffset = yOffset - ROW_HEIGHT
    end
    return yOffset - 12
end

function Mogfit:RefreshResultsPane(results)
    local pane = self.resultsPane
    if not pane then
        return
    end

    for _, region in ipairs(pane.rows) do
        region:Hide()
        if region.SetParent then
            region:SetParent(nil)
        end
    end
    wipe(pane.rows)

    local notOwnedCount = #results.notOwned
    local cannotUseCount = #results.cannotUse
    local issueCount = notOwnedCount + cannotUseCount
    if issueCount == 0 then
        pane.Summary:SetText("|cff67d26fAll appearances are available.|r")
    else
        pane.Summary:SetText(issueCount .. " imported piece" .. (issueCount == 1 and "" or "s") .. " could not be previewed.")
    end

    local yOffset = -8
    yOffset = AddSection(pane, "Not Owned", { r = 0.96, g = 0.55, b = 0.25 }, results.notOwned, yOffset)
    yOffset = AddSection(pane, "Cannot Use", { r = 0.92, g = 0.78, b = 0.32 }, results.cannotUse, yOffset)

    if issueCount == 0 then
        local complete = pane.Content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        complete:SetPoint("TOPLEFT", 10, yOffset)
        complete:SetText("The complete outfit was placed in your preview.")
        complete:SetWidth(PANEL_WIDTH - 82)
        complete:SetJustifyH("LEFT")
        table.insert(pane.rows, complete)
        yOffset = yOffset - 40
    end

    pane.Content:SetHeight(math.max(1, -yOffset + 12))
    pane:ClearAllPoints()
    pane:SetPoint("TOPLEFT", TransmogFrame, "TOPRIGHT", 6, 0)
    pane:Show()
end

function Mogfit:ShowExportDialog()
    local code, exportError = self:ExportPreview()
    if not code then
        self.Print(exportError)
        return
    end

    local dialog = self.transferDialog
    dialog.mode = "export"
    dialog.Title:SetText("Export Mogfit Outfit")
    dialog.Instructions:SetText("Press Ctrl+C to copy this code, then send it to another Mogfit user.")
    dialog.ErrorText:SetText("")
    dialog.EditBox:SetText(code)
    dialog.PrimaryButton:SetText("Done")
    dialog.PrimaryButton:SetScript("OnClick", function()
        dialog:Hide()
    end)
    dialog.CancelButton:Hide()
    dialog:Show()
    C_Timer.After(0, function()
        if dialog:IsShown() and dialog.mode == "export" then
            dialog.EditBox:SetFocus()
            dialog.EditBox:HighlightText()
        end
    end)
end

function Mogfit:ShowImportDialog()
    if not TransmogFrame or not TransmogFrame:IsShown() then
        self.Print("Open a Transmogrifier before importing an outfit.")
        return
    end

    local dialog = self.transferDialog
    dialog.mode = "import"
    dialog.Title:SetText("Import Mogfit Outfit")
    dialog.Instructions:SetText("Paste a Mogfit code below. Owned and usable pieces will replace the current preview.")
    dialog.ErrorText:SetText("")
    dialog.EditBox:SetText("")
    dialog.PrimaryButton:SetText("Apply Preview")
    dialog.PrimaryButton:SetScript("OnClick", function()
        local results, importError = Mogfit:ImportCode(dialog.EditBox:GetText())
        if not results then
            dialog.ErrorText:SetText(importError)
            return
        end
        dialog:Hide()
        Mogfit.Print(("Preview updated: %d slots applied, %d not owned, %d cannot use."):format(
            results.applied,
            #results.notOwned,
            #results.cannotUse
        ))
    end)
    dialog.CancelButton:Show()
    dialog:Show()
    dialog.EditBox:SetFocus()
end

local function AttachToTransmogFrame()
    if Mogfit.attached or not TransmogFrame then
        return
    end

    Mogfit.attached = true
    Mogfit.transferDialog = Mogfit.transferDialog or CreateTransferDialog()
    Mogfit.resultsPane = Mogfit.resultsPane or CreateResultsPane()

    local characterPreview = TransmogFrame.CharacterPreview
    local buttonParent = characterPreview or TransmogFrame
    local importButton = CreateButton(buttonParent, "Import", 82)
    local exportButton = CreateButton(buttonParent, "Export", 82)

    if characterPreview then
        local buttonFrameLevel = characterPreview:GetFrameLevel() + 20
        importButton:SetFrameLevel(buttonFrameLevel)
        exportButton:SetFrameLevel(buttonFrameLevel)
        importButton:SetPoint("BOTTOMRIGHT", characterPreview, "BOTTOMRIGHT", -22, 22)
        exportButton:SetPoint("RIGHT", importButton, "LEFT", -6, 0)
    else
        importButton:SetPoint("TOPRIGHT", TransmogFrame, "TOPRIGHT", -50, -35)
        exportButton:SetPoint("RIGHT", importButton, "LEFT", -6, 0)
    end

    importButton:SetScript("OnClick", function()
        Mogfit:ShowImportDialog()
    end)
    exportButton:SetScript("OnClick", function()
        Mogfit:ShowExportDialog()
    end)

    importButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Import a Mogfit outfit code")
        GameTooltip:AddLine("Collected appearances are placed into this preview.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    importButton:SetScript("OnLeave", GameTooltip_Hide)

    exportButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText("Export the current preview")
        GameTooltip:AddLine("Includes hidden slots, separate shoulders, weapons, illusions, and sheathe positions.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    exportButton:SetScript("OnLeave", GameTooltip_Hide)

    Mogfit.importButton = importButton
    Mogfit.exportButton = exportButton

    TransmogFrame:HookScript("OnHide", function()
        Mogfit.transferDialog:Hide()
        Mogfit.resultsPane:Hide()
    end)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("ADDON_LOADED")
loader:SetScript("OnEvent", function(_, _, loadedAddon)
    if loadedAddon == "Blizzard_Transmog" then
        AttachToTransmogFrame()
    elseif loadedAddon == addonName and C_AddOns.IsAddOnLoaded("Blizzard_Transmog") then
        AttachToTransmogFrame()
    end
end)
